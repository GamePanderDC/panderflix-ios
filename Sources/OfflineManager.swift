import Foundation
import Network
import UserNotifications

private struct BgDownloadMeta: Sendable {
    let dlId: String
    let dst: URL
    let subUrl: String?
    let fileName: String
    let title: String
    let subtitle: String
}

private final class BgTransferRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var metaByTaskId: [Int: BgDownloadMeta] = [:]
    private var lastProgTsById: [String: TimeInterval] = [:]

    func set(_ taskId: Int, meta: BgDownloadMeta) {
        lock.lock()
        metaByTaskId[taskId] = meta
        lock.unlock()
    }

    func get(_ taskId: Int) -> BgDownloadMeta? {
        lock.lock()
        let v = metaByTaskId[taskId]
        lock.unlock()
        return v
    }

    func remove(_ taskId: Int) -> BgDownloadMeta? {
        lock.lock()
        let v = metaByTaskId.removeValue(forKey: taskId)
        lock.unlock()
        return v
    }

    func shouldPublishProgress(taskId: Int, minInterval: TimeInterval = 1.2) -> BgDownloadMeta? {
        lock.lock()
        defer { lock.unlock() }
        guard let m = metaByTaskId[taskId] else { return nil }
        let nowTs = Date().timeIntervalSince1970
        let prev = lastProgTsById[m.dlId] ?? 0.0
        guard (nowTs - prev) >= minInterval else { return nil }
        lastProgTsById[m.dlId] = nowTs
        return m
    }

    func shouldPublishProgress(dlId: String, minInterval: TimeInterval = 1.2) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let nowTs = Date().timeIntervalSince1970
        let prev = lastProgTsById[dlId] ?? 0.0
        guard (nowTs - prev) >= minInterval else { return false }
        lastProgTsById[dlId] = nowTs
        return true
    }
}

typealias OfflineDownloadManager = OfflineManager

@MainActor
final class OfflineManager: NSObject, ObservableObject, URLSessionDownloadDelegate {
    @Published private(set) var entries: [OfflineDownloadItem] = []
    @Published private(set) var isUnmetered: Bool = true
    @Published private(set) var isWifiConnected: Bool = false

