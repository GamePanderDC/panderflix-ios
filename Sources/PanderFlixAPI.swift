import Foundation

struct PanderFlixError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

final class PanderFlixAPI {
    let store: SessionStore
    private let session: URLSession
    private let decoder: JSONDecoder

    private(set) var userSession: UserSession

    init(store: SessionStore) {
        self.store = store
        self.userSession = store.loadSession()
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 180
        self.session = URLSession(configuration: cfg)
        self.decoder = JSONDecoder()
    }

    func authHeaders() -> [String: String] {
        var hdrs: [String: String] = [
            "Authorization": "MediaBrowser Client=\"PanderFlix iOS\", Device=\"iPhone\", DeviceId=\"\(store.deviceId)\", Version=\"1.3.4\""
        ]
        if !userSession.accessToken.isEmpty {
            hdrs["X-Emby-Token"] = userSession.accessToken
            hdrs["Authorization"] = "MediaBrowser Client=\"PanderFlix iOS\", Device=\"iPhone\", DeviceId=\"\(store.deviceId)\", Version=\"1.3.4\", Token=\"\(userSession.accessToken)\""
        }
        return hdrs
    }

    private func enc(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s
    }

    func updateServerUrl(_ raw: String) {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !clean.isEmpty {
            userSession.serverUrl = clean
            store.saveSession(userSession)
        }
    }

    func resolveUrl(_ pathOrUrl: String) -> String {
        if pathOrUrl.hasPrefix("http://") || pathOrUrl.hasPrefix("https://") {
            return pathOrUrl
        }
        let base = userSession.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if pathOrUrl.hasPrefix("/") { return base + pathOrUrl }
        return base + "/" + pathOrUrl
    }

