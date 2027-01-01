import Foundation

struct PanderFlixError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

final class PanderFlixAPI {
    static let animeLibId = "35c8b411ba85297ab93779ba07be5d2b"
    static let moviesLibId = "b853ad1780b36e82af77f6d2445b7c22"
    static let seriesLibId = "e87b1123b76f6061f95c3d6d4b8f564c"

    let store: SessionStore
    private let session: URLSession
    private let sessionLock = NSLock()
    private var _userSession: UserSession
    var onUnauthorized: (@MainActor @Sendable () -> Void)? = nil

    var userSession: UserSession {
        sessionLock.lock()
        defer { sessionLock.unlock() }
        return _userSession
    }

    private func setUserSession(_ s: UserSession) {
        sessionLock.lock()
        _userSession = s
        sessionLock.unlock()
    }

    init(store: SessionStore) {
        self.store = store
        self._userSession = store.loadSession()
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.1.0"
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 180
        cfg.httpMaximumConnectionsPerHost = 16
        cfg.waitsForConnectivity = true
        cfg.requestCachePolicy = .useProtocolCachePolicy
        cfg.urlCache = URLCache(memoryCapacity: 64 * 1024 * 1024, diskCapacity: 512 * 1024 * 1024)
        self.session = URLSession(configuration: cfg)
        self.appVersion = ver
    }
    private let appVersion: String

    func authHeaders() -> [String: String] {
        let cur = userSession
        var hdrs: [String: String] = [
            "Authorization": "MediaBrowser Client=\"PanderFlix iOS\", Device=\"iPhone\", DeviceId=\"\(store.deviceId)\", Version=\"\(appVersion)\""
        ]
        if !cur.accessToken.isEmpty {
            hdrs["X-Emby-Token"] = cur.accessToken
            hdrs["Authorization"] = "MediaBrowser Client=\"PanderFlix iOS\", Device=\"iPhone\", DeviceId=\"\(store.deviceId)\", Version=\"\(appVersion)\", Token=\"\(cur.accessToken)\""
        }
        return hdrs
    }

    private func enc(_ s: String) -> String {
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=?+/:#"))
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    func updateServerUrl(_ raw: String) {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !clean.isEmpty {
            var cur = userSession
            cur.serverUrl = clean
            setUserSession(cur)
            store.saveSession(cur)
        }
    }

    func resolveUrl(_ pathOrUrl: String) -> String {
        let trimmed = pathOrUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return trimmed
        }
        let base = userSession.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.hasPrefix("/") { return base + trimmed }
        return base + "/" + trimmed
    }

    func resolveImageUrl(_ rawUrl: String?, item: CatalogItem? = nil, width: Int = 400) -> URL? {
        let raw = (rawUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let base = userSession.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if raw.isEmpty {
            // Fallback lookup by title / shiki_id via proxy if caller provided item metadata
            if let it = item, !it.displayTitle.isEmpty {
                var qParts: [String] = []
                if !it.shikiIdText.isEmpty { qParts.append("shiki_id=\(enc(it.shikiIdText))") }
                qParts.append("title=\(enc(it.displayTitle))")
                if let orig = it.original_title, !orig.isEmpty { qParts.append("orig=\(enc(orig))") }
                qParts.append("w=\(width)")
                return URL(string: "\(base)/pf-cinema/img?\(qParts.joined(separator: "&"))")
            }
            return nil
        }
        if raw.hasPrefix("/pf-cinema/img") {
            let full = raw.contains("w=") ? "\(base)\(raw)" : (raw.contains("?") ? "\(base)\(raw)&w=\(width)" : "\(base)\(raw)?w=\(width)")
            return URL(string: full)
        }
        if raw.hasPrefix("/Items/") && !userSession.accessToken.isEmpty && !raw.contains("api_key=") {
            let sep = raw.contains("?") ? "&" : "?"
            return URL(string: "\(base)\(raw)\(sep)api_key=\(enc(userSession.accessToken))")
        }
        if raw.hasPrefix("/") {
            return URL(string: "\(base)\(raw)")
        }
        if raw.hasPrefix("\(base)/pf-cinema/img") {
            return URL(string: raw)
        }
        if raw.hasPrefix("https://") || raw.hasPrefix("http://") {
            var qParts = ["url=\(enc(raw))", "w=\(width)"]
            if let it = item {
                if !it.shikiIdText.isEmpty { qParts.append("shiki_id=\(enc(it.shikiIdText))") }
                if let t = it.title, !t.isEmpty { qParts.append("title=\(enc(t))") }
                if let orig = it.original_title, !orig.isEmpty { qParts.append("orig=\(enc(orig))") }
            }
            return URL(string: "\(base)/pf-cinema/img?\(qParts.joined(separator: "&"))")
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

    func buildStreamUrlThumbUrl(streamUrl: String, tSec: Int) -> URL? {
        let base = userSession.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: "\(base)/pf-cinema/api/stream/thumb?mode=url&url=\(enc(streamUrl))&t=\(tSec)")
    }

    func buildLocalThumbUrl(itemId: String, tSec: Int) -> URL? {
        let base = userSession.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: "\(base)/pf-cinema/api/stream/thumb?mode=local&item_id=\(enc(itemId))&t=\(tSec)")
    }

    func fetchSkipSegments(
        item: CatalogItem,
        mode: String,
        episodeNum: Int?,
        durationSec: Double,
        hash: String = "",
        fileId: Int = 1,
        localItemId: String = "",
        shikiIdOverride: String = "",
        alias: String = "",
        isAnimeOverride: Bool = false
    ) async -> [SkipSegment] {
        let resolvedType = isAnimeOverride ? "anime" : (item.type ?? "movie")
        let resolvedShiki = !shikiIdOverride.isEmpty ? shikiIdOverride : item.shikiIdText
        var body: [String: Any] = [
            "type": resolvedType,
            "shiki_id": resolvedShiki,
            "episode_num": episodeNum ?? 0,
            "duration": durationSec,
            "mode": mode,
            "torrent_file_id": fileId,
            "title": item.displayTitle,
            "original_title": item.original_title ?? "",
            "year": item.yearText,
        ]
        if !alias.isEmpty { body["alias"] = alias }
        if !hash.isEmpty { body["torrent_hash"] = hash }
        if !localItemId.isEmpty { body["local_item_id"] = localItemId }
        let res: SkipSegmentsResponse? = try? await request("/pf-cinema/api/skip-segments", method: "POST", jsonBody: body)
        return res?.segments ?? []
    }

    func fetchCalendar() async throws -> CalendarResponse {
        try await request("/pf-cinema/api/calendar")
    }

    func fetchPersonCredits(name: String, role: String = "cast", charId: String? = nil) async throws -> PersonCreditsResponse {
        var path = "/pf-cinema/api/person-credits?name=\(enc(name))&role=\(enc(role))"
        if let cid = charId?.trimmingCharacters(in: .whitespacesAndNewlines), !cid.isEmpty {
            path += "&char_id=\(enc(cid))"
        }
        return try await request(path)
    }

    func saveTitleSourcePref(uid: String, mode: String, voice: String = "", studio: String = "") async {
        guard !uid.isEmpty else { return }
        let _: GenericOkResponse? = try? await request("/pf-cinema/api/prefs/title", method: "POST", jsonBody: [
            "uid": uid,
            "mode": mode,
            "voice": voice,
            "studio": studio,
        ])
    }

    func fetchSocialProfiles() async throws -> [SocialUserCard] {
        let res: SocialProfilesResponse = try await request("/pf-cinema/api/users/profiles")
        return res.users ?? []
    }

    func fetchPublicProfile(userId: String) async throws -> ProfileResponse {
        try await request("/pf-cinema/api/profile?user_id=\(enc(userId))")
    }

    func createCollection(name: String) async throws -> CollectionsResponse {
        try await request("/pf-cinema/api/collections/create", method: "POST", jsonBody: ["name": name])
    }

    func toggleCollectionItem(collectionId: String, item: CatalogItem) async throws -> CollectionsResponse {
        struct Req: Encodable {
            let collection_id: String
            let uid: String
            let item: CatalogItem
        }
        var copy = item
        copy.uid = item.stableUid
        return try await requestEncodable("/pf-cinema/api/collections/toggle-item", body: Req(collection_id: collectionId, uid: item.stableUid, item: copy))
    }

    func deleteCollection(collectionId: String) async throws -> CollectionsResponse {
        try await request("/pf-cinema/api/collections/delete", method: "POST", jsonBody: ["id": collectionId])
    }

    func sendPartyReaction(code: String, emoji: String) async throws -> WatchPartyState {
        try await request("/pf-cinema/api/party/react", method: "POST", jsonBody: ["code": code.uppercased(), "emoji": emoji])
    }

    func buildLocalStreamUrl(
        itemId: String,
        mediaSourceId: String,
        audioIndex: Int? = nil,
        supportsDirectStream: Bool = true,
        transcodingUrl: String? = nil
    ) -> String {
        let base = userSession.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let needHls = !supportsDirectStream || ((audioIndex ?? 0) > 0 && !(transcodingUrl ?? "").isEmpty)
        if needHls, let tu = transcodingUrl, !tu.isEmpty {
            var u = tu.hasPrefix("http") ? tu : "\(base)\(tu.hasPrefix("/") ? "" : "/")\(tu)"
            let sep = u.contains("?") ? "&" : "?"
            u += "\(sep)api_key=\(enc(userSession.accessToken))"
            if let a = audioIndex {
                u += "&AudioStreamIndex=\(a)"
            }
            return u
        }
        var u = "\(base)/Videos/\(enc(itemId))/stream?static=true&MediaSourceId=\(enc(mediaSourceId))&api_key=\(enc(userSession.accessToken))"
        if let a = audioIndex {
            u += "&AudioStreamIndex=\(a)"
        }
        return u
    }

    private func defaultTimeout(for path: String) -> TimeInterval {
        if path.contains("/gpu/status") || path.contains("/admin/status") || path.contains("/telegram/status")
            || path.contains("/offline/status") || path.contains("/remote/state") || path.contains("/stream/stop")
            || path.contains("/handoff/poll") || path.contains("/handoff/register") || path.contains("/analytics/event") {
            return 6.0
        }
        if path.contains("/embed/gpu-start") || path.contains("/stream/start")
            || path.contains("/torrent/open") || path.contains("/torrent/probe") {
            return 60.0
        }
        return 25.0
    }

    private func shouldTriggerUnauthorized(for path: String) -> Bool {
        if path.contains("/Users/AuthenticateByName") || path.contains("/pf-auth/register") {
            return false
        }
        return !userSession.accessToken.isEmpty
    }

    private func executeData(for req: URLRequest, path: String) async throws -> (Data, URLResponse) {
        let maxAttempts = 2
        var lastData: Data = Data()
        var lastResp: URLResponse?
        for attempt in 0..<maxAttempts {
            let (data, resp) = try await session.data(for: req)
            if let http = resp as? HTTPURLResponse {
                if (http.statusCode == 502 || http.statusCode == 503) && attempt + 1 < maxAttempts && !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    continue
                }
                if http.statusCode == 401 && shouldTriggerUnauthorized(for: path) {
                    if let hook = onUnauthorized {
                        Task { @MainActor in hook() }
                    }
                }
            }
            lastData = data
            lastResp = resp
            return (data, resp)
        }
        if let r = lastResp { return (lastData, r) }
        throw PanderFlixError(message: "Сервер временно недоступен")
    }

