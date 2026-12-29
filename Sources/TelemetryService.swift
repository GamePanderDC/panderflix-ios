import Foundation
import UIKit

private let pfPendingCrashDefaultsKey = "pf_pending_crash_v1"

private func pfUncaughtExceptionHandler(_ exception: NSException) {
    let name = exception.name.rawValue
    let reason = exception.reason ?? "Uncaught NSException"
    let stack = exception.callStackSymbols.joined(separator: "\n")
    let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.1.0"
    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "56"
    let route = TelemetryService.shared.snapshotRoute()
    let payload: [String: Any] = [
        "platform": "ios",
        "version": "\(ver) (\(build))",
        "kind": "crash",
        "message": "\(name): \(reason)",
        "stack": stack,
        "route": route,
        "ts": Date().timeIntervalSince1970,
    ]
    UserDefaults.standard.set(payload, forKey: pfPendingCrashDefaultsKey)
    UserDefaults.standard.synchronize()
}

final class TelemetryService: @unchecked Sendable {
    static let shared = TelemetryService()

    private let lock = NSLock()
    private var api: PanderFlixAPI? = nil
    private var currentRoute: String = "launch"
    private var lastSentAtByKey: [String: TimeInterval] = [:]
    private var crashHandlerInstalled: Bool = false
    private var startupDeviceBeaconSent: Bool = false
    private var lastDevicePerfSentAt: TimeInterval = 0
    private var cachedScreenString: String = ""
    private var cachedScreenScale: Double = 2.0

    private init() {}

    var appVersionString: String {
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "56"
        return "\(ver) (\(build))"
    }

    var deviceModelIdentifier: String {
        var sysInfo = utsname()
        uname(&sysInfo)
        let mirror = Mirror(reflecting: sysInfo.machine)
        let raw = mirror.children.reduce(into: "") { acc, el in
            guard let v = el.value as? Int8, v != 0 else { return }
            acc.append(Character(UnicodeScalar(UInt8(v))))
        }
        return raw.isEmpty ? "iPhone" : raw
    }

    var deviceRamGb: Double {
        let gb = Double(ProcessInfo.processInfo.physicalMemory) / (1024.0 * 1024.0 * 1024.0)
        return (gb * 100.0).rounded() / 100.0
    }

    var deviceCpuCores: Int {
        ProcessInfo.processInfo.processorCount
    }

    var deviceTier: String {
        let ram = deviceRamGb
        if ram <= 3.2 { return "low" }
        if ram < 5.5 { return "mid" }
        return "high"
    }

    var isLowTierDevice: Bool {
        deviceTier == "low"
    }

    @MainActor
    func captureScreenMetrics() {
        let bounds = UIScreen.main.bounds
        let scale = Double(UIScreen.main.scale)
        let w = Int(round(bounds.width * CGFloat(scale)))
        let h = Int(round(bounds.height * CGFloat(scale)))
        let screenStr = "\(min(w, h))x\(max(w, h))"
        lock.lock()
        cachedScreenString = screenStr
        cachedScreenScale = (scale * 100.0).rounded() / 100.0
        lock.unlock()
    }

    func sendStartupDeviceBeaconIfNeeded(force: Bool = false) {
        lock.lock()
        let already = startupDeviceBeaconSent
        if !already || force {
            startupDeviceBeaconSent = true
        }
        lock.unlock()
        if already && !force { return }
        reportDevicePerf(
            avgFps: nil,
            dropPct: nil,
            playbackMode: "startup",
            title: "",
            autoDowngraded: false
        )
    }

    static func reportDevicePerf(
        avgFps: Double? = nil,
        dropPct: Double? = nil,
        playbackMode: String = "",
        title: String = "",
        autoDowngraded: Bool = false
    ) {
        shared.reportDevicePerf(
            avgFps: avgFps,
            dropPct: dropPct,
            playbackMode: playbackMode,
            title: title,
            autoDowngraded: autoDowngraded
        )
    }