    func resolveImageUrl(_ rawUrl: String?, width: Int = 400) -> URL? {
        guard let raw = rawUrl, !raw.isEmpty else { return nil }
        let base = userSession.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if raw.hasPrefix("/pf-cinema/img") {
            let full = raw.contains("w=") ? "\(base)\(raw)" : "\(base)\(raw)&w=\(width)"
            return URL(string: full)
        }
        if raw.hasPrefix("/") {
            return URL(string: "\(base)\(raw)")
        }
        if raw.hasPrefix("https://") || raw.hasPrefix("http://") {
            if let q = raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                return URL(string: "\(base)/pf-cinema/img?url=\(q)&w=\(width)")
            }
        }
        return URL(string: raw)
    }

    func buildSubtitleUrl(hash: String, fileId: Int, subIndex: Int, seekOffset: Double, sessionId: String, format: String = "vtt") -> String {
        let base = userSession.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let fmtPart = format == "ass" ? "&format=ass" : ""
        return "\(base)/pf-cinema/api/stream/subtitle?hash=\(enc(hash))&file_id=\(fileId)&sub_index=\(subIndex)&seek_offset=\(Int(seekOffset))\(fmtPart)&session_id=\(enc(sessionId))"
    }

    func buildThumbUrl(hash: String, fileId: Int, tSec: Int) -> URL? {
        let base = userSession.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: "\(base)/pf-cinema/api/stream/thumb?mode=torrent&hash=\(enc(hash))&file_id=\(fileId)&t=\(tSec)")
    }

    private func request<T: Decodable>(_ path: String, method: String = "GET", jsonBody: [String: Any]? = nil) async throws -> T {
        guard let url = URL(string: resolveUrl(path)) else {
            throw PanderFlixError(message: "Неверный URL сервера")
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        for (k, v) in authHeaders() { req.setValue(v, forHTTPHeaderField: k) }
        if let body = jsonBody {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            if let errObj = try? decoder.decode(GenericOkResponse.self, from: data), let msg = errObj.error ?? errObj.message, !msg.isEmpty {
                throw PanderFlixError(message: msg)
            }
            throw PanderFlixError(message: "HTTP \(http.statusCode)")
        }
        return try decoder.decode(T.self, from: data)
    }

    private func requestEncodable<B: Encodable, T: Decodable>(_ path: String, body: B) async throws -> T {
        guard let url = URL(string: resolveUrl(path)) else {
            throw PanderFlixError(message: "Неверный URL сервера")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        for (k, v) in authHeaders() { req.setValue(v, forHTTPHeaderField: k) }
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(body)
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            if let errObj = try? decoder.decode(GenericOkResponse.self, from: data), let msg = errObj.error ?? errObj.message, !msg.isEmpty {
                throw PanderFlixError(message: msg)
            }
            throw PanderFlixError(message: "HTTP \(http.statusCode)")
        }
        return try decoder.decode(T.self, from: data)
    }

    func fetchText(_ rawUrl: String) async throws -> String {
        guard let url = URL(string: resolveUrl(rawUrl)) else { throw PanderFlixError(message: "Invalid URL") }
        var req = URLRequest(url: url)
        for (k, v) in authHeaders() { req.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            throw PanderFlixError(message: "HTTP \(http.statusCode)")
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    func login(server: String, username: String, password: String) async throws -> UserSession {
        updateServerUrl(server)
        let auth: JellyfinAuthResponse = try await request("/Users/AuthenticateByName", method: "POST", jsonBody: [
            "Username": username,
            "Pw": password,
        ])
        guard let tok = auth.AccessToken, let uid = auth.User?.Id, !tok.isEmpty else {
            throw PanderFlixError(message: "Не удалось получить токен Jellyfin")
        }
        let s = UserSession(serverUrl: userSession.serverUrl, accessToken: tok, userId: uid, username: auth.User?.Name ?? username, deviceId: store.deviceId)
        userSession = s
        store.saveSession(s)
        return s
    }

    func register(server: String, username: String, password: String, invite: String) async throws {
        updateServerUrl(server)
        let _: GenericOkResponse = try await request("/pf-auth/register", method: "POST", jsonBody: [
            "username": username,
            "password": password,
            "password_confirm": password,
            "invite_code": invite,
        ])
    }

    func logout() {
        userSession = UserSession(serverUrl: userSession.serverUrl, accessToken: "", userId: "", username: "", deviceId: store.deviceId)
        store.clearSession()
    }

    func fetchCatalog(tab: String = "all", page: Int = 1) async throws -> CatalogResponse {
        try await request("/pf-cinema/api/catalog?tab=\(enc(tab))&page=\(page)")
    }

    func searchOnline(query: String, mediaType: String = "all") async throws -> [CatalogItem] {
        let res: SearchResponse = try await request("/pf-cinema/api/search?q=\(enc(query))&type=\(enc(mediaType))")
        return res.items ?? []
    }

    func fetchFavorites() async throws -> [CatalogItem] {
        let res: FavoritesResponse = try await request("/pf-cinema/api/favorites")
        return res.items ?? []
    }

    func toggleFavorite(_ item: CatalogItem) async throws -> Bool {
        struct ToggleReq: Encodable { let item: CatalogItem }
        struct ToggleRes: Decodable { let favorited: Bool? }
        let res: ToggleRes = try await requestEncodable("/pf-cinema/api/favorites/toggle", body: ToggleReq(item: item))
        return res.favorited ?? false
    }

    func fetchContinueWatching() async throws -> [ContinueWatchingEntry] {
        let res: ContinueResponse = try await request("/pf-cinema/api/continue")
        return res.items ?? []
    }

    func saveContinueWatching(
        item: CatalogItem,
        mode: String,
        subtitle: String,
        episodeNum: Int?,
        position: Double,
        duration: Double,
        torrentHash: String = "",
        torrentFileId: Int? = nil,
        aniIndex: Int? = nil,
        aniQuality: String? = nil
    ) async {
        struct SaveCwReq: Encodable {
            let uid: String
            let item: CatalogItem
            let mode: String
            let subtitle: String
            let episode_num: Int?
            let position_sec: Double
            let duration: Double
            let torrent_hash: String?
            let torrent_file_id: Int?
            let ani_index: Int?
            let ani_quality: String?
        }
        let body = SaveCwReq(
            uid: item.stableUid,
            item: item,
            mode: mode,
            subtitle: subtitle,
            episode_num: episodeNum,
            position_sec: position,
            duration: duration,
            torrent_hash: torrentHash.isEmpty ? nil : torrentHash,
            torrent_file_id: torrentFileId,
            ani_index: aniIndex,
            ani_quality: aniQuality
        )
        let _: GenericOkResponse? = try? await requestEncodable("/pf-cinema/api/continue/save", body: body)
    }

    func removeContinueWatching(uid: String) async {
        let _: GenericOkResponse? = try? await request("/pf-cinema/api/continue/remove", method: "POST", jsonBody: ["uid": uid])
    }

    func fetchExtras(_ item: CatalogItem) async throws -> ExtrasPayload {
        struct Req: Encodable { let item: CatalogItem }
        return try await requestEncodable("/pf-cinema/api/extras", body: Req(item: item))
    }

    func fetchSources(_ item: CatalogItem, mode: String = "all") async throws -> SourcesResponse {
        struct Req: Encodable { let item: CatalogItem; let mode: String }
        return try await requestEncodable("/pf-cinema/api/sources", body: Req(item: item, mode: mode))
    }

    func openTorrent(release: TorrentRelease, item: CatalogItem) async throws -> TorrentOpenResponse {
        try await request("/pf-cinema/api/torrent/open", method: "POST", jsonBody: [
            "magnet_url": release.magnet_url ?? "",
            "download_url": release.download_url ?? "",
            "title": release.title.isEmpty ? item.displayTitle : release.title,
            "poster": item.poster ?? "",
        ])
    }

    func startTorrentStream(hash: String, fileId: Int, audioIndex: Int, seekSec: Double, quality: String, preferVoice: String, preferOrigSub: Bool) async throws -> StreamStartResponse {
        try await request("/pf-cinema/api/stream/start", method: "POST", jsonBody: [
            "hash": hash,
            "file_id": fileId,
            "audio_index": audioIndex,
            "seek_sec": seekSec,
            "transcode_quality": quality,
            "prefer_voice": preferVoice,
            "prefer_orig_sub": preferOrigSub,
        ])
    }

    func stopStreams() async {
        let _: GenericOkResponse? = try? await request("/pf-cinema/api/stream/stop", method: "POST", jsonBody: [:])
    }

    func sendToTv(item: CatalogItem) async throws {
        struct Req: Encodable { let item: CatalogItem; let pinned: Bool }
        let _: GenericOkResponse = try await requestEncodable("/pf-cinema/api/tv/add", body: Req(item: item, pinned: true))
    }

    func fetchUserPrefs() async -> UserPrefsPayload? {
        (try? await request("/pf-cinema/api/prefs") as UserPrefsResponse)?.prefs
    }

    func saveUserPrefs(voice: String, quality: String, origSub: Bool) async throws -> UserPrefsPayload? {
        let res: UserPrefsResponse = try await request("/pf-cinema/api/prefs", method: "POST", jsonBody: [
            "voice": voice,
            "quality": quality,
            "prefer_original_sub": origSub,
        ])
        return res.prefs
    }

    func fetchHandoff() async -> HandoffEntry? {
        (try? await request("/pf-cinema/api/handoff") as HandoffResponse)?.handoff
    }

    func sendHandoff(item: CatalogItem, mode: String, episodeNum: Int?, posSec: Double, playback: WatchPartyPlayback) async throws {
        struct Req: Encodable {
            let item: CatalogItem
            let mode: String
            let episode_num: Int?
            let position_sec: Double
            let playback: WatchPartyPlayback
            let source_device: String
        }
        let _: GenericOkResponse = try await requestEncodable("/pf-cinema/api/handoff", body: Req(
            item: item, mode: mode, episode_num: episodeNum, position_sec: posSec, playback: playback, source_device: "iPhone / iPad"
        ))
    }

    func clearHandoff() async {
        let _: GenericOkResponse? = try? await request("/pf-cinema/api/handoff", method: "POST", jsonBody: ["action": "clear"])
    }

    func createParty(item: CatalogItem, mode: String, episodeNum: Int?, posSec: Double, paused: Bool, playback: WatchPartyPlayback) async throws -> WatchPartyState {
        struct Req: Encodable {
            let item: CatalogItem
            let mode: String
            let episode_num: Int?
            let position_sec: Double
            let paused: Bool
            let playback: WatchPartyPlayback
        }
        return try await requestEncodable("/pf-cinema/api/party/create", body: Req(
            item: item, mode: mode, episode_num: episodeNum, position_sec: posSec, paused: paused, playback: playback
        ))
    }

    func joinParty(code: String) async throws -> WatchPartyState {
        try await request("/pf-cinema/api/party/join", method: "POST", jsonBody: ["code": code.uppercased()])
    }

    func syncParty(code: String, posSec: Double? = nil, paused: Bool? = nil) async throws -> WatchPartyState {
        var body: [String: Any] = ["code": code.uppercased()]
        if let p = posSec { body["position_sec"] = p }
        if let ps = paused { body["paused"] = ps }
        return try await request("/pf-cinema/api/party/sync", method: "POST", jsonBody: body)
    }

    func prepareOffline(mode: String, title: String, subtitle: String, url: String = "", hash: String = "", fileId: Int = 1) async throws -> OfflinePrepareResponse {
        try await request("/pf-cinema/api/offline/prepare", method: "POST", jsonBody: [
            "mode": mode,
            "format": "raw",
            "title": title,
            "subtitle": subtitle,
            "url": url,
            "hash": hash,
            "file_id": fileId,
        ])
    }

    func offlineJobStatus(jobId: String) async throws -> OfflinePrepareResponse {
        try await request("/pf-cinema/api/offline/status?job_id=\(enc(jobId))")
    }
}