    private func request<T: Decodable>(_ path: String, method: String = "GET", jsonBody: [String: Any]? = nil, timeout: TimeInterval? = nil) async throws -> T {
        guard let url = URL(string: resolveUrl(path)) else {
            throw PanderFlixError(message: "Неверный URL сервера")
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = timeout ?? defaultTimeout(for: path)
        for (k, v) in authHeaders() { req.setValue(v, forHTTPHeaderField: k) }
        if let body = jsonBody {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await executeData(for: req, path: path)
        let dec = JSONDecoder()
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            if let errObj = try? dec.decode(GenericOkResponse.self, from: data), let msg = errObj.error ?? errObj.message, !msg.isEmpty {
                throw PanderFlixError(message: msg)
            }
            throw PanderFlixError(message: "HTTP \(http.statusCode)")
        }
        return try dec.decode(T.self, from: data)
    }

    private func requestEncodable<B: Encodable, T: Decodable>(_ path: String, body: B, timeout: TimeInterval? = nil) async throws -> T {
        guard let url = URL(string: resolveUrl(path)) else {
            throw PanderFlixError(message: "Неверный URL сервера")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = timeout ?? defaultTimeout(for: path)
        for (k, v) in authHeaders() { req.setValue(v, forHTTPHeaderField: k) }
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(body)
        let (data, resp) = try await executeData(for: req, path: path)
        let dec = JSONDecoder()
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            if let errObj = try? dec.decode(GenericOkResponse.self, from: data), let msg = errObj.error ?? errObj.message, !msg.isEmpty {
                throw PanderFlixError(message: msg)
            }
            throw PanderFlixError(message: "HTTP \(http.statusCode)")
        }
        return try dec.decode(T.self, from: data)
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
            throw PanderFlixError(message: "Не удалось получить токен PanderFlix")
        }
        let s = UserSession(serverUrl: userSession.serverUrl, accessToken: tok, userId: uid, username: auth.User?.Name ?? username, deviceId: store.deviceId)
        setUserSession(s)
        store.saveSession(s)
        return s
    }

    func register(server: String, username: String, password: String, confirm: String) async throws {
        updateServerUrl(server)
        let _: GenericOkResponse = try await request("/pf-auth/register", method: "POST", jsonBody: [
            "username": username,
            "password": password,
            "password_confirm": confirm,
        ])
    }

    func logout() {
        setUserSession(UserSession(serverUrl: userSession.serverUrl, accessToken: "", userId: "", username: "", deviceId: store.deviceId))
        store.clearSession()
    }

    func fetchCatalog(
        tab: String = "all",
        page: Int = 1,
        genre: String = "",
        year: String = "",
        sort: String = "",
        hideWatched: Bool = false,
        mood: String = "",
        country: String = ""
    ) async throws -> CatalogResponse {
        var q = "/pf-cinema/api/catalog?tab=\(enc(tab))&page=\(page)&genre=\(enc(genre))&year=\(enc(year))&sort=\(enc(sort))"
        if hideWatched { q += "&hide_watched=1" }
        if !mood.isEmpty { q += "&mood=\(enc(mood))" }
        if !country.isEmpty { q += "&country=\(enc(country))" }
        return try await request(q)
    }

    func searchOnline(query: String, mediaType: String = "all") async throws -> [CatalogItem] {
        let res: SearchResponse = try await request("/pf-cinema/api/search?q=\(enc(query))&type=\(enc(mediaType))")
        return res.items ?? []
    }

    func fetchLocalLibrary(limitPerLib: Int = 200) async -> [CatalogItem] {
        let uid = userSession.userId
        guard !uid.isEmpty else { return [] }
        let libs: [(String, String)] = [
            ("movies", Self.moviesLibId),
            ("series", Self.seriesLibId),
            ("anime", Self.animeLibId),
        ]
        var merged: [(String, CatalogItem)] = []
        await withTaskGroup(of: [(String, CatalogItem)].self) { group in
            for (cat, libId) in libs {
                group.addTask {
                    let path = "/Users/\(self.enc(uid))/Items?ParentId=\(self.enc(libId))"
                        + "&IncludeItemTypes=Movie,Series&Recursive=true"
                        + "&Fields=PrimaryImageAspectRatio,ProductionYear,CommunityRating,DateCreated,Overview"
                        + "&SortBy=DateCreated,SortName&SortOrder=Descending&Limit=\(limitPerLib)"
                    guard let res: JellyfinItemsResponse = try? await self.request(path),
                          let items = res.Items else {
                        return []
                    }
                    return items.map { it in
                        let itemId = it.Id ?? ""
                        let pTag = it.ImageTags?["Primary"] ?? ""
                        let bTag = it.BackdropImageTags?.first ?? ""
                        let typeVal = (cat == "anime") ? "anime" : (it.Type == "Movie" ? "movie" : "series")
                        let poster = pTag.isEmpty ? "" : "/Items/\(self.enc(itemId))/Images/Primary?tag=\(self.enc(pTag))&fillHeight=520&quality=90"
                        let backdrop = bTag.isEmpty ? "" : "/Items/\(self.enc(itemId))/Images/Backdrop/0?tag=\(self.enc(bTag))&maxWidth=1280&quality=85"
                        let epCount = it.ChildCount ?? it.RecursiveItemCount
                        let mapped = CatalogItem(
                            uid: "local:\(itemId)",
                            id: itemId,
                            type: typeVal,
                            title: (it.Name?.isEmpty == false) ? it.Name : "Без названия",
                            original_title: it.OriginalTitle,
                            year: it.ProductionYear.map { FlexString(String($0)) },
                            poster: poster,
                            backdrop: backdrop,
                            rating: it.CommunityRating.map { FlexString(String(format: "%.1f", $0)) },
                            overview: it.Overview,
                            episodes_total: epCount.map { FlexString(String($0)) },
                            local_id: itemId,
                            local_cat: cat
                        )
                        return (it.DateCreated ?? "", mapped)
                    }
                }
            }
            for await chunk in group {
                merged.append(contentsOf: chunk)
            }
        }
        return merged.sorted { $0.0 > $1.0 }.map { $0.1 }
    }

