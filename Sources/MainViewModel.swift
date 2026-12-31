import Combine
import Foundation
import SwiftUI
import UIKit

enum AppTab: String, CaseIterable {
    case home = "Главная"
    case local = "Локальная"
    case downloads = "Загрузки"
    case search = "Поиск"
    case favorites = "Избранное"
    case profile = "Профиль"

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .local: return "folder.fill"
        case .downloads: return "arrow.down.circle.fill"
        case .search: return "magnifyingglass"
        case .favorites: return "heart.fill"
        case .profile: return "person.fill"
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
    @Published var homeCategoryTab: String = "all"
    @Published var homeCategoryItems: [CatalogItem] = []
    @Published var homeCategoryGenres: [String] = []
    @Published var homeCategoryGenre: String = ""
    @Published var homeCategoryPage: Int = 1
    @Published var homeCategoryHasMore: Bool = false
    @Published var homeCategoryLoading: Bool = false
    @Published var homeDiscoverItems: [CatalogItem] = []
    @Published var homeDiscoverPage: Int = 0
    @Published var homeDiscoverHasMore: Bool = true
    @Published var homeDiscoverLoading: Bool = false

    // Local Library tab state
    @Published var localItems: [CatalogItem] = []
    @Published var localLoading: Bool = false
    @Published var localLoaded: Bool = false
    @Published var localCategory: String = "all"
    @Published var localQuery: String = ""

    // Search state
    @Published var searchType: String = "all"
    @Published var searchResults: [CatalogItem] = []
    @Published var searchLoading: Bool = false
    @Published var onlineSuggestions: [CatalogItem] = []
    @Published var rollingRandom: Bool = false

    // Detail Sheet state
    @Published var activeDetailItem: CatalogItem? = nil
    @Published var detailExtras: ExtrasPayload? = nil
    @Published var detailAni: AniLibertySource? = nil
    @Published var detailAnimeVoices: [AniLibertySource] = []
    @Published var detailEmbedPack: EmbedPlayerPack? = nil
    @Published var detailSelectedEmbedStudio: String = ""
    @Published var detailTorrents: [TorrentRelease] = []
    @Published var detailPack: TorrentOpenResponse? = nil
    @Published var detailLocalEpisodes: [JellyfinItem] = []
    @Published var detailShikiRate: ShikiRateResponse? = nil
    @Published var detailListEntry: ListEntryState? = nil
    @Published var detailFastDubBadge: String = ""
    @Published var detailResolvedShikiId: String = ""
    @Published var detailUnreleased: Bool = false
    @Published var detailUnreleasedReason: String = ""
    @Published var detailLoadingFast: Bool = false
    @Published var detailLoadingTorrents: Bool = false
    @Published var openingTorrent: Bool = false
    @Published var aniQuality: String = "1080p"
    @Published var detailSelectedStudioVoice: String = ""
    @Published var activeTorrentMeta: TorrentRelease? = nil

    // Fullscreen Player state
    @Published var playerLaunch: PlayerLaunch? = nil
    @Published var startingPlay: Bool = false
    @Published var toastText: String? = nil
    @Published var showTvCodeSheet: Bool = false
    @Published var tvCodeInitialValue: String = ""

    // Smart Offline & Profile Preferences
    @Published var autoSkipEnabled: Bool = false
    @Published var smartAutoDeleteWatched: Bool = false
    @Published var smartAutoDownloadNext: Bool = false
    @Published var wifiOnlyDownloads: Bool = false
    @Published var defaultVoice: String = ""
    @Published var defaultQuality: String = ""
    @Published var preferOrigSub: Bool = false
    @Published var defaultTranscodeProfile: String = "auto"
    @Published var recentSearches: [String] = []
    @Published var hdAlerts: Set<String> = []
    @Published var episodeSubscriptions: Set<String> = []
    @Published var detailNextUnwatchedEp: Int? = nil
    @Published var probingTorrentId: String? = nil
    @Published var socialMatchPartners: [String] = []
    @Published var socialMatchResult: SocialMatchResponse? = nil
    @Published var socialMatchLoading: Bool = false
    @Published var activeTasteMatchFriend: SocialUserCard? = nil
    @Published var tasteMatchResult: FriendTasteMatchResponse? = nil
    @Published var tasteMatchLoading: Bool = false
    @Published var tasteMatchError: String? = nil
    @Published var adminHealth: ServerHealthResponse? = nil
    @Published var adminLoading: Bool = false
    @Published var heavyMedia: [HeavyMediaItem] = []
    @Published var episodeProgress: [String: [String: Double]] = [:]
    @Published var remoteState: RemoteStateResponse? = nil
    @Published var telegramStatus: TelegramStatusResponse? = nil
    @Published var telegramLoading: Bool = false

    @Published var activeParty: WatchPartyState? = nil
    @Published var incomingHandoff: HandoffEntry? = nil

    // Unified Profile, Watchlists, Badges & Watched Episodes
    @Published var listBadges: [String: ListBadgeInfo] = [:]
    @Published var watchedEpisodes: [String: Set<Int>] = [:]
    @Published var profileData: ProfileResponse? = nil
    @Published var profileLoading: Bool = false
    @Published var profileSyncing: Bool = false
    @Published var profileStatusFilter: String = "all"
    @Published var profileTypeFilter: String = "all"
    @Published var profileSearchQuery: String = ""
    @Published var profileViewMode: String = "list"
    @Published var profileSubTab: String = "lists"
    @Published var titleSources: [String: TitleSourcePref] = [:]
    @Published var userCollections: [UserCollection] = []
    @Published var altstoreUrl: String = "/pf-cinema/app/altstore.json"
    @Published var calendarData: CalendarResponse? = nil
    @Published var calendarLoading: Bool = false
    @Published var personCreditsDialog: PersonCreditsResponse? = nil
    @Published var personCreditsLoading: Bool = false
    @Published var socialUsers: [SocialUserCard] = []
    @Published var socialActivity: [SocialActivityItem] = []
    @Published var socialLoading: Bool = false
    @Published var viewedPublicProfile: ProfileResponse? = nil
    @Published var playerSkipSegments: [SkipSegment] = []
    @Published var gpuOnline: Bool = false
    @Published var gpuName: String = ""
    @Published var gpuWolAvailable: Bool = false
    @Published var rx9070AutoEnabled: Bool = true
    @Published var rx9070Fps60: Bool = true
    @Published var aiUpscaleMode: String = "auto"
    @Published var subFontSize: Double = 17.0
    @Published var subBgAlpha: Double = 0.55
    @Published var subColorHex: String = "#FFFFFF"
    @Published var ambientLightMode: String = "vivid"
    @Published var showRemainingTime: Bool = false
    @Published var audioBoostEnabled: Bool = false
    @Published var onlineGpuUpgrading: Bool = false
    var pendingDeepLinkUid: String? = nil
    var pendingDeepLinkStartSec: Double? = nil
    @Published var availableIosUpdate: AppIosUpdateInfo? = nil
    @Published var homeCategoryHideWatched: Bool = false
    @Published var homeCategoryMood: String = ""
    @Published var homeCategoryCountry: String = ""
    @Published var searchTrendingItems: [CatalogItem] = []
    @Published var searchTrendingPeople: [SearchTrendingPerson] = []
    @Published var ageLimit: Int = 0
    @Published var kidsMode: Bool = false
    @Published var kidsTier: String = "5-8"
    @Published var kidsPin: String = ""
    @Published var flowItems: [FlowReelItem] = []
    @Published var flowLoading: Bool = false
    @Published var flowType: String = "all"
    @Published var vibeMatchedThemes: [String] = []
    @Published var vibeResults: [CatalogItem] = []
    @Published var vibeLoading: Bool = false
    @Published var detailInsights: TitleInsightsResponse? = nil
    @Published var detailRecap: RecapResponse? = nil
    @Published var detailRecapLoading: Bool = false
    @Published var remoteSessions: [RemoteSessionDevice] = []
    @Published var remoteSessionsLoading: Bool = false
    @Published var filmOfTheDay: FilmOfTheDayResponse? = nil
    @Published var groupMatchState: GroupMatchResponse? = nil
    @Published var groupMatchLoading: Bool = false
    @Published var profileTop4: [CatalogItem] = []
    @Published var profileDiary: [DiaryEntry] = []
    @Published var savedMoments: [SavedMomentItem] = []
    @Published var dialogueBoostLevel: Int = 0
    @Published var smartRouletteItems: [CatalogItem] = []
    @Published var smartRouletteLoading: Bool = false
    @Published var swipeSession: SwipeSessionResponse? = nil
    @Published var swipeLoading: Bool = false
    @Published var liveTvChannels: [LiveTvChannel] = []
    @Published var liveTvGroups: [String] = []
    @Published var liveTvGroup: String = "Все"
    @Published var liveTvFavOnly: Bool = false
    @Published var liveTvDvrOnly: Bool = false
    @Published var liveTvMovieNowOnly: Bool = false
    @Published var categoryGridWide: Bool = true
    @Published var liveTvCustomM3u: String = ""
    @Published var liveTvCustomEpg: String = ""
    @Published var liveTvLoading: Bool = false
    @Published var liveTvEpgSheet: LiveTvEpgResponse? = nil
    @Published var liveTvEpgLoading: Bool = false
    @Published var curatedCollections: [CuratedCollection] = []
    @Published var curatedLoading: Bool = false
    @Published var curatedError: String? = nil
    @Published var curatedSelectedCat: String = "all"
    @Published var homeCollectionTitle: String = ""
    @Published var homeCollectionSubtitle: String = ""
    @Published var homeCollectionReturnTab: String = "all"
    @Published var conciergePicks: [ConciergePick] = []
    @Published var conciergeLoading: Bool = false
    private var conciergeSeenUids = Set<String>()
    private var lastLiveTvFetchAt: Date = .distantPast
    @Published var titleReviews: [TitleReviewItem] = []

    // Family Profiles & Watch Clubs (v3.3.0)
    @Published var familyProfiles: [FamilyProfileItem] = []
    @Published var activeFamilyProfileId: String = "main"
    @Published var familyProfilesLoading: Bool = false
    @Published var watchClubs: [WatchClubItem] = []
    @Published var watchClubsLoading: Bool = false

    var activeFamilyProfile: FamilyProfileItem? {
        familyProfiles.first(where: { $0.id == activeFamilyProfileId })
            ?? familyProfiles.first(where: { $0.active == true })
    }
    @Published var titleReviewsLoading: Bool = false
    @Published var connectDevices: [PanderConnectDevice] = []
    @Published var connectDevicesLoading: Bool = false
    @Published var incomingConnectCommand: PanderConnectCommand? = nil
    @Published var episodeComments: [EpisodeCommentItem] = []
    @Published var episodeCommentsLoading: Bool = false
    @Published var episodeCommentsItemKey: String = ""
    @Published var wrappedData: UserWrappedResponse? = nil
    @Published var wrappedLoading: Bool = false
    @Published var wrappedError: String? = nil
    @Published var showWrapped2026: Bool = false
    @Published var partyChatUnreadCount: Int = 0
    @Published var partyMiniChatMessages: [WatchPartyChatMessage] = []
    var activePlaybackPosSec: Double = 0.0
    var isPipActive: Bool = false
    private var onlineGpuTask: Task<Void, Never>? = nil
    private var torrentStartTask: Task<Void, Never>? = nil
    private var torrentStartGeneration: UInt64 = 0
    private var connectHeartbeatTask: Task<Void, Never>? = nil
    private var connectPollTask: Task<Void, Never>? = nil
    private var connectDismissTask: Task<Void, Never>? = nil
    private var seenConnectCommandIds = Set<String>()
    private var lastGpuCheckAt: Date = .distantPast
    private var prewarmedEmbeds: [String: EmbedStreamResolveResponse] = [:]
    var seenReactionIds = Set<String>()
    var seenPartyChatIds = Set<String>()
    var partyChatInitialized: Bool = false

    private var toastTask: Task<Void, Never>? = nil
    private var homeCatalogTask: Task<Void, Never>? = nil
    private var shikiMarkedKeys = Set<String>()
    private var playerSkipSegmentsKey: String = ""
    private var offlineCancellable: AnyCancellable? = nil
    private var backgroundObserver: NSObjectProtocol? = nil
    private var spotlightIndexedUids: Set<String> = []

