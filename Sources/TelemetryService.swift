import Foundation

private let pfPendingCrashDefaultsKey = "pf_pending_crash_v1"

private func pfUncaughtExceptionHandler(_ exception: NSException) {
    let name = exception.name.rawValue
    let reason = exception.reason ?? "Uncaught NSException"
    let stack = exception.callStackSymbols.joined(separator: "\n")
    let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.9.0"
    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "54"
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

    private init() {}

    var appVersionString: String {
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.9.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "54"
        return "\(ver) (\(build))"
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