    private let api: PanderFlixAPI
    private var tasks: [String: Task<Void, Never>] = [:]
    private var bgDownloadTasks: [String: URLSessionDownloadTask] = [:]
    private let bgRegistry = BgTransferRegistry()
    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "pf.net.monitor")
    private let indexQueue = DispatchQueue(label: "pf.offline.index", qos: .utility)
    private var lastIndexSaveAt: TimeInterval = 0
    private var notifAsked = false

    private lazy var bgSession: URLSession = {
        let cfg = URLSessionConfiguration.background(withIdentifier: "com.panderflix.app.offline.bg")
        cfg.isDiscretionary = false
        cfg.sessionSendsLaunchEvents = true
        cfg.allowsExpensiveNetworkAccess = true
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    nonisolated private static func offlineRootDir() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("PanderFlixOffline", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    nonisolated private static func safeFileName(for id: String) -> String {
        id.replacingOccurrences(of: "[^A-Za-z0-9._-]", with: "_", options: .regularExpression) + ".mp4"
    }

    private var rootDir: URL { Self.offlineRootDir() }

    private var indexUrl: URL { rootDir.appendingPathComponent("index.json") }

    init(api: PanderFlixAPI) {
        self.api = api
        super.init()
        _ = self.bgSession
        loadIndex()
        monitor.pathUpdateHandler = { [weak self] path in
            let unmetered = !path.isExpensive && path.status == .satisfied
            let wifiOk = !path.isExpensive && path.status == .satisfied && path.usesInterfaceType(.wifi)
            Task { @MainActor [weak self] in
                self?.isUnmetered = unmetered
                self?.isWifiConnected = wifiOk
                if unmetered {
                    self?.resumeAllWifiWaiting()
                }
            }
        }
        monitor.start(queue: monitorQueue)
    }

    private func loadIndex() {
        guard let data = try? Data(contentsOf: indexUrl),
              let decoded = try? JSONDecoder().decode([OfflineDownloadItem].self, from: data) else {
            return
        }
        entries = decoded.map { it in
            var copy = it
            if copy.status == "COMPLETED" && !FileManager.default.fileExists(atPath: fileUrl(copy.localFileName).path) {
                copy.status = "FAILED"
                copy.error = "Файл удалён"
            } else if copy.status == "QUEUED" || copy.status == "PREPARING" || copy.status == "DOWNLOADING" {
                copy.status = "PAUSED"
                copy.stage = "Пауза"
            }
            return copy
        }
        saveIndex()
    }

    private func saveIndex(force: Bool = true) {
        let now = Date().timeIntervalSince1970
        if !force && (now - lastIndexSaveAt) < 4.0 {
            return
        }
        lastIndexSaveAt = now
        let snapshot = entries
        let dstUrl = indexUrl
        indexQueue.async {
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: dstUrl, options: .atomic)
            }
        }
    }

    func fileUrl(_ name: String) -> URL {
        rootDir.appendingPathComponent(name)
    }

    func findCompleted(_ id: String) -> OfflineDownloadItem? {
        entries.first { $0.id == id && $0.status == "COMPLETED" && FileManager.default.fileExists(atPath: fileUrl($0.localFileName).path) }
    }

    func isBusy(_ id: String) -> Bool {
        entries.contains { $0.id == id && ($0.status == "QUEUED" || $0.status == "PREPARING" || $0.status == "DOWNLOADING") }
    }

    func enqueue(id: String, groupKey: String, uid: String, title: String, subtitle: String, type: String, episodeNum: Int, mode: String, url: String = "", hash: String = "", fileId: Int = 1, itemId: String = "", posterUrl: String = "", quality: String = "", rx9070_4k: Bool = false, isAnime: Bool = false) -> Bool {
        if findCompleted(id) != nil || isBusy(id) { return false }
        if !notifAsked {
            notifAsked = true
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        let safeName = Self.safeFileName(for: id)
        let waitWifi = api.store.wifiOnlyDownloads && !isUnmetered
        let item = OfflineDownloadItem(
            id: id,
            groupKey: groupKey,
            uid: uid,
            title: title,
            subtitle: subtitle,
            type: type,
            episodeNum: episodeNum,
            mode: mode,
            localFileName: safeName,
            subFileName: "",
            posterUrl: posterUrl,
            status: waitWifi ? "PAUSED" : "QUEUED",
            stage: waitWifi ? "Ожидание Wi-Fi…" : "В очереди…",
            progress: 0.0,
            resumePosSec: 0.0,
            durationSec: 0.0,
            needsSync: false,
            addedAt: Date().timeIntervalSince1970,
            error: "",
            sourceUrl: url,
            torrentHash: hash,
            torrentFileId: fileId,
            itemId: itemId,
            quality: quality,
            rx9070_4k: rx9070_4k,
            isAnime: isAnime
        )
        entries = [item] + entries.filter { $0.id != id }
        saveIndex()
        if !waitWifi {
            startTask(for: item)
        }
        return true
    }

    func pause(_ id: String) {
        tasks[id]?.cancel()
        tasks[id] = nil
        bgDownloadTasks[id]?.cancel()
        bgDownloadTasks[id] = nil
        update(id) {
            $0.status = "PAUSED"
            $0.stage = "Пауза"
            $0.error = ""
        }
    }

    func resume(_ id: String) {
        guard let cur = entries.first(where: { $0.id == id }) else { return }
        if api.store.wifiOnlyDownloads && !isUnmetered {
            update(id) { $0.status = "PAUSED"; $0.stage = "Ожидание Wi-Fi…" }
            return
        }
        update(id) { $0.status = "QUEUED"; $0.stage = "Подготовка…"; $0.error = "" }
        startTask(for: cur)
    }

    func resumeAllWifiWaiting() {
        if api.store.wifiOnlyDownloads && !isUnmetered { return }
        entries.filter { $0.status == "PAUSED" && $0.stage.contains("Wi-Fi") }.forEach { resume($0.id) }
    }

    func delete(_ id: String) {
        tasks[id]?.cancel()
        tasks[id] = nil
        bgDownloadTasks[id]?.cancel()
        bgDownloadTasks[id] = nil
        if let cur = entries.first(where: { $0.id == id }) {
            try? FileManager.default.removeItem(at: fileUrl(cur.localFileName))
            if !cur.subFileName.isEmpty {
                try? FileManager.default.removeItem(at: fileUrl(cur.subFileName))
            }
        }
        entries.removeAll { $0.id == id }
        saveIndex()
    }

    func clearAll() {
        tasks.values.forEach { $0.cancel() }
        tasks.removeAll()
        bgDownloadTasks.values.forEach { $0.cancel() }
        bgDownloadTasks.removeAll()
        entries.forEach {
            try? FileManager.default.removeItem(at: fileUrl($0.localFileName))
            if !$0.subFileName.isEmpty {
                try? FileManager.default.removeItem(at: fileUrl($0.subFileName))
            }
        }
        entries = []
        saveIndex()
    }

    func updateResumePos(_ id: String, pos: Double, dur: Double) {
        guard pos >= 2.0 else { return }
        update(id) {
            $0.resumePosSec = pos
            if dur > 0 { $0.durationSec = dur }
            $0.needsSync = true
        }
    }

    func markSynced(_ id: String) {
        update(id) { $0.needsSync = false }
    }

    private func update(_ id: String, persistNow: Bool = true, _ mutate: (inout OfflineDownloadItem) -> Void) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        var copy = entries[idx]
        mutate(&copy)
        entries[idx] = copy
        saveIndex(force: persistNow)
    }

    private func startTask(for spec: OfflineDownloadItem) {
        tasks[spec.id]?.cancel()
        let id = spec.id
        tasks[id] = Task { [weak self] in
            guard let self else { return }
            do {
                update(id) { $0.status = "PREPARING"; $0.stage = (spec.rx9070_4k == true) ? "PanderVision 4K HEVC…" : "Подготовка потока…" }
                var prep = try await api.prepareOffline(
                    mode: spec.mode,
                    title: spec.title,
                    subtitle: spec.subtitle,
                    url: spec.sourceUrl,
                    hash: spec.torrentHash,
                    fileId: spec.torrentFileId,
                    itemId: spec.itemId,
                    rx9070_4k: spec.rx9070_4k ?? false,
                    transcodeQuality: spec.quality,
                    isAnime: spec.isAnime ?? false,
                    fps60: api.store.rx9070Fps60,
                    preferHevc: spec.rx9070_4k ?? false
                )
                while prep.status != "ready" {
                    try Task.checkCancellation()
                    if prep.status == "error" {
                        throw PanderFlixError(message: prep.error ?? "Ошибка подготовки")
                    }
                    let pct = prep.progress ?? 0.0
                    let verb = (spec.rx9070_4k == true) ? "PanderVision 4K HEVC" : "Конвертация на сервере"
                    update(id, persistNow: false) { $0.progress = pct * 0.4; $0.stage = "\(verb) (\(Int(pct * 100))%)" }
                    try await Task.sleep(nanoseconds: 1_200_000_000)
                    if let jid = prep.job_id {
                        prep = try await api.offlineJobStatus(jobId: jid)
                    } else {
                        break
                    }
                }
                guard let dlPath = prep.download_url, let dlUrl = URL(string: api.resolveUrl(dlPath)) else {
                    throw PanderFlixError(message: "Нет ссылки для скачивания")
                }
                try Task.checkCancellation()
                update(id) { $0.status = "DOWNLOADING"; $0.stage = "Скачивание в фоне…"; $0.progress = 0.45 }
                var req = URLRequest(url: dlUrl)
                for (k, v) in api.authHeaders() { req.setValue(v, forHTTPHeaderField: k) }
                let dst = fileUrl(spec.localFileName)
                let meta = BgDownloadMeta(
                    dlId: id,
                    dst: dst,
                    subUrl: prep.subtitle_url,
                    fileName: spec.localFileName,
                    title: spec.title,
                    subtitle: spec.subtitle
                )
                let dlTask = bgSession.downloadTask(with: req)
                dlTask.taskDescription = id
                bgRegistry.set(dlTask.taskIdentifier, meta: meta)
                bgDownloadTasks[id] = dlTask
                dlTask.resume()
            } catch is CancellationError {
                // Keep PAUSED/deleted state intact
            } catch {
                update(id) {
                    $0.status = "FAILED"
                    $0.stage = "Ошибка"
                    $0.error = error.localizedDescription
                }
            }
            tasks[id] = nil
        }
    }

    private func completeBackgroundDownload(meta: BgDownloadMeta) {
        bgDownloadTasks[meta.dlId] = nil
        Task { [weak self] in
            guard let self else { return }
            var subName = ""
            if let subPath = meta.subUrl, !subPath.isEmpty, let vtt = try? await api.fetchText(subPath), !vtt.isEmpty {
                subName = meta.fileName + ".vtt"
                try? vtt.write(to: fileUrl(subName), atomically: true, encoding: .utf8)
            }
            update(meta.dlId) {
                $0.status = "COMPLETED"
                $0.stage = "Готово"
                $0.progress = 1.0
                $0.subFileName = subName
                $0.error = ""
            }
            let content = UNMutableNotificationContent()
            content.title = "Загрузка завершена"
            content.body = meta.subtitle.isEmpty ? meta.title : "\(meta.title) — \(meta.subtitle)"
            content.sound = .default
            let nReq = UNNotificationRequest(identifier: "pf_dl_\(meta.dlId)", content: content, trigger: nil)
            try? await UNUserNotificationCenter.current().add(nReq)
        }
    }

    private func completeReconciledBackgroundDownload(dlId: String) {
        bgDownloadTasks[dlId] = nil
        guard let cur = entries.first(where: { $0.id == dlId }) else { return }
        let meta = BgDownloadMeta(
            dlId: dlId,
            dst: fileUrl(cur.localFileName),
            subUrl: nil,
            fileName: cur.localFileName,
            title: cur.title,
            subtitle: cur.subtitle
        )
        completeBackgroundDownload(meta: meta)
    }

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let targetId: String
        if let meta = bgRegistry.shouldPublishProgress(taskId: downloadTask.taskIdentifier) {
            targetId = meta.dlId
        } else if let descId = downloadTask.taskDescription, !descId.isEmpty, bgRegistry.shouldPublishProgress(dlId: descId) {
            targetId = descId
        } else {
            return
        }
        let frac = totalBytesExpectedToWrite > 0 ? min(1.0, max(0.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))) : 0.25
        let pct = Int(frac * 100)
        Task { @MainActor [weak self] in
            self?.update(targetId, persistNow: false) {
                $0.status = "DOWNLOADING"
                $0.stage = "Скачивание в фоне (\(pct)%)"
                $0.progress = 0.45 + 0.55 * frac
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let meta = bgRegistry.get(downloadTask.taskIdentifier)
        let resolvedId = meta?.dlId ?? downloadTask.taskDescription ?? ""
        guard !resolvedId.isEmpty else {
            try? FileManager.default.removeItem(at: location)
            return
        }
        if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            try? FileManager.default.removeItem(at: location)
            let code = http.statusCode
            Task { @MainActor [weak self] in
                self?.bgDownloadTasks[resolvedId] = nil
                self?.update(resolvedId) {
                    $0.status = "FAILED"
                    $0.stage = "Ошибка HTTP \(code)"
                    $0.error = "Сервер вернул HTTP \(code)"
                }
            }
            return
        }
        let dstUrl = meta?.dst ?? Self.offlineRootDir().appendingPathComponent(Self.safeFileName(for: resolvedId))
        do {
            try? FileManager.default.removeItem(at: dstUrl)
            try FileManager.default.moveItem(at: location, to: dstUrl)
            Task { @MainActor [weak self] in
                if let meta {
                    self?.completeBackgroundDownload(meta: meta)
                } else {
                    self?.completeReconciledBackgroundDownload(dlId: resolvedId)
                }
            }
        } catch {
            Task { @MainActor [weak self] in
                self?.bgDownloadTasks[resolvedId] = nil
                self?.update(resolvedId) {
                    $0.status = "FAILED"
                    $0.stage = "Ошибка сохранения"
                    $0.error = error.localizedDescription
                }
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let removedMeta = bgRegistry.remove(task.taskIdentifier)
        guard let error else { return }
        let resolvedId = removedMeta?.dlId ?? task.taskDescription ?? ""
        guard !resolvedId.isEmpty else { return }
        let nsErr = error as NSError
        if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled { return }
        Task { @MainActor [weak self] in
            self?.bgDownloadTasks[resolvedId] = nil
            self?.update(resolvedId) {
                $0.status = "FAILED"
                $0.stage = "Ошибка сети"
                $0.error = error.localizedDescription
            }
        }
    }
}