    func fetchLocalEpisodes(seriesId: String) async throws -> [JellyfinItem] {
        let uid = userSession.userId
        guard !uid.isEmpty, !seriesId.isEmpty else { return [] }
        let res: JellyfinItemsResponse = try await request("/Shows/\(enc(seriesId))/Episodes?UserId=\(enc(uid))&Fields=Overview,MediaSources")
        return res.Items ?? []
    }

    func fetchLocalPlaybackInfo(itemId: String) async throws -> JellyfinPlaybackInfoResponse {
        let uid = userSession.userId
        return try await request("/Items/\(enc(itemId))/PlaybackInfo?UserId=\(enc(uid))", method: "POST", jsonBody: [:])
    }

    func fetchFavorites() async throws -> [CatalogItem] {
        let res: FavoritesResponse = try await request("/pf-cinema/api/favorites")
        return res.items ?? []
    }

    func toggleFavorite(_ item: CatalogItem) async throws -> FavoritesResponse {
        struct ToggleReq: Encodable { let item: CatalogItem }
        return try await requestEncodable("/pf-cinema/api/favorites/toggle", body: ToggleReq(item: item))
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
        torrentFileName: String = "",
        audioIndex: Int = 0,
        torrentMeta: TorrentRelease? = nil,
        aniIndex: Int = 0,
        aniQuality: String = "1080p",
        embedEpId: Int? = nil,
        embedStudio: String = "",
        embedIndex: Int = 0,
        embedUrl: String = ""
    ) async {
        struct SaveCwReq: Encodable {
            let uid: String
            let item: CatalogItem
            let title: String
            let subtitle: String
            let mode: String
            let episode_num: Int?
            let position_sec: Double
            let position: Double
            let duration: Double
            let playback: ContinuePlaybackData
            let torrent_hash: String?
            let torrent_file_id: Int?
        }
        var copyItem = item
        copyItem.uid = item.stableUid
        let pb: ContinuePlaybackData
        if mode == "aniliberty" {
            pb = ContinuePlaybackData(
                ani_title: item.displayTitle,
                ani_index: aniIndex,
                ani_quality: aniQuality
            )
        } else if mode == "embed" {
            pb = ContinuePlaybackData(
                embed_ep_id: embedEpId,
                embed_studio: embedStudio.isEmpty ? nil : embedStudio,
                embed_index: embedIndex,
                embed_url: embedUrl.isEmpty ? nil : embedUrl
            )
        } else {
            pb = ContinuePlaybackData(
                tor_hash: torrentHash.isEmpty ? nil : torrentHash,
                tor_magnet: torrentMeta?.magnet_url,
                tor_dl_url: torrentMeta?.download_url,
                tor_title: torrentMeta?.title,
                tor_file_id: torrentFileId,
                tor_file_name: torrentFileName.isEmpty ? nil : torrentFileName,
                tor_audio_index: audioIndex
            )
        }
        let body = SaveCwReq(
            uid: item.stableUid,
            item: copyItem,
            title: item.displayTitle,
            subtitle: subtitle,
            mode: mode,
            episode_num: episodeNum,
            position_sec: position,
            position: position,
            duration: duration,
            playback: pb,
            torrent_hash: torrentHash.isEmpty ? nil : torrentHash,
            torrent_file_id: torrentFileId
        )
        let _: GenericOkResponse? = try? await requestEncodable("/pf-cinema/api/continue", body: body)
    }

    func removeContinueWatching(uid: String) async {
        let _: GenericOkResponse? = try? await request("/pf-cinema/api/continue/remove", method: "POST", jsonBody: ["uid": uid])
    }

    /// Flat top-level JSON fields matching online_cinema.py `get_detail_extras`.
    func fetchExtras(_ item: CatalogItem) async throws -> ExtrasPayload {
        struct Req: Encodable {
            let type: String
            let title: String
            let original_title: String
            let shiki_id: String
            let imdb_id: String
            let tmdb_id: String
        }
        return try await requestEncodable(
            "/pf-cinema/api/extras",
            body: Req(
                type: item.type ?? "movie",
                title: item.displayTitle,
                original_title: item.original_title ?? "",
                shiki_id: item.shikiIdText,
                imdb_id: item.imdb_id ?? "",
                tmdb_id: item.tmdbIdText
            )
        )
    }

    /// Flat top-level JSON fields matching online_cinema.py `get_sources`.
    func fetchSources(_ item: CatalogItem, mode: String = "all") async throws -> SourcesResponse {
        struct Req: Encodable {
            let type: String
            let title: String
            let original_title: String
            let year: String
            let aniliberty_alias: String
            let shiki_id: String
            let imdb_id: String
            let tmdb_id: String
            let mode: String
        }
        return try await requestEncodable(
            "/pf-cinema/api/sources",
            body: Req(
                type: item.type ?? "movie",
                title: item.displayTitle,
                original_title: item.original_title ?? "",
                year: item.yearText,
                aniliberty_alias: item.aniliberty_alias ?? "",
                shiki_id: item.shikiIdText,
                imdb_id: item.imdb_id ?? "",
                tmdb_id: item.tmdbIdText,
                mode: mode
            )
        )
    }

    func fetchEmbedEpisode(epId: Int, team: String = "") async throws -> EmbedResolveResponse {
        try await request("/pf-cinema/api/embed/episode?ep_id=\(epId)&team=\(enc(team))")
    }

    func resolveEmbedStream(embedUrl: String = "", epId: Int = 0, team: String = "") async throws -> EmbedStreamResolveResponse {
        var body: [String: Any] = [:]
        if !embedUrl.isEmpty { body["embed_url"] = embedUrl }
        if epId > 0 { body["ep_id"] = epId }
        if !team.isEmpty { body["team"] = team }
        return try await request("/pf-cinema/api/embed/resolve-stream", method: "POST", jsonBody: body)
    }

    func fetchGpuStatus(timeout: TimeInterval = 6.0) async -> GpuStatusResponse {
        (try? await request("/pf-cinema/api/gpu/status", timeout: timeout)) ?? GpuStatusResponse(ok: true, online: false)
    }

    func startOnlineGpuStream(
        streamUrl: String,
        transcodeQuality: String,
        isAnime: Bool,
        audioIndex: Int = 0,
        seekSec: Double = 0.0,
        duration: Double = 0.0,
        nightMode: Bool = false,
        fps60: Bool = true,
        videoCodec: String = "h264",
        subtitleTracks: [SubtitleTrackInfo] = []
    ) async throws -> StreamStartResponse {
        var body: [String: Any] = [
            "stream_url": streamUrl,
            "transcode_quality": transcodeQuality,
            "is_anime": isAnime,
            "audio_index": audioIndex,
            "seek_sec": seekSec,
            "duration": duration,
            "night_mode": nightMode,
            "fps60": fps60,
            "video_codec": videoCodec,
        ]
        if !subtitleTracks.isEmpty, let sData = try? JSONEncoder().encode(subtitleTracks),
           let sArr = try? JSONSerialization.jsonObject(with: sData) {
            body["subtitle_tracks"] = sArr
        }
        return try await request("/pf-cinema/api/embed/gpu-start", method: "POST", jsonBody: body, timeout: 60.0)
    }

    func wakeGpuWorker() async throws -> GenericOkResponse {
        try await request("/pf-cinema/api/gpu/wake", method: "POST", jsonBody: [:])
    }

    func prewarmEmbed(embedUrl: String = "", epId: Int = 0, team: String = "") async {
        let body: [String: Any] = [
            "embed_url": embedUrl,
            "ep_id": epId,
            "team": team,
        ]
        let _: GenericOkResponse? = try? await request("/pf-cinema/api/embed/prewarm", method: "POST", jsonBody: body, timeout: 15)
    }