    init() {
        let a = PanderFlixAPI(store: store)
        self.api = a
        TelemetryService.shared.captureScreenMetrics()
        TelemetryService.shared.configure(api: a)
        self.offline = OfflineManager(api: a)
        self.offlineCancellable = self.offline.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        a.onUnauthorized = { [weak self] in
            guard let self, self.isLoggedIn else { return }
            self.logout()
            self.showToast("Сессия истекла — войдите снова")
        }
        self.backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.playerLaunch == nil && !self.isPipActive {
                    self.stopActiveTranscodeIfNeeded(useBackgroundTask: true)
                }
            }
        }
        self.isLoggedIn = a.userSession.isLoggedIn
        self.username = a.userSession.username
        self.autoSkipEnabled = store.autoSkip
        self.smartAutoDeleteWatched = store.smartAutoDeleteWatched
        self.smartAutoDownloadNext = store.smartAutoDownloadNext
        self.wifiOnlyDownloads = store.wifiOnlyDownloads
        self.defaultVoice = store.defaultVoice
        self.defaultQuality = store.defaultQuality
        self.preferOrigSub = store.preferOrigSub
        self.defaultTranscodeProfile = store.defaultTranscodeProfile
        self.rx9070AutoEnabled = store.rx9070AutoEnabled
        self.rx9070Fps60 = store.rx9070Fps60
        self.aiUpscaleMode = store.aiUpscaleMode
        self.subFontSize = store.subFontSize
        self.subBgAlpha = store.subBgAlpha
        self.subColorHex = store.subColorHex
        self.ambientLightMode = store.ambientLightMode
        self.showRemainingTime = store.showRemainingTime
        self.audioBoostEnabled = store.audioBoostEnabled
        self.dialogueBoostLevel = store.dialogueBoostLevel
        self.recentSearches = store.recentSearches
        self.hdAlerts = store.hdAlerts
        self.episodeSubscriptions = store.episodeSubscriptions
        self.kidsMode = store.kidsMode
        self.kidsPin = store.kidsPin
        self.ageLimit = store.ageLimit

        if isLoggedIn {
            TelemetryService.shared.sendStartupDeviceBeaconIfNeeded()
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

    func selectTab(_ tab: AppTab) {
        let wasHome = (selectedTab == .home)
        selectedTab = tab
        TelemetryService.shared.setRoute("tab/\(tab.rawValue)")
        switch tab {
        case .local:
            if !localLoaded && !localLoading {
                Task { await refreshLocalLibrary() }
            }
        case .search:
            ensureSearchSuggestions()
        case .favorites:
            Task {
                if let fv = try? await api.fetchFavorites() { favorites = fv }
            }
        case .home:
            if wasHome && homeCategoryTab != "all" {
                switchHomeCategory(tab: "all")
            } else if homeSections.isEmpty && !homeLoading {
                Task { await refreshHome() }
            }
        case .downloads:
            break
        case .profile:
            if profileData == nil && !profileLoading {
                Task { await refreshProfile() }
            }
        }
    }

    func badgeFor(_ item: CatalogItem) -> ListBadgeInfo? {
        if let b = listBadges[item.stableUid] { return b }
        if let u = item.uid, !u.isEmpty, let b = listBadges[u] { return b }
        return nil
    }

    func isEpisodeWatched(_ item: CatalogItem, epNum: Int) -> Bool {
        if let s = watchedEpisodes[item.stableUid], s.contains(epNum) { return true }
        if let u = item.uid, !u.isEmpty, let s = watchedEpisodes[u], s.contains(epNum) { return true }
        return false
    }

    func refreshProfile(syncShiki: Bool = false) async {
        if syncShiki { profileSyncing = true } else { profileLoading = true }
        defer {
            profileLoading = false
            profileSyncing = false
        }
        do {
            let res = try await api.fetchProfile(syncShiki: syncShiki)
            profileData = res
            if let vm = res.profile?.view_mode, vm == "grid" || vm == "list" {
                profileViewMode = vm
            }
            var nextMap = listBadges
            for it in res.items ?? [] {
                if !(it.status ?? "").isEmpty || (it.score ?? 0) > 0 {
                    nextMap[it.uid] = ListBadgeInfo(status: it.status, score: it.score)
                }
            }
            listBadges = nextMap
            if syncShiki { showToast("Синхронизация с Shikimori завершена") }
        } catch {
            if syncShiki { showToast("Не удалось синхронизировать профиль") }
        }
        async let t4 = api.fetchProfileTop4()
        async let diary = api.fetchProfileDiary()
        async let moms = api.fetchSavedMoments()
        profileTop4 = await t4
        profileDiary = await diary
        savedMoments = await moms
        Task { await loadFamilyProfiles() }
        Task { await loadWatchClubs() }
    }

    func updateItemListEntry(_ item: CatalogItem, status: String? = nil, score: Int? = nil, episodes: Int? = nil, note: String? = nil, remove: Bool = false) {
        Task {
            do {
                let res = try await api.updateListEntry(item: item, status: status, score: score, episodes: episodes, note: note, remove: remove)
                if let entry = res.entry {
                    if activeDetailItem?.stableUid == item.stableUid {
                        detailListEntry = entry
                    }
                    var nextMap = listBadges
                    if remove || ((entry.status ?? "").isEmpty && (entry.score ?? 0) <= 0) {
                        nextMap.removeValue(forKey: item.stableUid)
                    } else {
                        nextMap[item.stableUid] = ListBadgeInfo(status: entry.status, score: entry.score)
                    }
                    listBadges = nextMap
                }
                await refreshProfile()
                showToast(remove ? "Удалено из списка" : (note != nil ? "Заметка сохранена" : "Список обновлён"))
            } catch {
                showToast("Не удалось обновить список")
            }
        }
    }

    func updateProfileSettings(bio: String? = nil, bannerUrl: String? = nil, viewMode: String? = nil) {
        Task {
            do {
                let res = try await api.updateProfileSettings(bio: bio, bannerUrl: bannerUrl, viewMode: viewMode)
                if let p = res.profile, var cur = profileData {
                    cur.profile = p
                    profileData = cur
                }
                if let vm = viewMode, !vm.isEmpty {
                    profileViewMode = vm
                }
                if bio != nil || bannerUrl != nil {
                    showToast("Профиль сохранён")
                }
            } catch {
                showToast("Не удалось сохранить профиль")
            }
        }
    }

    func markEpisodeWatched(_ item: CatalogItem, epNum: Int, watched: Bool = true) {
        guard epNum > 0 else { return }
        let u = item.stableUid
        var cur = watchedEpisodes[u] ?? Set<Int>()
        if watched { cur.insert(epNum) } else { cur.remove(epNum) }
        watchedEpisodes[u] = cur
        Task {
            await api.markEpisodeWatched(uid: u, episodeNum: epNum, watched: watched)
        }
    }

    func markEpisodesUpTo(_ item: CatalogItem, upTo: Int) {
        let clamped = min(max(upTo, 1), 2000)
        let u = item.stableUid
        var cur = watchedEpisodes[u] ?? Set<Int>()
        for n in 1...clamped { cur.insert(n) }
        watchedEpisodes[u] = cur
        Task {
            await api.markEpisodeWatched(uid: u, episodeNum: clamped, watched: true, upTo: clamped)
            showToast("Отмечены серии 1–\(clamped)")
        }
    }

    func episodeProgressRatio(_ item: CatalogItem, epNum: Int) -> Double {
        if let m = episodeProgress[item.stableUid], let r = m[String(epNum)] { return min(max(r, 0), 1) }
        if let u = item.uid, !u.isEmpty, let m = episodeProgress[u], let r = m[String(epNum)] { return min(max(r, 0), 1) }
        return 0.0
    }

    func refreshRemoteState() {
        Task {
            remoteState = await api.fetchRemoteState()
        }
    }

    func sendRemoteCommand(_ action: String, value: Double? = nil) {
        Task {
            do {
                try await api.sendRemoteCmd(action: action, value: value)
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func importUserList(content: String) {
        Task {
            do {
                let res = try await api.importUserList(content: content)
                showToast("Импорт (\(res.format ?? "список")): \(res.imported ?? 0) тайтлов")
                await refreshProfile(syncShiki: false)
                await refreshHome()
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func deleteHeavyMedia(_ entry: HeavyMediaItem) {
        adminLoading = true
        Task {
            defer { adminLoading = false }
            do {
                try await api.deleteHeavyMedia(source: entry.source ?? "", arrId: entry.arr_id ?? 0)
                heavyMedia.removeAll { $0.id == entry.id }
                showToast("Удалено: \(entry.title ?? "файл")")
                if let h = try? await api.fetchAdminStatus() { adminHealth = h }
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func login(server: String, user: String, pass: String) async throws {
        let sess = try await api.login(server: server, username: user, password: pass)
        isLoggedIn = true
        username = sess.username
        TelemetryService.shared.sendStartupDeviceBeaconIfNeeded(force: true)
        await refreshHome()
    }

    func register(server: String, user: String, pass: String, confirm: String) async throws {
        try await api.register(server: server, username: user, password: pass, confirm: confirm)
        try await login(server: server, user: user, pass: pass)
    }

    func stopActiveTranscodeIfNeeded(useBackgroundTask: Bool = false, force: Bool = false, sessionId: String? = nil) {
        let hasActiveServerStream = force
            || playerLaunch?.mode == "torrent"
            || playerLaunch?.isOnlineGpu == true
            || playerLaunch?.isOnlineGpuWarming == true
            || onlineGpuUpgrading
            || onlineGpuTask != nil
            || torrentStartTask != nil
        let targetSid = sessionId ?? (force ? "" : (playerLaunch?.sessionId ?? ""))
        onlineGpuTask?.cancel()
        onlineGpuTask = nil
        onlineGpuUpgrading = false
        torrentStartTask?.cancel()
        torrentStartTask = nil
        torrentStartGeneration &+= 1
        guard hasActiveServerStream else { return }
        if useBackgroundTask {
            var bgId: UIBackgroundTaskIdentifier = .invalid
            bgId = UIApplication.shared.beginBackgroundTask(withName: "PanderFlixStopStreams") {
                if bgId != .invalid {
                    UIApplication.shared.endBackgroundTask(bgId)
                    bgId = .invalid
                }
            }
            Task {
                await api.stopStreams(sessionId: targetSid)
                if bgId != .invalid {
                    UIApplication.shared.endBackgroundTask(bgId)
                    bgId = .invalid
                }
            }
        } else {
            Task { await api.stopStreams(sessionId: targetSid) }
        }
    }

    func logout() {
        stopPanderConnectLoops()
        incomingConnectCommand = nil
        connectDevices = []
        wrappedData = nil
        wrappedError = nil
        episodeComments = []
        episodeCommentsItemKey = ""
        stopActiveTranscodeIfNeeded(force: playerLaunch?.mode == "torrent" || playerLaunch?.isOnlineGpu == true)
        api.logout()
        isLoggedIn = false
        username = ""
        homeSections = []
        heroSlides = []
        continueItems = []
        favorites = []
        localItems = []
        localLoaded = false
        curatedCollections = []
        conciergePicks = []
        conciergeSeenUids = []
        liveTvChannels = []
        homeCollectionTitle = ""
        homeCollectionSubtitle = ""
        homeCategoryTab = "all"
        activeDetailItem = nil
        playerLaunch = nil
        playerSkipSegments = []
        playerSkipSegmentsKey = ""
    }

    func refreshHome() async {
        guard !homeLoading else { return }
        homeLoading = true
        defer { homeLoading = false }

        async let catReq = try? api.fetchCatalog(tab: "all", page: 1)
        async let cwReq = try? api.fetchContinueWatching()
        async let favReq = try? api.fetchFavorites()
        async let hoReq = api.fetchHandoff()
        async let upReq = api.fetchUserPrefsResponse()
        async let epSubsReq = try? api.fetchEpisodeSubscriptions()

        if let cat = await catReq {
            homeSections = cat.sections ?? []
            heroSlides = buildBalancedHeroSlides(homeSections)
            if onlineSuggestions.isEmpty { rebuildOnlineSuggestions() }
            if homeDiscoverItems.isEmpty {
                loadMoreHomeDiscover()
            }
        }
        if let cw = await cwReq { continueItems = cw }
        if let fv = await favReq { favorites = fv }
        if let subsRes = await epSubsReq, let subsList = subsRes.subscriptions {
            episodeSubscriptions = Set(subsList.map(\.uid))
            store.episodeSubscriptions = episodeSubscriptions
        }
        let spotlightPool = favorites + continueItems.compactMap(\.item)
        if !spotlightPool.isEmpty {
            SpotlightIndexer.shared.indexBatch(spotlightPool, limit: 40)
            for it in spotlightPool.prefix(40) {
                spotlightIndexedUids.insert(it.stableUid)
            }
        }
        TelemetryService.shared.sendStartupDeviceBeaconIfNeeded()
        incomingHandoff = await hoReq
        if let upr = await upReq {
            if let badges = upr.list_badges, !badges.isEmpty {
                listBadges = badges
            }
            if let w = upr.watched, !w.isEmpty {
                watchedEpisodes = w.mapValues { Set($0) }
            }
            if let ts = upr.title_sources, !ts.isEmpty {
                titleSources = ts
            }
            if let ep = upr.episode_progress {
                episodeProgress = ep
            }
            if let cols = upr.collections {
                userCollections = cols
            }
            if let aurl = upr.altstore_url, !aurl.isEmpty {
                altstoreUrl = aurl
            }
            if let up = upr.prefs {
                defaultVoice = up.voice ?? defaultVoice
                defaultQuality = up.quality ?? defaultQuality
                preferOrigSub = up.prefer_original_sub ?? preferOrigSub
                let tp = up.transcode_profile ?? defaultTranscodeProfile
                defaultTranscodeProfile = tp.isEmpty ? "auto" : tp
                store.defaultVoice = defaultVoice
                store.defaultQuality = defaultQuality
                store.preferOrigSub = preferOrigSub
                store.defaultTranscodeProfile = defaultTranscodeProfile
                if let rs = up.recent_searches, !rs.isEmpty {
                    recentSearches = Array(rs.prefix(8))
                    store.recentSearches = recentSearches
                }
                if let ha = up.hd_alerts {
                    hdAlerts = Set(ha)
                    store.hdAlerts = hdAlerts
                }
                ageLimit = up.age_limit ?? store.ageLimit
                kidsMode = up.kids_mode ?? store.kidsMode
                kidsTier = (up.kids_tier ?? "").isEmpty ? "5-8" : (up.kids_tier ?? "5-8")
                store.ageLimit = ageLimit
                store.kidsMode = kidsMode
            }
        }
        await syncPendingOfflineProgress()
        offline.resumeAllWifiWaiting()
        if availableIosUpdate == nil {
            Task { await checkIosUpdate() }
        }
        // Quietly hydrate Live TV shelf ("Сейчас в эфире") and curated collections without blocking Home
        if liveTvChannels.isEmpty || Date().timeIntervalSince(lastLiveTvFetchAt) > 150 {
            Task { await loadLiveTvQuietly() }
        }
        if curatedCollections.isEmpty && !curatedLoading {
            Task { await loadCuratedCollections(force: false) }
        }
        Task {
            if let fotd = await api.fetchFilmOfTheDay(), fotd.item != nil {
                filmOfTheDay = fotd
            }
        }
        if profileTop4.isEmpty {
            Task { profileTop4 = await api.fetchProfileTop4() }
        }
        if familyProfiles.isEmpty && !familyProfilesLoading {
            Task { await loadFamilyProfiles() }
        }
        if watchClubs.isEmpty && !watchClubsLoading {
            Task { await loadWatchClubs() }
        }
    }

    func checkIosUpdate() async {
        guard let info = await api.checkIosUpdate() else { return }
        let curBuild = Int((Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "0") ?? 0
        if let remoteBuild = info.build, remoteBuild > curBuild {
            availableIosUpdate = info
        }
    }

    private func buildBalancedHeroSlides(_ sections: [CatalogSection]) -> [CatalogItem] {
        var seen = Set<String>()
        var pool: [CatalogItem] = []
        for it in sections.flatMap({ $0.items }) {
            let k = it.stableUid
            if !seen.contains(k), it.nonEmptyPoster != nil || it.nonEmptyBackdrop != nil {
                seen.insert(k)
                pool.append(it)
            }
        }
        let withBd = pool.filter { !($0.backdrop ?? "").isEmpty }
        let noBd = pool.filter { ($0.backdrop ?? "").isEmpty }
        return Array((withBd + noBd).prefix(12))
    }

    func refreshLocalLibrary() async {
        guard !localLoading else { return }
        localLoading = true
        localItems = await api.fetchLocalLibrary()
        localLoaded = true
        localLoading = false
    }

    func ensureSearchSuggestions() {
        if !localLoaded && !localLoading {
            Task { await refreshLocalLibrary() }
        }
        if onlineSuggestions.isEmpty && !homeSections.isEmpty {
            rebuildOnlineSuggestions()
        }
    }

    func rebuildOnlineSuggestions() {
        var seen = Set<String>()
        var all: [CatalogItem] = []
        for it in homeSections.flatMap({ $0.items }) {
            let k = it.stableUid
            if !seen.contains(k), !(it.title ?? "").isEmpty {
                seen.insert(k)
                all.append(it)
            }
        }
        let ani = all.filter { $0.type == "anime" }.shuffled().prefix(6)
        let mov = all.filter { $0.type == "movie" }.shuffled().prefix(6)
        let ser = all.filter { $0.type == "series" }.shuffled().prefix(6)
        var mixed: [CatalogItem] = []
        let maxCount = max(ani.count, max(mov.count, ser.count))
        for i in 0..<maxCount {
            if i < ani.count { mixed.append(ani[ani.index(ani.startIndex, offsetBy: i)]) }
            if i < mov.count { mixed.append(mov[mov.index(mov.startIndex, offsetBy: i)]) }
            if i < ser.count { mixed.append(ser[ser.index(ser.startIndex, offsetBy: i)]) }
        }
        onlineSuggestions = mixed
    }

    func rollRandomTitle() {
        guard !rollingRandom else { return }
        rollingRandom = true
        Task {
            defer { rollingRandom = false }
            if let picked = await api.pickMixedRandomItem(cachedSections: homeSections) {
                let kindLabel = (picked.local_id ?? "").isEmpty ? "Случайный онлайн" : "Случайный локальный"
                showToast("\(kindLabel): \(picked.displayTitle)")
                openDetail(picked)
            } else {
                showToast("Не удалось подобрать случайный тайтл")
            }
        }
    }

    func syncPendingOfflineProgress() async {
        let pending = offline.entries.filter { $0.needsSync && $0.resumePosSec >= 2.0 && !$0.uid.isEmpty }
        var syncedAny = false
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
            syncedAny = true
        }
        if syncedAny, let cw = try? await api.fetchContinueWatching() {
            continueItems = cw
        }
    }

    func runSearch(query: String, mediaType: String? = nil) async {
        let t = mediaType ?? searchType
        searchType = t
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { searchResults = []; return }
        searchLoading = true
        defer { searchLoading = false }
        do {
            searchResults = try await api.searchOnline(query: q, mediaType: t)
            recordRecentSearch(q)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    func recordRecentSearch(_ raw: String) {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 2 else { return }
        var next = recentSearches.filter { $0.caseInsensitiveCompare(clean) != .orderedSame }
        next.insert(clean, at: 0)
        if next.count > 8 { next = Array(next.prefix(8)) }
        if next != recentSearches {
            recentSearches = next
            store.recentSearches = next
            let v = defaultVoice, q = defaultQuality, os = preferOrigSub, tp = defaultTranscodeProfile
            Task {
                _ = try? await api.saveUserPrefs(voice: v, quality: q, origSub: os, transcodeProfile: tp, recentSearches: next)
            }
        }
    }

    func removeRecentSearch(_ q: String) {
        let next = recentSearches.filter { $0.caseInsensitiveCompare(q) != .orderedSame }
        recentSearches = next
        store.recentSearches = next
        let v = defaultVoice, dq = defaultQuality, os = preferOrigSub, tp = defaultTranscodeProfile
        Task {
            _ = try? await api.saveUserPrefs(voice: v, quality: dq, origSub: os, transcodeProfile: tp, recentSearches: next)
        }
    }

    func clearRecentSearches() {
        recentSearches = []
        store.recentSearches = []
        let v = defaultVoice, dq = defaultQuality, os = preferOrigSub, tp = defaultTranscodeProfile
        Task {
            _ = try? await api.saveUserPrefs(voice: v, quality: dq, origSub: os, transcodeProfile: tp, recentSearches: [])
        }
    }

    func openDetail(_ item: CatalogItem) {
        let targetUid = item.stableUid
        activeDetailItem = item
        detailExtras = nil
        detailAni = nil
        detailAnimeVoices = []
        detailEmbedPack = nil
        detailSelectedEmbedStudio = ""
        detailSelectedStudioVoice = ""
        detailTorrents = []
        detailPack = nil
        detailLocalEpisodes = []
        detailShikiRate = nil
        detailListEntry = nil
        detailInsights = nil
        detailRecap = nil
        detailRecapLoading = false
        detailFastDubBadge = ""
        detailNextUnwatchedEp = nil
        detailUnreleased = false
        detailUnreleasedReason = ""
        probingTorrentId = nil
        detailResolvedShikiId = item.shikiIdText
        detailLoadingFast = (item.local_id ?? "").isEmpty
        detailLoadingTorrents = (item.local_id ?? "").isEmpty || item.type != "anime"

        Task {
            Task { _ = await refreshGpuStatus(force: true) }
            // 1. Local series episodes if local item
            if let lid = item.local_id, !lid.isEmpty, item.type != "movie" {
                Task {
                    if let eps = try? await api.fetchLocalEpisodes(seriesId: lid),
                       activeDetailItem?.stableUid == targetUid {
                        detailLocalEpisodes = pfSortLocalEpisodesAscending(eps)
                    }
                }
            }

            // 2. Extras (backdrop, genres, director, cast, franchise, similar) + Editorial Insights
            Task {
                if let ex = try? await api.fetchExtras(item),
                   activeDetailItem?.stableUid == targetUid {
                    detailExtras = ex
                }
            }
            Task {
                if let ins = await api.fetchTitleInsights(item),
                   activeDetailItem?.stableUid == targetUid {
                    detailInsights = ins
                }
            }

            // 3. Universal library list + Shikimori rate + community reviews
            Task {
                if let res = try? await api.fetchItemListEntry(uid: targetUid, shikiId: item.shikiIdText),
                   activeDetailItem?.stableUid == targetUid {
                    detailListEntry = res.entry
                }
            }
            Task { await loadTitleReviews(uid: targetUid) }
            if item.type == "anime" && !item.shikiIdText.isEmpty {
                Task {
                    if let r = try? await api.fetchShikiRate(shikiId: item.shikiIdText),
                       activeDetailItem?.stableUid == targetUid {
                        detailShikiRate = r
                    }
                }
            }

            // 4. Fast sources lookup (AniLiberty + Kodik Embed) followed by Torrents unless unreleased
            if (item.local_id ?? "").isEmpty {
                Task {
                    var isUnreleasedTitle = false
                    do {
                        let fast = try await api.fetchSources(item, mode: "fast")
                        guard activeDetailItem?.stableUid == targetUid else { return }
                        detailLoadingFast = false
                        isUnreleasedTitle = fast.unreleased == true
                        detailUnreleased = isUnreleasedTitle
                        detailUnreleasedReason = fast.unreleased_reason ?? ""
                        detailFastDubBadge = fast.fast_dub_badge ?? ""
                        if isUnreleasedTitle {
                            detailLoadingTorrents = false
                            detailTorrents = []
                            return
                        }
                        let voicesPool = (fast.anime_voices?.isEmpty == false) ? (fast.anime_voices ?? []) : [fast.aniliberty].compactMap { $0 }
                        detailAnimeVoices = voicesPool
                        let normalizedPack = normalizeEmbedPackAscending(fast.embed_players)
                        detailEmbedPack = normalizedPack
                        let savedSrc = titleSources[targetUid]
                        let dv = ((savedSrc?.mode == "aniliberty" && !(savedSrc?.voice ?? "").isEmpty) ? savedSrc!.voice! : defaultVoice)
                            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        let matchedVoice = (!dv.isEmpty && voicesPool.count > 1)
                            ? voicesPool.first(where: { ($0.name ?? "").lowercased().contains(dv) })
                            : nil
                        let pickedVoice = matchedVoice ?? fast.aniliberty ?? voicesPool.first
                        detailAni = pickedVoice
                        if savedSrc?.mode == "embed", let st = savedSrc?.studio, !st.isEmpty {
                            detailSelectedEmbedStudio = st
                        } else if pickedVoice == nil, let firstSt = normalizedPack?.studios?.first {
                            let sName = (firstSt.team?.isEmpty == false ? firstSt.team! : (firstSt.player ?? "Kodik"))
                            detailSelectedEmbedStudio = sName
                        }
                        let newSid = fast.shiki_id?.value ?? ""
                        if !newSid.isEmpty && detailResolvedShikiId.isEmpty {
                            detailResolvedShikiId = newSid
                            if let r = try? await api.fetchShikiRate(shikiId: newSid),
                               activeDetailItem?.stableUid == targetUid {
                                detailShikiRate = r
                            }
                        }
                        if let firstQuals = pickedVoice?.episodes.first?.streams.keys, !firstQuals.isEmpty {
                            if !firstQuals.contains(aniQuality) {
                                if firstQuals.contains("1080p") { aniQuality = "1080p" }
                                else if firstQuals.contains("720p") { aniQuality = "720p" }
                                else if let fq = firstQuals.first { aniQuality = fq }
                            }
                        }
                        if let pack = normalizedPack {
                            let prefSt = !detailSelectedEmbedStudio.isEmpty ? detailSelectedEmbedStudio :
                                (pack.studios?.first(where: { ($0.team ?? $0.player ?? "").lowercased().contains("collaps") })?.team
                                 ?? pack.studios?.first?.team
                                 ?? pack.studios?.first?.player ?? "")
                            if let ep0 = (pack.studio_episodes?[prefSt]?.first ?? pack.episodes?.first) {
                                Task {
                                    _ = try? await resolveEmbedCached(embedUrl: ep0.embed_url ?? "", epId: ep0.id, team: prefSt)
                                }
                            }
                        }
                    } catch {
                        if activeDetailItem?.stableUid == targetUid {
                            detailLoadingFast = false
                        }
                    }

                    // 5. Torrents lookup (skipped when unreleased)
                    guard !isUnreleasedTitle, activeDetailItem?.stableUid == targetUid, !detailUnreleased else {
                        if activeDetailItem?.stableUid == targetUid {
                            detailLoadingTorrents = false
                        }
                        return
                    }
                    detailLoadingTorrents = true
                    do {
                        let allSrc = try await api.fetchSources(item, mode: "torrents")
                        guard activeDetailItem?.stableUid == targetUid, !detailUnreleased else { return }
                        detailLoadingTorrents = false
                        detailTorrents = allSrc.torrents ?? []
                        detailNextUnwatchedEp = allSrc.next_unwatched_ep
                        if detailAni == nil, let a = allSrc.aniliberty {
                            detailAni = a
                        }
                    } catch {
                        if activeDetailItem?.stableUid == targetUid {
                            detailLoadingTorrents = false
                            if item.type != "anime" || detailAni == nil {
                                showToast("Не удалось загрузить раздачи: \(error.localizedDescription)")
                            }
                        }
                    }
                }
            } else if item.type != "anime" {
                // Local non-anime item: still allow optional torrents lookup
                Task {
                    detailLoadingTorrents = true
                    do {
                        let allSrc = try await api.fetchSources(item, mode: "torrents")
                        guard activeDetailItem?.stableUid == targetUid, !detailUnreleased else { return }
                        detailLoadingTorrents = false
                        detailTorrents = allSrc.torrents ?? []
                        detailNextUnwatchedEp = allSrc.next_unwatched_ep
                    } catch {
                        if activeDetailItem?.stableUid == targetUid {
                            detailLoadingTorrents = false
                        }
                    }
                }
            }
        }
    }

    func switchHomeCategory(tab: String, genre: String = "", preserveCollectionHeader: Bool = false) {
        homeCategoryTab = tab
        homeCategoryGenre = genre
        homeCategoryPage = 1
        if !preserveCollectionHeader {
            homeCollectionTitle = ""
            homeCollectionSubtitle = ""
            homeCollectionReturnTab = "all"
        }
        homeCatalogTask?.cancel()
        if tab == "all" {
            homeCategoryItems = []
            homeCategoryGenres = []
            homeCategoryHasMore = false
            homeCategoryLoading = false
            return
        }
        if tab == "curated" {
            homeCategoryItems = []
            homeCategoryGenres = []
            homeCategoryHasMore = false
            homeCategoryLoading = false
            if curatedCollections.isEmpty && !curatedLoading {
                Task { await loadCuratedCollections(force: false) }
            }
            return
        }
        if tab == "calendar" {
            calendarLoading = true
            homeCatalogTask = Task {
                do {
                    let cal = try await api.fetchCalendar()
                    if Task.isCancelled { return }
                    calendarData = cal
                } catch {
                    if !Task.isCancelled { showToast("Не удалось загрузить расписание") }
                }
                calendarLoading = false
            }
            return
        }
        if tab == "tv_live" {
            Task { await loadLiveTv(force: liveTvChannels.isEmpty) }
            return
        }
        homeCategoryLoading = true
        let hw = homeCategoryHideWatched
        let md = homeCategoryMood
        let ct = homeCategoryCountry
        homeCatalogTask = Task {
            do {
                let res = try await api.fetchCatalog(tab: tab, page: 1, genre: genre, hideWatched: hw, mood: md, country: ct)
                if Task.isCancelled { return }
                homeCategoryItems = res.items ?? []
                if let gs = res.facets?.genres, !gs.isEmpty {
                    homeCategoryGenres = gs
                } else if genre.isEmpty {
                    homeCategoryGenres = []
                }
                homeCategoryHasMore = res.has_more ?? false
                homeCategoryLoading = false
            } catch {
                if !Task.isCancelled {
                    homeCategoryLoading = false
                    showToast("Не удалось загрузить каталог")
                }
            }
        }
    }

    func openCollectionTab(tab: String, genre: String = "", title: String, subtitle: String = "", returnTo: String? = nil) {
        homeCollectionReturnTab = returnTo ?? (homeCategoryTab == "curated" ? "curated" : "all")
        homeCollectionTitle = title
        homeCollectionSubtitle = subtitle
        homeCategoryMood = ""
        homeCategoryCountry = ""
        selectedTab = .home
        switchHomeCategory(tab: tab, genre: genre, preserveCollectionHeader: true)
    }

    func normalizeEmbedPackAscending(_ pack: EmbedPlayerPack?) -> EmbedPlayerPack? {
        guard var p = pack else { return nil }
        if let eps = p.episodes, !eps.isEmpty {
            p.episodes = pfSortEmbedEpisodesAscending(eps)
        }
        if let se = p.studio_episodes, !se.isEmpty {
            var sortedMap: [String: [EmbedEpisodeInfo]] = [:]
            for (k, arr) in se {
                sortedMap[k] = pfSortEmbedEpisodesAscending(arr)
            }
            p.studio_episodes = sortedMap
        }
        return p
    }

    func loadMoreHomeCategory() {
        guard !homeCategoryLoading, homeCategoryHasMore, homeCategoryTab != "all" else { return }
        let nextPage = homeCategoryPage + 1
        let curTab = homeCategoryTab
        let curGenre = homeCategoryGenre
        let hw = homeCategoryHideWatched
        let md = homeCategoryMood
        let ct = homeCategoryCountry
        homeCategoryLoading = true
        homeCatalogTask = Task {
            do {
                let res = try await api.fetchCatalog(tab: curTab, page: nextPage, genre: curGenre, hideWatched: hw, mood: md, country: ct)
                if Task.isCancelled { return }
                var seen = Set(homeCategoryItems.map { $0.stableUid })
                let extra = (res.items ?? []).filter { seen.insert($0.stableUid).inserted }
                homeCategoryItems.append(contentsOf: extra)
                homeCategoryPage = nextPage
                homeCategoryHasMore = res.has_more ?? false
                homeCategoryLoading = false
            } catch {
                if !Task.isCancelled {
                    homeCategoryLoading = false
                }
            }
        }
    }

    func loadMoreHomeCategoryIfNeeded(currentItem: CatalogItem) {
        guard !homeCategoryLoading, homeCategoryHasMore, homeCategoryTab != "all" else { return }
        if let idx = homeCategoryItems.firstIndex(where: { $0.stableUid == currentItem.stableUid }),
           idx >= max(0, homeCategoryItems.count - 6) {
            loadMoreHomeCategory()
        }
    }

    func loadMoreHomeDiscover() {
        guard !homeDiscoverLoading, homeDiscoverHasMore else { return }
        let nextPage = max(1, homeDiscoverPage + 1)
        homeDiscoverLoading = true
        Task {
            do {
                let res = try await api.fetchCatalog(tab: "discover", page: nextPage)
                var seen = Set(homeDiscoverItems.map { $0.stableUid })
                let extra = (res.items ?? []).filter { seen.insert($0.stableUid).inserted }
                homeDiscoverItems.append(contentsOf: extra)
                homeDiscoverPage = nextPage
                homeDiscoverHasMore = (res.has_more ?? false) && !extra.isEmpty
                homeDiscoverLoading = false
            } catch {
                homeDiscoverLoading = false
            }
        }
    }

    func loadMoreHomeDiscoverIfNeeded(currentItem: CatalogItem) {
        guard !homeDiscoverLoading, homeDiscoverHasMore else { return }
        if let idx = homeDiscoverItems.firstIndex(where: { $0.stableUid == currentItem.stableUid }),
           idx >= max(0, homeDiscoverItems.count - 6) {
            loadMoreHomeDiscover()
        }
    }

    func selectAnimeVoice(_ src: AniLibertySource) {
        detailSelectedStudioVoice = ""
        detailSelectedEmbedStudio = ""
        detailAni = src
        if let it = activeDetailItem {
            saveTitleSourceSelection(it, mode: "aniliberty", voice: src.name ?? "")
        }
        if let firstQuals = src.episodes.first?.streams.keys, !firstQuals.isEmpty, !firstQuals.contains(aniQuality) {
            if firstQuals.contains("1080p") { aniQuality = "1080p" }
            else if firstQuals.contains("720p") { aniQuality = "720p" }
            else if let fq = firstQuals.first { aniQuality = fq }
        }
    }

    func saveTitleSourceSelection(_ item: CatalogItem, mode: String, voice: String = "", studio: String = "") {
        let u = item.stableUid
        titleSources[u] = TitleSourcePref(mode: mode, voice: voice, studio: studio)
        Task { await api.saveTitleSourcePref(uid: u, mode: mode, voice: voice, studio: studio) }
    }

    func setRx9070Auto(_ enabled: Bool) {
        rx9070AutoEnabled = enabled
        store.rx9070AutoEnabled = enabled
        showToast(enabled ? "PanderVision 4K автогенерация включена" : "PanderVision 4K отключён по умолчанию")
    }

    func isHighResHardwareStream(_ launch: PlayerLaunch) -> Bool {
        if launch.isOnlineGpu { return true }
        let tq = launch.transcodeQuality.lowercased()
        return tq.contains("4k") || tq.contains("1440") || tq.contains("2160")
    }

    func resolvedAiMode(for launch: PlayerLaunch) -> String {
        if isHighResHardwareStream(launch) { return "off" }
        if aiUpscaleMode == "off" || aiUpscaleMode == "anime4k" || aiUpscaleMode == "kino" {
            return aiUpscaleMode
        }
        return launch.isAnimeContent ? "anime4k" : "kino"
    }

    func cycleAiMode(for launch: PlayerLaunch) {
        let cur = resolvedAiMode(for: launch)
        let next: String
        switch cur {
        case "anime4k": next = "kino"
        case "kino": next = "off"
        default: next = "anime4k"
        }
        aiUpscaleMode = next
        store.aiUpscaleMode = next
        showToast("Улучшение картинки: \(pfHumanizeAiMode(next))")
    }

    func setAmbientLightMode(_ mode: String) {
        let clean = ["vivid", "soft", "off"].contains(mode) ? mode : "vivid"
        ambientLightMode = clean
        store.ambientLightMode = clean
        let label = clean == "vivid" ? "Яркий" : (clean == "soft" ? "Мягкий" : "Выкл")
        showToast("Ambient Light: \(label)")
    }

    func toggleShowRemainingTime() {
        showRemainingTime.toggle()
        store.showRemainingTime = showRemainingTime
    }

    func toggleAudioBoost() {
        setDialogueBoostLevel(dialogueBoostLevel > 0 ? 0 : 1)
    }

    func cycleDialogueBoostLevel() {
        setDialogueBoostLevel((dialogueBoostLevel + 1) % 3)
    }

    func setDialogueBoostLevel(_ level: Int) {
        let clean = min(2, max(0, level))
        dialogueBoostLevel = clean
        audioBoostEnabled = clean > 0
        store.dialogueBoostLevel = clean
        let label = clean == 2 ? "Речь Макс" : (clean == 1 ? "Речь +" : "Выкл")
        showToast("Усиление диалогов: \(label)")
    }

    func manualMarkShikiEpisode(item: CatalogItem, episodeNum: Int) {
        let shikiId = item.shikiIdText.isEmpty ? detailResolvedShikiId : item.shikiIdText
        guard !shikiId.isEmpty, episodeNum > 0 else { return }
        let markKey = "\(shikiId):\(episodeNum)"
        shikiMarkedKeys.insert(markKey)
        markEpisodeWatched(item, epNum: episodeNum, watched: true)
        Task {
            await api.markShikiEpisode(shikiId: shikiId, episode: episodeNum, title: item.displayTitle)
            showToast("Отмечено на Shikimori: серия \(episodeNum)")
        }
    }

    static func extractTvCode(from raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let url = URL(string: trimmed), let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            if let qCode = comps.queryItems?.first(where: { $0.name.lowercased() == "code" || $0.name.lowercased() == "pf_qr" })?.value {
                let clean = qCode.uppercased().filter { $0.isLetter || $0.isNumber }
                if clean.count >= 4 { return String(clean.prefix(12)) }
            }
            let parts = url.pathComponents.filter { $0 != "/" }
            if let idx = parts.firstIndex(where: { $0.lowercased() == "tv-code" }), idx + 1 < parts.count {
                let clean = parts[idx + 1].uppercased().filter { $0.isLetter || $0.isNumber }
                if clean.count >= 4 { return String(clean.prefix(12)) }
            }
            if (url.host ?? "").lowercased() == "tv-code", let first = parts.first {
                let clean = first.uppercased().filter { $0.isLetter || $0.isNumber }
                if clean.count >= 4 { return String(clean.prefix(12)) }
            }
        }
        let cleanDirect = trimmed.uppercased().filter { $0.isLetter || $0.isNumber }
        return String(cleanDirect.prefix(12))
    }

    func openTvCodeSheet(prefill: String = "") {
        tvCodeInitialValue = Self.extractTvCode(from: prefill)
        showTvCodeSheet = true
    }

    func handleIncomingUrl(_ url: URL) {
        let lowerAbs = url.absoluteString.lowercased()
        let hostLower = (url.host ?? "").lowercased()
        let pathPartsAll = url.pathComponents.filter { $0 != "/" }
        let isTvCodeLink = (url.scheme?.lowercased() == "panderflix" && (hostLower == "tv-code" || hostLower == "tvcode" || pathPartsAll.first?.lowercased() == "tv-code"))
            || pathPartsAll.contains(where: { $0.lowercased() == "tv-code" })
            || lowerAbs.contains("pf_qr=")
        if isTvCodeLink {
            let code = Self.extractTvCode(from: url.absoluteString)
            openTvCodeSheet(prefill: code)
            return
        }

        let isWrappedLink = (url.scheme?.lowercased() == "panderflix" && (hostLower == "wrapped" || hostLower == "kinogod2026" || pathPartsAll.first?.lowercased() == "wrapped" || pathPartsAll.first?.lowercased() == "kinogod2026"))
            || pathPartsAll.contains(where: { $0.lowercased() == "wrapped" || $0.lowercased() == "kinogod2026" })
        if isWrappedLink {
            openWrapped2026()
            return
        }

        var uid = ""
        var startSec: Double? = nil

        if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            if let tVal = comps.queryItems?.first(where: { $0.name == "t" })?.value,
               let sec = Double(tVal), sec > 0 {
                startSec = sec
            }
            if url.scheme?.lowercased() == "panderflix" {
                let host = (url.host ?? "").lowercased()
                let pathParts = url.pathComponents.filter { $0 != "/" }
                if host == "watch", let first = pathParts.first {
                    uid = first
                } else if pathParts.count >= 2 && pathParts[0].lowercased() == "watch" {
                    uid = pathParts[1]
                }
            } else {
                let pathParts = url.pathComponents.filter { $0 != "/" }
                if let idx = pathParts.firstIndex(where: { $0.lowercased() == "watch" }), idx + 1 < pathParts.count {
                    uid = pathParts[idx + 1]
                } else if let frag = comps.fragment, !frag.isEmpty {
                    let cleanFrag = frag.hasPrefix("/") ? String(frag.dropFirst()) : frag
                    let fragParts = cleanFrag.split(separator: "?", maxSplits: 1).map(String.init)
                    if fragParts[0].lowercased().hasPrefix("watch/") {
                        uid = String(fragParts[0].dropFirst("watch/".count))
                    }
                    if fragParts.count > 1, startSec == nil {
                        for kv in fragParts[1].split(separator: "&") {
                            let pair = kv.split(separator: "=", maxSplits: 1).map(String.init)
                            if pair.count == 2 && pair[0] == "t", let sec = Double(pair[1]), sec > 0 {
                                startSec = sec
                            }
                        }
                    }
                }
            }
        }

        uid = (uid.removingPercentEncoding ?? uid).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uid.isEmpty else { return }
        openTitleByUid(uid, startSec: startSec)
    }

    func handleSpotlightActivity(_ activity: NSUserActivity) {
        guard let uid = SpotlightIndexer.shared.uid(from: activity), !uid.isEmpty else { return }
        openTitleByUid(uid, startSec: nil)
    }

    func openTitleByUid(_ uid: String, startSec: Double? = nil) {
        let cleanUid = uid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUid.isEmpty else { return }

        pendingDeepLinkUid = cleanUid
        pendingDeepLinkStartSec = startSec

        let pools: [CatalogItem] = homeSections.flatMap(\.items)
            + localItems
            + favorites
            + continueItems.compactMap(\.item)
            + homeDiscoverItems
            + homeCategoryItems
            + searchResults

        if let found = pools.first(where: { $0.stableUid == cleanUid || $0.uid == cleanUid || $0.id == cleanUid }) {
            openDetail(found)
            return
        }

        let synthetic = synthesizeCatalogItem(fromUid: cleanUid)
        openDetail(synthetic)
        Task {
            if let remote = await api.fetchTitleByUid(uid: cleanUid),
               activeDetailItem?.stableUid == synthetic.stableUid {
                activeDetailItem = remote
            }
        }
    }

    private func synthesizeCatalogItem(fromUid uid: String) -> CatalogItem {
        let parts = uid.split(separator: ":").map(String.init)
        if uid.hasPrefix("local:"), parts.count >= 2 {
            let lid = String(uid.dropFirst("local:".count))
            return CatalogItem(uid: uid, id: lid, type: "movie", title: "Загрузка…", local_id: lid)
        }
        if uid.hasPrefix("shiki:"), parts.count >= 2 {
            let sid = parts[1]
            return CatalogItem(uid: uid, id: uid, type: "anime", title: "Аниме #\(sid)", shiki_id: FlexString(sid))
        }
        if uid.hasPrefix("tmdb:"), parts.count >= 3 {
            let kind = parts[1].lowercased()
            let tid = parts[2]
            let mappedType = (kind == "tv" || kind == "series") ? "series" : "movie"
            return CatalogItem(uid: uid, id: uid, type: mappedType, title: mappedType == "series" ? "Сериал" : "Фильм", tmdb_id: FlexString(tid))
        }
        if uid.hasPrefix("imdb:"), parts.count >= 2 {
            return CatalogItem(uid: uid, id: uid, type: "movie", title: "Тайтл", imdb_id: parts[1])
        }
        return CatalogItem(uid: uid, id: uid, type: "movie", title: uid)
    }

    private func consumeDeepLinkStartSec(for item: CatalogItem, fallback: Double) -> Double {
        if fallback > 0.0 { return fallback }
        if pendingDeepLinkUid == item.stableUid, let t = pendingDeepLinkStartSec, t > 0.0 {
            pendingDeepLinkUid = nil
            pendingDeepLinkStartSec = nil
            return t
        }
        return fallback
    }

    func detectIsAnime(_ item: CatalogItem, studio: String = "", provider: String = "") -> Bool {
        if item.type == "anime" || !item.shikiIdText.isEmpty { return true }
        if (item.genres ?? []).contains(where: { let l = $0.lowercased(); return l.contains("аниме") || l.contains("anime") }) {
            return true
        }
        let sp = "\(studio) \(provider)".lowercased()
        let keys = ["kodik", "anilib", "anidub", "animevost", "aniqit", "dreamcast", "studio band", "дубляжная", "shiza", "anistar", "aniplague", "sovetromantica", "animelib"]
        return keys.contains(where: { sp.contains($0) })
    }

    @discardableResult
    func refreshGpuStatus(force: Bool = false, timeout: TimeInterval = 6.0) async -> Bool {
        if !force && Date().timeIntervalSince(lastGpuCheckAt) < 10.0 {
            return gpuOnline
        }
        let st = await api.fetchGpuStatus(timeout: timeout)
        lastGpuCheckAt = Date()
        gpuOnline = st.online ?? false
        let g = (st.gpu ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        gpuName = g.isEmpty ? "PanderVision" : g
        gpuWolAvailable = st.wol_available ?? false
        return gpuOnline
    }

    func wakeGpuPc() {
        Task {
            do {
                _ = try await api.wakeGpuWorker()
                showToast("Отправлен Wake-on-LAN на домашний ПК")
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if await refreshGpuStatus(force: true) {
                    showToast("PanderVision в сети!")
                }
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func setRx9070Fps60(_ enabled: Bool) {
        rx9070Fps60 = enabled
        store.rx9070Fps60 = enabled
    }

    func updateSubStyle(fontSize: Double? = nil, bgAlpha: Double? = nil, colorHex: String? = nil) {
        if let fs = fontSize {
            subFontSize = min(32, max(12, fs))
            store.subFontSize = subFontSize
        }
        if let ba = bgAlpha {
            subBgAlpha = min(0.95, max(0.0, ba))
            store.subBgAlpha = subBgAlpha
        }
        if let ch = colorHex {
            subColorHex = ch
            store.subColorHex = ch
        }
    }

    private func resolveEmbedCached(embedUrl: String, epId: Int, team: String) async throws -> EmbedStreamResolveResponse {
        let key = "\(epId)|\(team)|\(embedUrl)"
        if let hit = prewarmedEmbeds[key] { return hit }
        let res = try await api.resolveEmbedStream(embedUrl: embedUrl, epId: epId, team: team)
        if res.ok == true && (res.stream_type == "hls" || res.stream_type == "raw") && !(res.url ?? "").isEmpty {
            if prewarmedEmbeds.count > 18, let fk = prewarmedEmbeds.keys.first {
                prewarmedEmbeds.removeValue(forKey: fk)
            }
            prewarmedEmbeds[key] = res
        }
        return res
    }

    func quickPlaySmart(_ item: CatalogItem) {
        if startingPlay { return }
        let matchesDetail = (activeDetailItem?.stableUid == item.stableUid)
        let dlStart = consumeDeepLinkStartSec(for: item, fallback: 0.0)
        let savedSrc = titleSources[item.stableUid]
        if let lid = item.local_id, !lid.isEmpty, savedSrc?.mode == "local" {
            if matchesDetail, item.type != "movie", let first = detailLocalEpisodes.first {
                playLocalItem(item, playId: first.id, subtitle: "Серия \(first.IndexNumber ?? 1)", episodeNum: first.IndexNumber ?? 1, allEpisodes: detailLocalEpisodes, epIndex: 0, resumeSec: dlStart)
            } else {
                playLocalItem(item, playId: lid, subtitle: item.typeDisplay, episodeNum: nil, resumeSec: dlStart)
            }
            return
        }
        startingPlay = true
        Task {
            if let qp = try? await api.quickPlay(item), qp.ok == true {
                startingPlay = false
                switch qp.action {
                case "resume":
                    if let cw = qp.cw {
                        resumeContinue(cw)
                        return
                    }
                case "local":
                    if let lid = item.local_id, !lid.isEmpty {
                        if item.type != "movie" {
                            let eps = matchesDetail && !detailLocalEpisodes.isEmpty
                                ? detailLocalEpisodes
                                : pfSortLocalEpisodesAscending((try? await api.fetchLocalEpisodes(seriesId: lid)) ?? [])
                            if let first = eps.first {
                                let sNum = pfExtractSeasonNumber(explicitSeason: first.ParentIndexNumber, name: first.Name)
                                let eNum = first.IndexNumber ?? 1
                                let sub = "S\(sNum)E\(eNum)" + ((first.Name?.isEmpty == false) ? " · \(first.Name!)" : "")
                                playLocalItem(item, playId: first.id, subtitle: sub, episodeNum: eNum, allEpisodes: eps, epIndex: 0, resumeSec: dlStart)
                                return
                            }
                        }
                        playLocalItem(item, playId: lid, subtitle: item.typeDisplay, episodeNum: nil, resumeSec: dlStart)
                        return
                    }
                case "embed":
                    let rawPack = qp.embed_players ?? (matchesDetail ? detailEmbedPack : nil)
                    let sortedPack = normalizeEmbedPackAscending(rawPack)
                    if matchesDetail, let p = sortedPack { detailEmbedPack = p }
                    let stName = (qp.studio?.isEmpty == false ? qp.studio! : nil) ?? sortedPack?.studios?.first?.team ?? sortedPack?.studios?.first?.player ?? "Kodik"
                    let rawEps = rawPack?.studio_episodes?[stName] ?? rawPack?.episodes ?? []
                    let sortedEps = sortedPack?.studio_episodes?[stName] ?? sortedPack?.episodes ?? pfSortEmbedEpisodesAscending(rawEps)
                    let reqIdx = qp.ep_index ?? 0
                    if !sortedEps.isEmpty {
                        // Default to Season 1 Episode 1 when starting fresh (ep_index == 0 / nil)
                        if reqIdx <= 0 {
                            let ep0 = sortedEps[0]
                            if let resolved = qp.resolved_stream, rawEps.first?.id == ep0.id {
                                launchResolvedEmbedStream(item: item, studio: stName, epIndex: 0, episodes: sortedEps, resolved: resolved, pack: sortedPack, resumeSec: dlStart)
                            } else {
                                playEmbedEpisode(item, studio: stName, index: 0, episodesOverride: sortedEps, resumeSec: dlStart)
                            }
                            return
                        }
                        let targetId = (reqIdx < rawEps.count) ? rawEps[reqIdx].id : nil
                        let mappedIdx = targetId.flatMap { tid in sortedEps.firstIndex(where: { $0.id == tid }) } ?? min(max(0, reqIdx), sortedEps.count - 1)
                        if let resolved = qp.resolved_stream {
                            launchResolvedEmbedStream(item: item, studio: stName, epIndex: mappedIdx, episodes: sortedEps, resolved: resolved, pack: sortedPack, resumeSec: dlStart)
                            return
                        } else {
                            playEmbedEpisode(item, studio: stName, index: mappedIdx, episodesOverride: sortedEps, resumeSec: dlStart)
                            return
                        }
                    }
                case "aniliberty":
                    if let ani = qp.aniliberty, !ani.episodes.isEmpty {
                        if matchesDetail { detailAni = ani }
                        let idx = min(max(0, qp.ep_index ?? 0), ani.episodes.count - 1)
                        playAniLiberty(item, src: ani, index: idx, resumeSec: dlStart)
                        return
                    }
                case "torrent":
                    if let h = qp.hash, !h.isEmpty, let f = qp.file {
                        await startTorrentPlayback(item: item, hash: h, files: qp.files ?? [f], file: f, seekSec: dlStart, quality: defaultTranscodeProfile, torrentMeta: qp.release)
                        return
                    }
                default:
                    break
                }
            }
            startingPlay = false
            guard activeDetailItem?.stableUid == item.stableUid else {
                openDetail(item)
                return
            }
            if savedSrc?.mode == "embed", let pack = detailEmbedPack, let studios = pack.studios, !studios.isEmpty {
                let stName = (savedSrc?.studio?.isEmpty == false ? savedSrc!.studio! : nil) ?? studios.first?.team ?? "Kodik"
                let eps = pfSortEmbedEpisodesAscending(pack.studio_episodes?[stName] ?? pack.episodes ?? [])
                if !eps.isEmpty {
                    playEmbedEpisode(item, studio: stName, index: 0, episodesOverride: eps, resumeSec: dlStart)
                    return
                }
            }
            if let ani = detailAni, !ani.episodes.isEmpty {
                let idx = ani.episodes.firstIndex(where: { !isEpisodeWatched(item, epNum: $0.ordinal) }) ?? 0
                playAniLiberty(item, src: ani, index: idx, resumeSec: dlStart)
                return
            }
            if !detailTorrents.isEmpty {
                quickPlayBestTorrent(item, torrents: detailTorrents)
                return
            }
            if let pack = detailEmbedPack, let st0 = pack.studios?.first {
                let stName = (st0.team?.isEmpty == false ? st0.team! : nil) ?? st0.player ?? "Kodik"
                let eps = pfSortEmbedEpisodesAscending(pack.studio_episodes?[stName] ?? pack.episodes ?? [])
                if !eps.isEmpty {
                    playEmbedEpisode(item, studio: stName, index: 0, episodesOverride: eps, resumeSec: dlStart)
                    return
                }
            }
            showToast("Источники ещё загружаются…")
        }
    }

    func playTrailer(_ item: CatalogItem) {
        startingPlay = true
        Task {
            let ytId = detailExtras?.trailer_url ?? ""
            let res = try? await api.resolveTrailerSources(item, ytId: ytId)
            startingPlay = false
            let direct = ((res?.direct_hls?.isEmpty == false) ? res?.direct_hls : nil) ?? res?.direct_url ?? ""
            if !direct.isEmpty {
                let abs = api.resolveUrl(direct)
                let isAni = detectIsAnime(item)
                playerLaunch = PlayerLaunch(
                    item: item,
                    mode: "trailer",
                    streamUrl: abs,
                    title: "\(item.displayTitle) — Трейлер",
                    subtitle: "Трейлер",
                    episodeNum: nil,
                    durationSec: 0.0,
                    resumePosSec: 0.0,
                    seekOffsetSec: 0.0,
                    sessionId: "",
                    audioIndex: 0,
                    subIndex: -1,
                    audioTracks: [],
                    subtitleTracks: [],
                    aniliberty: nil,
                    aniIndex: 0,
                    aniQuality: "1080p",
                    torrentHash: "",
                    torrentFiles: [],
                    torrentFileId: nil,
                    torrentFileName: "",
                    torrentMeta: nil,
                    transcodeQuality: "auto",
                    localPlayId: "",
                    localMediaSourceId: "",
                    localAudioStreamIndex: nil,
                    localAudioStreams: [],
                    localEpisodes: [],
                    localEpIndex: 0,
                    offlineId: "",
                    offlineSubPath: "",
                    offlineGroup: [],
                    offlineIndex: 0,
                    isAnimeContent: isAni
                )
                return
            }
            let emb = (res?.rutube_embed?.isEmpty == false ? res?.rutube_embed : nil)
                ?? (res?.embed_url?.isEmpty == false ? res?.embed_url : nil)
                ?? detailExtras?.trailer_embed
                ?? ""
            if !emb.isEmpty {
                playerLaunch = PlayerLaunch(
                    item: item,
                    mode: "embed",
                    streamUrl: emb,
                    title: "\(item.displayTitle) — Трейлер",
                    subtitle: "Трейлер",
                    episodeNum: nil,
                    durationSec: 0.0,
                    resumePosSec: 0.0,
                    seekOffsetSec: 0.0,
                    sessionId: "",
                    audioIndex: 0,
                    subIndex: -1,
                    audioTracks: [],
                    subtitleTracks: [],
                    aniliberty: nil,
                    aniIndex: 0,
                    aniQuality: "1080p",
                    torrentHash: "",
                    torrentFiles: [],
                    torrentFileId: nil,
                    torrentFileName: "",
                    torrentMeta: nil,
                    transcodeQuality: "auto",
                    localPlayId: "",
                    localMediaSourceId: "",
                    localAudioStreamIndex: nil,
                    localAudioStreams: [],
                    localEpisodes: [],
                    localEpIndex: 0,
                    offlineId: "",
                    offlineSubPath: "",
                    offlineGroup: [],
                    offlineIndex: 0,
                    embedStudio: "Трейлер"
                )
            } else {
                showToast("Трейлер не найден")
            }
        }
    }

    func openPersonCredits(_ name: String, role: String = "cast") {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 2 else { return }
        personCreditsLoading = true
        personCreditsDialog = PersonCreditsResponse(ok: true, person: PersonInfo(name: clean, photo: nil, bio: nil), items: [])
        Task {
            do {
                let res = try await api.fetchPersonCredits(name: clean, role: role)
                personCreditsDialog = res
            } catch {
                showToast("Не удалось загрузить фильмографию")
            }
            personCreditsLoading = false
        }
    }

    func loadSocialProfiles() {
        socialLoading = true
        Task {
            async let profilesReq = try? api.fetchSocialProfiles()
            async let actReq = api.fetchSocialActivity()
            if let list = await profilesReq {
                socialUsers = list
                if socialMatchPartners.isEmpty {
                    let firstFriend = list.first { $0.is_self != true }
                    if let ff = firstFriend {
                        socialMatchPartners = [ff.id]
                    }
                }
            }
            socialActivity = await actReq
            socialLoading = false
        }
    }

    func toggleSocialMatchPartner(_ uid: String) {
        if let idx = socialMatchPartners.firstIndex(of: uid) {
            socialMatchPartners.remove(at: idx)
        } else {
            socialMatchPartners.append(uid)
        }
    }

    func runSocialMatch() {
        guard !socialMatchPartners.isEmpty else {
            showToast("Выберите хотя бы одного друга")
            return
        }
        socialMatchLoading = true
        Task {
            defer { socialMatchLoading = false }
            do {
                socialMatchResult = try await api.fetchSocialMatch(partnerUids: socialMatchPartners)
            } catch {
                showToast("Не удалось подобрать совпадения")
            }
        }
    }

    func toggleHdAlert(_ item: CatalogItem) {
        Task {
            do {
                let res = try await api.toggleHdAlert(item: item)
                if let list = res.alerts {
                    hdAlerts = Set(list)
                } else if res.subscribed == true {
                    hdAlerts.insert(item.stableUid)
                } else {
                    hdAlerts.remove(item.stableUid)
                }
                store.hdAlerts = hdAlerts
                showToast(res.subscribed == true ? "Уведомление в Telegram о 1080p/4K включено" : "Уведомление о HD отключено")
            } catch {
                showToast("Не удалось обновить уведомление")
            }
        }
    }

    func isSubscribedToEpisodes(_ item: CatalogItem) -> Bool {
        episodeSubscriptions.contains(item.stableUid)
    }

    func toggleEpisodeSubscription(_ item: CatalogItem) {
        let uid = item.stableUid
        let title = item.displayTitle
        let rawType = (item.type ?? "").lowercased()
        let subType = (rawType == "anime") ? "anime" : "series"
        let shikiId = !item.shikiIdText.isEmpty ? item.shikiIdText : detailResolvedShikiId
        let epCount: Int = {
            if let c = detailAni?.episodes.count, c > 0 { return c }
            if let c = detailEmbedPack?.episodes?.count, c > 0 { return c }
            if !detailLocalEpisodes.isEmpty { return detailLocalEpisodes.count }
            if let c = detailPack?.files.count, c > 0 { return c }
            return 0
        }()

        let haptic = UIImpactFeedbackGenerator(style: .medium)
        haptic.impactOccurred()

        Task {
            do {
                let res = try await api.toggleEpisodeSubscription(
                    uid: uid,
                    title: title,
                    type: subType,
                    shikiId: shikiId,
                    episodesCount: epCount
                )
                if let list = res.subscriptions {
                    episodeSubscriptions = Set(list.map(\.uid))
                } else if let sub = res.subscribed {
                    if sub {
                        episodeSubscriptions.insert(uid)
                    } else {
                        episodeSubscriptions.remove(uid)
                    }
                } else {
                    if episodeSubscriptions.contains(uid) {
                        episodeSubscriptions.remove(uid)
                    } else {
                        episodeSubscriptions.insert(uid)
                    }
                }
                store.episodeSubscriptions = episodeSubscriptions
                let isNowSub = episodeSubscriptions.contains(uid)
                showToast(isNowSub ? "Уведомления о новых сериях включены" : "Уведомления о сериях отключены")
            } catch {
                showToast("Не удалось обновить подписку на серии")
            }
        }
    }

    func openFriendTasteMatch(_ friend: SocialUserCard) {
        activeTasteMatchFriend = friend
        tasteMatchResult = nil
        tasteMatchError = nil
        tasteMatchLoading = true
        Task {
            defer { tasteMatchLoading = false }
            do {
                let res = try await api.fetchFriendTasteMatch(friendId: friend.id)
                if res.ok != false {
                    tasteMatchResult = res
                    return
                }
            } catch {
                // Fallback to /pf-cinema/api/social/match if taste-match endpoint is unavailable
            }
            do {
                let fallback = try await api.fetchSocialMatch(partnerUids: [friend.id])
                let recs = (fallback.items ?? []).map { $0.toCatalogItem() }
                var genreCounts: [String: Int] = [:]
                for it in recs {
                    for g in (it.genres ?? []) {
                        let clean = g.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !clean.isEmpty { genreCounts[clean, default: 0] += 1 }
                    }
                }
                let topGenres = genreCounts.sorted { $0.value > $1.value }.prefix(6).map(\.key)
                tasteMatchResult = FriendTasteMatchResponse(
                    ok: true,
                    match_pct: friend.match_pct ?? 0,
                    shared_genres: topGenres,
                    recommended: recs,
                    error: nil
                )
            } catch {
                tasteMatchError = "Не удалось загрузить совместимость вкусов"
            }
        }
    }

    func loadAdminHealth() {
        adminLoading = true
        Task {
            defer { adminLoading = false }
            if let h = try? await api.fetchAdminStatus() {
                adminHealth = h
            }
            heavyMedia = await api.fetchHeavyMedia()
        }
    }

    func runAdminCleanup(scope: String) {
        adminLoading = true
        Task {
            do {
                let res = try await api.runAdminCleanup(scope: scope)
                showToast("Очищено (\(scope)): раздач \(res.torrents_removed ?? 0), кеш \(res.caches_cleared ?? 0)")
                if let h = try? await api.fetchAdminStatus() {
                    adminHealth = h
                }
            } catch {
                showToast("Ошибка очистки кеша")
            }
            adminLoading = false
        }
    }

    func loadTelegramStatus() {
        telegramLoading = true
        Task {
            defer { telegramLoading = false }
            if let st = try? await api.fetchTelegramStatus() {
                telegramStatus = st
            }
        }
    }

    func createTelegramDeepLink() async -> URL? {
        guard let res = try? await api.createTelegramLinkToken(), let s = res.deep_link, !s.isEmpty else {
            showToast("Не удалось создать ссылку")
            return nil
        }
        return URL(string: s)
    }

    func saveTelegramSettings(chatId: String? = nil, notifyEpisodes: Bool? = nil, notifyDownloads: Bool? = nil) {
        Task {
            do {
                let st = try await api.saveTelegramSettings(chatId: chatId, notifyEpisodes: notifyEpisodes, notifyDownloads: notifyDownloads)
                telegramStatus = st
                showToast((st.chat_id ?? "").isEmpty ? "Telegram отвязан" : "Настройки Telegram сохранены")
                await refreshProfile()
            } catch {
                showToast("Ошибка сохранения Telegram")
            }
        }
    }

    func sendTelegramTest() {
        Task {
            do {
                _ = try await api.sendTelegramTest()
                showToast("Тестовое сообщение отправлено в Telegram!")
            } catch {
                showToast("Не удалось отправить тест")
            }
        }
    }

    func openPublicProfile(_ userId: String) {
        Task {
            do {
                viewedPublicProfile = try await api.fetchPublicProfile(userId: userId)
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func createCollection(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        Task {
            do {
                let res = try await api.createCollection(name: clean)
                userCollections = res.collections ?? []
                profileData?.collections = userCollections
                showToast("Коллекция создана")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func toggleCollectionItem(collectionId: String, item: CatalogItem) {
        Task {
            do {
                let res = try await api.toggleCollectionItem(collectionId: collectionId, item: item)
                userCollections = res.collections ?? []
                profileData?.collections = userCollections
                showToast(res.added == true ? "Добавлено в коллекцию" : "Убрано из коллекции")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func deleteCollection(_ collectionId: String) {
        Task {
            if let res = try? await api.deleteCollection(collectionId: collectionId) {
                userCollections = res.collections ?? []
                profileData?.collections = userCollections
            }
        }
    }

    func loadSkipSegments(for launch: PlayerLaunch, durationOverride: Double? = nil, forceRefresh: Bool = false) async {
        let epKey = "\(launch.item.stableUid)|\(launch.episodeNum ?? -1)"
        if !launch.initialSkipSegments.isEmpty {
            playerSkipSegments = launch.initialSkipSegments
            playerSkipSegmentsKey = epKey
            return
        }
        if playerSkipSegmentsKey != epKey {
            playerSkipSegments = []
            playerSkipSegmentsKey = epKey
        } else if !forceRefresh && !playerSkipSegments.isEmpty {
            return
        }
        guard launch.mode != "offline", launch.mode != "embed" else { return }
        let effDur = (durationOverride ?? 0.0) > 30.0 ? (durationOverride ?? 0.0) : launch.durationSec
        let shikiOverride = launch.item.shikiIdText.isEmpty ? detailResolvedShikiId : launch.item.shikiIdText
        let segs = await api.fetchSkipSegments(
            item: launch.item,
            mode: launch.mode,
            episodeNum: launch.episodeNum,
            durationSec: effDur,
            hash: launch.torrentHash,
            fileId: launch.torrentFileId ?? 1,
            localItemId: launch.localPlayId.isEmpty ? (launch.item.local_id ?? "") : launch.localPlayId,
            shikiIdOverride: shikiOverride,
            alias: launch.aniliberty?.alias ?? "",
            isAnimeOverride: launch.isAnimeContent
        )
        if playerLaunch?.id == launch.id {
            playerSkipSegments = segs
            playerSkipSegmentsKey = epKey
        }
    }

    func sendPartyEmoji(_ emoji: String) {
        guard let code = activeParty?.code, !code.isEmpty else { return }
        Task { _ = try? await api.sendPartyReaction(code: code, emoji: emoji) }
    }

    func processIncomingPartyMessages(_ state: WatchPartyState) {
        let msgs = state.chat ?? []
        if !partyChatInitialized {
            seenPartyChatIds = Set(msgs.map { $0.id })
            partyChatInitialized = true
            return
        }
        let isHostSelf = state.is_host == true
        for m in msgs where !seenPartyChatIds.contains(m.id) {
            seenPartyChatIds.insert(m.id)
            let senderName = (m.name?.isEmpty == false) ? m.name! : "Участник"
            let isSelf = !username.isEmpty ? (senderName.caseInsensitiveCompare(username) == .orderedSame) : (isHostSelf && m.is_host == true)
            if !isSelf, let txt = m.text, !txt.isEmpty {
                partyChatUnreadCount += 1
                partyMiniChatMessages = Array((partyMiniChatMessages + [m]).suffix(3))
                showToast("\(senderName): \(txt)")
            }
        }
    }

    func dismissMiniChatMessage(_ id: String) {
        partyMiniChatMessages.removeAll { $0.id == id }
    }

    func transferPartyHost(_ targetUserId: String) {
        guard let code = activeParty?.code, !code.isEmpty, !targetUserId.isEmpty else { return }
        Task {
            do {
                activeParty = try await api.transferPartyHost(code: code, targetUserId: targetUserId)
                showToast("Права хоста переданы")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func addCurrentToPartyQueue(_ launch: PlayerLaunch) {
        guard let code = activeParty?.code, !code.isEmpty else { return }
        let pb = buildPartyPlayback(launch)
        let effMode = launch.mode == "hls" ? "embed" : launch.mode
        Task {
            do {
                activeParty = try await api.updatePartyQueue(code: code, action: "add", item: launch.item, mode: effMode, episodeNum: launch.episodeNum, playback: pb)
                showToast("Добавлено в очередь комнаты")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func removeFromPartyQueue(_ qid: String) {
        guard let code = activeParty?.code, !code.isEmpty else { return }
        Task {
            if let st = try? await api.updatePartyQueue(code: code, action: "remove", qid: qid) {
                activeParty = st
            }
        }
    }

    func playNextFromPartyQueue() {
        guard let code = activeParty?.code, !code.isEmpty else { return }
        Task {
            do {
                let st = try await api.updatePartyQueue(code: code, action: "next")
                activeParty = st
                guard let it = st.item else { return }
                if st.mode == "aniliberty" {
                    if let src = try? await api.fetchSources(it, mode: "fast"), let ani = src.aniliberty {
                        playAniLiberty(it, src: ani, index: st.playback?.ani_index ?? 0, quality: st.playback?.ani_quality, resumeSec: st.position_sec ?? 0.0)
                    }
                } else if st.mode == "embed" || st.mode == "hls" {
                    resumeContinue(embedContinueEntry(it, episodeNum: st.episode_num, posSec: st.position_sec, playback: st.playback))
                } else if st.mode == "torrent", let h = st.playback?.hash, !h.isEmpty {
                    let f = TorrentFileEntry(id: st.playback?.file_id ?? 1, name: st.playback?.title ?? it.displayTitle, path: nil, size: 0, season: nil, episode: st.episode_num)
                    await startTorrentPlayback(item: it, hash: h, files: [f], file: f, seekSec: st.position_sec ?? 0.0)
                }
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func sendPartyChat(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let code = activeParty?.code, !code.isEmpty else { return }
        Task {
            if let st = try? await api.sendPartyChat(code: code, text: clean) {
                for m in st.chat ?? [] { seenPartyChatIds.insert(m.id) }
                activeParty = st
            }
        }
    }

    func clearPartyChatUnread() {
        partyChatUnreadCount = 0
    }

    func updateShikiRate(shikiId: String, status: String?, score: Int?) {
        Task {
            do {
                let res = try await api.updateShikiRate(shikiId: shikiId, status: status, score: score)
                detailShikiRate = res
                showToast("Shikimori обновлён")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func isFavorited(_ item: CatalogItem) -> Bool {
        favorites.contains { $0.stableUid == item.stableUid }
    }

    func toggleFavorite(_ item: CatalogItem) {
        Task {
            do {
                let res = try await api.toggleFavorite(item)
                if let list = res.items {
                    favorites = list
                } else {
                    favorites = (try? await api.fetchFavorites()) ?? favorites
                }
                if res.favorited == true {
                    SpotlightIndexer.shared.index(item: item, reason: "Избранное")
                    spotlightIndexedUids.insert(item.stableUid)
                } else {
                    let stillWatched = continueItems.contains { $0.item?.stableUid == item.stableUid }
                    if !stillWatched {
                        SpotlightIndexer.shared.remove(uid: item.stableUid)
                        spotlightIndexedUids.remove(item.stableUid)
                    }
                }
                showToast((res.favorited ?? false) ? "Добавлено в Избранное" : "Убрано из Избранного")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func sendToTv(_ item: CatalogItem, release: TorrentRelease? = nil) {
        Task {
            do {
                try await api.sendToTv(item: item, release: release)
                showToast("Добавлено в медиатеку ТВ (.strm)")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func quickPlayBestTorrent(_ item: CatalogItem, torrents: [TorrentRelease]) {
        guard !torrents.isEmpty else { return }
        let non3d = torrents.filter { !($0.is_3d ?? false) }
        let seeded = non3d.filter { ($0.seeders ?? 0) > 0 }
        let pool = seeded.isEmpty ? (non3d.isEmpty ? torrents : non3d) : seeded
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

    func selectTorrentStudio(_ item: CatalogItem, studio: String) {
        if detailSelectedStudioVoice.caseInsensitiveCompare(studio) == .orderedSame && detailPack != nil {
            detailSelectedStudioVoice = ""
            return
        }
        let stLower = studio.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let candidates = detailTorrents.filter { r in
            !(r.is_3d ?? false) && (r.voices ?? []).contains { v in
                let vl = v.lowercased()
                return vl.contains(stLower) || stLower.contains(vl)
            }
        }
        let best = candidates.max { a, b in
            func score(_ r: TorrentRelease) -> Double {
                var sc = min(180.0, log(Double(max(0, r.seeders ?? 0) + 1)) * 35.0)
                if r.is_ru == true { sc += 120.0 }
                let rq = (r.quality ?? "").lowercased()
                if rq.contains("1080") { sc += 200.0 }
                else if rq.contains("4k") || rq.contains("2160") { sc += 150.0 }
                else if rq.contains("720") { sc += 90.0 }
                return sc
            }
            return score(a) < score(b)
        }
        detailSelectedStudioVoice = studio
        if let rel = best {
            openTorrent(item, release: rel, autoPlayMulti: false)
        } else {
            showToast("Раздачи для студии \(studio) ещё не найдены")
        }
    }

    func openTorrent(_ item: CatalogItem, release: TorrentRelease, autoPlayMulti: Bool = false) {
        guard !openingTorrent else { return }
        activeTorrentMeta = release
        openingTorrent = true
        startingPlay = true
        let targetEp: Int? = (item.type == "movie") ? nil : (detailNextUnwatchedEp ?? ((watchedEpisodes[item.stableUid]?.max() ?? 0) > 0 ? (watchedEpisodes[item.stableUid]!.max()! + 1) : nil))
        Task {
            do {
                var pack = try await api.openTorrent(release: release, item: item, targetEpisode: targetEp)
                pack.files = pfSortTorrentFilesAscending(pack.files)
                openingTorrent = false
                detailPack = pack
                let recFile = (targetEp != nil)
                    ? pack.recommended_file_id.flatMap { rid in pack.files.first(where: { $0.id == rid }) }
                    : nil
                if pack.files.isEmpty {
                    startingPlay = false
                    showToast("Видеофайлы в раздаче не найдены")
                } else if (pack.files.count == 1 || autoPlayMulti), let picked = (recFile ?? pack.files.first) {
                    await startTorrentPlayback(item: item, hash: pack.hash, files: pack.files, file: picked, audioIdx: -1, seekSec: 0.0, quality: defaultTranscodeProfile, torrentMeta: release)
                } else {
                    startingPlay = false
                }
            } catch {
                openingTorrent = false
                startingPlay = false
                showToast(error.localizedDescription)
            }
        }
    }

    func probeTorrentRelease(_ item: CatalogItem, release: TorrentRelease) {
        guard probingTorrentId == nil else { return }
        probingTorrentId = release.id
        Task {
            defer { probingTorrentId = nil }
            do {
                let pr = try await api.probeTorrent(release: release, item: item)
                if let idx = detailTorrents.firstIndex(where: { $0.id == release.id }) {
                    var updated = detailTorrents[idx]
                    updated.audio_preview = pr.audio_preview
                    updated.subs_preview = pr.subs_preview
                    detailTorrents[idx] = updated
                }
            } catch {
                showToast("Не удалось прочитать дорожки MKV")
            }
        }
    }

    func downloadTorrentRelease(_ item: CatalogItem, release: TorrentRelease) {
        guard !openingTorrent else { return }
        activeTorrentMeta = release
        openingTorrent = true
        Task {
            do {
                let pack = try await api.openTorrent(release: release, item: item)
                openingTorrent = false
                detailPack = pack
                if pack.files.count == 1, let first = pack.files.first {
                    downloadTorrentFile(item, hash: pack.hash, file: first, extraSubtitle: release.quality ?? "")
                } else if pack.files.isEmpty {
                    showToast("Видеофайлы в раздаче не найдены")
                } else {
                    showToast("Выберите серии для скачивания в списке файлов выше")
                }
            } catch {
                openingTorrent = false
                showToast(error.localizedDescription)
            }
        }
    }

    func downloadTorrentFile(_ item: CatalogItem, hash: String, file: TorrentFileEntry, extraSubtitle: String = "") {
        let dlId = "tor:\(hash):\(file.id)"
        let subLbl = !extraSubtitle.isEmpty ? extraSubtitle : (file.episode != nil ? "Серия \(file.episode!)" : file.name)
        let added = offline.enqueue(
            id: dlId,
            groupKey: item.stableUid,
            uid: item.stableUid,
            title: item.displayTitle,
            subtitle: subLbl,
            type: item.type ?? "movie",
            episodeNum: file.episode ?? 0,
            mode: "torrent",
            hash: hash,
            fileId: file.id,
            posterUrl: item.nonEmptyPoster ?? ""
        )
        showToast(added ? "Добавлено в Загрузки" : "Уже скачано или в очереди")
    }

    func downloadLocalItem(_ item: CatalogItem, playId: String, subtitle: String = "", episodeNum: Int = 0) {
        let dlId = "loc:\(playId)"
        let added = offline.enqueue(
            id: dlId,
            groupKey: item.stableUid,
            uid: item.stableUid,
            title: item.displayTitle,
            subtitle: subtitle,
            type: item.type ?? "movie",
            episodeNum: episodeNum,
            mode: "local",
            itemId: playId,
            posterUrl: item.nonEmptyPoster ?? ""
        )
        showToast(added ? "Добавлено в Загрузки" : "Уже скачано или в очереди")
    }

    func downloadEmbedEpisode(_ item: CatalogItem, studio: String, ep: EmbedEpisodeInfo, index: Int, rx9070_4k: Bool = false) {
        let isMovie = (item.type == "movie")
        let ord = isMovie ? 0 : (ep.ordinal ?? (index + 1))
        let isAni = detectIsAnime(item, studio: studio)
        let q = rx9070_4k ? store.onlineGpuQuality(isAnime: isAni) : ""
        let dlId = "emb:\(item.stableUid):\(ep.id):\(studio):\(rx9070_4k ? "gpu4k" : "raw")"
        let baseSub = isMovie ? (studio.isEmpty ? item.typeDisplay : studio) : "Серия \(ord) · \(studio)"
        let subLbl = baseSub + (rx9070_4k ? " · 4K" : "")
        showToast("Поиск потока для загрузки…")
        Task {
            do {
                let resolved = try await resolveEmbedCached(embedUrl: ep.embed_url ?? "", epId: ep.id, team: studio)
                let direct = (resolved.url?.isEmpty == false ? resolved.url! : nil)
                    ?? resolved.streams?["1080p"]
                    ?? resolved.streams?["720p"]
                    ?? resolved.streams?.values.first
                    ?? ""
                guard resolved.ok == true, (resolved.stream_type == "hls" || resolved.stream_type == "raw"), !direct.isEmpty else {
                    showToast("Поток \(studio) не поддерживается для офлайн-скачивания")
                    return
                }
                let added = offline.enqueue(
                    id: dlId,
                    groupKey: item.stableUid,
                    uid: item.stableUid,
                    title: item.displayTitle,
                    subtitle: subLbl,
                    type: item.type ?? "movie",
                    episodeNum: ord,
                    mode: "hls",
                    url: direct,
                    posterUrl: item.nonEmptyPoster ?? "",
                    quality: q,
                    rx9070_4k: rx9070_4k,
                    isAnime: isAni
                )
                showToast(added ? (rx9070_4k ? "PanderVision 4K HEVC скачивание запущено" : "Добавлено в Загрузки") : "Уже скачано или в очереди")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func downloadEmbedBatch(_ item: CatalogItem, studio: String, episodes: [EmbedEpisodeInfo], maxCount: Int = 0, rx9070_4k: Bool = false) {
        guard !episodes.isEmpty else { return }
        let isMovie = (item.type == "movie")
        let unwatched = isMovie ? episodes : episodes.filter { !isEpisodeWatched(item, epNum: $0.ordinal ?? 0) }
        let chosen = maxCount > 0 ? Array((unwatched.isEmpty ? episodes : unwatched).prefix(maxCount)) : episodes
        let isAni = detectIsAnime(item, studio: studio)
        let q = rx9070_4k ? store.onlineGpuQuality(isAnime: isAni) : ""
        showToast(isMovie ? "Очередь загрузки…" : "Очередь загрузки: \(chosen.count) сер.")
        Task {
            var count = 0
            for (i, ep) in chosen.enumerated() {
                if let resolved = try? await resolveEmbedCached(embedUrl: ep.embed_url ?? "", epId: ep.id, team: studio) {
                    let direct = (resolved.url?.isEmpty == false ? resolved.url! : nil)
                        ?? resolved.streams?["1080p"]
                        ?? resolved.streams?["720p"]
                        ?? resolved.streams?.values.first
                        ?? ""
                    if resolved.ok == true, (resolved.stream_type == "hls" || resolved.stream_type == "raw"), !direct.isEmpty {
                        let ord = isMovie ? 0 : (ep.ordinal ?? (i + 1))
                        let dlId = "emb:\(item.stableUid):\(ep.id):\(studio):\(rx9070_4k ? "gpu4k" : "raw")"
                        let baseSub = isMovie ? (studio.isEmpty ? item.typeDisplay : studio) : "Серия \(ord) · \(studio)"
                        let subLbl = baseSub + (rx9070_4k ? " · 4K" : "")
                        if offline.enqueue(
                            id: dlId, groupKey: item.stableUid, uid: item.stableUid,
                            title: item.displayTitle, subtitle: subLbl, type: item.type ?? "movie",
                            episodeNum: ord, mode: "hls", url: direct, posterUrl: item.nonEmptyPoster ?? "",
                            quality: q, rx9070_4k: rx9070_4k, isAnime: isAni
                        ) { count += 1 }
                    }
                }
            }
            if count > 0 { showToast(isMovie ? "Поставлено в загрузку" : "Поставлено в загрузку: \(count) сер.") }
        }
    }

    func prewarmNextEpisode(for launch: PlayerLaunch) {
        Task {
            if (launch.mode == "hls" || launch.mode == "embed"), launch.embedIndex + 1 < launch.embedEpisodes.count {
                let nxt = launch.embedEpisodes[launch.embedIndex + 1]
                await api.prewarmEmbed(embedUrl: nxt.embed_url ?? "", epId: nxt.id, team: launch.embedStudio)
                _ = try? await resolveEmbedCached(embedUrl: nxt.embed_url ?? "", epId: nxt.id, team: launch.embedStudio)
            } else if launch.mode == "torrent", let fid = launch.torrentFileId,
                      let idx = launch.torrentFiles.firstIndex(where: { $0.id == fid }),
                      idx + 1 < launch.torrentFiles.count {
                await api.prewarmTorrent(hash: launch.torrentHash, fileId: launch.torrentFiles[idx + 1].id)
            }
        }
    }

    func playLocalItem(
        _ parentItem: CatalogItem,
        playId: String,
        subtitle: String,
        episodeNum: Int?,
        allEpisodes: [JellyfinItem] = [],
        epIndex: Int = 0,
        audioIdx: Int? = nil,
        resumeSec: Double = 0.0
    ) {
        stopActiveTranscodeIfNeeded()
        let effResume = consumeDeepLinkStartSec(for: parentItem, fallback: resumeSec)
        let isMovie = (parentItem.type == "movie")
        let safeSub = (isMovie && subtitle.lowercased().hasPrefix("серия")) ? parentItem.typeDisplay : subtitle
        startingPlay = true
        Task {
            do {
                let info = try await api.fetchLocalPlaybackInfo(itemId: playId)
                startingPlay = false
                guard let src = info.MediaSources?.first, let srcId = src.Id else {
                    showToast("Источник воспроизведения не найден")
                    return
                }
                let audioStreams = (src.MediaStreams ?? []).filter { $0.`Type` == "Audio" }
                let savedAudio = store.titleAudioPref(parentItem.stableUid)
                let effAudio = audioIdx ?? savedAudio.flatMap { sa in audioStreams.contains(where: { $0.Index == sa }) ? sa : nil }
                let dur = Double(src.RunTimeTicks ?? 0) / 10_000_000.0
                let url = api.buildLocalStreamUrl(
                    itemId: playId,
                    mediaSourceId: srcId,
                    audioIndex: effAudio,
                    supportsDirectStream: src.SupportsDirectStream ?? true,
                    transcodingUrl: src.TranscodingUrl
                )
                playerLaunch = PlayerLaunch(
                    item: parentItem,
                    mode: "local",
                    streamUrl: url,
                    title: parentItem.displayTitle,
                    subtitle: safeSub,
                    episodeNum: isMovie ? nil : episodeNum,
                    durationSec: dur,
                    resumePosSec: effResume,
                    seekOffsetSec: 0.0,
                    sessionId: "",
                    audioIndex: 0,
                    subIndex: -1,
                    audioTracks: [],
                    subtitleTracks: [],
                    aniliberty: nil,
                    aniIndex: 0,
                    aniQuality: "1080p",
                    torrentHash: "",
                    torrentFiles: [],
                    torrentFileId: nil,
                    torrentFileName: "",
                    torrentMeta: nil,
                    transcodeQuality: "auto",
                    localPlayId: playId,
                    localMediaSourceId: srcId,
                    localAudioStreamIndex: effAudio ?? audioStreams.first?.Index,
                    localAudioStreams: audioStreams,
                    localEpisodes: allEpisodes,
                    localEpIndex: epIndex,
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
    }

    func selectEmbedStudio(_ studio: String) {
        if detailSelectedEmbedStudio.caseInsensitiveCompare(studio) == .orderedSame {
            detailSelectedEmbedStudio = ""
        } else {
            detailSelectedEmbedStudio = studio
            detailSelectedStudioVoice = ""
            if let it = activeDetailItem {
                saveTitleSourceSelection(it, mode: "embed", studio: studio)
            }
        }
    }

    func playEmbedEpisode(
        _ item: CatalogItem,
        studio: String,
        index: Int,
        episodesOverride: [EmbedEpisodeInfo]? = nil,
        resumeSec: Double = 0.0,
        failedStudios: Set<String> = []
    ) {
        stopActiveTranscodeIfNeeded()
        let effResume = consumeDeepLinkStartSec(for: item, fallback: resumeSec)
        let isMovie = (item.type == "movie")
        let pack = detailEmbedPack ?? playerLaunch?.embedPackSnapshot
        let eps = episodesOverride
            ?? pack?.studio_episodes?[studio]
            ?? pack?.episodes
            ?? []
        guard index >= 0 && index < eps.count else { return }
        let ep = eps[index]
        let epNum: Int? = isMovie ? nil : (ep.ordinal ?? (index + 1))
        let baseSub = isMovie ? (studio.isEmpty ? item.typeDisplay : studio) : "Серия \(epNum ?? 1) · \(studio)"
        startingPlay = true
        Task {
            do {
                let resolved = try await resolveEmbedCached(embedUrl: ep.embed_url ?? "", epId: ep.id, team: studio)
                if resolved.ok == true && (resolved.stream_type == "hls" || resolved.stream_type == "raw") &&
                    (!(resolved.url ?? "").isEmpty || !(resolved.streams ?? [:]).isEmpty) {
                    startingPlay = false
                    launchResolvedEmbedStream(item: item, studio: studio, epIndex: index, episodes: eps, resolved: resolved, pack: pack, resumeSec: effResume)
                    return
                }
                if let directUrl = ep.embed_url, !directUrl.isEmpty {
                    startingPlay = false
                    let launch = PlayerLaunch(
                        item: item,
                        mode: "embed",
                        streamUrl: directUrl,
                        title: item.displayTitle,
                        subtitle: baseSub,
                        episodeNum: epNum,
                        durationSec: resolved.duration ?? 0.0,
                        resumePosSec: effResume,
                        seekOffsetSec: 0.0,
                        sessionId: "",
                        audioIndex: 0,
                        subIndex: -1,
                        audioTracks: [],
                        subtitleTracks: [],
                        aniliberty: nil,
                        aniIndex: 0,
                        aniQuality: "1080p",
                        torrentHash: "",
                        torrentFiles: [],
                        torrentFileId: nil,
                        torrentFileName: "",
                        torrentMeta: nil,
                        transcodeQuality: "auto",
                        localPlayId: "",
                        localMediaSourceId: "",
                        localAudioStreamIndex: nil,
                        localAudioStreams: [],
                        localEpisodes: [],
                        localEpIndex: 0,
                        offlineId: "",
                        offlineSubPath: "",
                        offlineGroup: [],
                        offlineIndex: 0,
                        embedStudio: studio,
                        embedEpisodes: eps,
                        embedIndex: index,
                        embedPackSnapshot: pack,
                        isAnimeContent: detectIsAnime(item, studio: studio, provider: resolved.provider ?? "")
                    )
                    saveEmbedContinueProgress(launch: launch, posSec: effResume, durSec: resolved.duration ?? 0.0)
                    activePlaybackPosSec = effResume
                    playerLaunch = launch
                    return
                }
                let res = try await api.fetchEmbedEpisode(epId: ep.id, team: studio)
                startingPlay = false
                let best = res.best ?? res.players?.first
                let eUrl = best?.embed_url ?? ""
                let direct = best?.direct_streams?.values.first ?? ""
                let stLabel = (best?.team?.isEmpty == false) ? (best?.team ?? studio) : studio
                let resolvedSub = isMovie ? (stLabel.isEmpty ? item.typeDisplay : stLabel) : "Серия \(epNum ?? 1) · \(stLabel)"
                if !eUrl.isEmpty {
                    if let res2 = try? await resolveEmbedCached(embedUrl: eUrl, epId: ep.id, team: stLabel),
                       res2.ok == true && (res2.stream_type == "hls" || res2.stream_type == "raw") &&
                       (!(res2.url ?? "").isEmpty || !(res2.streams ?? [:]).isEmpty) {
                        launchResolvedEmbedStream(item: item, studio: stLabel, epIndex: index, episodes: eps, resolved: res2, pack: pack, resumeSec: effResume)
                        return
                    }
                    let launch = PlayerLaunch(
                        item: item,
                        mode: "embed",
                        streamUrl: eUrl,
                        title: item.displayTitle,
                        subtitle: resolvedSub,
                        episodeNum: epNum,
                        durationSec: 0.0,
                        resumePosSec: effResume,
                        seekOffsetSec: 0.0,
                        sessionId: "",
                        audioIndex: 0,
                        subIndex: -1,
                        audioTracks: [],
                        subtitleTracks: [],
                        aniliberty: nil,
                        aniIndex: 0,
                        aniQuality: "1080p",
                        torrentHash: "",
                        torrentFiles: [],
                        torrentFileId: nil,
                        torrentFileName: "",
                        torrentMeta: nil,
                        transcodeQuality: "auto",
                        localPlayId: "",
                        localMediaSourceId: "",
                        localAudioStreamIndex: nil,
                        localAudioStreams: [],
                        localEpisodes: [],
                        localEpIndex: 0,
                        offlineId: "",
                        offlineSubPath: "",
                        offlineGroup: [],
                        offlineIndex: 0,
                        embedStudio: stLabel,
                        embedEpisodes: eps,
                        embedIndex: index,
                        embedPackSnapshot: pack,
                        isAnimeContent: detectIsAnime(item, studio: stLabel)
                    )
                    saveEmbedContinueProgress(launch: launch, posSec: effResume, durSec: 0.0)
                    activePlaybackPosSec = effResume
                    playerLaunch = launch
                } else if !direct.isEmpty {
                    let abs = api.resolveUrl(direct)
                    let isAni = detectIsAnime(item, studio: stLabel)
                    let gpuQ = store.onlineGpuQuality(isAnime: isAni)
                    let preloadGpu = shouldPreloadOnlineGpu(rawUrl: direct)
                    let launch = PlayerLaunch(
                        item: item,
                        mode: "hls",
                        streamUrl: preloadGpu ? "" : abs,
                        title: item.displayTitle,
                        subtitle: resolvedSub,
                        episodeNum: epNum,
                        durationSec: 0.0,
                        resumePosSec: effResume,
                        seekOffsetSec: 0.0,
                        sessionId: "",
                        audioIndex: 0,
                        subIndex: -1,
                        audioTracks: [],
                        subtitleTracks: [],
                        aniliberty: nil,
                        aniIndex: 0,
                        aniQuality: "720p",
                        torrentHash: "",
                        torrentFiles: [],
                        torrentFileId: nil,
                        torrentFileName: "",
                        torrentMeta: nil,
                        transcodeQuality: "auto",
                        localPlayId: "",
                        localMediaSourceId: "",
                        localAudioStreamIndex: nil,
                        localAudioStreams: [],
                        localEpisodes: [],
                        localEpIndex: 0,
                        offlineId: "",
                        offlineSubPath: "",
                        offlineGroup: [],
                        offlineIndex: 0,
                        embedStudio: stLabel,
                        embedEpisodes: eps,
                        embedIndex: index,
                        embedDirectUrl: direct,
                        embedPackSnapshot: pack,
                        isOnlineGpu: false,
                        isOnlineGpuWarming: preloadGpu,
                        gpuQuality: gpuQ,
                        isAnimeContent: isAni
                    )
                    saveEmbedContinueProgress(launch: launch, posSec: effResume, durSec: 0.0)
                    activePlaybackPosSec = effResume
                    playerLaunch = launch
                    if preloadGpu {
                        startOnlineGpuPreload(for: launch, targetQuality: gpuQ, resumeSec: effResume, audioIndex: 0)
                    }
                } else {
                    if attemptEmbedLoadFailover(item: item, failedStudio: studio, epNum: epNum, index: index, pack: pack, resumeSec: effResume, failedStudios: failedStudios) {
                        return
                    }
                    showToast(res.error ?? "Сторонний плеер для серии не найден")
                }
            } catch {
                startingPlay = false
                if attemptEmbedLoadFailover(item: item, failedStudio: studio, epNum: epNum, index: index, pack: pack, resumeSec: effResume, failedStudios: failedStudios) {
                    return
                }
                showToast("Не удалось открыть сторонний плеер")
            }
        }
    }

    private func attemptEmbedLoadFailover(
        item: CatalogItem,
        failedStudio: String,
        epNum: Int?,
        index: Int,
        pack: EmbedPlayerPack?,
        resumeSec: Double,
        failedStudios: Set<String>
    ) -> Bool {
        var tried = failedStudios
        tried.insert(failedStudio.lowercased())
        guard let studios = pack?.studios else { return false }
        for st in studios {
            let stName = (st.team?.isEmpty == false ? st.team! : nil) ?? st.player ?? ""
            guard !stName.isEmpty, !tried.contains(stName.lowercased()) else { continue }
            let nextEps = pack?.studio_episodes?[stName] ?? pack?.episodes ?? []
            guard !nextEps.isEmpty else { continue }
            tried.insert(stName.lowercased())
            let nextIdx = epNum.flatMap { n in nextEps.firstIndex(where: { $0.ordinal == n }) }
                ?? min(max(0, index), nextEps.count - 1)
            Task {
                await api.sendAnalyticsEvent(
                    event: "balancer_failover",
                    source: failedStudio.isEmpty ? "embed" : failedStudio,
                    uid: item.stableUid,
                    title: item.displayTitle
                )
            }
            showToast("Источник недоступен — переключение на \(stName)…")
            playEmbedEpisode(item, studio: stName, index: nextIdx, episodesOverride: nextEps, resumeSec: resumeSec, failedStudios: tried)
            return true
        }
        return false
    }

    private func resolvePreferredOnlineAudioIndex(item: CatalogItem, audioNames: [String]) -> Int {
        guard !audioNames.isEmpty else { return 0 }
        if let savedIdx = store.titleAudioPref(item.stableUid), savedIdx >= 0, savedIdx < audioNames.count {
            return savedIdx
        }
        let pref = defaultVoice.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !pref.isEmpty else { return 0 }
        if let exact = audioNames.firstIndex(where: { $0.lowercased().contains(pref) }) {
            return exact
        }
        let words = pref.split(whereSeparator: { $0 == " " || $0 == "," || $0 == ";" }).map(String.init).filter { $0.count >= 3 }
        for w in words {
            if let hit = audioNames.firstIndex(where: { $0.lowercased().contains(w) }) {
                return hit
            }
        }
        return 0
    }

    private func shouldPreloadOnlineGpu(rawUrl: String) -> Bool {
        guard rx9070AutoEnabled && !rawUrl.isEmpty else { return false }
        if Date().timeIntervalSince(lastGpuCheckAt) < 30.0 && !gpuOnline {
            return false
        }
        return true
    }

    private func launchResolvedEmbedStream(
        item: CatalogItem,
        studio: String,
        epIndex: Int,
        episodes: [EmbedEpisodeInfo],
        resolved: EmbedStreamResolveResponse,
        pack: EmbedPlayerPack?,
        resumeSec: Double
    ) {
        let prevSid = playerLaunch?.sessionId ?? ""
        if !prevSid.isEmpty {
            stopActiveTranscodeIfNeeded(sessionId: prevSid)
        } else {
            onlineGpuTask?.cancel()
            onlineGpuTask = nil
            onlineGpuUpgrading = false
            torrentStartTask?.cancel()
            torrentStartTask = nil
            torrentStartGeneration &+= 1
        }
        let isMovie = (item.type == "movie")
        let ep = (epIndex >= 0 && epIndex < episodes.count) ? episodes[epIndex] : nil
        let epNum: Int? = isMovie ? nil : (ep?.ordinal ?? (epIndex + 1))
        let rawUrl = (resolved.url?.isEmpty == false ? resolved.url! : nil)
            ?? resolved.streams?["1080p"]
            ?? resolved.streams?["720p"]
            ?? resolved.streams?.values.first
            ?? ""
        let absUrl = api.resolveUrl(rawUrl)
        let isAni = detectIsAnime(item, studio: studio, provider: resolved.provider ?? "")
        let audioNames = resolved.audio_names ?? []
        let initAudIdx = resolvePreferredOnlineAudioIndex(item: item, audioNames: audioNames)
        let initSkips = resolved.skip_segments ?? []
        let audTracks = audioNames.enumerated().map { idx, nm in
            AudioTrackInfo(index: idx, audio_index: idx, codec: nil, language: nil, lang: nil, title: nm, label: nm, channels: 2)
        }
        let gpuQ = store.onlineGpuQuality(isAnime: isAni)
        let preloadGpu = shouldPreloadOnlineGpu(rawUrl: rawUrl)
        let subText = isMovie ? (studio.isEmpty ? item.typeDisplay : studio) : "Серия \(epNum ?? 1) · \(studio)"
        let launch = PlayerLaunch(
            item: item,
            mode: "hls",
            streamUrl: preloadGpu ? "" : absUrl,
            title: item.displayTitle,
            subtitle: subText,
            episodeNum: epNum,
            durationSec: resolved.duration ?? 0.0,
            resumePosSec: resumeSec,
            seekOffsetSec: 0.0,
            sessionId: "",
            audioIndex: initAudIdx,
            subIndex: -1,
            audioTracks: audTracks,
            subtitleTracks: resolved.subtitles ?? [],
            aniliberty: nil,
            aniIndex: 0,
            aniQuality: "1080p",
            torrentHash: "",
            torrentFiles: [],
            torrentFileId: nil,
            torrentFileName: "",
            torrentMeta: nil,
            transcodeQuality: "auto",
            localPlayId: "",
            localMediaSourceId: "",
            localAudioStreamIndex: nil,
            localAudioStreams: [],
            localEpisodes: [],
            localEpIndex: 0,
            offlineId: "",
            offlineSubPath: "",
            offlineGroup: [],
            offlineIndex: 0,
            embedStudio: studio,
            embedEpisodes: episodes,
            embedIndex: epIndex,
            embedDirectUrl: rawUrl,
            embedAudioNames: audioNames,
            embedExtSubtitles: resolved.subtitles ?? [],
            embedPackSnapshot: pack,
            isOnlineGpu: false,
            isOnlineGpuWarming: preloadGpu,
            gpuQuality: gpuQ,
            isAnimeContent: isAni,
            initialSkipSegments: initSkips
        )
        let epKey = "\(launch.item.stableUid)|\(launch.episodeNum ?? -1)"
        if !initSkips.isEmpty || playerSkipSegmentsKey != epKey {
            playerSkipSegments = initSkips
            playerSkipSegmentsKey = epKey
        }
        saveEmbedContinueProgress(launch: launch, posSec: resumeSec, durSec: resolved.duration ?? 0.0)
        activePlaybackPosSec = resumeSec
        playerLaunch = launch
        if (epIndex + 1) < episodes.count {
            let nxt = episodes[epIndex + 1]
            Task { _ = try? await resolveEmbedCached(embedUrl: nxt.embed_url ?? "", epId: nxt.id, team: studio) }
        }
        if preloadGpu {
            startOnlineGpuPreload(for: launch, targetQuality: gpuQ, resumeSec: resumeSec, audioIndex: initAudIdx)
        }
    }

    func startOnlineGpuPreload(
        for baseLaunch: PlayerLaunch,
        targetQuality: String,
        resumeSec: Double,
        audioIndex: Int
    ) {
        let rawDirect = baseLaunch.embedDirectUrl.isEmpty ? baseLaunch.streamUrl : baseLaunch.embedDirectUrl
        guard !rawDirect.isEmpty else {
            startFallbackRawStream(for: baseLaunch, toast: "PanderVision 4K недоступен — запущен обычный поток")
            return
        }
        onlineGpuTask?.cancel()
        onlineGpuTask = Task {
            defer { self.onlineGpuTask = nil }
            let needsCheck = !gpuOnline || Date().timeIntervalSince(lastGpuCheckAt) >= 15.0
            let online = needsCheck ? await refreshGpuStatus(force: true, timeout: 2.5) : true
            guard !Task.isCancelled, playerLaunch?.id == baseLaunch.id else {
                onlineGpuUpgrading = false
                return
            }
            if !online {
                onlineGpuUpgrading = false
                startFallbackRawStream(for: baseLaunch, toast: "PanderVision 4K недоступен — запущен обычный поток")
                return
            }
            onlineGpuUpgrading = true
            do {
                let st = try await api.startOnlineGpuStream(
                    streamUrl: rawDirect,
                    transcodeQuality: targetQuality,
                    isAnime: baseLaunch.isAnimeContent,
                    audioIndex: audioIndex,
                    seekSec: resumeSec,
                    duration: baseLaunch.durationSec,
                    nightMode: baseLaunch.nightMode,
                    fps60: rx9070Fps60,
                    videoCodec: "hevc",
                    subtitleTracks: baseLaunch.subtitleTracks
                )
                onlineGpuUpgrading = false
                guard !Task.isCancelled,
                      var cur = playerLaunch,
                      cur.id == baseLaunch.id else {
                    if let sid = st.session_id, !sid.isEmpty {
                        Task { await api.stopStreams(sessionId: sid) }
                    }
                    return
                }
                let sOff = st.seek_offset ?? resumeSec
                cur.streamUrl = api.resolveUrl(st.url)
                cur.sessionId = st.session_id ?? ""
                cur.seekOffsetSec = sOff
                cur.resumePosSec = sOff
                cur.durationSec = cur.durationSec > 30.0 ? cur.durationSec : max(cur.durationSec, st.duration ?? 0.0)
                cur.audioIndex = audioIndex
                if let retSubs = st.subtitle_tracks, !retSubs.isEmpty {
                    cur.subtitleTracks = retSubs
                }
                cur.id = UUID()
                cur.isOnlineGpu = true
                cur.isOnlineGpuWarming = false
                cur.gpuQuality = (st.transcode_quality?.isEmpty == false ? st.transcode_quality! : targetQuality)
                store.setOnlineGpuQuality(isAnime: baseLaunch.isAnimeContent, cur.gpuQuality)
                playerLaunch = cur
                showToast("PanderVision 4K HEVC активен (\(pfHumanizeQuality(cur.gpuQuality)))")
            } catch {
                onlineGpuUpgrading = false
                if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                    return
                }
                guard playerLaunch?.id == baseLaunch.id else { return }
                startFallbackRawStream(for: baseLaunch, toast: "PanderVision 4K недоступен — запущен обычный поток")
            }
        }
    }

    private func startFallbackRawStream(for baseLaunch: PlayerLaunch, toast: String?) {
        guard var cur = playerLaunch, cur.id == baseLaunch.id else { return }
        let rawFallback = !cur.embedDirectUrl.isEmpty ? cur.embedDirectUrl : cur.streamUrl
        let resolvedFallback = api.resolveUrl(rawFallback)
        guard !resolvedFallback.isEmpty else {
            showToast("Не удалось открыть видеопоток")
            return
        }
        cur.streamUrl = resolvedFallback
        cur.sessionId = ""
        cur.seekOffsetSec = 0.0
        cur.isOnlineGpu = false
        cur.isOnlineGpuWarming = false
        cur.id = UUID()
        playerLaunch = cur
        if let msg = toast, !msg.isEmpty {
            showToast(msg)
        }
    }

    func cancelOnlineGpuWarmupAndPlayRaw(for launch: PlayerLaunch) {
        guard launch.isOnlineGpuWarming, playerLaunch?.id == launch.id else { return }
        onlineGpuTask?.cancel()
        onlineGpuTask = nil
        onlineGpuUpgrading = false
        startFallbackRawStream(for: launch, toast: "Запущен обычный поток (без 4K)")
        Task { await api.stopStreams() }
    }

    func triggerOnlineGpuUpgrade(
        for baseLaunch: PlayerLaunch,
        targetQuality: String? = nil,
        resumeOverride: Double? = nil,
        audioOverride: Int? = nil,
        silentIfOffline: Bool = false
    ) {
        let rawDirect = baseLaunch.embedDirectUrl.isEmpty ? baseLaunch.streamUrl : baseLaunch.embedDirectUrl
        guard !rawDirect.isEmpty else { return }
        let qual = (targetQuality?.isEmpty == false ? targetQuality! : baseLaunch.gpuQuality)
        let audIdx = audioOverride ?? baseLaunch.audioIndex
        let startSeek = resumeOverride ?? (activePlaybackPosSec > 2.0 ? activePlaybackPosSec : baseLaunch.resumePosSec)
        onlineGpuTask?.cancel()
        onlineGpuTask = Task {
            defer { self.onlineGpuTask = nil }
            let needsStatusCheck = !baseLaunch.isOnlineGpu && (!gpuOnline || Date().timeIntervalSince(lastGpuCheckAt) >= 60.0)
            let online = needsStatusCheck ? await refreshGpuStatus(force: !silentIfOffline, timeout: 2.5) : true
            guard !Task.isCancelled else {
                onlineGpuUpgrading = false
                return
            }
            if !online {
                onlineGpuUpgrading = false
                if !silentIfOffline { showToast("Сервер PanderVision 4K сейчас не в сети") }
                return
            }
            onlineGpuUpgrading = true
            do {
                let st = try await api.startOnlineGpuStream(
                    streamUrl: rawDirect,
                    transcodeQuality: qual,
                    isAnime: baseLaunch.isAnimeContent,
                    audioIndex: audIdx,
                    seekSec: startSeek,
                    duration: baseLaunch.durationSec,
                    nightMode: baseLaunch.nightMode,
                    fps60: rx9070Fps60,
                    videoCodec: "hevc",
                    subtitleTracks: baseLaunch.subtitleTracks
                )
                onlineGpuUpgrading = false
                guard !Task.isCancelled,
                      var cur = playerLaunch,
                      cur.item.stableUid == baseLaunch.item.stableUid,
                      cur.embedIndex == baseLaunch.embedIndex,
                      cur.aniIndex == baseLaunch.aniIndex else {
                    if let sid = st.session_id, !sid.isEmpty {
                        Task { await api.stopStreams(sessionId: sid) }
                    }
                    return
                }
                let explicitSeek = (resumeOverride != nil)
                let livePos = explicitSeek ? startSeek : max(startSeek, activePlaybackPosSec)
                let sOff = st.seek_offset ?? startSeek
                cur.streamUrl = api.resolveUrl(st.url)
                cur.sessionId = st.session_id ?? ""
                cur.seekOffsetSec = sOff
                cur.resumePosSec = explicitSeek ? sOff : max(sOff, livePos)
                cur.durationSec = cur.durationSec > 30.0 ? cur.durationSec : max(cur.durationSec, st.duration ?? 0.0)
                cur.audioIndex = audIdx
                if let retSubs = st.subtitle_tracks, !retSubs.isEmpty {
                    cur.subtitleTracks = retSubs
                }
                cur.id = UUID()
                cur.isOnlineGpu = true
                cur.isOnlineGpuWarming = false
                cur.gpuQuality = (st.transcode_quality?.isEmpty == false ? st.transcode_quality! : qual)
                store.setOnlineGpuQuality(isAnime: baseLaunch.isAnimeContent, cur.gpuQuality)
                playerLaunch = cur
                showToast("PanderVision 4K HEVC активен (\(pfHumanizeQuality(cur.gpuQuality)))")
            } catch {
                onlineGpuUpgrading = false
                if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                    return
                }
                if !silentIfOffline {
                    showToast(error.localizedDescription)
                }
            }
        }
    }

    func toggleOnlineGpu(for launch: PlayerLaunch, curPosSec: Double, targetQuality: String? = nil) {
        if launch.isOnlineGpu && targetQuality == nil {
            onlineGpuTask?.cancel()
            onlineGpuUpgrading = false
            rx9070AutoEnabled = false
            store.rx9070AutoEnabled = false
            var reverted = launch
            reverted.streamUrl = api.resolveUrl(launch.embedDirectUrl.isEmpty ? launch.streamUrl : launch.embedDirectUrl)
            reverted.sessionId = ""
            reverted.seekOffsetSec = 0.0
            reverted.resumePosSec = curPosSec
            reverted.id = UUID()
            reverted.isOnlineGpu = false
            playerLaunch = reverted
            Task { await api.stopStreams(sessionId: launch.sessionId) }
            showToast("Переключено на прямой поток + Metal AI")
            return
        }
        rx9070AutoEnabled = true
        store.rx9070AutoEnabled = true
        triggerOnlineGpuUpgrade(for: launch, targetQuality: targetQuality, resumeOverride: curPosSec, silentIfOffline: false)
    }

    func fallbackFromOnlineGpu(for launch: PlayerLaunch, curPosSec: Double) {
        guard launch.isOnlineGpu, playerLaunch?.id == launch.id else { return }
        onlineGpuTask?.cancel()
        onlineGpuUpgrading = false
        let rawFallback = !launch.embedDirectUrl.isEmpty ? launch.embedDirectUrl : launch.streamUrl
        let resolvedFallback = api.resolveUrl(rawFallback)
        guard !resolvedFallback.isEmpty, resolvedFallback != launch.streamUrl else { return }
        var reverted = launch
        reverted.streamUrl = resolvedFallback
        reverted.sessionId = ""
        reverted.seekOffsetSec = 0.0
        reverted.resumePosSec = max(launch.resumePosSec, curPosSec)
        reverted.id = UUID()
        reverted.isOnlineGpu = false
        playerLaunch = reverted
        Task { await api.stopStreams(sessionId: launch.sessionId) }
        showToast("Домашний ПК недоступен — переключено на прямой поток")
    }

    func autoEcoDisableOnlineGpu(for launch: PlayerLaunch, curPosSec: Double, dropPct: Double) {
        guard launch.isOnlineGpu, playerLaunch?.id == launch.id else { return }
        onlineGpuTask?.cancel()
        onlineGpuUpgrading = false
        rx9070AutoEnabled = false
        store.rx9070AutoEnabled = false
        let rawFallback = !launch.embedDirectUrl.isEmpty ? launch.embedDirectUrl : launch.streamUrl
        let resolvedFallback = api.resolveUrl(rawFallback)
        if !resolvedFallback.isEmpty && resolvedFallback != launch.streamUrl {
            var reverted = launch
            reverted.streamUrl = resolvedFallback
            reverted.sessionId = ""
            reverted.seekOffsetSec = 0.0
            reverted.resumePosSec = max(launch.resumePosSec, curPosSec)
            reverted.id = UUID()
            reverted.isOnlineGpu = false
            playerLaunch = reverted
            Task { await api.stopStreams(sessionId: launch.sessionId) }
        }
        showToast("Авто-Эко: 4K GPU отключён (пропуск кадров \(Int(dropPct.rounded()))%)")
    }

    func switchOnlineAudioTrack(for launch: PlayerLaunch, audioIdx: Int, curPosSec: Double) {
        let trackName = launch.audioTracks.first(where: { $0.resolvedIndex == audioIdx })?.title
            ?? (audioIdx < launch.embedAudioNames.count ? launch.embedAudioNames[audioIdx] : "")
        if launch.isOnlineGpu {
            triggerOnlineGpuUpgrade(for: launch, targetQuality: launch.gpuQuality, resumeOverride: curPosSec, audioOverride: audioIdx, silentIfOffline: false)
        } else {
            var updated = launch
            updated.id = UUID()
            updated.audioIndex = audioIdx
            updated.resumePosSec = curPosSec
            playerLaunch = updated
        }
        if !trackName.isEmpty { showToast("Озвучка: \(trackName)") }
    }

    func saveEmbedContinueProgress(launch: PlayerLaunch, posSec: Double, durSec: Double) {
        guard launch.mode == "embed" || (launch.mode == "hls" && !launch.embedStudio.isEmpty) else { return }
        let existing = continueItems.first(where: { $0.uid == launch.item.stableUid })
        let effDur = durSec > 0.0 ? durSec : (launch.durationSec > 0.0 ? launch.durationSec : (existing?.duration ?? 0.0))
        if posSec <= 0.0 && effDur <= 0.0 { return }
        let isMovie = (launch.item.type == "movie")
        let safeSub = (isMovie && launch.subtitle.lowercased().hasPrefix("серия"))
            ? (launch.embedStudio.isEmpty ? launch.item.typeDisplay : launch.embedStudio)
            : launch.subtitle
        let epId = (launch.embedIndex >= 0 && launch.embedIndex < launch.embedEpisodes.count) ? launch.embedEpisodes[launch.embedIndex].id : nil
        Task {
            await api.saveContinueWatching(
                item: launch.item,
                mode: "embed",
                subtitle: safeSub,
                episodeNum: isMovie ? nil : launch.episodeNum,
                position: max(0.0, posSec),
                duration: max(0.0, effDur),
                embedEpId: epId,
                embedStudio: launch.embedStudio,
                embedIndex: launch.embedIndex,
                embedUrl: launch.embedDirectUrl.isEmpty ? launch.streamUrl : launch.embedDirectUrl
            )
            if let cw = try? await api.fetchContinueWatching() {
                continueItems = cw
            }
        }
    }

    func playAniLiberty(_ item: CatalogItem, src: AniLibertySource, index: Int, quality: String? = nil, resumeSec: Double = 0.0, bypassGpuPreload: Bool = false) {
        guard index >= 0 && index < src.episodes.count else { return }
        let prevSid = playerLaunch?.sessionId ?? ""
        if !prevSid.isEmpty {
            stopActiveTranscodeIfNeeded(sessionId: prevSid)
        } else {
            onlineGpuTask?.cancel()
            onlineGpuTask = nil
            onlineGpuUpgrading = false
            torrentStartTask?.cancel()
            torrentStartTask = nil
            torrentStartGeneration &+= 1
        }
        let effResume = consumeDeepLinkStartSec(for: item, fallback: resumeSec)
        let ep = src.episodes[index]
        let q = quality ?? aniQuality
        let url = ep.streams[q] ?? ep.streams["1080p"] ?? ep.streams["720p"] ?? ep.streams.values.first ?? ""
        guard !url.isEmpty else {
            showToast("Поток серии не найден")
            return
        }
        let activeQ = ep.streams.first(where: { $0.value == url })?.key ?? q
        let epTitle = (ep.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let isMovie = (item.type == "movie")
        let subText = isMovie ? (epTitle.isEmpty ? item.typeDisplay : epTitle) : ("Серия \(ep.ordinal)" + (epTitle.isEmpty || epTitle.lowercased().contains("серия") ? "" : " · \(epTitle)"))
        let gpuQ = store.onlineGpuQuality(isAnime: true)
        let preloadGpu = !bypassGpuPreload && shouldPreloadOnlineGpu(rawUrl: url)
        let launch = PlayerLaunch(
            item: item,
            mode: "aniliberty",
            streamUrl: preloadGpu ? "" : url,
            title: item.displayTitle,
            subtitle: subText,
            episodeNum: isMovie ? nil : ep.ordinal,
            durationSec: 0.0,
            resumePosSec: effResume,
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
            torrentFileName: "",
            torrentMeta: nil,
            transcodeQuality: "auto",
            localPlayId: "",
            localMediaSourceId: "",
            localAudioStreamIndex: nil,
            localAudioStreams: [],
            localEpisodes: [],
            localEpIndex: 0,
            offlineId: "",
            offlineSubPath: "",
            offlineGroup: [],
            offlineIndex: 0,
            embedDirectUrl: url,
            embedPackSnapshot: detailEmbedPack ?? playerLaunch?.embedPackSnapshot,
            isOnlineGpu: false,
            isOnlineGpuWarming: preloadGpu,
            gpuQuality: gpuQ,
            isAnimeContent: true
        )
        activePlaybackPosSec = effResume
        playerLaunch = launch
        if preloadGpu {
            startOnlineGpuPreload(for: launch, targetQuality: gpuQ, resumeSec: effResume, audioIndex: 0)
        }
    }

    func startTorrentPlayback(
        item: CatalogItem,
        hash: String,
        files: [TorrentFileEntry],
        file: TorrentFileEntry,
        audioIdx: Int = -1,
        seekSec: Double = 0.0,
        quality: String = "auto",
        torrentMeta: TorrentRelease? = nil,
        nightMode: Bool = false
    ) async {
        onlineGpuTask?.cancel()
        onlineGpuTask = nil
        onlineGpuUpgrading = false
        torrentStartTask?.cancel()
        torrentStartGeneration &+= 1
        let gen = torrentStartGeneration

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.torrentStartGeneration == gen {
                    self.torrentStartTask = nil
                }
            }
            let resolvedMeta = torrentMeta ?? self.activeTorrentMeta
            if torrentMeta != nil { self.activeTorrentMeta = torrentMeta }
            self.startingPlay = true
            let explicitStudio = self.detailSelectedStudioVoice.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedAudio: Int
            if audioIdx >= 0 {
                resolvedAudio = audioIdx
            } else if !explicitStudio.isEmpty {
                resolvedAudio = -1
            } else {
                resolvedAudio = self.store.titleAudioPref(item.stableUid) ?? -1
            }
            let effVoice = explicitStudio.isEmpty ? self.defaultVoice : explicitStudio
            let effOrigSub: Bool
            if !explicitStudio.isEmpty {
                let low = explicitStudio.lowercased()
                effOrigSub = low.contains("субтитр") || low.contains("оригинал")
            } else {
                effOrigSub = self.preferOrigSub
            }
            do {
                let isMovie = (item.type == "movie")
                let effSeek = self.consumeDeepLinkStartSec(for: item, fallback: seekSec)
                let st = try await self.api.startTorrentStream(
                    hash: hash,
                    fileId: file.id,
                    audioIndex: resolvedAudio,
                    seekSec: effSeek,
                    quality: quality,
                    preferVoice: effVoice,
                    preferOrigSub: effOrigSub,
                    nightMode: nightMode,
                    fps60: self.rx9070Fps60,
                    videoCodec: "hevc"
                )
                guard !Task.isCancelled, self.torrentStartGeneration == gen else { return }
                self.startingPlay = false
                let savedSub = self.store.titleSubPref(item.stableUid)
                var subIdx = savedSub ?? -1
                let sTracks = st.subtitle_tracks ?? []
                if savedSub == nil && effOrigSub && !sTracks.isEmpty {
                    let ruTrack = sTracks.first {
                        let s = ($0.displayLabel + " " + $0.resolvedLang).lowercased()
                        return s.contains("ru") || s.contains("рус")
                    }
                    subIdx = (ruTrack ?? sTracks[0]).resolvedIndex
                }
                if subIdx >= 0 && !sTracks.contains(where: { $0.resolvedIndex == subIdx }) {
                    subIdx = -1
                }
                self.playerLaunch = PlayerLaunch(
                    item: item,
                    mode: "torrent",
                    streamUrl: self.api.resolveUrl(st.url),
                    title: item.displayTitle,
                    subtitle: (!isMovie && file.episode != nil) ? "Серия \(file.episode!)" : file.name,
                    episodeNum: isMovie ? nil : file.episode,
                    durationSec: st.duration ?? 0.0,
                    resumePosSec: effSeek,
                    seekOffsetSec: st.seek_offset ?? effSeek,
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
                    torrentFileName: file.name,
                    torrentMeta: resolvedMeta,
                    transcodeQuality: st.transcode_quality ?? quality,
                    nightMode: nightMode,
                    localPlayId: "",
                    localMediaSourceId: "",
                    localAudioStreamIndex: nil,
                    localAudioStreams: [],
                    localEpisodes: [],
                    localEpIndex: 0,
                    offlineId: "",
                    offlineSubPath: "",
                    offlineGroup: [],
                    offlineIndex: 0
                )
            } catch {
                guard self.torrentStartGeneration == gen else { return }
                self.startingPlay = false
                if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                    return
                }
                self.showToast(error.localizedDescription)
            }
        }
        torrentStartTask = task
        await task.value
    }

    func playOffline(_ entry: OfflineDownloadItem, group: [OfflineDownloadItem]) {
        stopActiveTranscodeIfNeeded()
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
            torrentFileName: "",
            torrentMeta: nil,
            transcodeQuality: "auto",
            localPlayId: "",
            localMediaSourceId: "",
            localAudioStreamIndex: nil,
            localAudioStreams: [],
            localEpisodes: [],
            localEpIndex: 0,
            offlineId: entry.id,
            offlineSubPath: subPath,
            offlineGroup: sorted,
            offlineIndex: idx
        )
    }

    func resumeContinue(_ cw: ContinueWatchingEntry) {
        let it = cw.item ?? CatalogItem(uid: cw.uid, id: cw.uid, type: "movie", title: cw.resolvedTitle)
        let isMovie = (it.type == "movie")
        let cwDone = cw.isEpisodeFinished
        let posSec = cwDone ? 0.0 : max(0.0, cw.resolvedPos)
        let pb = cw.playback

        if cw.mode == "embed" || (cw.mode == "hls" && cw.resolvedTorrentHash.isEmpty) {
            startingPlay = true
            Task {
                if let src = try? await api.fetchSources(it, mode: "fast") {
                    let isAni = (pb?.ani_quality?.isEmpty == false) && (pb?.embed_studio ?? "").isEmpty && (pb?.embed_url ?? "").isEmpty && (pb?.embed_ep_id ?? 0) <= 0
                    if isAni, let ani = src.aniliberty, !ani.episodes.isEmpty {
                        startingPlay = false
                        let byEpNum = cw.episode_num.flatMap { epN in ani.episodes.firstIndex(where: { $0.ordinal == epN }) }
                        var idx = byEpNum ?? min(max(0, pb?.ani_index ?? 0), ani.episodes.count - 1)
                        if cwDone && !isMovie, idx + 1 < ani.episodes.count { idx += 1 }
                        playAniLiberty(it, src: ani, index: idx, quality: pb?.ani_quality, resumeSec: posSec)
                        return
                    }
                    if let pack = src.embed_players {
                        detailEmbedPack = pack
                        let studio = (pb?.embed_studio?.isEmpty == false ? pb?.embed_studio : nil) ?? pack.studios?.first?.team ?? "Kodik"
                        let eps = pack.studio_episodes?[studio] ?? pack.episodes ?? []
                        if !eps.isEmpty {
                            startingPlay = false
                            let byEpId = (pb?.embed_ep_id ?? 0) > 0 ? eps.firstIndex(where: { $0.id == pb?.embed_ep_id }) : nil
                            let byNum = cw.episode_num.flatMap { epN in eps.firstIndex(where: { $0.ordinal == epN }) }
                            var idx = byEpId ?? byNum ?? min(max(0, pb?.embed_index ?? 0), eps.count - 1)
                            if cwDone && !isMovie, idx + 1 < eps.count { idx += 1 }
                            playEmbedEpisode(it, studio: studio, index: idx, episodesOverride: eps, resumeSec: posSec)
                            return
                        }
                    }
                }
                if let eUrl = pb?.embed_url, !eUrl.isEmpty {
                    let studio = pb?.embed_studio ?? "Kodik"
                    let fallbackEps = [EmbedEpisodeInfo(id: pb?.embed_ep_id ?? 0, number: nil, ordinal: isMovie ? nil : (cw.episode_num ?? 1), name: nil, season: nil, embed_url: eUrl)]
                    if let resolved = try? await api.resolveEmbedStream(embedUrl: eUrl, epId: pb?.embed_ep_id ?? 0, team: studio),
                       resolved.ok == true && (resolved.stream_type == "hls" || resolved.stream_type == "raw") {
                        startingPlay = false
                        launchResolvedEmbedStream(item: it, studio: studio, epIndex: 0, episodes: fallbackEps, resolved: resolved, pack: detailEmbedPack, resumeSec: posSec)
                        return
                    }
                    startingPlay = false
                    let rawSub = (cw.subtitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let safeSub = isMovie
                        ? (rawSub.isEmpty || rawSub.lowercased().hasPrefix("серия") ? (studio.isEmpty ? it.typeDisplay : studio) : rawSub)
                        : (rawSub.isEmpty ? "Серия \(cw.episode_num ?? 1)" : rawSub)
                    playerLaunch = PlayerLaunch(
                        item: it,
                        mode: "embed",
                        streamUrl: eUrl,
                        title: it.displayTitle,
                        subtitle: safeSub,
                        episodeNum: isMovie ? nil : cw.episode_num,
                        durationSec: cw.duration ?? 0.0,
                        resumePosSec: posSec,
                        seekOffsetSec: 0.0,
                        sessionId: "",
                        audioIndex: 0,
                        subIndex: -1,
                        audioTracks: [],
                        subtitleTracks: [],
                        aniliberty: nil,
                        aniIndex: 0,
                        aniQuality: "1080p",
                        torrentHash: "",
                        torrentFiles: [],
                        torrentFileId: nil,
                        torrentFileName: "",
                        torrentMeta: nil,
                        transcodeQuality: "auto",
                        localPlayId: "",
                        localMediaSourceId: "",
                        localAudioStreamIndex: nil,
                        localAudioStreams: [],
                        localEpisodes: [],
                        localEpIndex: 0,
                        offlineId: "",
                        offlineSubPath: "",
                        offlineGroup: [],
                        offlineIndex: 0,
                        embedStudio: studio,
                        embedEpisodes: fallbackEps,
                        embedIndex: 0
                    )
                } else {
                    startingPlay = false
                    openDetail(it)
                }
            }
            return
        }

        if cw.mode == "aniliberty" {
            startingPlay = true
            Task {
                if let src = try? await api.fetchSources(it, mode: "fast"), let ani = src.aniliberty, !ani.episodes.isEmpty {
                    startingPlay = false
                    let byEpNum = cw.episode_num.flatMap { epN in ani.episodes.firstIndex(where: { $0.ordinal == epN }) }
                    var idx = byEpNum ?? min(max(0, pb?.ani_index ?? 0), ani.episodes.count - 1)
                    if cwDone && !isMovie, idx + 1 < ani.episodes.count { idx += 1 }
                    playAniLiberty(it, src: ani, index: idx, quality: pb?.ani_quality, resumeSec: posSec)
                } else {
                    startingPlay = false
                    showToast("AniLiberty поток не найден — выберите источник вручную")
                    openDetail(it)
                }
            }
            return
        }

        if cw.mode == "local" || !(it.local_id ?? "").isEmpty {
            let locId = it.local_id ?? ""
            guard !locId.isEmpty else {
                openDetail(it)
                return
            }
            startingPlay = true
            Task {
                if !isMovie, let rawEps = try? await api.fetchLocalEpisodes(seriesId: locId), !rawEps.isEmpty {
                    let eps = pfSortLocalEpisodesAscending(rawEps)
                    let savedSeason: Int? = {
                        guard let sub = cw.subtitle, !sub.isEmpty,
                              let r = sub.range(of: "(?:Сезон|Season|S)\\s*0*(\\d{1,3})", options: [.regularExpression, .caseInsensitive]) else {
                            return nil
                        }
                        let digits = String(sub[r]).filter(\.isNumber)
                        return Int(digits)
                    }()
                    var epIdx = cw.episode_num.flatMap { n in
                        if let s = savedSeason,
                           let exact = eps.firstIndex(where: {
                               pfExtractSeasonNumber(explicitSeason: $0.ParentIndexNumber, name: $0.Name) == s && $0.IndexNumber == n
                           }) {
                            return exact
                        }
                        return eps.firstIndex(where: { $0.IndexNumber == n })
                    } ?? 0
                    if cwDone && (epIdx + 1) < eps.count {
                        epIdx += 1
                    }
                    let target = eps[epIdx]
                    let targetSeason = pfExtractSeasonNumber(explicitSeason: target.ParentIndexNumber, name: target.Name)
                    let targetNum = target.IndexNumber ?? (epIdx + 1)
                    let defaultSub = "S\(targetSeason)E\(targetNum)" + ((target.Name?.isEmpty == false) ? " · \(target.Name!)" : "")
                    let epSub = (!cwDone && !(cw.subtitle ?? "").isEmpty) ? cw.subtitle! : defaultSub
                    playLocalItem(it, playId: target.id, subtitle: epSub, episodeNum: targetNum, allEpisodes: eps, epIndex: epIdx, resumeSec: posSec)
                } else {
                    let rawSub = (cw.subtitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let safeSub = (rawSub.isEmpty || rawSub.lowercased().hasPrefix("серия")) ? it.typeDisplay : rawSub
                    playLocalItem(it, playId: locId, subtitle: safeSub, episodeNum: nil, resumeSec: posSec)
                }
            }
            return
        }

        // Torrent mode: fast hash+fileId or cold magnet/dl fallback (advances next episode on cwDone and preserves full file list)
        let savedHash = cw.resolvedTorrentHash
        let savedFileId = cw.resolvedTorrentFileId
        let savedName = !(pb?.tor_file_name ?? "").isEmpty ? pb!.tor_file_name! : (cw.subtitle ?? it.displayTitle)
        let relMeta: TorrentRelease? = (!(pb?.tor_magnet ?? "").isEmpty || !(pb?.tor_dl_url ?? "").isEmpty || !savedHash.isEmpty)
            ? TorrentRelease(
                title: (pb?.tor_title ?? "").isEmpty ? it.displayTitle : pb!.tor_title!,
                magnet_url: pb?.tor_magnet,
                download_url: pb?.tor_dl_url,
                info_hash: savedHash
            )
            : nil

        startingPlay = true
        Task {
            // If episode finished on a multi-episode torrent, try opening the torrent pack first so we can advance to the next episode with full file list
            if cwDone && !isMovie, let meta = relMeta,
               (!(meta.magnet_url ?? "").isEmpty || !(meta.download_url ?? "").isEmpty),
               let pack = try? await api.openTorrent(release: meta, item: it), !pack.files.isEmpty {
                var targetIdx = savedFileId.flatMap { id in pack.files.firstIndex(where: { $0.id == id }) }
                    ?? pack.files.firstIndex(where: { $0.name == savedName })
                    ?? cw.episode_num.flatMap { epN in pack.files.firstIndex(where: { $0.episode == epN }) }
                    ?? 0
                if (targetIdx + 1) < pack.files.count {
                    targetIdx += 1
                }
                await startTorrentPlayback(item: it, hash: pack.hash, files: pack.files, file: pack.files[targetIdx], audioIdx: pb?.tor_audio_index ?? -1, seekSec: 0.0, torrentMeta: meta)
                return
            }

            if !savedHash.isEmpty, let fid = savedFileId {
                var knownFiles: [TorrentFileEntry] = []
                if detailPack?.hash == savedHash, let df = detailPack?.files, !df.isEmpty {
                    knownFiles = df
                } else if let meta = relMeta, (!(meta.magnet_url ?? "").isEmpty || !(meta.download_url ?? "").isEmpty),
                          let pack = try? await api.openTorrent(release: meta, item: it), !pack.files.isEmpty {
                    knownFiles = pack.files
                }
                if cwDone && !isMovie && !knownFiles.isEmpty {
                    var idx = knownFiles.firstIndex(where: { $0.id == fid })
                        ?? cw.episode_num.flatMap { epN in knownFiles.firstIndex(where: { $0.episode == epN }) }
                        ?? 0
                    if (idx + 1) < knownFiles.count { idx += 1 }
                    await startTorrentPlayback(item: it, hash: savedHash, files: knownFiles, file: knownFiles[idx], audioIdx: pb?.tor_audio_index ?? -1, seekSec: 0.0, torrentMeta: relMeta)
                    return
                }
                let quickFile = knownFiles.first(where: { $0.id == fid })
                    ?? TorrentFileEntry(id: fid, name: savedName, path: nil, size: 0, season: nil, episode: isMovie ? nil : cw.episode_num)
                if let st = try? await api.startTorrentStream(
                    hash: savedHash,
                    fileId: fid,
                    audioIndex: pb?.tor_audio_index ?? -1,
                    seekSec: posSec,
                    quality: "auto",
                    preferVoice: defaultVoice,
                    preferOrigSub: preferOrigSub,
                    fps60: rx9070Fps60,
                    videoCodec: "hevc"
                ) {
                    startingPlay = false
                    let rawSub = (cw.subtitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let safeSub = (isMovie && rawSub.lowercased().hasPrefix("серия"))
                        ? quickFile.name
                        : (rawSub.isEmpty ? quickFile.name : rawSub)
                    playerLaunch = PlayerLaunch(
                        item: it,
                        mode: "torrent",
                        streamUrl: api.resolveUrl(st.url),
                        title: it.displayTitle,
                        subtitle: safeSub,
                        episodeNum: isMovie ? nil : cw.episode_num,
                        durationSec: st.duration ?? 0.0,
                        resumePosSec: posSec,
                        seekOffsetSec: st.seek_offset ?? posSec,
                        sessionId: st.session_id ?? "",
                        audioIndex: st.audio_index ?? 0,
                        subIndex: st.subtitle_tracks?.first?.resolvedIndex ?? -1,
                        audioTracks: st.audio_tracks ?? [],
                        subtitleTracks: st.subtitle_tracks ?? [],
                        aniliberty: nil,
                        aniIndex: 0,
                        aniQuality: "1080p",
                        torrentHash: savedHash,
                        torrentFiles: knownFiles.isEmpty ? [quickFile] : knownFiles,
                        torrentFileId: fid,
                        torrentFileName: quickFile.name,
                        torrentMeta: relMeta,
                        transcodeQuality: st.transcode_quality ?? "auto",
                        localPlayId: "",
                        localMediaSourceId: "",
                        localAudioStreamIndex: nil,
                        localAudioStreams: [],
                        localEpisodes: [],
                        localEpIndex: 0,
                        offlineId: "",
                        offlineSubPath: "",
                        offlineGroup: [],
                        offlineIndex: 0
                    )
                    return
                }
            }

            if let meta = relMeta, (!(meta.magnet_url ?? "").isEmpty || !(meta.download_url ?? "").isEmpty),
               let pack = try? await api.openTorrent(release: meta, item: it), !pack.files.isEmpty {
                var targetIdx = savedFileId.flatMap { id in pack.files.firstIndex(where: { $0.id == id }) }
                    ?? pack.files.firstIndex(where: { $0.name == savedName })
                    ?? cw.episode_num.flatMap { epN in pack.files.firstIndex(where: { $0.episode == epN }) }
                    ?? 0
                if cwDone && !isMovie && (targetIdx + 1) < pack.files.count {
                    targetIdx += 1
                }
                await startTorrentPlayback(item: it, hash: pack.hash, files: pack.files, file: pack.files[targetIdx], audioIdx: pb?.tor_audio_index ?? -1, seekSec: posSec, torrentMeta: meta)
                return
            }

            startingPlay = false
            showToast("Выберите раздачу — сохранённый поток недоступен")
            openDetail(it)
        }
    }

    func saveProgress(_ launch: PlayerLaunch, pos: Double, dur: Double) {
        if launch.mode == "offline" {
            offline.updateResumePos(launch.offlineId, pos: pos, dur: dur)
            return
        }
        if launch.mode == "trailer" || launch.tvChannel != nil || (launch.item.uid ?? "").lowercased().hasPrefix("tv:") || launch.item.type == "tv" {
            return
        }
        let isMovie = (launch.item.type == "movie")
        let safeSub = (isMovie && launch.subtitle.lowercased().hasPrefix("серия"))
            ? (launch.embedStudio.isEmpty ? launch.item.typeDisplay : launch.embedStudio)
            : launch.subtitle
        let effEpNum: Int? = isMovie ? nil : launch.episodeNum
        let saveMode = (launch.mode == "hls") ? "embed" : launch.mode
        let epId = (launch.embedIndex >= 0 && launch.embedIndex < launch.embedEpisodes.count) ? launch.embedEpisodes[launch.embedIndex].id : nil
        let isAppActive = (UIApplication.shared.applicationState == .active)
        if !spotlightIndexedUids.contains(launch.item.stableUid) {
            spotlightIndexedUids.insert(launch.item.stableUid)
            SpotlightIndexer.shared.index(item: launch.item, reason: "Продолжить просмотр")
        }
        Task {
            await api.saveContinueWatching(
                item: launch.item,
                mode: saveMode,
                subtitle: safeSub,
                episodeNum: effEpNum,
                position: pos,
                duration: dur,
                torrentHash: launch.torrentHash,
                torrentFileId: launch.torrentFileId,
                torrentFileName: launch.torrentFileName,
                audioIndex: launch.audioIndex,
                torrentMeta: launch.torrentMeta,
                aniIndex: launch.aniIndex,
                aniQuality: launch.aniQuality,
                embedEpId: epId,
                embedStudio: launch.embedStudio,
                embedIndex: launch.embedIndex,
                embedUrl: launch.embedDirectUrl.isEmpty ? launch.streamUrl : launch.embedDirectUrl
            )
            guard isAppActive && UIApplication.shared.applicationState == .active else { return }
            let shikiId = launch.item.shikiIdText.isEmpty ? detailResolvedShikiId : launch.item.shikiIdText
            if launch.item.type == "anime", !shikiId.isEmpty, dur > 30, (pos / dur) >= 0.78 {
                let epNum = launch.episodeNum ?? 1
                let markKey = "\(shikiId):\(epNum)"
                if !shikiMarkedKeys.contains(markKey) {
                    shikiMarkedKeys.insert(markKey)
                    await api.markShikiEpisode(shikiId: shikiId, episode: epNum, title: launch.item.displayTitle)
                }
            }
            if !isMovie, let epNum = launch.episodeNum, dur > 30, (pos / dur) >= 0.80, !isEpisodeWatched(launch.item, epNum: epNum) {
                markEpisodeWatched(launch.item, epNum: epNum, watched: true)
            }
        }
    }

    func onPlaybackEnded(_ launch: PlayerLaunch) {
        if launch.tvChannel != nil || launch.mode == "trailer" || launch.item.type == "tv" {
            return
        }
        if UIApplication.shared.applicationState == .active, launch.item.type != "movie", let epNum = launch.episodeNum {
            markEpisodeWatched(launch.item, epNum: epNum, watched: true)
        }
        if smartAutoDeleteWatched && launch.mode == "offline" && !launch.offlineId.isEmpty {
            offline.delete(launch.offlineId)
            showToast("Умный офлайн: файл удалён после просмотра")
        }
        if smartAutoDownloadNext {
            _ = enqueueSmartNextEpisodeIfNeeded(for: launch, requireWifi: wifiOnlyDownloads, count: 2, silent: true)
        }
    }

    @discardableResult
    func enqueueSmartNextEpisodeIfNeeded(
        for launch: PlayerLaunch,
        requireWifi: Bool = true,
        count: Int = 1,
        silent: Bool = false
    ) -> Bool {
        guard launch.tvChannel == nil,
              launch.mode != "trailer",
              launch.item.type != "movie",
              launch.item.type != "tv" else {
            return false
        }
        if requireWifi && !offline.isWifiConnected {
            return false
        }
        let maxOffsets = max(1, min(2, count))
        var enqueuedAny = false

        if launch.mode == "aniliberty", let ani = launch.aniliberty {
            for offset in 1...maxOffsets {
                let nextIdx = launch.aniIndex + offset
                guard nextIdx < ani.episodes.count else { break }
                let ep = ani.episodes[nextIdx]
                let url = ep.streams[launch.aniQuality] ?? ep.streams.values.first ?? ""
                guard !url.isEmpty else { continue }
                let dlId = "ani:\(launch.item.stableUid):\(ep.ordinal):\(launch.aniQuality)"
                if offline.findCompleted(dlId) != nil || offline.isBusy(dlId) { continue }
                if offline.enqueue(
                    id: dlId,
                    groupKey: launch.item.stableUid,
                    uid: launch.item.stableUid,
                    title: launch.item.displayTitle,
                    subtitle: "Серия \(ep.ordinal)",
                    type: "anime",
                    episodeNum: ep.ordinal,
                    mode: "aniliberty",
                    url: url,
                    posterUrl: launch.item.nonEmptyPoster ?? "",
                    quality: launch.aniQuality
                ) {
                    enqueuedAny = true
                }
            }
        } else if launch.mode == "torrent", !launch.torrentHash.isEmpty, launch.torrentFiles.count > 1,
                  let curIdx = launch.torrentFiles.firstIndex(where: { $0.id == launch.torrentFileId }) {
            for offset in 1...maxOffsets {
                let idx = curIdx + offset
                guard idx < launch.torrentFiles.count else { break }
                let file = launch.torrentFiles[idx]
                let dlId = "tor:\(launch.torrentHash):\(file.id)"
                if offline.findCompleted(dlId) != nil || offline.isBusy(dlId) { continue }
                let subLbl = file.episode != nil ? "Серия \(file.episode!)" : file.name
                if offline.enqueue(
                    id: dlId,
                    groupKey: launch.item.stableUid,
                    uid: launch.item.stableUid,
                    title: launch.item.displayTitle,
                    subtitle: subLbl,
                    type: launch.item.type ?? "series",
                    episodeNum: file.episode ?? (idx + 1),
                    mode: "torrent",
                    hash: launch.torrentHash,
                    fileId: file.id,
                    posterUrl: launch.item.nonEmptyPoster ?? ""
                ) {
                    enqueuedAny = true
                }
            }
        } else if launch.mode == "local", launch.localEpisodes.count > 1 {
            for offset in 1...maxOffsets {
                let idx = launch.localEpIndex + offset
                guard idx < launch.localEpisodes.count else { break }
                let ep = launch.localEpisodes[idx]
                let dlId = "loc:\(ep.id)"
                if offline.findCompleted(dlId) != nil || offline.isBusy(dlId) { continue }
                let eNum = ep.IndexNumber ?? (idx + 1)
                if offline.enqueue(
                    id: dlId,
                    groupKey: launch.item.stableUid,
                    uid: launch.item.stableUid,
                    title: launch.item.displayTitle,
                    subtitle: "Серия \(eNum)",
                    type: launch.item.type ?? "series",
                    episodeNum: eNum,
                    mode: "local",
                    itemId: ep.id,
                    posterUrl: launch.item.nonEmptyPoster ?? ""
                ) {
                    enqueuedAny = true
                }
            }
        } else if (launch.mode == "hls" || launch.mode == "embed"),
                  launch.embedIndex >= 0,
                  (launch.embedIndex + 1) < launch.embedEpisodes.count {
            let nextIdx = launch.embedIndex + 1
            let ep = launch.embedEpisodes[nextIdx]
            let studio = launch.embedStudio
            let ord = ep.ordinal ?? (nextIdx + 1)
            let dlId = "emb:\(launch.item.stableUid):\(ep.id):\(studio):raw"
            if offline.findCompleted(dlId) == nil && !offline.isBusy(dlId) {
                let itemCopy = launch.item
                let isAni = detectIsAnime(itemCopy, studio: studio)
                let subLbl = "Серия \(ord)" + (studio.isEmpty ? "" : " · \(studio)")
                enqueuedAny = true
                Task { [weak self] in
                    guard let self else { return }
                    if requireWifi && !self.offline.isWifiConnected { return }
                    guard let resolved = try? await self.resolveEmbedCached(
                        embedUrl: ep.embed_url ?? "",
                        epId: ep.id,
                        team: studio
                    ) else { return }
                    let direct = (resolved.url?.isEmpty == false ? resolved.url! : nil)
                        ?? resolved.streams?["1080p"]
                        ?? resolved.streams?["720p"]
                        ?? resolved.streams?.values.first
                        ?? ""
                    guard resolved.ok == true,
                          (resolved.stream_type == "hls" || resolved.stream_type == "raw"),
                          !direct.isEmpty else { return }
                    _ = self.offline.enqueue(
                        id: dlId,
                        groupKey: itemCopy.stableUid,
                        uid: itemCopy.stableUid,
                        title: itemCopy.displayTitle,
                        subtitle: subLbl,
                        type: itemCopy.type ?? "series",
                        episodeNum: ord,
                        mode: "hls",
                        url: direct,
                        posterUrl: itemCopy.nonEmptyPoster ?? "",
                        quality: "",
                        rx9070_4k: false,
                        isAnime: isAni
                    )
                }
            }
        }

        if enqueuedAny && !silent {
            showToast("Умная загрузка (Wi-Fi): следующая серия добавлена в очередь")
        }
        return enqueuedAny
    }

    func closePlayer() {
        stopActiveTranscodeIfNeeded(force: playerLaunch?.mode == "torrent" || playerLaunch?.isOnlineGpu == true || playerLaunch?.isOnlineGpuWarming == true)
        playerLaunch = nil
        playerSkipSegments = []
        playerSkipSegmentsKey = ""
        activeParty = nil
        partyChatUnreadCount = 0
        seenPartyChatIds.removeAll()
        partyChatInitialized = false
        seenReactionIds.removeAll()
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

    func saveProfilePrefs(voice: String, quality: String, origSub: Bool, transcodeProfile: String = "auto") {
        defaultVoice = voice
        defaultQuality = quality
        preferOrigSub = origSub
        defaultTranscodeProfile = transcodeProfile.isEmpty ? "auto" : transcodeProfile
        store.defaultVoice = voice
        store.defaultQuality = quality
        store.preferOrigSub = origSub
        store.defaultTranscodeProfile = defaultTranscodeProfile
        Task {
            _ = try? await api.saveUserPrefs(voice: voice, quality: quality, origSub: origSub, transcodeProfile: defaultTranscodeProfile)
            showToast("Настройки профиля сохранены")
        }
    }

    func buildPartyPlayback(_ launch: PlayerLaunch) -> WatchPartyPlayback {
        let epId = (launch.embedIndex >= 0 && launch.embedIndex < launch.embedEpisodes.count) ? launch.embedEpisodes[launch.embedIndex].id : nil
        let eUrl = !launch.embedDirectUrl.isEmpty
            ? launch.embedDirectUrl
            : ((launch.embedIndex >= 0 && launch.embedIndex < launch.embedEpisodes.count) ? launch.embedEpisodes[launch.embedIndex].embed_url : nil)
        return WatchPartyPlayback(
            ani_index: launch.aniIndex,
            ani_quality: launch.aniQuality,
            hash: launch.torrentHash,
            file_id: launch.torrentFileId ?? 1,
            title: launch.title,
            embed_studio: launch.embedStudio.isEmpty ? nil : launch.embedStudio,
            embed_ep_id: epId,
            embed_index: launch.embedIndex,
            embed_url: eUrl
        )
    }

    func loadRemoteSessions() async {
        remoteSessionsLoading = true
        defer { remoteSessionsLoading = false }
        if let res = await api.fetchRemoteSessions() {
            remoteSessions = res.sessions ?? []
        }
    }

    func sendHandoff(_ launch: PlayerLaunch, posSec: Double, targetDevice: String? = nil) {
        Task {
            let pb = buildPartyPlayback(launch)
            let effMode = launch.mode == "hls" ? "embed" : launch.mode
            let activeVoice: String = {
                if !launch.embedStudio.isEmpty { return launch.embedStudio }
                if let aniName = launch.aniliberty?.name, !aniName.isEmpty { return aniName }
                if let tr = launch.audioTracks.first(where: { $0.resolvedIndex == launch.audioIndex }) {
                    return (tr.title?.isEmpty == false) ? tr.title! : tr.displayLabel
                }
                return ""
            }()
            let isPv4k = launch.isOnlineGpu || launch.transcodeQuality.lowercased() == "4k"
            do {
                try await api.sendHandoff(
                    item: launch.item,
                    mode: effMode,
                    episodeNum: launch.episodeNum,
                    posSec: posSec,
                    playback: pb,
                    voiceover: activeVoice,
                    panderVision4k: isPv4k,
                    targetDevice: targetDevice
                )
                let dest = (targetDevice ?? "").isEmpty ? "ТВ / браузер" : targetDevice!
                showToast("Передано на \(dest)")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    private func embedContinueEntry(_ item: CatalogItem, episodeNum: Int?, posSec: Double?, playback pb: WatchPartyPlayback?) -> ContinueWatchingEntry {
        ContinueWatchingEntry(
            uid: item.stableUid,
            item: item,
            title: item.displayTitle,
            subtitle: pb?.embed_studio,
            mode: "embed",
            episode_num: episodeNum,
            position_sec: posSec,
            position: posSec,
            duration: nil,
            playback: ContinuePlaybackData(
                embed_ep_id: pb?.embed_ep_id,
                embed_studio: pb?.embed_studio,
                embed_index: pb?.embed_index,
                embed_url: pb?.embed_url
            ),
            torrent_hash: nil,
            torrent_file_id: nil,
            updated_at: nil
        )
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
        } else if h.mode == "embed" || h.mode == "hls" {
            resumeContinue(embedContinueEntry(it, episodeNum: h.episode_num, posSec: h.position_sec, playback: h.playback))
        } else if h.mode == "torrent", let hash = h.playback?.hash, !hash.isEmpty {
            let f = TorrentFileEntry(id: h.playback?.file_id ?? 1, name: h.playback?.title ?? it.displayTitle, path: nil, size: 0, season: nil, episode: h.episode_num)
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
            let pb = buildPartyPlayback(launch)
            let effMode = launch.mode == "hls" ? "embed" : launch.mode
            if let st = try? await api.createParty(item: launch.item, mode: effMode, episodeNum: launch.episodeNum, posSec: posSec, paused: paused, playback: pb) {
                seenPartyChatIds = Set((st.chat ?? []).map { $0.id })
                partyChatInitialized = true
                partyChatUnreadCount = 0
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
                seenReactionIds = Set((st.reactions ?? []).map { $0.id })
                seenPartyChatIds = Set((st.chat ?? []).map { $0.id })
                partyChatInitialized = true
                partyChatUnreadCount = 0
                activeParty = st
                guard let it = st.item else { showToast("Подключено к \(clean)"); return }
                if st.mode == "aniliberty" {
                    if let src = try? await api.fetchSources(it, mode: "fast"), let ani = src.aniliberty {
                        playAniLiberty(it, src: ani, index: st.playback?.ani_index ?? 0, quality: st.playback?.ani_quality, resumeSec: st.position_sec ?? 0.0)
                    }
                } else if st.mode == "embed" || st.mode == "hls" {
                    resumeContinue(embedContinueEntry(it, episodeNum: st.episode_num, posSec: st.position_sec, playback: st.playback))
                } else if st.mode == "torrent", let h = st.playback?.hash, !h.isEmpty {
                    let f = TorrentFileEntry(id: st.playback?.file_id ?? 1, name: st.playback?.title ?? it.displayTitle, path: nil, size: 0, season: nil, episode: st.episode_num)
                    await startTorrentPlayback(item: it, hash: h, files: [f], file: f, seekSec: st.position_sec ?? 0.0)
                }
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func toggleHomeHideWatched() {
        homeCategoryHideWatched.toggle()
        switchHomeCategory(tab: homeCategoryTab, genre: homeCategoryGenre)
    }

    func updateHomeMood(_ mood: String) {
        homeCategoryMood = (homeCategoryMood == mood) ? "" : mood
        switchHomeCategory(tab: homeCategoryTab, genre: homeCategoryGenre)
    }

    func updateHomeCountry(_ country: String) {
        homeCategoryCountry = (homeCategoryCountry == country) ? "" : country
        switchHomeCategory(tab: homeCategoryTab, genre: homeCategoryGenre)
    }

    func loadSearchTrending() {
        guard searchTrendingItems.isEmpty && searchTrendingPeople.isEmpty else { return }
        Task {
            if let res = await api.fetchSearchTrending() {
                searchTrendingItems = res.items ?? []
                searchTrendingPeople = res.people ?? []
            }
        }
    }

    func setKidsPin(_ pin: String) {
        let clean = pin.filter(\.isNumber)
        kidsPin = clean
        store.kidsPin = clean
        showToast(clean.isEmpty ? "Родительский PIN удалён" : "Родительский PIN установлен")
    }

    func applyKidsSettings(mode: Bool, tier: String, newAge: Int) {
        kidsMode = mode
        kidsTier = tier
        ageLimit = newAge
        store.kidsMode = mode
        store.ageLimit = newAge
        flowItems = []
        vibeResults = []
        vibeMatchedThemes = []
        Task {
            if let _ = try? await api.saveUserPrefs(voice: defaultVoice, quality: defaultQuality, origSub: preferOrigSub, transcodeProfile: defaultTranscodeProfile, ageLimit: newAge, kidsMode: mode, kidsTier: tier) {
                await refreshHome()
                showToast(mode ? "Детский режим включён (до \(newAge > 0 ? newAge : 8)+)" : (newAge > 0 ? "Ограничение до \(newAge)+" : "Детский режим выключен"))
            }
        }
    }

    func isChannelKidsSafe(_ ch: LiveTvChannel) -> Bool {
        let hay = "\(ch.name) \(ch.group ?? "") \(ch.program_now?.title ?? "")".lowercased()
        let blocked = ["18+", "adult", "взрос", "xxx", "эротик", "ужас", "horror", "криминал", "боевик", "нст"]
        if blocked.contains(where: { hay.contains($0) }) { return false }
        let kidsHints = ["дет", "мульт", "карусель", "солнце", "дисней", "disney", "nick", "cartoon", "kids", "tiiji", "tiji", "gulli", "рыжий", "малыш", "сказк", "познав", "природ", "животн", "discovery", "national geographic", "наук"]
        return kidsHints.contains(where: { hay.contains($0) })
    }

    func loadFlow(type: String? = nil, force: Bool = false) async {
        let targetType = type ?? flowType
        let typeChanged = targetType != flowType
        flowType = targetType
        if flowLoading && !typeChanged { return }
        if !force && !typeChanged && !flowItems.isEmpty { return }
        flowLoading = true
        defer { flowLoading = false }
        do {
            let items = try await api.fetchFlowFeed(type: targetType, kids: kidsMode)
            flowItems = items
        } catch {
            showToast(error.localizedDescription)
        }
    }

    func runVibeSearch(query: String) async {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 2 else {
            vibeResults = []
            vibeMatchedThemes = []
            return
        }
        vibeLoading = true
        defer { vibeLoading = false }
        do {
            let res = try await api.searchByVibe(query: clean, kids: kidsMode)
            vibeMatchedThemes = res.matched_themes ?? []
            vibeResults = res.items ?? []
        } catch {
            showToast(error.localizedDescription)
        }
    }

    func loadDetailRecap(for item: CatalogItem, season: Int = 1, episode: Int = 2) {
        let targetUid = item.stableUid
        detailRecapLoading = true
        detailRecap = nil
        Task {
            defer { detailRecapLoading = false }
            do {
                let res = try await api.fetchRecap(item, season: season, episode: episode)
                if activeDetailItem?.stableUid == targetUid {
                    detailRecap = res
                }
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    // MARK: - PanderFlix 3.5 Global Pack Actions

    func isInTop4(_ item: CatalogItem) -> Bool {
        profileTop4.contains { $0.stableUid == item.stableUid }
    }

    func toggleTop4(_ item: CatalogItem) {
        Task {
            do {
                let updated = try await api.toggleProfileTop4(item: item)
                profileTop4 = updated
                let nowIn = updated.contains { $0.stableUid == item.stableUid }
                showToast(nowIn ? "Закреплено в Топ-4 профиля" : "Убрано из Топ-4")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func addSavedMoment(launch: PlayerLaunch, posSec: Double, note: String, quote: String) {
        Task {
            do {
                let list = try await api.addSavedMoment(
                    item: launch.item,
                    episodeNum: launch.episodeNum,
                    positionSec: posSec,
                    note: note,
                    quote: quote
                )
                savedMoments = list
                showToast("Сцена сохранена (\(formatSecondsClock(posSec)))")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func deleteSavedMoment(id: String) {
        Task {
            do {
                let list = try await api.deleteSavedMoment(id: id)
                savedMoments = list
                showToast("Момент удалён")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func openSavedMoment(_ moment: SavedMomentItem) {
        let cat = moment.toCatalogItem()
        if let pos = moment.position_sec, pos > 3.0 {
            showToast("Момент на \(formatSecondsClock(pos))")
        }
        openDetail(cat)
    }

    func createGroupMatch(type: String) {
        groupMatchLoading = true
        Task {
            defer { groupMatchLoading = false }
            do {
                groupMatchState = try await api.createGroupMatch(type: type)
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func joinOrRefreshGroupMatch(code: String, silent: Bool = false) {
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard clean.count >= 4 else { return }
        if !silent { groupMatchLoading = true }
        Task {
            defer { if !silent { groupMatchLoading = false } }
            do {
                groupMatchState = try await api.fetchGroupMatchState(code: clean)
            } catch {
                if !silent { showToast(error.localizedDescription) }
            }
        }
    }

    func voteGroupMatch(uid: String, liked: Bool) {
        guard let code = groupMatchState?.code, !code.isEmpty else { return }
        Task {
            do {
                let res = try await api.voteGroupMatch(code: code, uid: uid, liked: liked)
                let prevMatchCnt = groupMatchState?.matches?.count ?? 0
                groupMatchState = res
                if (res.matches?.count ?? 0) > prevMatchCnt {
                    showToast("Есть совпадение!")
                }
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func reactToTitle(_ item: CatalogItem, reaction: String, tags: [String]) {
        Task {
            if let res = try? await api.reactToTitle(item: item, reaction: reaction, tags: tags) {
                if var ex = detailExtras {
                    ex.user_reaction = UserReactionInfo(reaction: res.reaction, tags: res.tags)
                    ex.reactions_summary = res.summary
                    detailExtras = ex
                }
                showToast(reaction == "dislike" ? "Скрыто из личных рекомендаций" : "Реакция сохранена")
            }
        }
    }

    func loadTitleReviews(uid: String) async {
        titleReviews = []
        titleReviewsLoading = true
        if let res = await api.fetchTitleReviews(uid: uid) {
            titleReviews = res.items ?? []
        }
        titleReviewsLoading = false
    }

    func postTitleReview(uid: String, text: String, score: Int, spoiler: Bool) {
        Task {
            do {
                let res = try await api.postTitleReview(uid: uid, text: text, score: score, spoiler: spoiler)
                titleReviews = res.items ?? []
                showToast("Отзыв опубликован")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func toggleReviewHelpful(uid: String, id: String) {
        Task {
            if let res = try? await api.postTitleReview(uid: uid, action: "helpful", id: id) {
                titleReviews = res.items ?? []
            }
        }
    }

    func deleteTitleReview(uid: String, id: String) {
        Task {
            if let res = try? await api.postTitleReview(uid: uid, action: "delete", id: id) {
                titleReviews = res.items ?? []
            }
        }
    }

    func rollSmartRoulette(type: String, genre: String, era: String, minRating: Double, unwatchedOnly: Bool) {
        smartRouletteLoading = true
        Task {
            do {
                let res = try await api.rollSmartRoulette(type: type, genre: genre, era: era, minRating: minRating, unwatchedOnly: unwatchedOnly)
                smartRouletteItems = res.items ?? []
                if smartRouletteItems.isEmpty { showToast("Под фильтры ничего не нашлось") }
            } catch {
                showToast(error.localizedDescription)
            }
            smartRouletteLoading = false
        }
    }

    func startSwipeSession(code: String = "", type: String = "all") {
        swipeLoading = true
        Task {
            do {
                swipeSession = try await api.createOrJoinSwipe(code: code, type: type)
            } catch {
                showToast(error.localizedDescription)
            }
            swipeLoading = false
        }
    }

    func refreshSwipeSession(code: String) {
        Task {
            if let st = try? await api.getSwipeState(code: code) {
                swipeSession = st
            }
        }
    }

    func voteSwipe(code: String, item: CatalogItem, like: Bool) {
        Task {
            if let res = try? await api.voteSwipe(code: code, item: item, like: like) {
                swipeSession = res
                if let m = res.matches?.last {
                    showToast("Совпадение: \(m.displayTitle)!")
                }
            }
        }
    }

    func loadLiveTv(force: Bool = false) async {
        liveTvLoading = true
        do {
            let res = try await api.fetchLiveTvChannels(refresh: force)
            liveTvChannels = res.channels ?? []
            liveTvGroups = res.groups ?? []
            liveTvCustomM3u = res.custom_m3u ?? ""
            liveTvCustomEpg = res.custom_epg ?? ""
            lastLiveTvFetchAt = Date()
        } catch {
            showToast("Не удалось загрузить каналы")
        }
        liveTvLoading = false
    }

    func loadLiveTvQuietly() async {
        guard !liveTvLoading else { return }
        do {
            let res = try await api.fetchLiveTvChannels(refresh: false)
            if let chs = res.channels, !chs.isEmpty {
                liveTvChannels = chs
                liveTvGroups = res.groups ?? []
                liveTvCustomM3u = res.custom_m3u ?? ""
                liveTvCustomEpg = res.custom_epg ?? ""
                lastLiveTvFetchAt = Date()
            }
        } catch {
            // Silent background refresh for Home Live TV shelf
        }
    }

    var homeLiveTvChannels: [LiveTvChannel] {
        let basePool = kidsMode ? liveTvChannels.filter { isChannelKidsSafe($0) } : liveTvChannels
        let pool = basePool.isEmpty ? liveTvChannels : basePool
        guard !pool.isEmpty else { return [] }
        let scored: [(ch: LiveTvChannel, score: Int, idx: Int)] = pool.enumerated().map { idx, ch in
            var sc = 0
            if ch.is_favorite == true { sc += 140 }
            let hasProg = !(ch.program_now?.title ?? "").isEmpty
            let hasThumb = !(ch.program_now?.thumb ?? "").isEmpty
            if hasProg { sc += 45 }
            if hasThumb { sc += 65 }
            if ch.dvr == true { sc += 12 }
            let nm = ch.name.lowercased()
            let grp = (ch.group ?? "").lowercased()
            if grp.contains("кино") || grp.contains("федерал") || grp.contains("популяр") || grp.contains("развлеч") {
                sc += 28
            }
            if nm.contains("hd") || nm.contains("fhd") { sc += 10 }
            if nm.range(of: "\\+\\d", options: .regularExpression) != nil { sc -= 28 }
            if nm.contains("оригинал") || nm.contains("тест") || nm.contains("резерв") { sc -= 20 }
            return (ch, sc, idx)
        }.sorted { ($0.score != $1.score) ? ($0.score > $1.score) : ($0.idx < $1.idx) }

        var out: [LiveTvChannel] = []
        var seenBase = Set<String>()
        for row in scored {
            if out.count >= 16 { break }
            let base = row.ch.name.lowercased()
                .replacingOccurrences(of: "\\s*(hd|fhd|uhd|4k|\\+\\d+)\\b", with: "", options: .regularExpression)
                .replacingOccurrences(of: "[^a-zа-яё0-9]+", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !base.isEmpty && seenBase.contains(base) { continue }
            if !base.isEmpty { seenBase.insert(base) }
            out.append(row.ch)
        }
        return out
    }

    func loadCuratedCollections(force: Bool = false) async {
        if curatedLoading { return }
        if !force && !curatedCollections.isEmpty { return }
        curatedLoading = true
        curatedError = nil
        do {
            let cols = try await api.fetchCuratedCollections()
            curatedCollections = cols.filter { !($0.items ?? []).isEmpty }
        } catch {
            curatedError = error.localizedDescription
        }
        curatedLoading = false
    }

    func runKinopodborConcierge(company: String, format: String, mood: String, reroll: Bool = false) async {
        conciergeLoading = true
        if !reroll {
            conciergeSeenUids.removeAll()
        }
        defer { conciergeLoading = false }

        let targetType: String
        switch format {
        case "movie": targetType = "movie"
        case "series": targetType = "series"
        case "anime": targetType = "anime"
        case "cartoon": targetType = "movie"
        default: targetType = "all"
        }

        let targetGenre: String
        let targetMoodParam: String
        let targetTab: String
        switch mood {
        case "cozy":
            targetGenre = company == "family" ? "Семейный" : (company == "date" ? "Мелодрама" : "Комедия")
            targetMoodParam = "cozy"
        case "adrenaline":
            targetGenre = "Боевик"
            targetMoodParam = "adrenaline"
        case "mindbend":
            targetGenre = "Детектив"
            targetMoodParam = "mindbend"
        case "scifi":
            targetGenre = "Фантастика"
            targetMoodParam = "scifi"
        case "laugh":
            targetGenre = "Комедия"
            targetMoodParam = "cozy"
        case "thrill":
            targetGenre = "Триллер"
            targetMoodParam = "mindbend"
        default:
            targetGenre = ""
            targetMoodParam = ""
        }

        if format == "cartoon" || company == "family" {
            targetTab = format == "cartoon" ? "cartoons_disney" : "theme_family"
        } else if format == "anime" {
            targetTab = "anime_top"
        } else if format == "series" {
            targetTab = "series"
        } else if format == "movie" {
            targetTab = "movies"
        } else {
            targetTab = mood == "mindbend" ? "theme_mindfuck" : (mood == "scifi" ? "theme_future_danger" : "movies")
        }

        let pagePick = reroll ? Int.random(in: 2...4) : 1
        async let rouletteReq = try? api.rollSmartRoulette(
            type: targetType,
            genre: format == "cartoon" ? "Мультфильм" : targetGenre,
            era: "all",
            minRating: 6.5,
            unwatchedOnly: true
        )
        async let catReq = try? api.fetchCatalog(
            tab: targetTab,
            page: pagePick,
            genre: (targetTab == "movies" || targetTab == "series") ? targetGenre : "",
            hideWatched: true,
            mood: (targetTab == "movies" || targetTab == "series") ? targetMoodParam : ""
        )

        var pool: [CatalogItem] = []
        if let rItems = (await rouletteReq)?.items { pool.append(contentsOf: rItems) }
        if let cItems = (await catReq)?.items { pool.append(contentsOf: cItems) }
        pool.append(contentsOf: curatedCollections.flatMap { $0.items ?? [] })
        pool.append(contentsOf: homeSections.flatMap { $0.items })

        let moodKeywords: [String] = {
            switch mood {
            case "cozy": return ["комед", "семейн", "мелодрам", "приключ", "повседнев", "романт", "мульт"]
            case "adrenaline": return ["боевик", "экшен", "приключ", "криминал", "триллер", "военн"]
            case "mindbend": return ["детектив", "триллер", "мистик", "психолог", "фантаст", "криминал"]
            case "scifi": return ["фантаст", "киберпанк", "космос", "фэнтези", "приключ"]
            case "laugh": return ["комед", "мульт", "семейн", "ситком"]
            case "thrill": return ["ужас", "хоррор", "триллер", "мистик", "детектив"]
            default: return []
            }
        }()
        let companyKeywords: [String] = {
            switch company {
            case "date": return ["романт", "мелодрам", "комед", "драм", "триллер"]
            case "friends": return ["боевик", "комед", "ужас", "криминал", "фантаст", "триллер"]
            case "family": return ["семейн", "мульт", "приключ", "фэнтези", "комед"]
            default: return ["триллер", "драм", "фантаст", "детектив", "аниме"]
            }
        }()

        let companyLabel: String = {
            switch company {
            case "date": return "Для двоих"
            case "friends": return "Для компании"
            case "family": return "Для всей семьи"
            default: return "Соло-сеанс"
            }
        }()
        let moodLabel: String = {
            switch mood {
            case "cozy": return "уютное настроение"
            case "adrenaline": return "заряд драйва"
            case "mindbend": return "интрига и загадка"
            case "scifi": return "фантастический мир"
            case "laugh": return "отличный юмор"
            case "thrill": return "напряжённый саспенс"
            default: return "точный выбор"
            }
        }()

        var seen = Set<String>()
        var scored: [(item: CatalogItem, score: Double, reason: String)] = []
        for it in pool {
            let uid = it.stableUid
            if uid.isEmpty || seen.contains(uid) || it.nonEmptyPoster == nil { continue }
            seen.insert(uid)
            if reroll && conciergeSeenUids.contains(uid) { continue }

            let genresLow = (it.genres ?? []).map { $0.lowercased() }.joined(separator: " ")
            let titleLow = it.displayTitle.lowercased()
            let isCartoon = genresLow.contains("мульт") || genresLow.contains("анимац") || genresLow.contains("семейн")
            let isHorror = genresLow.contains("ужас") || genresLow.contains("хоррор")

            if company == "family" && isHorror { continue }

            var sc = 76.0
            let rating = it.numericRating
            if rating >= 8.2 { sc += 10.0 }
            else if rating >= 7.5 { sc += 7.0 }
            else if rating >= 6.8 { sc += 4.0 }

            // Format fit
            if format == "cartoon" {
                if isCartoon { sc += 11.0 } else { sc -= 12.0 }
            } else if format != "any" {
                if (it.type ?? "movie") == format { sc += 9.0 } else { sc -= 14.0 }
            } else {
                sc += 4.0
            }

            // Mood & company keyword hits
            var moodHits = 0
            for kw in moodKeywords where genresLow.contains(kw) || titleLow.contains(kw) {
                moodHits += 1
            }
            sc += Double(min(moodHits, 3)) * 3.8

            var compHits = 0
            for kw in companyKeywords where genresLow.contains(kw) {
                compHits += 1
            }
            sc += Double(min(compHits, 2)) * 2.5

            // Unwatched bonus
            let st = listBadges[uid]?.status ?? ""
            if st == "completed" {
                sc -= 15.0
            } else if st == "planned" {
                sc += 4.0
            }

            // Small deterministic jitter for fresh rerolls
            sc += Double.random(in: 0.0...2.4)

            let reasonStr = "\(companyLabel) · \(moodLabel)"
            scored.append((it, sc, reasonStr))
        }

        scored.sort { $0.score > $1.score }
        let top6 = Array(scored.prefix(6))
        if top6.isEmpty && reroll {
            conciergeSeenUids.removeAll()
            await runKinopodborConcierge(company: company, format: format, mood: mood, reroll: false)
            return
        }

        var picks: [ConciergePick] = []
        for (idx, row) in top6.enumerated() {
            conciergeSeenUids.insert(row.item.stableUid)
            let rawPct = Int(row.score.rounded())
            let ceiling = max(86, 99 - idx * 2)
            let pct = min(ceiling, max(84, rawPct))
            picks.append(ConciergePick(item: row.item, matchPercent: pct, reason: row.reason))
        }
        picks.sort { $0.matchPercent > $1.matchPercent }
        conciergePicks = picks
    }

    func toggleLiveTvFav(chId: String) {
        liveTvChannels = liveTvChannels.map { ch in
            var copy = ch
            if copy.id == chId { copy.is_favorite = !(copy.is_favorite ?? false) }
            return copy
        }
        Task { _ = try? await api.saveLiveTvSettings(toggleFavId: chId) }
    }

    func saveLiveTvConfig(m3u: String, epg: String) {
        liveTvCustomM3u = m3u
        liveTvCustomEpg = epg
        Task {
            _ = try? await api.saveLiveTvSettings(m3u: m3u, epg: epg)
            await loadLiveTv(force: true)
        }
    }

    func openLiveTvEpg(_ ch: LiveTvChannel) {
        let rawCid = (ch.cid ?? "").isEmpty ? String(ch.id.hasPrefix("smo:") ? ch.id.dropFirst(4) : Substring(ch.id)) : (ch.cid ?? ch.id)
        liveTvEpgLoading = true
        liveTvEpgSheet = LiveTvEpgResponse(ok: true, error: nil, channel: ch, program_now: ch.program_now, program_next: ch.program_next, days: [], server_ts: nil)
        Task {
            do {
                let res = try await api.fetchLiveTvEpg(cid: rawCid)
                self.liveTvEpgSheet = res
            } catch {
                self.showToast("Не удалось загрузить программу передач")
            }
            self.liveTvEpgLoading = false
        }
    }

    private static let tvHmFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "ru_RU")
        df.dateFormat = "HH:mm"
        return df
    }()

    private func fmtTvHm(_ ts: Int64?, fallback: String?) -> String {
        guard let ts = ts, ts > 0 else { return fallback ?? "" }
        return Self.tvHmFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    func playLiveTvChannel(_ ch: LiveTvChannel, program: LiveTvEpgProgram? = nil, seekOffsetSec: Double = 0.0, restartCurrentProgram: Bool = false) {
        stopActiveTranscodeIfNeeded()
        let cidRaw = (ch.cid ?? "").isEmpty ? (ch.id.hasPrefix("smo:") ? String(ch.id.dropFirst(4)) : "") : (ch.cid ?? "")
        let archProg: LiveTvEpgProgram? = (program != nil && !(program?.is_live ?? false) && (program?.start_ts ?? 0) > 0) ? program : nil
        let offSec = Int64(max(0.0, seekOffsetSec))
        let isTimeshiftLive = archProg == nil && (offSec > 0 || restartCurrentProgram) && (ch.dvr ?? false) && !cidRaw.isEmpty && (ch.program_now?.start_ts ?? 0) > 0

        let rawU: String
        if let ap = archProg, !cidRaw.isEmpty {
            let encCid = cidRaw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cidRaw
            rawU = "/pf-cinema/api/tv/smotreshka?cid=\(encCid)&start=\(ap.start_ts + offSec)"
        } else if isTimeshiftLive, let liveStart = ch.program_now?.start_ts {
            let encCid = cidRaw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cidRaw
            rawU = "/pf-cinema/api/tv/smotreshka?cid=\(encCid)&start=\(liveStart + offSec)"
        } else {
            rawU = (ch.proxy_url ?? "").isEmpty ? (ch.url ?? "") : (ch.proxy_url ?? "")
        }

        var streamUrl = api.resolveUrl(rawU)
        let tok = api.userSession.accessToken
        if !tok.isEmpty && streamUrl.contains("/pf-cinema/") && !streamUrl.contains("token=") {
            let encTok = tok.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? tok
            streamUrl += (streamUrl.contains("?") ? "&" : "?") + "token=\(encTok)"
        }
        let pNow = ch.program_now
        let durSec: Double = {
            if let ap = archProg, ap.duration > 0 { return Double(ap.duration) }
            if let d = pNow?.duration, d > 0 { return Double(d) }
            return 0.0
        }()
        let liveElapsed: Double = {
            guard archProg == nil && !isTimeshiftLive, let stTs = pNow?.start_ts, stTs > 0 else { return 0.0 }
            let diff = Double(Int64(Date().timeIntervalSince1970) - stTs)
            return min(max(0.0, diff), max(3600.0, durSec))
        }()
        let subTxt: String = {
            if let ap = archProg {
                return "Архив (\(fmtTvHm(ap.start_ts, fallback: ap.start))–\(fmtTvHm(ap.stop_ts, fallback: ap.stop))) · \(ap.title)"
            }
            if isTimeshiftLive {
                return offSec == 0 ? "С начала · \(pNow?.title ?? "Эфир")" : "Перемотка · \(pNow?.title ?? "Эфир")"
            }
            if let pn = pNow {
                return "В эфире (\(fmtTvHm(pn.start_ts, fallback: pn.start))–\(fmtTvHm(pn.stop_ts, fallback: pn.stop))) · \(pn.title ?? "")"
            }
            return "Прямой эфир"
        }()
        let numPref = !(ch.number ?? "").isEmpty ? "\(ch.number!) · " : ""
        let titleTxt = "\(numPref)\(ch.name)"
        let tvItem = CatalogItem(uid: "tv:\(ch.id)", id: ch.id, type: "tv", title: titleTxt, poster: ch.logo)
        playerLaunch = PlayerLaunch(
            item: tvItem,
            mode: "hls",
            streamUrl: streamUrl,
            title: titleTxt,
            subtitle: subTxt,
            episodeNum: nil,
            durationSec: durSec,
            resumePosSec: 0,
            seekOffsetSec: (archProg != nil || isTimeshiftLive) ? Double(offSec) : liveElapsed,
            sessionId: "",
            audioIndex: 0,
            subIndex: -1,
            audioTracks: [],
            subtitleTracks: [],
            aniliberty: nil,
            aniIndex: 0,
            aniQuality: "1080p",
            torrentHash: "",
            torrentFiles: [],
            torrentFileId: nil,
            torrentFileName: "",
            torrentMeta: nil,
            transcodeQuality: "auto",
            localPlayId: "",
            localMediaSourceId: "",
            localAudioStreamIndex: nil,
            localAudioStreams: [],
            localEpisodes: [],
            localEpIndex: 0,
            offlineId: "",
            offlineSubPath: "",
            offlineGroup: [],
            offlineIndex: 0,
            isOnlineGpu: false,
            tvChannel: ch,
            tvArchiveProg: archProg,
            isTvArchive: (archProg != nil || isTimeshiftLive)
        )
    }

    // MARK: - PanderConnect Cross-Device Handoff (v3.1.0)

    var connectDeviceId: String { store.deviceId }

    var connectDeviceName: String {
        let raw = UIDevice.current.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? "iPhone" : raw
    }

    private var currentConnectScreen: String {
        if playerLaunch != nil { return "player" }
        if activeDetailItem != nil { return "detail" }
        return selectedTab.rawValue
    }

    private var currentConnectActiveTitle: String {
        if let pl = playerLaunch { return pl.title }
        if let dt = activeDetailItem { return dt.displayTitle }
        return ""
    }

    func startPanderConnectLoops() {
        guard isLoggedIn else {
            stopPanderConnectLoops()
            return
        }
        if connectHeartbeatTask == nil {
            connectHeartbeatTask = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self, self.isLoggedIn else { break }
                    _ = await self.api.handoffRegister(
                        deviceId: self.connectDeviceId,
                        deviceName: self.connectDeviceName,
                        screen: self.currentConnectScreen,
                        activeTitle: self.currentConnectActiveTitle
                    )
                    try? await Task.sleep(nanoseconds: 30_000_000_000)
                }
            }
        }
        if connectPollTask == nil {
            connectPollTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                while !Task.isCancelled {
                    guard let self, self.isLoggedIn else { break }
                    let cmds = await self.api.handoffPoll(deviceId: self.connectDeviceId)
                    if let latest = cmds.last, !self.seenConnectCommandIds.contains(latest.id) {
                        self.seenConnectCommandIds.insert(latest.id)
                        if self.seenConnectCommandIds.count > 64 {
                            self.seenConnectCommandIds = Set([latest.id])
                        }
                        self.incomingConnectCommand = latest
                        self.connectDismissTask?.cancel()
                        self.connectDismissTask = Task { [weak self] in
                            try? await Task.sleep(nanoseconds: 25_000_000_000)
                            guard !Task.isCancelled, let self else { return }
                            if self.incomingConnectCommand?.id == latest.id {
                                self.incomingConnectCommand = nil
                            }
                        }
                    }
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                }
            }
        }
    }

    func stopPanderConnectLoops() {
        connectHeartbeatTask?.cancel()
        connectHeartbeatTask = nil
        connectPollTask?.cancel()
        connectPollTask = nil
        connectDismissTask?.cancel()
        connectDismissTask = nil
    }

    func dismissIncomingConnectCommand() {
        connectDismissTask?.cancel()
        connectDismissTask = nil
        incomingConnectCommand = nil
    }

    func loadConnectDevices() async {
        guard isLoggedIn else {
            connectDevices = []
            return
        }
        connectDevicesLoading = true
        defer { connectDevicesLoading = false }
        let list = await api.handoffListDevices(deviceId: connectDeviceId)
        connectDevices = list.filter { $0.is_self != true }
    }

    func castToConnectDevice(_ device: PanderConnectDevice, launch: PlayerLaunch, posSec: Double) {
        let activeVoice: String = {
            if !launch.embedStudio.isEmpty { return launch.embedStudio }
            if let aniName = launch.aniliberty?.name, !aniName.isEmpty { return aniName }
            if let tr = launch.audioTracks.first(where: { $0.resolvedIndex == launch.audioIndex }) {
                return (tr.title?.isEmpty == false) ? tr.title! : tr.displayLabel
            }
            return ""
        }()
        let seasonVal: Int = {
            if launch.embedIndex >= 0 && launch.embedIndex < launch.embedEpisodes.count,
               let s = launch.embedEpisodes[launch.embedIndex].season, s > 0 {
                return s
            }
            return (launch.episodeNum ?? 0) > 0 ? 1 : 0
        }()
        let episodeVal = launch.episodeNum ?? 0
        let posInt = max(0, Int(posSec.rounded()))
        let targetName = device.displayName
        Task {
            do {
                let res = try await api.handoffCast(
                    targetDeviceId: device.device_id,
                    uid: launch.item.stableUid,
                    title: launch.title,
                    poster: launch.item.nonEmptyPoster ?? "",
                    mediaType: launch.item.type ?? "movie",
                    season: seasonVal,
                    episode: episodeVal,
                    positionSec: posInt,
                    audioLabel: activeVoice,
                    subLabel: "",
                    senderDevice: connectDeviceName
                )
                if res.ok == false {
                    showToast(res.error ?? "Не удалось передать на устройство")
                } else {
                    closePlayer()
                    showToast("Передано на \(targetName)")
                }
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func acceptConnectCommand(_ cmd: PanderConnectCommand) {
        dismissIncomingConnectCommand()
        let posSec = Double(max(0, cmd.position_sec ?? 0))
        let cleanUid = cmd.uid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUid.isEmpty else { return }

        let pools: [CatalogItem] = homeSections.flatMap(\.items)
            + localItems
            + favorites
            + continueItems.compactMap(\.item)
            + homeDiscoverItems
            + homeCategoryItems
            + searchResults

        var resolvedItem = pools.first(where: { $0.stableUid == cleanUid || $0.uid == cleanUid || $0.id == cleanUid })
            ?? synthesizeCatalogItem(fromUid: cleanUid)
        if let t = cmd.title, !t.isEmpty { resolvedItem.title = t }
        if let p = cmd.poster, !p.isEmpty { resolvedItem.poster = p }
        if let mt = cmd.media_type, !mt.isEmpty { resolvedItem.type = mt }

        playItemAtTimecode(
            resolvedItem,
            season: cmd.season,
            episode: cmd.episode,
            positionSec: posSec,
            audioLabel: cmd.audio_label
        )
    }

    func playItemAtTimecode(
        _ baseItem: CatalogItem,
        season: Int? = nil,
        episode: Int? = nil,
        positionSec: Double,
        audioLabel: String? = nil
    ) {
        let targetPos = max(0.0, positionSec)
        let targetEp = (episode ?? 0) > 0 ? episode : nil
        let targetSeason = (season ?? 0) > 0 ? season : nil
        let targetAudio = (audioLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        pendingDeepLinkUid = baseItem.stableUid
        pendingDeepLinkStartSec = targetPos > 0 ? targetPos : nil
        startingPlay = true

        Task {
            let fetched = await api.fetchTitleByUid(uid: baseItem.stableUid)
            let item = fetched ?? baseItem

            if let lid = item.local_id, !lid.isEmpty {
                if item.type != "movie" {
                    let eps = pfSortLocalEpisodesAscending((try? await api.fetchLocalEpisodes(seriesId: lid)) ?? [])
                    if !eps.isEmpty {
                        let idx: Int = {
                            if let ep = targetEp {
                                if let s = targetSeason, let exact = eps.firstIndex(where: {
                                    pfExtractSeasonNumber(explicitSeason: $0.ParentIndexNumber, name: $0.Name) == s && ($0.IndexNumber ?? 0) == ep
                                }) {
                                    return exact
                                }
                                if let byEp = eps.firstIndex(where: { ($0.IndexNumber ?? 0) == ep }) {
                                    return byEp
                                }
                            }
                            return 0
                        }()
                        let chosen = eps[idx]
                        let sNum = pfExtractSeasonNumber(explicitSeason: chosen.ParentIndexNumber, name: chosen.Name)
                        let eNum = chosen.IndexNumber ?? (idx + 1)
                        let sub = "S\(sNum)E\(eNum)" + ((chosen.Name?.isEmpty == false) ? " · \(chosen.Name!)" : "")
                        startingPlay = false
                        playLocalItem(item, playId: chosen.id, subtitle: sub, episodeNum: eNum, allEpisodes: eps, epIndex: idx, resumeSec: targetPos)
                        return
                    }
                } else {
                    startingPlay = false
                    playLocalItem(item, playId: lid, subtitle: item.typeDisplay, episodeNum: nil, resumeSec: targetPos)
                    return
                }
            }

            if let fast = try? await api.fetchSources(item, mode: "fast") {
                let normPack = normalizeEmbedPackAscending(fast.embed_players)
                let voicesPool = (fast.anime_voices?.isEmpty == false) ? (fast.anime_voices ?? []) : [fast.aniliberty].compactMap { $0 }

                if !targetAudio.isEmpty, let pack = normPack, let studios = pack.studios, !studios.isEmpty {
                    if let matchedSt = studios.first(where: {
                        let nm = (($0.team?.isEmpty == false ? $0.team! : nil) ?? $0.player ?? "").lowercased()
                        return !nm.isEmpty && (nm.contains(targetAudio) || targetAudio.contains(nm))
                    }) {
                        let stName = (matchedSt.team?.isEmpty == false ? matchedSt.team! : nil) ?? matchedSt.player ?? "Kodik"
                        let eps = pack.studio_episodes?[stName] ?? pack.episodes ?? []
                        if !eps.isEmpty {
                            let idx = matchEmbedEpisodeIndex(eps, season: targetSeason, episode: targetEp)
                            if activeDetailItem?.stableUid == item.stableUid { detailEmbedPack = pack }
                            startingPlay = false
                            playEmbedEpisode(item, studio: stName, index: idx, episodesOverride: eps, resumeSec: targetPos)
                            return
                        }
                    }
                }

                if !voicesPool.isEmpty {
                    let chosenVoice = (!targetAudio.isEmpty
                        ? voicesPool.first(where: { ($0.name ?? "").lowercased().contains(targetAudio) })
                        : nil) ?? fast.aniliberty ?? voicesPool.first
                    if let ani = chosenVoice, !ani.episodes.isEmpty {
                        let idx: Int = {
                            if let ep = targetEp, let found = ani.episodes.firstIndex(where: { $0.ordinal == ep }) {
                                return found
                            }
                            return 0
                        }()
                        if activeDetailItem?.stableUid == item.stableUid {
                            detailAni = ani
                            detailAnimeVoices = voicesPool
                        }
                        startingPlay = false
                        playAniLiberty(item, src: ani, index: idx, resumeSec: targetPos)
                        return
                    }
                }

                if let pack = normPack, let studios = pack.studios, !studios.isEmpty {
                    let st0 = studios[0]
                    let stName = (st0.team?.isEmpty == false ? st0.team! : nil) ?? st0.player ?? "Kodik"
                    let eps = pack.studio_episodes?[stName] ?? pack.episodes ?? []
                    if !eps.isEmpty {
                        let idx = matchEmbedEpisodeIndex(eps, season: targetSeason, episode: targetEp)
                        if activeDetailItem?.stableUid == item.stableUid { detailEmbedPack = pack }
                        startingPlay = false
                        playEmbedEpisode(item, studio: stName, index: idx, episodesOverride: eps, resumeSec: targetPos)
                        return
                    }
                }
            }

            startingPlay = false
            openDetail(item)
            if targetPos > 0 {
                showToast("Откройте любой источник — запуск с \(formatSecondsClock(targetPos))")
            }
        }
    }

    private func matchEmbedEpisodeIndex(_ eps: [EmbedEpisodeInfo], season: Int?, episode: Int?) -> Int {
        guard !eps.isEmpty else { return 0 }
        if let ep = episode {
            if let s = season, let exact = eps.firstIndex(where: { ($0.season ?? 1) == s && $0.ordinal == ep }) {
                return exact
            }
            if let byOrd = eps.firstIndex(where: { $0.ordinal == ep }) {
                return byOrd
            }
        }
        return 0
    }

    // MARK: - Episode Comments with Timestamps & Spoiler Shield (v3.1.0)

    func loadEpisodeComments(itemKey: String, season: Int = 0, episode: Int = 0) {
        let cleanKey = itemKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else { return }
        episodeCommentsItemKey = cleanKey
        episodeCommentsLoading = true
        Task {
            let list = await api.fetchEpisodeComments(itemKey: cleanKey, season: season, episode: episode)
            if episodeCommentsItemKey == cleanKey {
                episodeComments = list
                episodeCommentsLoading = false
            }
        }
    }

    func postEpisodeComment(
        itemKey: String,
        season: Int = 0,
        episode: Int = 0,
        body: String,
        spoiler: Bool = false,
        timecodeSec: Int? = nil
    ) async -> Bool {
        let clean = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 2 else {
            showToast("Комментарий должен быть не короче 2 символов")
            return false
        }
        do {
            let res = try await api.postEpisodeComment(
                itemKey: itemKey,
                season: season,
                episode: episode,
                body: clean,
                spoiler: spoiler,
                timecodeSec: timecodeSec
            )
            if res.ok == true, let created = res.comment {
                if episodeCommentsItemKey == itemKey {
                    episodeComments.insert(created, at: 0)
                }
                showToast("Комментарий добавлен")
                return true
            }
            showToast(res.error ?? "Не удалось отправить комментарий")
            return false
        } catch {
            showToast(error.localizedDescription)
            return false
        }
    }

    func reactEpisodeComment(commentId: String, reaction: String) {
        Task {
            do {
                let res = try await api.reactEpisodeComment(commentId: commentId, reaction: reaction)
                if res.ok == true, let idx = episodeComments.firstIndex(where: { $0.id == commentId }) {
                    var updated = episodeComments[idx]
                    updated.reactions = res.reactions ?? updated.reactions
                    var mine = Set(updated.my_reactions ?? [])
                    if res.active == true {
                        mine.insert(reaction)
                    } else {
                        mine.remove(reaction)
                    }
                    updated.my_reactions = Array(mine)
                    episodeComments[idx] = updated
                }
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func deleteEpisodeComment(commentId: String) {
        Task {
            do {
                let res = try await api.deleteEpisodeComment(commentId: commentId)
                if res.ok == true {
                    episodeComments.removeAll(where: { $0.id == commentId })
                    showToast("Комментарий удалён")
                } else {
                    showToast(res.error ?? "Не удалось удалить комментарий")
                }
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    // MARK: - Smart Balancer Auto-Failover (v3.1.0)

    func attemptSmartBalancerFailover(
        for launch: PlayerLaunch,
        curPosSec: Double,
        triedSources: inout Set<String>
    ) -> Bool {
        guard launch.tvChannel == nil, !launch.isOnlineGpu else { return false }
        let safePos = max(0.0, curPosSec)
        let matchesDetail = (activeDetailItem?.stableUid == launch.item.stableUid)

        if launch.mode == "hls" || launch.mode == "embed" {
            let currentLabel = !launch.embedStudio.isEmpty ? launch.embedStudio : launch.mode
            triedSources.insert("embed:\(currentLabel.lowercased())")

            let pack = launch.embedPackSnapshot ?? (matchesDetail ? detailEmbedPack : nil)
            if let studios = pack?.studios {
                for st in studios {
                    let stName = (st.team?.isEmpty == false ? st.team! : nil) ?? st.player ?? ""
                    let key = "embed:\(stName.lowercased())"
                    guard !stName.isEmpty, !triedSources.contains(key) else { continue }
                    let eps = pack?.studio_episodes?[stName] ?? pack?.episodes ?? []
                    guard !eps.isEmpty else { continue }
                    triedSources.insert(key)
                    let epIdx = launch.episodeNum.flatMap { n in eps.firstIndex(where: { $0.ordinal == n }) }
                        ?? min(max(0, launch.embedIndex), eps.count - 1)
                    Task {
                        await api.sendAnalyticsEvent(
                            event: "balancer_failover",
                            source: currentLabel,
                            uid: launch.item.stableUid,
                            title: launch.title
                        )
                    }
                    showToast("Авто-переключение источника: \(stName)…")
                    playEmbedEpisode(launch.item, studio: stName, index: epIdx, episodesOverride: eps, resumeSec: safePos)
                    return true
                }
            }

            if matchesDetail, let ani = detailAni, !ani.episodes.isEmpty {
                let aniKey = "ani:\((ani.name ?? ani.alias ?? "aniliberty").lowercased())"
                if !triedSources.contains(aniKey) {
                    triedSources.insert(aniKey)
                    let epIdx = launch.episodeNum.flatMap { n in ani.episodes.firstIndex(where: { $0.ordinal == n }) } ?? 0
                    Task {
                        await api.sendAnalyticsEvent(
                            event: "balancer_failover",
                            source: currentLabel,
                            uid: launch.item.stableUid,
                            title: launch.title
                        )
                    }
                    showToast("Авто-переключение источника: \(ani.name ?? "AniLiberty")…")
                    playAniLiberty(launch.item, src: ani, index: epIdx, resumeSec: safePos)
                    return true
                }
            }
            return false
        }

        if launch.mode == "aniliberty" {
            let currentLabel = (launch.aniliberty?.name?.isEmpty == false ? launch.aniliberty!.name! : nil) ?? "aniliberty"
            let curKey = "ani:\((launch.aniliberty?.name ?? launch.aniliberty?.alias ?? "aniliberty").lowercased())"
            triedSources.insert(curKey)

            if matchesDetail {
                for voice in detailAnimeVoices where !voice.episodes.isEmpty {
                    let vKey = "ani:\((voice.name ?? voice.alias ?? "").lowercased())"
                    guard !triedSources.contains(vKey) else { continue }
                    triedSources.insert(vKey)
                    let epIdx = launch.episodeNum.flatMap { n in voice.episodes.firstIndex(where: { $0.ordinal == n }) }
                        ?? min(max(0, launch.aniIndex), voice.episodes.count - 1)
                    Task {
                        await api.sendAnalyticsEvent(
                            event: "balancer_failover",
                            source: currentLabel,
                            uid: launch.item.stableUid,
                            title: launch.title
                        )
                    }
                    showToast("Авто-переключение источника: \(voice.name ?? "резервная озвучка")…")
                    playAniLiberty(launch.item, src: voice, index: epIdx, quality: launch.aniQuality, resumeSec: safePos)
                    return true
                }

                if let pack = detailEmbedPack, let studios = pack.studios {
                    for st in studios {
                        let stName = (st.team?.isEmpty == false ? st.team! : nil) ?? st.player ?? ""
                        let key = "embed:\(stName.lowercased())"
                        guard !stName.isEmpty, !triedSources.contains(key) else { continue }
                        let eps = pack.studio_episodes?[stName] ?? pack.episodes ?? []
                        guard !eps.isEmpty else { continue }
                        triedSources.insert(key)
                        let epIdx = launch.episodeNum.flatMap { n in eps.firstIndex(where: { $0.ordinal == n }) } ?? 0
                        Task {
                            await api.sendAnalyticsEvent(
                                event: "balancer_failover",
                                source: currentLabel,
                                uid: launch.item.stableUid,
                                title: launch.title
                            )
                        }
                        showToast("Авто-переключение источника: \(stName)…")
                        playEmbedEpisode(launch.item, studio: stName, index: epIdx, episodesOverride: eps, resumeSec: safePos)
                        return true
                    }
                }
            }
            return false
        }

        return false
    }

    // MARK: - Kino-Passport & Wrapped (v3.4.0)

    func openWrapped2026() {
        showWrapped2026 = true
        Task { await loadUserWrapped(force: false) }
    }

    func loadUserWrapped(force: Bool = false) async {
        if !force && wrappedData != nil { return }
        wrappedLoading = true
        wrappedError = nil
        defer { wrappedLoading = false }
        do {
            let res = try await api.fetchProfileWrapped()
            if res.ok == false {
                wrappedError = res.error ?? "Не удалось загрузить Кино-паспорт"
            } else {
                wrappedData = res
            }
        } catch {
            wrappedError = error.localizedDescription
        }
    }

    // MARK: - Family Profiles Switcher (v3.3.0)

    func loadFamilyProfiles() async {
        guard isLoggedIn else { return }
        familyProfilesLoading = true
        defer { familyProfilesLoading = false }
        do {
            let res = try await api.fetchFamilyProfiles()
            if res.ok != false {
                familyProfiles = res.profiles ?? []
                if let aid = res.active_profile_id, !aid.isEmpty {
                    activeFamilyProfileId = aid
                }
            }
        } catch {
            // Quiet background failure
        }
    }

    func switchFamilyProfile(profileId: String, pin: String = "") async -> FamilyProfilesResponse? {
        do {
            let res = try await api.switchFamilyProfile(profileId: profileId, pin: pin)
            if res.ok == true {
                familyProfiles = res.profiles ?? familyProfiles
                let nextId = res.active_profile_id ?? profileId
                activeFamilyProfileId = nextId
                if let switched = familyProfiles.first(where: { $0.id == nextId }) {
                    let wantKids = switched.is_kids == true
                    let targetAge = wantKids ? max(6, switched.age_limit ?? 12) : 0
                    if kidsMode != wantKids || ageLimit != targetAge {
                        applyKidsSettings(mode: wantKids, tier: wantKids ? "9-12" : kidsTier, newAge: targetAge)
                    } else {
                        showToast("Профиль переключён: \(switched.name)")
                    }
                } else {
                    showToast("Профиль переключён")
                }
            } else if res.pin_required != true, let err = res.error, !err.isEmpty {
                showToast(err)
            }
            return res
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    func createFamilyProfile(
        name: String,
        avatarIcon: String,
        avatarColor: String,
        isKids: Bool,
        ageLimit: Int = 12,
        pin: String = ""
    ) async -> FamilyProfilesResponse? {
        do {
            let res = try await api.createFamilyProfile(
                name: name,
                avatarIcon: avatarIcon,
                avatarColor: avatarColor,
                isKids: isKids,
                ageLimit: ageLimit,
                pin: pin
            )
            if res.ok == true {
                familyProfiles = res.profiles ?? familyProfiles
                if let aid = res.active_profile_id, !aid.isEmpty {
                    activeFamilyProfileId = aid
                }
                showToast("Профиль «\(name)» создан")
            } else if let err = res.error, !err.isEmpty {
                showToast(err)
            }
            return res
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    func deleteFamilyProfile(profileId: String) async -> FamilyProfilesResponse? {
        do {
            let res = try await api.deleteFamilyProfile(profileId: profileId)
            if res.ok == true {
                familyProfiles = res.profiles ?? familyProfiles
                if let aid = res.active_profile_id, !aid.isEmpty {
                    activeFamilyProfileId = aid
                }
                showToast("Профиль удалён")
            } else if let err = res.error, !err.isEmpty {
                showToast(err)
            }
            return res
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    // MARK: - Shared Watch Clubs ("Кино-клубы") (v3.3.0)

    func loadWatchClubs() async {
        guard isLoggedIn else { return }
        watchClubsLoading = true
        defer { watchClubsLoading = false }
        do {
            let res = try await api.fetchWatchClubs()
            if res.ok != false {
                watchClubs = res.clubs ?? []
            }
        } catch {
            // Quiet background failure
        }
    }

    func createWatchClub(name: String) async -> String? {
        do {
            let res = try await api.createWatchClub(name: name)
            if res.ok == true {
                watchClubs = res.clubs ?? watchClubs
                let code = res.code ?? ""
                showToast(code.isEmpty ? "Кино-клуб создан" : "Кино-клуб создан · код \(code)")
                return code
            } else if let err = res.error, !err.isEmpty {
                showToast(err)
            }
        } catch {
            showToast(error.localizedDescription)
        }
        return nil
    }

    func joinWatchClub(code: String) async -> Bool {
        do {
            let res = try await api.joinWatchClub(code: code)
            if res.ok == true {
                watchClubs = res.clubs ?? watchClubs
                showToast("Вы присоединились к Кино-клубу")
                return true
            } else if let err = res.error, !err.isEmpty {
                showToast(err)
            }
        } catch {
            showToast(error.localizedDescription)
        }
        return false
    }

    func leaveWatchClub(code: String) async {
        do {
            let res = try await api.leaveWatchClub(code: code)
            if res.ok == true {
                watchClubs = res.clubs ?? watchClubs
                showToast("Вы покинули Кино-клуб")
            } else if let err = res.error, !err.isEmpty {
                showToast(err)
            }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    func addTitleToWatchClub(code: String, item: CatalogItem) async {
        do {
            let res = try await api.addTitleToWatchClub(code: code, item: item)
            if res.ok == true {
                watchClubs = res.clubs ?? watchClubs
                showToast("Добавлено в Кино-клуб")
            } else if let err = res.error, !err.isEmpty {
                showToast(err)
            }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    func voteWatchClubTitle(code: String, uid: String) async {
        do {
            let res = try await api.voteWatchClubTitle(code: code, uid: uid)
            if res.ok == true {
                watchClubs = res.clubs ?? watchClubs
            } else if let err = res.error, !err.isEmpty {
                showToast(err)
            }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    func removeTitleFromWatchClub(code: String, uid: String) async {
        do {
            let res = try await api.removeTitleFromWatchClub(code: code, uid: uid)
            if res.ok == true {
                watchClubs = res.clubs ?? watchClubs
                showToast("Удалено из Кино-клуба")
            } else if let err = res.error, !err.isEmpty {
                showToast(err)
            }
        } catch {
            showToast(error.localizedDescription)
        }
    }
}