    func reportDevicePerf(
        avgFps: Double? = nil,
        dropPct: Double? = nil,
        playbackMode: String = "",
        title: String = "",
        autoDowngraded: Bool = false
    ) {
        let now = Date().timeIntervalSince1970
        lock.lock()
        let currentApi = api
        let screenStr = cachedScreenString
        let dprVal = cachedScreenScale
        let isPlaybackSample = (avgFps != nil || dropPct != nil || autoDowngraded)
        if isPlaybackSample && !autoDowngraded && (now - lastDevicePerfSentAt) < 8.0 {
            lock.unlock()
            return
        }
        if isPlaybackSample {
            lastDevicePerfSentAt = now
        }
        lock.unlock()

        guard let currentApi,
              !currentApi.userSession.serverUrl.isEmpty,
              !currentApi.userSession.accessToken.isEmpty else {
            return
        }

        let model = deviceModelIdentifier
        let cores = deviceCpuCores
        let ram = deviceRamGb
        let tier = deviceTier
        let hw4k60 = (tier != "low")
        let tierReason = "\(model) · \(String(format: "%.1f", ram))GB · \(cores)c"

        if screenStr.isEmpty {
            Task { @MainActor in
                self.captureScreenMetrics()
                self.lock.lock()
                let s = self.cachedScreenString
                let d = self.cachedScreenScale
                self.lock.unlock()
                self.sendDevicePerfPayload(
                    api: currentApi,
                    model: model,
                    cores: cores,
                    ram: ram,
                    screen: s,
                    dpr: d,
                    hw4k60: hw4k60,
                    tier: tier,
                    tierReason: tierReason,
                    avgFps: avgFps,
                    dropPct: dropPct,
                    playbackMode: playbackMode,
                    title: title,
                    autoDowngraded: autoDowngraded
                )
            }
        } else {
            sendDevicePerfPayload(
                api: currentApi,
                model: model,
                cores: cores,
                ram: ram,
                screen: screenStr,
                dpr: dprVal,
                hw4k60: hw4k60,
                tier: tier,
                tierReason: tierReason,
                avgFps: avgFps,
                dropPct: dropPct,
                playbackMode: playbackMode,
                title: title,
                autoDowngraded: autoDowngraded
            )
        }
    }

    private func sendDevicePerfPayload(
        api: PanderFlixAPI,
        model: String,
        cores: Int,
        ram: Double,
        screen: String,
        dpr: Double,
        hw4k60: Bool,
        tier: String,
        tierReason: String,
        avgFps: Double?,
        dropPct: Double?,
        playbackMode: String,
        title: String,
        autoDowngraded: Bool
    ) {
        let urlStr = api.resolveUrl("/pf-cinema/api/telemetry/device")
        guard let url = URL(string: urlStr) else { return }
        var body: [String: Any] = [
            "platform": "ios",
            "version": appVersionString,
            "device_label": "iOS · \(model)",
            "gpu_vendor": "Apple",
            "gpu_renderer": "Apple GPU (\(model))",
            "cpu_cores": cores,
            "ram_gb": ram,
            "screen": screen,
            "dpr": dpr,
            "hw_4k60": hw4k60,
            "hw_4k30": true,
            "tier": tier,
            "tier_reason": tierReason,
            "playback_mode": String(playbackMode.prefix(48)),
            "title": String(title.prefix(100)),
            "auto_downgraded": autoDowngraded,
        ]
        if let avgFps, avgFps.isFinite, avgFps >= 0 {
            body["avg_fps"] = (avgFps * 10.0).rounded() / 10.0
        }
        if let dropPct, dropPct.isFinite, dropPct >= 0 {
            body["drop_pct"] = (dropPct * 10.0).rounded() / 10.0
        }
        guard let jsonData = try? JSONSerialization.data(withJSONObject: body) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 12
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        for (k, v) in api.authHeaders() {
            req.setValue(v, forHTTPHeaderField: k)
        }
        req.httpBody = jsonData
        Task.detached(priority: .utility) {
            _ = try? await URLSession.shared.data(for: req)
        }
    }

    func installCrashHandler() {
        lock.lock()
        let already = crashHandlerInstalled
        crashHandlerInstalled = true
        lock.unlock()
        guard !already else { return }
        NSSetUncaughtExceptionHandler(pfUncaughtExceptionHandler)
    }