    func translateWord(text: String, src: String = "auto", dst: String = "ru") async -> String? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let path = "/pf-cinema/api/translate-word?text=\(enc(clean))&src=\(enc(src))&dst=\(enc(dst))"
        guard let res: TranslateWordResponse = try? await request(path, timeout: 10),
              res.ok == true,
              let tr = res.translation?.trimmingCharacters(in: .whitespacesAndNewlines),
              !tr.isEmpty else {
            return nil
        }
        return tr
    }

    func prewarmTorrent(hash: String, fileId: Int) async {
        let _: GenericOkResponse? = try? await request("/pf-cinema/api/stream/prewarm", method: "POST", jsonBody: [
            "hash": hash,
            "file_id": fileId,
        ])
    }

    func quickPlay(_ item: CatalogItem) async throws -> QuickPlayResponse {
        struct Req: Encodable {
            let item: CatalogItem
        }
        var copy = item
        copy.uid = item.stableUid
        return try await requestEncodable("/pf-cinema/api/quick-play", body: Req(item: copy))
    }

    func resolveTrailerSources(_ item: CatalogItem, ytId: String = "") async throws -> TrailerResolveResponse {
        let q = "/pf-cinema/api/trailer/resolve?yt_id=\(enc(ytId))&title=\(enc(item.displayTitle))&orig=\(enc(item.original_title ?? ""))&year=\(enc(item.yearText))&type=\(enc(item.type ?? ""))"
        return try await request(q)
    }

    func fetchShikiRate(shikiId: String) async throws -> ShikiRateResponse {
        try await request("/pf-cinema/api/shikimori-rate?shiki_id=\(enc(shikiId))")
    }

    func updateShikiRate(shikiId: String, status: String?, score: Int?) async throws -> ShikiRateResponse {
        var body: [String: Any] = ["shiki_id": shikiId]
        if let st = status, !st.isEmpty { body["status"] = st }
        if let sc = score { body["score"] = sc }
        return try await request("/pf-cinema/api/shikimori-rate", method: "POST", jsonBody: body)
    }

    func markShikiEpisode(shikiId: String, episode: Int, title: String) async {
        let _: GenericOkResponse? = try? await request("/pf-cinema/api/shikimori-mark", method: "POST", jsonBody: [
            "shiki_id": shikiId,
            "episode": episode,
            "title": title,
        ])
    }

    func pickMixedRandomItem(cachedSections: [CatalogSection]) async -> CatalogItem? {
        let tabs: [(String, Int)] = [("movies", 8), ("series", 8), ("anime_top", 6), ("anime", 4)]
        let picked = tabs.randomElement() ?? ("movies", 1)
        let page = Int.random(in: 1...picked.1)

        async let freshOnline = try? fetchCatalog(tab: picked.0, page: page).items
        async let localPool = fetchLocalLibrary(limitPerLib: 60)

        let secPool = cachedSections.flatMap { $0.items }
        var seen = Set<String>()
        var onlinePool: [CatalogItem] = []
        for it in ((await freshOnline) ?? []) + secPool {
            if !(it.title ?? "").isEmpty && (it.local_id ?? "").isEmpty {
                let k = it.stableUid
                if !seen.contains(k) {
                    seen.insert(k)
                    onlinePool.append(it)
                }
            }
        }
        let locals = await localPool
        if !onlinePool.isEmpty && !locals.isEmpty {
            return Bool.random() || Double.random(in: 0..<1) < 0.7 ? onlinePool.randomElement() : locals.randomElement()
        }
        return onlinePool.randomElement() ?? locals.randomElement()
    }

    func openTorrent(release: TorrentRelease, item: CatalogItem, targetEpisode: Int? = nil) async throws -> TorrentOpenResponse {
        var body: [String: Any] = [
            "magnet_url": release.magnet_url ?? "",
            "download_url": release.download_url ?? "",
            "title": release.title.isEmpty ? item.displayTitle : release.title,
            "poster": item.poster ?? "",
        ]
        if let te = targetEpisode, te > 0 { body["target_episode"] = te }
        return try await request("/pf-cinema/api/torrent/open", method: "POST", jsonBody: body)
    }

    func probeTorrent(release: TorrentRelease, item: CatalogItem) async throws -> TorrentProbeResponse {
        var body: [String: Any] = [
            "magnet_url": release.magnet_url ?? "",
            "download_url": release.download_url ?? "",
            "title": release.title.isEmpty ? item.displayTitle : release.title,
        ]
        if let ih = release.info_hash, !ih.isEmpty { body["hash"] = ih }
        return try await request("/pf-cinema/api/torrent/probe", method: "POST", jsonBody: body)
    }

    func startTorrentStream(hash: String, fileId: Int, audioIndex: Int, seekSec: Double, quality: String, preferVoice: String, preferOrigSub: Bool, nightMode: Bool = false, fps60: Bool = true, videoCodec: String = "h264") async throws -> StreamStartResponse {
        var body: [String: Any] = [
            "hash": hash,
            "file_id": fileId,
            "audio_index": audioIndex,
            "seek_sec": seekSec,
            "transcode_quality": quality,
            "prefer_orig_sub": preferOrigSub,
            "night_mode": nightMode,
            "fps60": fps60,
            "video_codec": videoCodec,
        ]
        if !preferVoice.isEmpty { body["prefer_voice"] = preferVoice }
        return try await request("/pf-cinema/api/stream/start", method: "POST", jsonBody: body, timeout: 60.0)
    }

    func stopStreams(sessionId: String = "") async {
        let body: [String: Any] = sessionId.isEmpty ? [:] : ["session_id": sessionId]
        let _: GenericOkResponse? = try? await request("/pf-cinema/api/stream/stop", method: "POST", jsonBody: body, timeout: 6.0)
    }

    func sendToTv(item: CatalogItem, release: TorrentRelease? = nil) async throws {
        struct Req: Encodable {
            let item: CatalogItem
            let pinned: Bool
            let release: TorrentRelease?
        }
        var copy = item
        copy.uid = item.stableUid
        let _: GenericOkResponse = try await requestEncodable("/pf-cinema/api/tv/add", body: Req(item: copy, pinned: true, release: release))
    }

    func fetchUserPrefsResponse() async -> UserPrefsResponse? {
        try? await request("/pf-cinema/api/prefs")
    }

    func fetchUserPrefs() async -> UserPrefsPayload? {
        (await fetchUserPrefsResponse())?.prefs
    }

    func saveUserPrefs(
        voice: String,
        quality: String,
        origSub: Bool,
        transcodeProfile: String = "auto",
        recentSearches: [String]? = nil,
        ageLimit: Int? = nil,
        kidsMode: Bool? = nil,
        kidsTier: String? = nil,
        kidsBreakMinutes: Int? = nil
    ) async throws -> UserPrefsPayload? {
        var body: [String: Any] = [
            "voice": voice,
            "quality": quality,
            "prefer_original_sub": origSub,
            "transcode_profile": transcodeProfile.isEmpty ? "auto" : transcodeProfile,
        ]
        if let rs = recentSearches { body["recent_searches"] = rs }
        if let al = ageLimit { body["age_limit"] = al }
        if let km = kidsMode { body["kids_mode"] = km }
        if let kt = kidsTier, !kt.isEmpty { body["kids_tier"] = kt }
        if let kb = kidsBreakMinutes { body["kids_break_minutes"] = kb }
        let res: UserPrefsResponse = try await request("/pf-cinema/api/prefs", method: "POST", jsonBody: body)
        return res.prefs
    }

    func fetchSocialMatch(partnerUids: [String]) async throws -> SocialMatchResponse {
        try await request("/pf-cinema/api/social/match?users=\(enc(partnerUids.joined(separator: ",")))")
    }

    func fetchFriendTasteMatch(friendId: String) async throws -> FriendTasteMatchResponse {
        try await request("/pf-cinema/api/friends/taste-match?friend_id=\(enc(friendId))")
    }

    func fetchEpisodeSubscriptions() async throws -> EpisodeSubscriptionsResponse {
        try await request("/pf-cinema/api/subscriptions")
    }

    func toggleEpisodeSubscription(
        uid: String,
        title: String,
        type: String,
        shikiId: String,
        episodesCount: Int
    ) async throws -> EpisodeSubscriptionToggleResponse {
        let body: [String: Any] = [
            "uid": uid,
            "title": title,
            "type": type,
            "shiki_id": shikiId,
            "episodes_count": episodesCount,
        ]
        return try await request("/pf-cinema/api/subscriptions/toggle", method: "POST", jsonBody: body)
    }

    func toggleHdAlert(item: CatalogItem) async throws -> HdAlertResponse {
        struct Req: Encodable {
            let uid: String
            let item: CatalogItem
        }
        var copy = item
        copy.uid = item.stableUid
        return try await requestEncodable("/pf-cinema/api/alerts/hd", body: Req(uid: item.stableUid, item: copy))
    }

    func fetchAdminStatus() async throws -> ServerHealthResponse {
        try await request("/pf-cinema/api/admin/status")
    }

    func runAdminCleanup(scope: String = "all") async throws -> ServerCleanupResponse {
        try await request("/pf-cinema/api/admin/cleanup", method: "POST", jsonBody: ["scope": scope])
    }

    func fetchTelegramStatus() async throws -> TelegramStatusResponse {
        try await request("/pf-cinema/api/telegram/status")
    }

    func createTelegramLinkToken() async throws -> TelegramLinkTokenResponse {
        try await request("/pf-cinema/api/telegram/link-token", method: "POST", jsonBody: [:])
    }

    func saveTelegramSettings(chatId: String? = nil, notifyEpisodes: Bool? = nil, notifyDownloads: Bool? = nil) async throws -> TelegramStatusResponse {
        var body: [String: Any] = [:]
        if let cid = chatId { body["chat_id"] = cid }
        if let ep = notifyEpisodes { body["notify_episodes"] = ep }
        if let dl = notifyDownloads { body["notify_downloads"] = dl }
        return try await request("/pf-cinema/api/telegram/settings", method: "POST", jsonBody: body)
    }

    func sendTelegramTest() async throws -> GenericOkResponse {
        try await request("/pf-cinema/api/telegram/test", method: "POST", jsonBody: [:])
    }

    func fetchProfile(syncShiki: Bool = false) async throws -> ProfileResponse {
        try await request("/pf-cinema/api/profile?sync_shiki=\(syncShiki ? "1" : "0")")
    }

    func fetchItemListEntry(uid: String, shikiId: String = "") async throws -> ListItemEntryResponse {
        try await request("/pf-cinema/api/list/item?uid=\(enc(uid))&shiki_id=\(enc(shikiId))")
    }

    func updateListEntry(
        item: CatalogItem,
        status: String? = nil,
        score: Int? = nil,
        episodes: Int? = nil,
        note: String? = nil,
        remove: Bool = false
    ) async throws -> ListItemEntryResponse {
        struct Req: Encodable {
            let item: CatalogItem
            let uid: String
            let shiki_id: String?
            let status: String?
            let score: Int?
            let episodes: Int?
            let note: String?
            let remove: Bool?
        }
        var copy = item
        copy.uid = item.stableUid
        return try await requestEncodable(
            "/pf-cinema/api/list/update",
            body: Req(
                item: copy,
                uid: item.stableUid,
                shiki_id: item.shikiIdText.isEmpty ? nil : item.shikiIdText,
                status: status,
                score: score,
                episodes: episodes,
                note: note,
                remove: remove ? true : nil
            )
        )
    }

    func updateProfileSettings(bio: String? = nil, bannerUrl: String? = nil, viewMode: String? = nil) async throws -> ProfileUpdateResponse {
        var body: [String: Any] = [:]
        if let b = bio { body["bio"] = b }
        if let bn = bannerUrl { body["banner_url"] = bn }
        if let vm = viewMode { body["view_mode"] = vm }
        return try await request("/pf-cinema/api/profile/update", method: "POST", jsonBody: body)
    }

    func markEpisodeWatched(uid: String, episodeNum: Int, watched: Bool = true, upTo: Int? = nil) async {
        guard !uid.isEmpty, episodeNum > 0 || (upTo ?? 0) > 0 else { return }
        var body: [String: Any] = [
            "uid": uid,
            "episode_num": episodeNum,
            "watched": watched,
        ]
        if let u = upTo, u > 0 { body["up_to"] = u }
        let _: GenericOkResponse? = try? await request("/pf-cinema/api/watched", method: "POST", jsonBody: body)
    }

    func searchExternalSubtitles(type: String, imdbId: String, season: Int = 1, episode: Int = 1) async -> [ExternalSubtitleItem] {
        let res: ExternalSubtitlesResponse? = try? await request("/pf-cinema/api/subtitles/search?type=\(enc(type))&imdb_id=\(enc(imdbId))&season=\(season)&episode=\(episode)")
        return res?.subtitles ?? []
    }

    func fetchRemoteState() async -> RemoteStateResponse? {
        try? await request("/pf-cinema/api/remote/state")
    }

    func sendRemoteCmd(action: String, value: Double? = nil) async throws {
        var body: [String: Any] = ["action": action]
        if let v = value { body["value"] = v }
        let _: GenericOkResponse = try await request("/pf-cinema/api/remote/cmd", method: "POST", jsonBody: body)
    }

    func reportRemoteState(title: String, subtitle: String, mode: String, paused: Bool, posSec: Double, durSec: Double, vol: Double) async -> [RemoteCommandItem] {
        let body: [String: Any] = [
            "title": title,
            "subtitle": subtitle,
            "mode": mode,
            "paused": paused,
            "position_sec": posSec,
            "duration_sec": durSec,
            "volume": vol,
        ]
        let res: RemoteReportResponse? = try? await request("/pf-cinema/api/remote/report", method: "POST", jsonBody: body)
        return res?.commands ?? []
    }

    func importUserList(content: String) async throws -> ImportListResponse {
        try await request("/pf-cinema/api/profile/import", method: "POST", jsonBody: ["content": content])
    }

    func fetchHeavyMedia() async -> [HeavyMediaItem] {
        let res: HeavyMediaResponse? = try? await request("/pf-cinema/api/admin/heavy-media")
        return res?.items ?? []
    }

    func deleteHeavyMedia(source: String, arrId: Int) async throws {
        let _: GenericOkResponse = try await request("/pf-cinema/api/admin/heavy-media/delete", method: "POST", jsonBody: [
            "source": source,
            "arr_id": arrId,
        ])
    }

    func fetchHandoff() async -> HandoffEntry? {
        (try? await request("/pf-cinema/api/handoff") as HandoffResponse)?.handoff
    }

    func sendHandoff(
        item: CatalogItem,
        mode: String,
        episodeNum: Int?,
        posSec: Double,
        playback: WatchPartyPlayback,
        voiceover: String? = nil,
        panderVision4k: Bool = false,
        targetDevice: String? = nil
    ) async throws {
        struct Req: Encodable {
            let uid: String
            let item: CatalogItem
            let mode: String
            let episode_num: Int?
            let position_sec: Double
            let playback: WatchPartyPlayback
            let voiceover: String?
            let pander_vision_4k: Bool
            let source_device: String
            let target_device: String?
        }
        var copy = item
        copy.uid = item.stableUid
        let cleanVoice = (voiceover ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTarget = (targetDevice ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let _: GenericOkResponse = try await requestEncodable("/pf-cinema/api/handoff", body: Req(
            uid: item.stableUid,
            item: copy,
            mode: mode,
            episode_num: episodeNum,
            position_sec: posSec,
            playback: playback,
            voiceover: cleanVoice.isEmpty ? nil : cleanVoice,
            pander_vision_4k: panderVision4k,
            source_device: "iPhone / iPad",
            target_device: cleanTarget.isEmpty ? nil : cleanTarget
        ))
    }

    func fetchRemoteSessions() async -> RemoteSessionsResponse? {
        try? await request("/pf-cinema/api/remote/sessions")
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
        var copy = item
        copy.uid = item.stableUid
        return try await requestEncodable("/pf-cinema/api/party/create", body: Req(
            item: copy, mode: mode, episode_num: episodeNum, position_sec: posSec, paused: paused, playback: playback
        ))
    }

    func joinParty(code: String) async throws -> WatchPartyState {
        try await request("/pf-cinema/api/party/join", method: "POST", jsonBody: ["code": code.uppercased()])
    }

    func syncParty(code: String, posSec: Double? = nil, paused: Bool? = nil, mode: String? = nil, episodeNum: Int? = nil, playback: WatchPartyPlayback? = nil) async throws -> WatchPartyState {
        struct Req: Encodable {
            let code: String
            let position_sec: Double?
            let paused: Bool?
            let mode: String?
            let episode_num: Int?
            let playback: WatchPartyPlayback?
        }
        return try await requestEncodable("/pf-cinema/api/party/sync", body: Req(
            code: code.uppercased(),
            position_sec: posSec,
            paused: paused,
            mode: mode,
            episode_num: episodeNum,
            playback: playback
        ))
    }

    func sendPartyChat(code: String, text: String) async throws -> WatchPartyState {
        try await request("/pf-cinema/api/party/chat", method: "POST", jsonBody: [
            "code": code.uppercased(),
            "text": text,
        ])
    }

    func transferPartyHost(code: String, targetUserId: String) async throws -> WatchPartyState {
        try await request("/pf-cinema/api/party/transfer", method: "POST", jsonBody: [
            "code": code.uppercased(),
            "target_user_id": targetUserId,
        ])
    }

    func updatePartyQueue(code: String, action: String, item: CatalogItem? = nil, mode: String? = nil, episodeNum: Int? = nil, playback: WatchPartyPlayback? = nil, qid: String? = nil) async throws -> WatchPartyState {
        struct Req: Encodable {
            let code: String
            let action: String
            let item: CatalogItem?
            let mode: String?
            let episode_num: Int?
            let playback: WatchPartyPlayback?
            let qid: String?
        }
        var copy = item
        if var c = copy {
            c.uid = c.stableUid
            copy = c
        }
        return try await requestEncodable("/pf-cinema/api/party/queue", body: Req(
            code: code.uppercased(),
            action: action,
            item: copy,
            mode: mode,
            episode_num: episodeNum,
            playback: playback,
            qid: qid
        ))
    }

    func fetchSocialActivity() async -> [SocialActivityItem] {
        ((try? await request("/pf-cinema/api/social/activity")) as SocialActivityResponse?)?.items ?? []
    }

    func checkIosUpdate() async -> AppIosUpdateInfo? {
        try? await request("/pf-cinema/app/version_ios.json")
    }

    func prepareOffline(mode: String, title: String, subtitle: String, url: String = "", hash: String = "", fileId: Int = 1, itemId: String = "", rx9070_4k: Bool = false, transcodeQuality: String = "", isAnime: Bool = false, fps60: Bool = true, preferHevc: Bool? = nil) async throws -> OfflinePrepareResponse {
        var body: [String: Any] = [
            "mode": mode,
            "format": "raw",
            "title": title,
            "subtitle": subtitle,
            "url": url,
            "hash": hash,
            "file_id": fileId,
            "rx9070_4k": rx9070_4k,
            "prefer_hevc": preferHevc ?? rx9070_4k,
            "is_anime": isAnime,
            "fps60": fps60,
        ]
        if !transcodeQuality.isEmpty { body["transcode_quality"] = transcodeQuality }
        if !itemId.isEmpty { body["item_id"] = itemId }
        return try await request("/pf-cinema/api/offline/prepare", method: "POST", jsonBody: body)
    }

    func offlineJobStatus(jobId: String) async throws -> OfflinePrepareResponse {
        try await request("/pf-cinema/api/offline/status?job_id=\(enc(jobId))")
    }

    func fetchSearchTrending() async -> SearchTrendingResponse? {
        try? await request("/pf-cinema/api/search/trending")
    }

    func reactToTitle(item: CatalogItem, reaction: String, tags: [String]) async throws -> ReactResponse {
        struct Req: Encodable {
            let uid: String
            let item: CatalogItem
            let reaction: String
            let tags: [String]
        }
        var copy = item
        copy.uid = item.stableUid
        return try await requestEncodable("/pf-cinema/api/library/react", body: Req(uid: item.stableUid, item: copy, reaction: reaction, tags: tags))
    }

    func fetchTitleReviews(uid: String) async -> TitleReviewsResponse? {
        try? await request("/pf-cinema/api/title/reviews?uid=\(enc(uid))")
    }

    func postTitleReview(uid: String, text: String = "", score: Int = 0, spoiler: Bool = false, action: String = "create", id: String = "") async throws -> TitleReviewsResponse {
        var body: [String: Any] = ["uid": uid, "action": action, "score": score, "spoiler": spoiler]
        if !id.isEmpty { body["id"] = id }
        if !text.isEmpty { body["text"] = text }
        return try await request("/pf-cinema/api/title/reviews", method: "POST", jsonBody: body)
    }

    func rollSmartRoulette(type: String = "all", genre: String = "", era: String = "all", minRating: Double = 0.0, unwatchedOnly: Bool = true) async throws -> SmartRouletteResponse {
        try await request("/pf-cinema/api/roulette", method: "POST", jsonBody: [
            "type": type, "genre": genre, "era": era, "min_rating": minRating, "unwatched_only": unwatchedOnly,
        ])
    }

    func createOrJoinSwipe(code: String = "", type: String = "all") async throws -> SwipeSessionResponse {
        var body: [String: Any] = ["type": type]
        if !code.isEmpty { body["code"] = code.trimmingCharacters(in: .whitespaces).uppercased() }
        return try await request("/pf-cinema/api/social/swipe/session", method: "POST", jsonBody: body)
    }

    func getSwipeState(code: String) async throws -> SwipeSessionResponse {
        try await request("/pf-cinema/api/social/swipe/state?code=\(enc(code))")
    }

    func voteSwipe(code: String, item: CatalogItem, like: Bool) async throws -> SwipeSessionResponse {
        struct Req: Encodable {
            let code: String
            let uid: String
            let item: CatalogItem
            let like: Bool
        }
        var copy = item
        copy.uid = item.stableUid
        return try await requestEncodable("/pf-cinema/api/social/swipe/vote", body: Req(code: code, uid: item.stableUid, item: copy, like: like))
    }

    func fetchLiveTvChannels(refresh: Bool = false) async throws -> LiveTvChannelsResponse {
        try await request("/pf-cinema/api/tv/channels?refresh=\(refresh ? "1" : "0")")
    }

    func fetchLiveTvEpg(cid: String) async throws -> LiveTvEpgResponse {
        try await request("/pf-cinema/api/tv/epg?cid=\(enc(cid))")
    }

    func saveLiveTvSettings(m3u: String? = nil, epg: String? = nil, toggleFavId: String? = nil) async throws -> GenericOkResponse {
        var body: [String: Any] = [:]
        if let m = m3u { body["live_tv_m3u"] = m }
        if let e = epg { body["live_tv_epg"] = e }
        if let f = toggleFavId, !f.isEmpty { body["toggle_fav_id"] = f }
        return try await request("/pf-cinema/api/tv/settings", method: "POST", jsonBody: body)
    }

    func fetchCuratedCollections() async throws -> [CuratedCollection] {
        let res: CuratedCollectionsResponse = try await request("/pf-cinema/api/collections/curated")
        return res.collections ?? []
    }

    func fetchTitleByUid(uid: String) async -> CatalogItem? {
        struct Res: Decodable {
            let ok: Bool?
            let item: CatalogItem?
        }
        guard !uid.isEmpty else { return nil }
        let res: Res? = try? await request("/pf-cinema/api/item?uid=\(enc(uid))")
        return res?.item
    }

    // MARK: - PanderFlix 3.0 Cinema Pack APIs

    func fetchFlowFeed(type: String = "all", kids: Bool = false) async throws -> [FlowReelItem] {
        let q = "/pf-cinema/api/flow?type=\(enc(type))&kids=\(kids ? "1" : "0")"
        let res: FlowFeedResponse = try await request(q)
        return res.items ?? []
    }

    func searchByVibe(query: String, kids: Bool = false) async throws -> VibeSearchResponse {
        try await request("/pf-cinema/api/search/vibe", method: "POST", jsonBody: [
            "query": query,
            "kids": kids,
        ])
    }

    func fetchTitleInsights(_ item: CatalogItem, genresOverride: [String]? = nil) async -> TitleInsightsResponse? {
        let gList = (genresOverride?.isEmpty == false ? genresOverride : item.genres) ?? []
        let genresJoined = gList.joined(separator: ",")
        let q = "/pf-cinema/api/title/insights?uid=\(enc(item.stableUid))&title=\(enc(item.displayTitle))&orig=\(enc(item.original_title ?? ""))&type=\(enc(item.type ?? ""))&genres=\(enc(genresJoined))&rating=\(enc(item.ratingText))&year=\(enc(item.yearText))"
        return try? await request(q)
    }

    func fetchRecap(_ item: CatalogItem, season: Int = 1, episode: Int = 2) async throws -> RecapResponse {
        let rawType = (item.type ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let effType: String = {
            if !rawType.isEmpty { return rawType }
            return item.stableUid.hasPrefix("shiki:") ? "anime" : "series"
        }()
        let q = "/pf-cinema/api/recap?uid=\(enc(item.stableUid))&season=\(max(1, season))&episode=\(max(1, episode))&title=\(enc(item.displayTitle))&orig=\(enc(item.original_title ?? ""))&type=\(enc(effType))"
        return try await request(q)
    }

    func fetchJournalArticle(slug: String) async throws -> JournalArticleResponse {
        try await request("/pf-cinema/api/journal/article?slug=\(enc(slug))")
    }

    // MARK: - PanderFlix 3.5 Global Pack APIs

    func fetchFilmOfTheDay() async -> FilmOfTheDayResponse? {
        try? await request("/pf-cinema/api/film-of-the-day")
    }

    func createGroupMatch(type: String = "all") async throws -> GroupMatchResponse {
        try await request("/pf-cinema/api/match/create", method: "POST", jsonBody: ["type": type])
    }

    func fetchGroupMatchState(code: String) async throws -> GroupMatchResponse {
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return try await request("/pf-cinema/api/match/state?code=\(enc(clean))")
    }

    func voteGroupMatch(code: String, uid: String, liked: Bool) async throws -> GroupMatchResponse {
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return try await request("/pf-cinema/api/match/vote", method: "POST", jsonBody: [
            "code": clean,
            "uid": uid,
            "liked": liked,
        ])
    }

    func fetchProfileTop4() async -> [CatalogItem] {
        let res: ProfileTop4Response? = try? await request("/pf-cinema/api/profile/top4")
        return res?.items ?? []
    }

    func toggleProfileTop4(item: CatalogItem) async throws -> [CatalogItem] {
        let itemDict: [String: Any] = [
            "uid": item.stableUid,
            "title": item.displayTitle,
            "poster": item.nonEmptyPoster ?? "",
            "backdrop": item.nonEmptyBackdrop ?? "",
            "year": item.yearText,
            "rating": item.ratingText,
            "type": item.type ?? "movie",
        ]
        let res: ProfileTop4Response = try await request("/pf-cinema/api/profile/top4", method: "POST", jsonBody: [
            "action": "toggle",
            "item": itemDict,
        ])
        return res.items ?? []
    }

    func fetchProfileDiary() async -> [DiaryEntry] {
        let res: ProfileDiaryResponse? = try? await request("/pf-cinema/api/profile/diary")
        return res?.entries ?? []
    }

    func fetchSavedMoments() async -> [SavedMomentItem] {
        let res: SavedMomentsResponse? = try? await request("/pf-cinema/api/moments")
        return res?.moments ?? []
    }

    func addSavedMoment(
        item: CatalogItem,
        episodeNum: Int?,
        positionSec: Double,
        note: String,
        quote: String
    ) async throws -> [SavedMomentItem] {
        var body: [String: Any] = [
            "action": "add",
            "uid": item.stableUid,
            "title": item.displayTitle,
            "poster": item.nonEmptyPoster ?? "",
            "backdrop": item.nonEmptyBackdrop ?? "",
            "type": item.type ?? "movie",
            "position_sec": max(0.0, positionSec),
            "note": note.trimmingCharacters(in: .whitespacesAndNewlines),
            "quote": quote.trimmingCharacters(in: .whitespacesAndNewlines),
        ]
        if let ep = episodeNum, ep > 0 { body["episode_num"] = ep }
        let res: SavedMomentsResponse = try await request("/pf-cinema/api/moments", method: "POST", jsonBody: body)
        return res.moments ?? []
    }

    func deleteSavedMoment(id: String) async throws -> [SavedMomentItem] {
        let res: SavedMomentsResponse = try await request("/pf-cinema/api/moments", method: "POST", jsonBody: [
            "action": "delete",
            "id": id,
        ])
        return res.moments ?? []
    }

    // MARK: - InSight AI 2.0 APIs

    func fetchInSightMeta(
        item: CatalogItem,
        season: Int?,
        episode: Int?,
        shikiIdOverride: String? = nil
    ) async -> InSightMetaResponse? {
        let effShiki = (shikiIdOverride?.isEmpty == false ? shikiIdOverride! : item.shikiIdText)
        var parts: [String] = [
            "uid=\(enc(item.stableUid))",
            "type=\(enc(item.type ?? "movie"))",
            "title=\(enc(item.displayTitle))",
        ]
        if let orig = item.original_title, !orig.isEmpty {
            parts.append("orig=\(enc(orig))")
        }
        if let s = season, s > 0 {
            parts.append("season=\(s)")
        }
        if let e = episode, e > 0 {
            parts.append("episode=\(e)")
        }
        if !item.tmdbIdText.isEmpty {
            parts.append("tmdb_id=\(enc(item.tmdbIdText))")
        }
        if !effShiki.isEmpty {
            parts.append("shiki_id=\(enc(effShiki))")
        }
        return try? await request("/pf-cinema/api/insight/meta?\(parts.joined(separator: "&"))")
    }

    func recognizeInSightMusic(
        launch: PlayerLaunch,
        season: Int?,
        posSec: Double,
        skipSegments: [SkipSegment],
        shikiIdOverride: String? = nil,
        forceShazam: Bool = false
    ) async -> InSightMusicResponse? {
        let item = launch.item
        let effShiki = (shikiIdOverride?.isEmpty == false ? shikiIdOverride! : item.shikiIdText)
        let segsPayload: [[String: Any]] = skipSegments.map { seg in
            [
                "start": seg.start,
                "end": seg.end,
                "type": seg.type,
            ]
        }
        var body: [String: Any] = [
            "uid": item.stableUid,
            "type": item.type ?? "movie",
            "pos_sec": max(0.0, posSec),
            "seek_offset": max(0.0, launch.seekOffsetSec),
            "sid": launch.sessionId,
            "stream_url": launch.streamUrl,
            "shiki_id": effShiki,
            "title": item.displayTitle,
            "orig": item.original_title ?? "",
            "skip_segments": segsPayload,
            "force_shazam": forceShazam,
        ]
        if let s = season, s > 0 { body["season"] = s }
        if let e = launch.episodeNum, e > 0 { body["episode"] = e }
        return try? await request("/pf-cinema/api/insight/music", method: "POST", jsonBody: body)
    }

    func analyzeInSightFrame(
        frameBase64: String,
        launch: PlayerLaunch,
        season: Int?,
        posSec: Double,
        cast: [InSightCastPerson],
        shikiIdOverride: String? = nil
    ) async -> InSightFrameResponse? {
        let item = launch.item
        let effShiki = (shikiIdOverride?.isEmpty == false ? shikiIdOverride! : item.shikiIdText)
        var body: [String: Any] = [
            "frame_b64": frameBase64,
            "uid": item.stableUid,
            "type": item.type ?? "movie",
            "pos_sec": max(0.0, posSec),
            "seek_offset": max(0.0, launch.seekOffsetSec),
            "sid": launch.sessionId,
            "stream_url": launch.streamUrl,
            "tmdb_id": item.tmdbIdText,
            "shiki_id": effShiki,
            "title": item.displayTitle,
            "orig": item.original_title ?? "",
            "cast": Array(cast.prefix(30)).map { $0.toJsonDict() },
        ]
        if let s = season, s > 0 { body["season"] = s }
        if let e = launch.episodeNum, e > 0 { body["episode"] = e }
        return try? await request("/pf-cinema/api/insight/frame", method: "POST", jsonBody: body)
    }

    // MARK: - PanderConnect Cross-Device Handoff (v3.1.0)

    func handoffRegister(deviceId: String, deviceName: String, screen: String, activeTitle: String) async -> PanderConnectRegisterResponse? {
        guard !deviceId.isEmpty, userSession.isLoggedIn else { return nil }
        let body: [String: Any] = [
            "device_id": deviceId,
            "device_name": deviceName,
            "platform": "ios",
            "screen": screen,
            "active_title": activeTitle,
        ]
        return try? await request("/pf-cinema/api/handoff/register", method: "POST", jsonBody: body, timeout: 6.0)
    }

    func handoffPoll(deviceId: String) async -> [PanderConnectCommand] {
        guard !deviceId.isEmpty, userSession.isLoggedIn else { return [] }
        let res: PanderConnectPollResponse? = try? await request("/pf-cinema/api/handoff/poll?device_id=\(enc(deviceId))", timeout: 6.0)
        return res?.commands ?? []
    }

    func handoffListDevices(deviceId: String) async -> [PanderConnectDevice] {
        guard userSession.isLoggedIn else { return [] }
        let res: PanderConnectDevicesResponse? = try? await request("/pf-cinema/api/handoff/devices?device_id=\(enc(deviceId))", timeout: 8.0)
        return res?.devices ?? []
    }

    func handoffCast(
        targetDeviceId: String,
        uid: String,
        title: String,
        poster: String,
        mediaType: String,
        season: Int,
        episode: Int,
        positionSec: Int,
        audioLabel: String,
        subLabel: String = "",
        senderDevice: String
    ) async throws -> GenericOkResponse {
        let body: [String: Any] = [
            "target_device_id": targetDeviceId,
            "uid": uid,
            "title": title,
            "poster": poster,
            "media_type": mediaType,
            "season": max(0, season),
            "episode": max(0, episode),
            "position_sec": max(0, positionSec),
            "audio_label": audioLabel,
            "sub_label": subLabel,
            "sender_device": senderDevice,
        ]
        return try await request("/pf-cinema/api/handoff/cast", method: "POST", jsonBody: body, timeout: 10.0)
    }

    // MARK: - Episode Comments with Timestamps & Spoiler Shield (v3.1.0)

    func fetchEpisodeComments(itemKey: String, season: Int = 0, episode: Int = 0, limit: Int = 60) async -> [EpisodeCommentItem] {
        guard !itemKey.isEmpty else { return [] }
        var path = "/pf-cinema/api/comments?item_key=\(enc(itemKey))&limit=\(limit)"
        if season > 0 { path += "&season=\(season)" }
        if episode > 0 { path += "&episode=\(episode)" }
        let res: EpisodeCommentsResponse? = try? await request(path, timeout: 12.0)
        return res?.comments ?? []
    }

    func postEpisodeComment(
        itemKey: String,
        season: Int = 0,
        episode: Int = 0,
        body: String,
        spoiler: Bool = false,
        timecodeSec: Int? = nil
    ) async throws -> EpisodeCommentPostResponse {
        var payload: [String: Any] = [
            "item_key": itemKey,
            "season": max(0, season),
            "episode": max(0, episode),
            "body": body,
            "spoiler": spoiler,
        ]
        if let tc = timecodeSec, tc >= 0 {
            payload["timecode_sec"] = tc
        }
        return try await request("/pf-cinema/api/comments", method: "POST", jsonBody: payload, timeout: 12.0)
    }

    func reactEpisodeComment(commentId: String, reaction: String) async throws -> EpisodeCommentReactResponse {
        try await request(
            "/pf-cinema/api/comments/react",
            method: "POST",
            jsonBody: [
                "comment_id": commentId,
                "reaction": reaction,
            ],
            timeout: 10.0
        )
    }

    func deleteEpisodeComment(commentId: String) async throws -> GenericOkResponse {
        try await request(
            "/pf-cinema/api/comments/delete",
            method: "POST",
            jsonBody: ["comment_id": commentId],
            timeout: 10.0
        )
    }

    // MARK: - Product Analytics (TTFF & Smart Balancer Failover) (v3.1.0)

    func sendAnalyticsEvent(
        event: String,
        ttffMs: Int? = nil,
        source: String? = nil,
        uid: String? = nil,
        title: String? = nil
    ) async {
        var payload: [String: Any] = ["event": event]
        if let ttffMs { payload["ttff_ms"] = ttffMs }
        if let source, !source.isEmpty { payload["source"] = source }
        if let uid, !uid.isEmpty { payload["uid"] = uid }
        if let title, !title.isEmpty { payload["title"] = title }
        let _: GenericOkResponse? = try? await request("/pf-cinema/api/analytics/event", method: "POST", jsonBody: payload, timeout: 6.0)
    }

    // MARK: - Kino-Passport & Wrapped (v3.1.0)

    func fetchProfileWrapped() async throws -> UserWrappedResponse {
        try await request("/pf-cinema/api/profile/wrapped", timeout: 15.0)
    }

    // MARK: - AI-Киноконсьерж (v3.2.0)

    func conciergeRecommend(query: String, excludeWatched: Bool = true) async throws -> ConciergeRecommendResponse {
        let payload: [String: Any] = [
            "query": query,
            "exclude_watched": excludeWatched,
        ]
        return try await request("/pf-cinema/api/concierge", method: "POST", jsonBody: payload, timeout: 15.0)
    }

    // MARK: - Family Profiles Switcher (v3.3.0)

    func fetchFamilyProfiles() async throws -> FamilyProfilesResponse {
        try await request("/pf-cinema/api/family-profiles", timeout: 12.0)
    }

    func switchFamilyProfile(profileId: String, pin: String = "") async throws -> FamilyProfilesResponse {
        var payload: [String: Any] = [
            "action": "switch",
            "profile_id": profileId,
        ]
        if !pin.isEmpty {
            payload["pin"] = pin
        }
        return try await request("/pf-cinema/api/family-profiles", method: "POST", jsonBody: payload, timeout: 12.0)
    }

    func createFamilyProfile(
        name: String,
        avatarIcon: String,
        avatarColor: String,
        isKids: Bool,
        ageLimit: Int,
        pin: String
    ) async throws -> FamilyProfilesResponse {
        var payload: [String: Any] = [
            "action": "create",
            "name": name,
            "avatar_icon": avatarIcon,
            "avatar_color": avatarColor,
            "is_kids": isKids,
            "age_limit": isKids ? max(6, min(18, ageLimit > 0 ? ageLimit : 12)) : 0,
        ]
        if !pin.isEmpty {
            payload["pin"] = pin
        }
        return try await request("/pf-cinema/api/family-profiles", method: "POST", jsonBody: payload, timeout: 12.0)
    }

    func deleteFamilyProfile(profileId: String) async throws -> FamilyProfilesResponse {
        let payload: [String: Any] = [
            "action": "delete",
            "profile_id": profileId,
        ]
        return try await request("/pf-cinema/api/family-profiles", method: "POST", jsonBody: payload, timeout: 12.0)
    }

    // MARK: - Shared Watch Clubs ("Кино-клубы") (v3.3.0)

    func fetchWatchClubs() async throws -> WatchClubsResponse {
        try await request("/pf-cinema/api/clubs", timeout: 12.0)
    }

    func createWatchClub(name: String) async throws -> WatchClubsResponse {
        let payload: [String: Any] = [
            "action": "create",
            "name": name,
        ]
        return try await request("/pf-cinema/api/clubs", method: "POST", jsonBody: payload, timeout: 12.0)
    }

    func joinWatchClub(code: String) async throws -> WatchClubsResponse {
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let payload: [String: Any] = [
            "action": "join",
            "code": clean,
        ]
        return try await request("/pf-cinema/api/clubs", method: "POST", jsonBody: payload, timeout: 12.0)
    }

    func leaveWatchClub(code: String) async throws -> WatchClubsResponse {
        let payload: [String: Any] = [
            "action": "leave",
            "code": code,
        ]
        return try await request("/pf-cinema/api/clubs", method: "POST", jsonBody: payload, timeout: 12.0)
    }

    func addTitleToWatchClub(code: String, item: CatalogItem) async throws -> WatchClubsResponse {
        let payload: [String: Any] = [
            "action": "add_title",
            "code": code,
            "uid": item.stableUid,
            "title": item.displayTitle,
            "poster": item.nonEmptyPoster ?? "",
            "year": item.yearText,
            "rating": item.ratingText,
            "type": item.type ?? "movie",
        ]
        return try await request("/pf-cinema/api/clubs", method: "POST", jsonBody: payload, timeout: 12.0)
    }

    func voteWatchClubTitle(code: String, uid: String) async throws -> WatchClubsResponse {
        let payload: [String: Any] = [
            "action": "vote",
            "code": code,
            "uid": uid,
        ]
        return try await request("/pf-cinema/api/clubs", method: "POST", jsonBody: payload, timeout: 12.0)
    }

    func removeTitleFromWatchClub(code: String, uid: String) async throws -> WatchClubsResponse {
        let payload: [String: Any] = [
            "action": "remove_title",
            "code": code,
            "uid": uid,
        ]
        return try await request("/pf-cinema/api/clubs", method: "POST", jsonBody: payload, timeout: 12.0)
    }

    // MARK: - Smart TV / MSX QR Code Approval (v3.3.1)

    struct TvQrApproveResponse: Codable {
        let ok: Bool?
        let username: String?
        let error: String?
    }

    func approveTvCode(code: String) async throws -> TvQrApproveResponse {
        let clean = code.uppercased().filter { $0.isLetter || $0.isNumber }
        let payload: [String: Any] = [
            "code": String(clean.prefix(12)),
        ]
        return try await request("/pf-cinema/api/qr/approve", method: "POST", jsonBody: payload, timeout: 12.0)
    }
}
