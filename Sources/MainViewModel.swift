import Foundation
import SwiftUI

enum AppTab: String, CaseIterable {
    case home = "Главная"
    case search = "Поиск"
    case favorites = "Избранное"
    case downloads = "Загрузки"

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .search: return "magnifyingglass"
        case .favorites: return "heart.fill"
        case .downloads: return "arrow.down.circle.fill"
        }
    }
}

@MainActor
final class MainViewModel: ObservableObject {
    let store = SessionStore()
    let api: PanderFlixAPI
    let offline: OfflineManager

    @Published var isLoggedIn: Bool = false
    @Published var username: String = ""
    @Published var selectedTab: AppTab = .home

    @Published var homeSections: [CatalogSection] = []
    @Published var heroSlides: [CatalogItem] = []
    @Published var continueItems: [ContinueWatchingEntry] = []
    @Published var favorites: [CatalogItem] = []
    @Published var homeLoading: Bool = false

    @Published var searchResults: [CatalogItem] = []
    @Published var searchLoading: Bool = false

    // Detail Sheet / Push state
    @Published var activeDetailItem: CatalogItem? = nil
    @Published var detailExtras: ExtrasPayload? = nil
    @Published var detailAni: AniLibertySource? = nil
    @Published var detailTorrents: [TorrentRelease] = []
    @Published var detailPack: TorrentOpenResponse? = nil
    @Published var detailLoadingFast: Bool = false
    @Published var detailLoadingTorrents: Bool = false
    @Published var aniQuality: String = "1080p"

    // Fullscreen Player state
    @Published var playerLaunch: PlayerLaunch? = nil
    @Published var startingPlay: Bool = false
    @Published var toastText: String? = nil

    // Smart Offline & Profile Preferences
    @Published var autoSkipEnabled: Bool = false
    @Published var smartAutoDeleteWatched: Bool = false
    @Published var smartAutoDownloadNext: Bool = false
    @Published var wifiOnlyDownloads: Bool = false
    @Published var defaultVoice: String = ""
    @Published var defaultQuality: String = ""
    @Published var preferOrigSub: Bool = false

    @Published var activeParty: WatchPartyState? = nil
    @Published var incomingHandoff: HandoffEntry? = nil

    private var toastTask: Task<Void, Never>? = nil

    init() {
        let a = PanderFlixAPI(store: store)
        self.api = a
        self.offline = OfflineManager(api: a)
        self.isLoggedIn = a.userSession.isLoggedIn
        self.username = a.userSession.username
        self.autoSkipEnabled = store.autoSkip
        self.smartAutoDeleteWatched = store.smartAutoDeleteWatched
        self.smartAutoDownloadNext = store.smartAutoDownloadNext
        self.wifiOnlyDownloads = store.wifiOnlyDownloads
        self.defaultVoice = store.defaultVoice
        self.defaultQuality = store.defaultQuality
        self.preferOrigSub = store.preferOrigSub

        if isLoggedIn {
            Task { await refreshHome() }
        }
    }