    func configure(api: PanderFlixAPI) {
        lock.lock()
        self.api = api
        lock.unlock()
        flushPendingCrashIfNeeded()
    }

    func setRoute(_ route: String) {
        let clean = route.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        lock.lock()
        currentRoute = clean
        lock.unlock()
    }

    func snapshotRoute() -> String {
        lock.lock()
        defer { lock.unlock() }
        return currentRoute
    }

    func flushPendingCrashIfNeeded() {
        guard let pending = UserDefaults.standard.dictionary(forKey: pfPendingCrashDefaultsKey) else {
            return
        }
        guard let currentApi = snapshotApi(), !currentApi.userSession.serverUrl.isEmpty else {
            return
        }
        UserDefaults.standard.removeObject(forKey: pfPendingCrashDefaultsKey)
        let message = (pending["message"] as? String) ?? "Crash on previous launch"
        let stack = (pending["stack"] as? String) ?? ""
        let route = (pending["route"] as? String) ?? ""
        let ver = (pending["version"] as? String) ?? appVersionString
        let extra: [String: Any] = [
            "os": ProcessInfo.processInfo.operatingSystemVersionString,
            "crash_ts": pending["ts"] ?? 0,
        ]
        sendPayload(
            api: currentApi,
            version: ver,
            kind: "crash",
            message: message,
            stack: stack,
            route: route,
            extra: extra
        )
    }

    static func report(
        kind: String = "error",
        message: String,
        stack: String = "",
        route: String = "",
        extra: [String: Any]? = nil
    ) {
        shared.reportInternal(kind: kind, message: message, stack: stack, route: route, extra: extra)
    }

    private func snapshotApi() -> PanderFlixAPI? {
        lock.lock()
        defer { lock.unlock() }
        return api
    }

    private func reportInternal(
        kind: String,
        message: String,
        stack: String,
        route: String,
        extra: [String: Any]?
    ) {
        let trimmedMsg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMsg.isEmpty else { return }

        let now = Date().timeIntervalSince1970
        let rateKey = "\(kind)|\(trimmedMsg.prefix(180))"
        lock.lock()
        if let prev = lastSentAtByKey[rateKey], (now - prev) < 30.0 {
            lock.unlock()
            return
        }
        lastSentAtByKey[rateKey] = now
        if lastSentAtByKey.count > 64 {
            lastSentAtByKey = lastSentAtByKey.filter { (now - $0.value) < 60.0 }
        }
        let currentApi = api
        let fallbackRoute = currentRoute
        lock.unlock()

        guard let currentApi, !currentApi.userSession.serverUrl.isEmpty else { return }
        let finalRoute = route.isEmpty ? fallbackRoute : route
        var mergedExtra: [String: Any] = [
            "os": ProcessInfo.processInfo.operatingSystemVersionString,
        ]
        if let extra {
            for (k, v) in extra { mergedExtra[k] = v }
        }
        sendPayload(
            api: currentApi,
            version: appVersionString,
            kind: kind,
            message: String(trimmedMsg.prefix(1200)),
            stack: String(stack.prefix(4000)),
            route: String(finalRoute.prefix(200)),
            extra: mergedExtra
        )
    }

    private func sendPayload(
        api: PanderFlixAPI,
        version: String,
        kind: String,
        message: String,
        stack: String,
        route: String,
        extra: [String: Any]
    ) {
        let urlStr = api.resolveUrl("/pf-cinema/api/telemetry/error")
        guard let url = URL(string: urlStr) else { return }
        var body: [String: Any] = [
            "platform": "ios",
            "version": version,
            "kind": kind,
            "message": message,
            "stack": stack,
            "route": route,
        ]
        if !extra.isEmpty {
            body["extra"] = extra
        }
        guard let jsonData = try? JSONSerialization.data(withJSONObject: body) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 12
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        for (k, v) in api.authHeaders() {
            req.setValue(v, forHTTPHeaderField: k)
        }
        req.httpBody = jsonData
        Task.detached(priority: .utility) {
            _ = try? await URLSession.shared.data(for: req)
        }
    }
}
