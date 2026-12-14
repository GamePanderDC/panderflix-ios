import Foundation
import Network

@MainActor
final class OfflineManager: ObservableObject {
    @Published private(set) var entries: [OfflineDownloadItem] = []
    @Published private(set) var isUnmetered: Bool = true

    private let api: PanderFlixAPI
    private var tasks: [String: Task<Void, Never>] = [:]
    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "pf.net.monitor")

    private var rootDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("PanderFlixOffline", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var indexUrl: URL { rootDir.appendingPathComponent("index.json") }

    init(api: PanderFlixAPI) {
        self.api = api
        loadIndex()
        monitor.pathUpdateHandler = { [weak self] path in
            let unmetered = !path.isExpensive && path.status == .satisfied
            Task { @MainActor [weak self] in
                self?.isUnmetered = unmetered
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

    private func saveIndex() {
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: indexUrl, options: .atomic)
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
        let safeName = id.replacingOccurrences(of: "[^A-Za-z0-9._-]", with: "_", options: .regularExpression) + ".mp4"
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
        entries.forEach {
            try? FileManager.default.removeItem(at: fileUrl($0.localFileName))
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

    private func update(_ id: String, _ mutate: (inout OfflineDownloadItem) -> Void) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        var copy = entries[idx]
        mutate(&copy)
        entries[idx] = copy
        saveIndex()
    }

    private func startTask(for spec: OfflineDownloadItem) {
        tasks[spec.id]?.cancel()
        let id = spec.id
        tasks[id] = Task { [weak self] in
            guard let self else { return }
            do {
                update(id) { $0.status = "PREPARING"; $0.stage = (spec.rx9070_4k == true) ? "RX 9070 AI…" : "Подготовка потока…" }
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
                    isAnime: spec.isAnime ?? false
                )
                while prep.status != "ready" {
                    try Task.checkCancellation()
                    if prep.status == "error" {
                        throw PanderFlixError(message: prep.error ?? "Ошибка подготовки")
                    }
                    let pct = prep.progress ?? 0.0
                    let verb = (spec.rx9070_4k == true) ? "RX 9070 AI апскейл" : "Конвертация на сервере"
                    update(id) { $0.progress = pct * 0.4; $0.stage = "\(verb) (\(Int(pct * 100))%)" }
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
                update(id) { $0.status = "DOWNLOADING"; $0.stage = "Скачивание файла…"; $0.progress = 0.45 }
                var req = URLRequest(url: dlUrl)
                for (k, v) in api.authHeaders() { req.setValue(v, forHTTPHeaderField: k) }
                let (tmpUrl, resp) = try await URLSession.shared.download(for: req)
                try Task.checkCancellation()
                if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
                    throw PanderFlixError(message: "HTTP \(http.statusCode)")
                }
                let dst = fileUrl(spec.localFileName)
                try? FileManager.default.removeItem(at: dst)
                try FileManager.default.moveItem(at: tmpUrl, to: dst)

                var subName = ""
                if let subPath = prep.subtitle_url, !subPath.isEmpty, let vtt = try? await api.fetchText(subPath), !vtt.isEmpty {
                    subName = spec.localFileName + ".vtt"
                    try? vtt.write(to: fileUrl(subName), atomically: true, encoding: .utf8)
                }

                update(id) {
                    $0.status = "COMPLETED"
                    $0.stage = "Готово"
                    $0.progress = 1.0
                    $0.subFileName = subName
                    $0.error = ""
                }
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
}