    func showToast(_ msg: String) {
        toastText = msg
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if !Task.isCancelled && toastText == msg {
                toastText = nil
            }
        }
    }

    func login(server: String, user: String, pass: String) async throws {
        let sess = try await api.login(server: server, username: user, password: pass)
        isLoggedIn = true
        username = sess.username
        await refreshHome()
    }

    func register(server: String, user: String, pass: String, invite: String) async throws {
        try await api.register(server: server, username: user, password: pass, invite: invite)
        try await login(server: server, user: user, pass: pass)
    }

    func logout() {
        api.logout()
        isLoggedIn = false
        username = ""
        homeSections = []
        continueItems = []
        favorites = []
        activeDetailItem = nil
        playerLaunch = nil
    }

    func refreshHome() async {
        guard !homeLoading else { return }
        homeLoading = true
        defer { homeLoading = false }

        async let catReq = try? api.fetchCatalog(tab: "all", page: 1)
        async let cwReq = try? api.fetchContinueWatching()
        async let favReq = try? api.fetchFavorites()
        async let hoReq = api.fetchHandoff()
        async let upReq = api.fetchUserPrefs()

        if let cat = await catReq {
            homeSections = cat.sections ?? []
            heroSlides = Array(homeSections.flatMap { $0.items }.filter { !($0.poster ?? "").isEmpty }.prefix(12))
        }
        if let cw = await cwReq { continueItems = cw }
        if let fv = await favReq { favorites = fv }
        incomingHandoff = await hoReq
        if let up = await upReq {
            defaultVoice = up.voice ?? defaultVoice
            defaultQuality = up.quality ?? defaultQuality
            preferOrigSub = up.prefer_original_sub ?? preferOrigSub
            store.defaultVoice = defaultVoice
            store.defaultQuality = defaultQuality
            store.preferOrigSub = preferOrigSub
        }
        await syncPendingOfflineProgress()
        offline.resumeAllWifiWaiting()
    }

    func syncPendingOfflineProgress() async {
        let pending = offline.entries.filter { $0.needsSync && $0.resumePosSec >= 2.0 && !$0.uid.isEmpty }
        for e in pending {
            let item = CatalogItem(uid: e.uid, id: e.uid, type: e.type, title: e.title)
            let mode = e.id.hasPrefix("ani:") ? "aniliberty" : (e.id.hasPrefix("tor:") ? "torrent" : e.mode)
            await api.saveContinueWatching(
                item: item,
                mode: mode,
                subtitle: e.subtitle,
                episodeNum: e.episodeNum > 0 ? e.episodeNum : nil,
                position: e.resumePosSec,
                duration: e.durationSec > 0 ? e.durationSec : (e.resumePosSec + 60.0)
            )
            offline.markSynced(e.id)
        }
    }

    func runSearch(query: String) async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { searchResults = []; return }
        searchLoading = true
        defer { searchLoading = false }
        searchResults = (try? await api.searchOnline(query: q)) ?? []
    }

    func openDetail(_ item: CatalogItem) {
        activeDetailItem = item
        detailExtras = nil
        detailAni = nil
        detailTorrents = []
        detailPack = nil
        detailLoadingFast = item.type == "anime"
        detailLoadingTorrents = true

        Task {
            async let ex = try? api.fetchExtras(item)
            if item.type == "anime" {
                if let fast = try? await api.fetchSources(item, mode: "fast") {
                    detailAni = fast.aniliberty
                }
                detailLoadingFast = false
            }
            if let allSrc = try? await api.fetchSources(item, mode: "torrents") {
                detailTorrents = allSrc.torrents ?? []
                if detailAni == nil { detailAni = allSrc.aniliberty }
            }
            detailLoadingTorrents = false
            detailExtras = await ex
        }
    }

    func isFavorited(_ item: CatalogItem) -> Bool {
        favorites.contains { $0.stableUid == item.stableUid }
    }

    func toggleFavorite(_ item: CatalogItem) {
        Task {
            if let fav = try? await api.toggleFavorite(item) {
                favorites = (try? await api.fetchFavorites()) ?? favorites
                showToast(fav ? "Добавлено в избранное" : "Удалено из избранного")
            }
        }
    }

    func sendToTv(_ item: CatalogItem) {
        Task {
            do {
                try await api.sendToTv(item: item)
                showToast("Добавлено в медиатеку ТВ")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func quickPlayBestTorrent(_ item: CatalogItem, torrents: [TorrentRelease]) {
        guard !torrents.isEmpty else { return }
        let non3d = torrents.filter { !($0.is_3d ?? false) }
        let pool = non3d.filter { ($0.seeders ?? 0) > 0 }.isEmpty ? (non3d.isEmpty ? torrents : non3d) : non3d.filter { ($0.seeders ?? 0) > 0 }
        let dv = defaultVoice.lowercased()
        let dq = defaultQuality.lowercased()
        guard let best = pool.max(by: { a, b in
            func score(_ r: TorrentRelease) -> Double {
                var sc = min(180.0, log(Double(max(0, r.seeders ?? 0) + 1)) * 35.0)
                if r.is_ru == true { sc += 120.0 }
                if !dv.isEmpty && (r.voices ?? []).contains(where: { $0.lowercased().contains(dv) }) { sc += 500.0 }
                let rq = (r.quality ?? "").lowercased()
                if !dq.isEmpty && rq.contains(dq) { sc += 350.0 }
                if rq.contains("1080") { sc += 200.0 }
                else if rq.contains("4k") || rq.contains("2160") { sc += 150.0 }
                else if rq.contains("720") { sc += 90.0 }
                return sc
            }
            return score(a) < score(b)
        }) else { return }

        showToast("Быстрый старт: \(best.quality ?? "HD") · \(best.seeders ?? 0) сид.")
        openTorrent(item, release: best, autoPlayMulti: true)
    }

    func openTorrent(_ item: CatalogItem, release: TorrentRelease, autoPlayMulti: Bool = false) {
        startingPlay = true
        Task {
            do {
                let pack = try await api.openTorrent(release: release, item: item)
                detailPack = pack
                if (pack.files.count == 1 || autoPlayMulti), let first = pack.files.first {
                    await startTorrentPlayback(item: item, hash: pack.hash, files: pack.files, file: first, audioIdx: -1, seekSec: 0.0, quality: "auto")
                } else {
                    startingPlay = false
                }
            } catch {
                startingPlay = false
                showToast(error.localizedDescription)
            }
        }
    }

    func playAniLiberty(_ item: CatalogItem, src: AniLibertySource, index: Int, quality: String? = nil, resumeSec: Double = 0.0) {
        guard index >= 0 && index < src.episodes.count else { return }
        let ep = src.episodes[index]
        let q = quality ?? aniQuality
        let url = ep.streams[q] ?? ep.streams["1080p"] ?? ep.streams["720p"] ?? ep.streams.values.first ?? ""
        guard !url.isEmpty else { return }
        let activeQ = ep.streams.first(where: { $0.value == url })?.key ?? q
        playerLaunch = PlayerLaunch(
            item: item,
            mode: "aniliberty",
            streamUrl: url,
            title: item.displayTitle,
            subtitle: "Серия \(ep.ordinal)" + ((ep.name ?? "").isEmpty ? "" : " · \(ep.name!)"),
            episodeNum: ep.ordinal,
            durationSec: 0.0,
            resumePosSec: resumeSec,
            seekOffsetSec: 0.0,
            sessionId: "",
            audioIndex: 0,
            subIndex: -1,
            audioTracks: [],
            subtitleTracks: [],
            aniliberty: src,
            aniIndex: index,
            aniQuality: activeQ,
            torrentHash: "",
            torrentFiles: [],
            torrentFileId: nil,
            transcodeQuality: "auto",
            offlineId: "",
            offlineSubPath: "",
            offlineGroup: [],
            offlineIndex: 0
        )
    }

    func startTorrentPlayback(item: CatalogItem, hash: String, files: [TorrentFileEntry], file: TorrentFileEntry, audioIdx: Int = -1, seekSec: Double = 0.0, quality: String = "auto") async {
        startingPlay = true
        let resolvedAudio = audioIdx >= 0 ? audioIdx : (store.titleAudioPref(item.stableUid) ?? -1)
        do {
            let st = try await api.startTorrentStream(
                hash: hash,
                fileId: file.id,
                audioIndex: resolvedAudio,
                seekSec: seekSec,
                quality: quality,
                preferVoice: defaultVoice,
                preferOrigSub: preferOrigSub
            )
            startingPlay = false
            let savedSub = store.titleSubPref(item.stableUid)
            var subIdx = savedSub ?? -1
            let sTracks = st.subtitle_tracks ?? []
            if savedSub == nil && preferOrigSub && !sTracks.isEmpty {
                let ruTrack = sTracks.first { ($0.displayLabel + " " + ($0.language ?? "")).lowercased().contains("ru") || ($0.displayLabel).lowercased().contains("рус") }
                subIdx = (ruTrack ?? sTracks[0]).resolvedIndex
            }
            if subIdx >= 0 && !sTracks.contains(where: { $0.resolvedIndex == subIdx }) {
                subIdx = -1
            }
            playerLaunch = PlayerLaunch(
                item: item,
                mode: "torrent",
                streamUrl: api.resolveUrl(st.url),
                title: item.displayTitle,
                subtitle: file.episode != nil ? "Серия \(file.episode!)" : file.name,
                episodeNum: file.episode,
                durationSec: st.duration ?? 0.0,
                resumePosSec: 0.0,
                seekOffsetSec: st.seek_offset ?? seekSec,
                sessionId: st.session_id ?? "",
                audioIndex: st.audio_index ?? 0,
                subIndex: subIdx,
                audioTracks: st.audio_tracks ?? [],
                subtitleTracks: sTracks,
                aniliberty: nil,
                aniIndex: 0,
                aniQuality: "1080p",
                torrentHash: hash,
                torrentFiles: files,
                torrentFileId: file.id,
                transcodeQuality: st.transcode_quality ?? quality,
                offlineId: "",
                offlineSubPath: "",
                offlineGroup: [],
                offlineIndex: 0
            )
        } catch {
            startingPlay = false
            showToast(error.localizedDescription)
        }
    }

    func playOffline(_ entry: OfflineDownloadItem, group: [OfflineDownloadItem]) {
        let localUrl = offline.fileUrl(entry.localFileName).path
        let subPath = entry.subFileName.isEmpty ? "" : offline.fileUrl(entry.subFileName).path
        let sorted = group.sorted { $0.episodeNum < $1.episodeNum }
        let idx = sorted.firstIndex(where: { $0.id == entry.id }) ?? 0
        playerLaunch = PlayerLaunch(
            item: CatalogItem(uid: entry.uid, id: entry.uid, type: entry.type, title: entry.title),
            mode: "offline",
            streamUrl: localUrl,
            title: entry.title,
            subtitle: entry.subtitle.isEmpty ? "Офлайн" : "Офлайн · \(entry.subtitle)",
            episodeNum: entry.episodeNum > 0 ? entry.episodeNum : nil,
            durationSec: entry.durationSec,
            resumePosSec: entry.resumePosSec,
            seekOffsetSec: 0.0,
            sessionId: "",
            audioIndex: 0,
            subIndex: subPath.isEmpty ? -1 : 0,
            audioTracks: [],
            subtitleTracks: [],
            aniliberty: nil,
            aniIndex: 0,
            aniQuality: "1080p",
            torrentHash: "",
            torrentFiles: [],
            torrentFileId: nil,
            transcodeQuality: "auto",
            offlineId: entry.id,
            offlineSubPath: subPath,
            offlineGroup: sorted,
            offlineIndex: idx
        )
    }

    func resumeContinue(_ cw: ContinueWatchingEntry) {
        guard let it = cw.item ?? Optional(CatalogItem(uid: cw.uid, id: cw.uid, type: "movie", title: cw.resolvedTitle)) else { return }
        if cw.mode == "aniliberty" {
            Task {
                if let src = try? await api.fetchSources(it, mode: "fast"), let ani = src.aniliberty {
                    playAniLiberty(it, src: ani, index: cw.playback?.ani_index ?? 0, quality: cw.playback?.ani_quality, resumeSec: cw.resolvedPos)
                } else {
                    openDetail(it)
                }
            }
        } else if cw.mode == "torrent", let h = cw.playback?.tor_hash, !h.isEmpty {
            let f = TorrentFileEntry(id: cw.playback?.tor_file_id ?? 1, name: cw.playback?.tor_file_name ?? it.displayTitle, size: 0, season: nil, episode: cw.episode_num)
            Task {
                await startTorrentPlayback(item: it, hash: h, files: [f], file: f, audioIdx: cw.playback?.tor_audio_index ?? -1, seekSec: cw.resolvedPos)
            }
        } else {
            openDetail(it)
        }
    }

    func saveProgress(_ launch: PlayerLaunch, pos: Double, dur: Double) {
        if launch.mode == "offline" {
            offline.updateResumePos(launch.offlineId, pos: pos, dur: dur)
            return
        }
        Task {
            await api.saveContinueWatching(
                item: launch.item,
                mode: launch.mode,
                subtitle: launch.subtitle,
                episodeNum: launch.episodeNum,
                position: pos,
                duration: dur,
                torrentHash: launch.torrentHash,
                torrentFileId: launch.torrentFileId,
                aniIndex: launch.mode == "aniliberty" ? launch.aniIndex : nil,
                aniQuality: launch.mode == "aniliberty" ? launch.aniQuality : nil
            )
        }
    }

    func onPlaybackEnded(_ launch: PlayerLaunch) {
        if smartAutoDeleteWatched && launch.mode == "offline" && !launch.offlineId.isEmpty {
            offline.delete(launch.offlineId)
            showToast("Умный офлайн: файл удалён после просмотра")
        }
        if smartAutoDownloadNext && launch.mode == "aniliberty", let ani = launch.aniliberty {
            let nextIdx = launch.aniIndex + 1
            if nextIdx < ani.episodes.count {
                let ep = ani.episodes[nextIdx]
                let url = ep.streams[launch.aniQuality] ?? ep.streams.values.first ?? ""
                if !url.isEmpty {
                    let dlId = "ani:\(launch.item.stableUid):\(ep.ordinal):\(launch.aniQuality)"
                    _ = offline.enqueue(
                        id: dlId,
                        groupKey: launch.item.stableUid,
                        uid: launch.item.stableUid,
                        title: launch.item.displayTitle,
                        subtitle: "Серия \(ep.ordinal)",
                        type: "anime",
                        episodeNum: ep.ordinal,
                        mode: "aniliberty",
                        url: url,
                        posterUrl: launch.item.poster ?? "",
                        quality: launch.aniQuality
                    )
                    showToast("Умный офлайн: качаем серию \(ep.ordinal)")
                }
            }
        }
    }

    func closePlayer() {
        let wasTorrent = playerLaunch?.mode == "torrent"
        playerLaunch = nil
        activeParty = nil
        if wasTorrent {
            Task { await api.stopStreams() }
        }
        Task {
            if let cw = try? await api.fetchContinueWatching() {
                continueItems = cw
            }
        }
    }

    func toggleAutoSkip() {
        autoSkipEnabled.toggle()
        store.autoSkip = autoSkipEnabled
        showToast(autoSkipEnabled ? "Автопропуск включён" : "Автопропуск выключен")
    }

    func toggleSmartAutoDelete() {
        smartAutoDeleteWatched.toggle()
        store.smartAutoDeleteWatched = smartAutoDeleteWatched
    }

    func toggleSmartAutoNext() {
        smartAutoDownloadNext.toggle()
        store.smartAutoDownloadNext = smartAutoDownloadNext
    }

    func toggleWifiOnly() {
        wifiOnlyDownloads.toggle()
        store.wifiOnlyDownloads = wifiOnlyDownloads
        if !wifiOnlyDownloads { offline.resumeAllWifiWaiting() }
    }

    func saveProfilePrefs(voice: String, quality: String, origSub: Bool) {
        defaultVoice = voice
        defaultQuality = quality
        preferOrigSub = origSub
        store.defaultVoice = voice
        store.defaultQuality = quality
        store.preferOrigSub = origSub
        Task {
            _ = try? await api.saveUserPrefs(voice: voice, quality: quality, origSub: origSub)
            showToast("Настройки профиля сохранены")
        }
    }

    func sendHandoff(_ launch: PlayerLaunch, posSec: Double) {
        Task {
            let pb = WatchPartyPlayback(ani_index: launch.aniIndex, ani_quality: launch.aniQuality, hash: launch.torrentHash, file_id: launch.torrentFileId ?? 1, title: launch.title)
            do {
                try await api.sendHandoff(item: launch.item, mode: launch.mode, episodeNum: launch.episodeNum, posSec: posSec, playback: pb)
                showToast("Передано на ТВ / браузер")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func acceptHandoff(_ h: HandoffEntry) {
        guard let it = h.item else { return }
        incomingHandoff = nil
        Task { await api.clearHandoff() }
        if h.mode == "aniliberty" {
            Task {
                if let src = try? await api.fetchSources(it, mode: "fast"), let ani = src.aniliberty {
                    playAniLiberty(it, src: ani, index: h.playback?.ani_index ?? 0, quality: h.playback?.ani_quality, resumeSec: h.position_sec ?? 0.0)
                }
            }
        } else if h.mode == "torrent", let hash = h.playback?.hash, !hash.isEmpty {
            let f = TorrentFileEntry(id: h.playback?.file_id ?? 1, name: h.playback?.title ?? it.displayTitle, size: 0, season: nil, episode: h.episode_num)
            Task {
                await startTorrentPlayback(item: it, hash: hash, files: [f], file: f, seekSec: h.position_sec ?? 0.0)
            }
        } else {
            openDetail(it)
        }
    }

    func createOrShareParty(_ launch: PlayerLaunch, posSec: Double, paused: Bool) {
        if let cur = activeParty, let c = cur.code {
            showToast("Watch Party: \(c) (\(cur.participants?.count ?? 1) уч.)")
            return
        }
        Task {
            let pb = WatchPartyPlayback(ani_index: launch.aniIndex, ani_quality: launch.aniQuality, hash: launch.torrentHash, file_id: launch.torrentFileId ?? 1, title: launch.title)
            if let st = try? await api.createParty(item: launch.item, mode: launch.mode, episodeNum: launch.episodeNum, posSec: posSec, paused: paused, playback: pb) {
                activeParty = st
                showToast("Комната \(st.code ?? "") создана!")
            }
        }
    }

    func joinParty(code: String) {
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard clean.count >= 4 else { return }
        Task {
            do {
                let st = try await api.joinParty(code: clean)
                activeParty = st
                guard let it = st.item else { showToast("Подключено к \(clean)"); return }
                if st.mode == "aniliberty" {
                    if let src = try? await api.fetchSources(it, mode: "fast"), let ani = src.aniliberty {
                        playAniLiberty(it, src: ani, index: st.playback?.ani_index ?? 0, quality: st.playback?.ani_quality, resumeSec: st.position_sec ?? 0.0)
                    }
                } else if st.mode == "torrent", let h = st.playback?.hash, !h.isEmpty {
                    let f = TorrentFileEntry(id: st.playback?.file_id ?? 1, name: st.playback?.title ?? it.displayTitle, size: 0, season: nil, episode: st.episode_num)
                    await startTorrentPlayback(item: it, hash: h, files: [f], file: f, seekSec: st.position_sec ?? 0.0)
                }
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }
}
