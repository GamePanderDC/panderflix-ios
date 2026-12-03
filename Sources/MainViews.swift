import SwiftUI

struct RootContentView: View {
    @EnvironmentObject var vm: MainViewModel

    var body: some View {
        ZStack {
            if vm.isLoggedIn {
                MainTabView()
            } else {
                LoginView()
            }

            if vm.startingPlay {
                ZStack {
                    Color.black.opacity(0.60).ignoresSafeArea()
                    LiquidGlassCard(cornerRadius: 20) {
                        VStack(spacing: 12) {
                            ProgressView()
                                .tint(PfColors.accent)
                                .scaleEffect(1.2)
                            Text("Запуск потока…")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 28)
                        .padding(.vertical, 22)
                    }
                }
                .transition(.opacity)
            }

            if let toast = vm.toastText, !toast.isEmpty {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 1))
                        .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
                        .padding(.bottom, vm.isLoggedIn ? 86 : 36)
                }
                .allowsHitTesting(false)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: vm.toastText)
        .sheet(item: $vm.activeDetailItem) { item in
            DetailView(item: item)
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .fullScreenCover(item: $vm.playerLaunch) { launch in
            PlayerView(launch: launch)
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
    }
}

// MARK: - Login

struct LoginView: View {
    @EnvironmentObject var vm: MainViewModel
    @State private var serverUrl: String = ""
    @State private var username: String = ""
    @State private var password: String = ""
    @State private var inviteCode: String = ""
    @State private var isRegisterMode: Bool = false
    @State private var loading: Bool = false
    @State private var errorText: String? = nil

    var body: some View {
        LiquidGlassBackdrop {
            ScrollView {
                VStack(spacing: 24) {
                    Spacer(minLength: 42)

                    VStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(PfColors.accent.opacity(0.22))
                                .frame(width: 76, height: 76)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                                        .stroke(PfColors.accent.opacity(0.6), lineWidth: 1.5)
                                )
                            Image(systemName: "play.fill")
                                .font(.system(size: 32, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        Text("PanderFlix")
                            .font(.system(size: 32, weight: .heavy))
                            .foregroundStyle(.white)
                        Text("Онлайн-кинотеатр и медиатека")
                            .font(.system(size: 14))
                            .foregroundStyle(PfColors.textSecondary)
                    }

                    LiquidGlassCard(cornerRadius: 24) {
                        VStack(spacing: 14) {
                            HStack(spacing: 8) {
                                ModeTabPill(title: "Вход", active: !isRegisterMode) {
                                    isRegisterMode = false
                                    errorText = nil
                                }
                                ModeTabPill(title: "Регистрация", active: isRegisterMode) {
                                    isRegisterMode = true
                                    errorText = nil
                                }
                            }

                            AuthField(title: "Сервер", text: $serverUrl, placeholder: "https://kino.gamepander.ru", isSecure: false)
                                .textInputAutocapitalization(.never)
                                .keyboardType(.URL)
                                .autocorrectionDisabled()

                            AuthField(title: "Логин", text: $username, placeholder: "Имя пользователя", isSecure: false)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()

                            AuthField(title: "Пароль", text: $password, placeholder: "••••••••", isSecure: true)

                            if isRegisterMode {
                                AuthField(title: "Инвайт-код", text: $inviteCode, placeholder: "Код приглашения", isSecure: false)
                                    .textInputAutocapitalization(.characters)
                                    .autocorrectionDisabled()
                            }

                            if let err = errorText, !err.isEmpty {
                                Text(err)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.45))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            Button {
                                submit()
                            } label: {
                                HStack {
                                    if loading {
                                        ProgressView().tint(.white)
                                    } else {
                                        Text(isRegisterMode ? "Создать аккаунт" : "Войти")
                                            .font(.system(size: 16, weight: .bold))
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .foregroundStyle(.white)
                                .background(PfColors.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .disabled(loading || username.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)
                            .padding(.top, 4)
                        }
                        .padding(20)
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 40)
            }
        }
        .onAppear {
            if serverUrl.isEmpty {
                serverUrl = vm.store.loadSession().serverUrl
            }
        }
    }

    private func submit() {
        errorText = nil
        loading = true
        let srv = serverUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let usr = username.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            defer { loading = false }
            do {
                if isRegisterMode {
                    try await vm.register(server: srv, user: usr, pass: password, invite: inviteCode.trimmingCharacters(in: .whitespacesAndNewlines))
                } else {
                    try await vm.login(server: srv, user: usr, pass: password)
                }
            } catch {
                errorText = error.localizedDescription
            }
        }
    }
}

private struct ModeTabPill: View {
    let title: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(active ? PfColors.accent.opacity(0.85) : Color.white.opacity(0.06))
                )
        }
        .buttonStyle(.plain)
    }
}

private struct AuthField: View {
    let title: String
    @Binding var text: String
    let placeholder: String
    let isSecure: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(PfColors.textSecondary)
            Group {
                if isSecure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .font(.system(size: 15))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
        }
    }
}

// MARK: - Main Tabs

struct MainTabView: View {
    @EnvironmentObject var vm: MainViewModel

    var body: some View {
        LiquidGlassBackdrop {
            ZStack(alignment: .bottom) {
                Group {
                    switch vm.selectedTab {
                    case .home:
                        HomeView()
                    case .search:
                        SearchView()
                    case .favorites:
                        FavoritesView()
                    case .downloads:
                        DownloadsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Floating Liquid Glass Tab Bar
                HStack(spacing: 4) {
                    ForEach(AppTab.allCases, id: \.self) { tab in
                        let selected = vm.selectedTab == tab
                        Button {
                            vm.selectedTab = tab
                        } label: {
                            VStack(spacing: 3) {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: tab.icon)
                                        .font(.system(size: 18, weight: selected ? .bold : .medium))
                                    if tab == .downloads {
                                        let activeCnt = vm.offline.entries.filter { $0.status == "DOWNLOADING" || $0.status == "PREPARING" || $0.status == "QUEUED" }.count
                                        if activeCnt > 0 {
                                            Text("\(activeCnt)")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 4)
                                                .background(PfColors.accent, in: Capsule())
                                                .offset(x: 8, y: -4)
                                        }
                                    }
                                }
                                Text(tab.rawValue)
                                    .font(.system(size: 10.5, weight: selected ? .bold : .medium))
                            }
                            .foregroundStyle(selected ? .white : PfColors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                Capsule().fill(selected ? PfColors.accent.opacity(0.32) : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject var vm: MainViewModel
    @State private var showProfileSheet = false
    @State private var showPartySheet = false
    @State private var partyCodeInput = ""

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                // Header
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("PanderFlix")
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(.white)
                        Text(vm.username.isEmpty ? "Онлайн-кинотеатр" : "Профиль: \(vm.username)")
                            .font(.system(size: 12.5))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                    Spacer()
                    IconCircleButton(icon: "person.2.fill") { showPartySheet = true }
                    IconCircleButton(icon: "slider.horizontal.3") { showProfileSheet = true }
                    IconCircleButton(icon: "rectangle.portrait.and.arrow.right") { vm.logout() }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)

                // Incoming Handoff Banner
                if let h = vm.incomingHandoff, let item = h.item {
                    LiquidGlassCard(cornerRadius: 18) {
                        HStack(spacing: 12) {
                            Image(systemName: "tv.and.hifispeaker.fill")
                                .font(.system(size: 22))
                                .foregroundStyle(PfColors.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Продолжить с \(h.source_device ?? "другого устройства")")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(PfColors.accent)
                                Text(item.displayTitle)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                            }
                            Spacer()
                            GlassPillButton(title: "Открыть", icon: "play.fill", primary: true) {
                                vm.acceptHandoff(h)
                            }
                        }
                        .padding(14)
                    }
                    .padding(.horizontal, 16)
                }

                // Hero Slider
                if !vm.heroSlides.isEmpty {
                    TabView {
                        ForEach(vm.heroSlides.prefix(8), id: \.stableUid) { slide in
                            HeroSlideCard(item: slide, api: vm.api) {
                                vm.openDetail(slide)
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                    .frame(height: 230)
                    .tabViewStyle(.page(indexDisplayMode: .automatic))
                } else if vm.homeLoading {
                    HStack {
                        Spacer()
                        ProgressView().tint(PfColors.accent)
                        Spacer()
                    }
                    .frame(height: 160)
                }

                // Continue Watching
                if !vm.continueItems.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Продолжить просмотр")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)

                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 12) {
                                ForEach(vm.continueItems) { cw in
                                    ContinueCard(entry: cw, api: vm.api) {
                                        vm.resumeContinue(cw)
                                    } onDelete: {
                                        Task {
                                            await vm.api.removeContinueWatching(uid: cw.uid)
                                            vm.continueItems.removeAll { $0.id == cw.id }
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                }

                // Catalog Sections
                ForEach(vm.homeSections) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(section.title)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)

                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(alignment: .top, spacing: 12) {
                                ForEach(section.items, id: \.stableUid) { item in
                                    Button {
                                        vm.openDetail(item)
                                    } label: {
                                        PosterCardView(item: item, api: vm.api, width: 122)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                }
            }
            .padding(.bottom, 96)
        }
        .refreshable {
            await vm.refreshHome()
        }
        .sheet(isPresented: $showProfileSheet) {
            ProfilePrefsSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showPartySheet) {
            WatchPartyJoinSheet(code: $partyCodeInput) { code in
                showPartySheet = false
                vm.joinParty(code: code)
            }
            .preferredColorScheme(.dark)
        }
    }
}

private struct IconCircleButton: View {
    let icon: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(PfColors.glassBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct HeroSlideCard: View {
    let item: CatalogItem
    let api: PanderFlixAPI
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .bottomLeading) {
                AsyncImage(url: api.resolveImageUrl(item.backdrop ?? item.poster, width: 780)) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().scaledToFill()
                    default:
                        Color.white.opacity(0.08)
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 220, maxHeight: 220)
                .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.45), .black.opacity(0.92)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(item.typeDisplay.uppercased())
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(PfColors.accent.opacity(0.85), in: Capsule())

                        if !item.yearText.isEmpty {
                            Text(item.yearText)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        if !item.ratingText.isEmpty {
                            HStack(spacing: 3) {
                                Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(.yellow)
                                Text(item.ratingText).font(.system(size: 12, weight: .bold))
                            }
                            .foregroundStyle(.white)
                        }
                    }

                    Text(item.displayTitle)
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineLimit(2)

                    if let ov = item.overview, !ov.isEmpty {
                        Text(ov)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(2)
                    }
                }
                .padding(16)
            }
            .frame(height: 220)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct ContinueCard: View {
    let entry: ContinueWatchingEntry
    let api: PanderFlixAPI
    let onTap: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 6) {
                    ZStack(alignment: .bottomLeading) {
                        AsyncImage(url: api.resolveImageUrl(entry.item?.backdrop ?? entry.item?.poster, width: 400)) { phase in
                            switch phase {
                            case .success(let img): img.resizable().scaledToFill()
                            default: Color.white.opacity(0.08)
                            }
                        }
                        .frame(width: 196, height: 110)
                        .clipped()

                        LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 16))
                                    .foregroundStyle(PfColors.accent)
                                Text(formatSecondsClock(entry.resolvedPos))
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            let dur = max(1.0, entry.duration ?? 1.0)
                            let pct = min(1.0, max(0.04, entry.resolvedPos / dur))
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.white.opacity(0.25))
                                    Capsule().fill(PfColors.accent).frame(width: g.size.width * pct)
                                }
                            }
                            .frame(height: 3.5)
                        }
                        .padding(8)
                    }
                    .frame(width: 196, height: 110)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.15), lineWidth: 1))

                    Text(entry.resolvedTitle)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .frame(width: 196, alignment: .leading)

                    if let sub = entry.subtitle, !sub.isEmpty {
                        Text(sub)
                            .font(.system(size: 11))
                            .foregroundStyle(PfColors.textSecondary)
                            .lineLimit(1)
                            .frame(width: 196, alignment: .leading)
                    }
                }

                Button(action: onDelete) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.white.opacity(0.85), .black.opacity(0.55))
                }
                .buttonStyle(.plain)
                .padding(6)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Search

struct SearchView: View {
    @EnvironmentObject var vm: MainViewModel
    @State private var query: String = ""
    @State private var debounceTask: Task<Void, Never>? = nil

    private let cols = [
        GridItem(.adaptive(minimum: 108, maximum: 150), spacing: 12)
    ]

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(PfColors.textSecondary)
                TextField("Фильмы, сериалы, аниме, актёры…", text: $query)
                    .font(.system(size: 15))
                    .foregroundStyle(.white)
                    .submitLabel(.search)
                    .onSubmit {
                        Task { await vm.runSearch(query: query) }
                    }
                    .onChange(of: query) { val in
                        debounceTask?.cancel()
                        debounceTask = Task {
                            try? await Task.sleep(nanoseconds: 420_000_000)
                            if !Task.isCancelled {
                                await vm.runSearch(query: val)
                            }
                        }
                    }
                if !query.isEmpty {
                    Button {
                        query = ""
                        vm.searchResults = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(PfColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
            .padding(.horizontal, 16)
            .padding(.top, 12)

            if vm.searchLoading {
                Spacer()
                ProgressView().tint(PfColors.accent)
                Spacer()
            } else if vm.searchResults.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "film.stack")
                        .font(.system(size: 38))
                        .foregroundStyle(PfColors.textSecondary)
                    Text(query.count < 2 ? "Введите название, актёра или режиссёра" : "Ничего не найдено")
                        .font(.system(size: 14))
                        .foregroundStyle(PfColors.textSecondary)
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(vm.searchResults, id: \.stableUid) { item in
                            Button {
                                vm.openDetail(item)
                            } label: {
                                PosterCardView(item: item, api: vm.api, width: 108)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 96)
                }
            }
        }
    }
}

// MARK: - Favorites

struct FavoritesView: View {
    @EnvironmentObject var vm: MainViewModel
    private let cols = [
        GridItem(.adaptive(minimum: 108, maximum: 150), spacing: 12)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Избранное")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(vm.favorites.count)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PfColors.textSecondary)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            if vm.favorites.isEmpty {
                Spacer()
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "heart")
                            .font(.system(size: 38))
                            .foregroundStyle(PfColors.textSecondary)
                        Text("Список избранного пуст")
                            .font(.system(size: 14))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                    Spacer()
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(vm.favorites, id: \.stableUid) { item in
                            Button {
                                vm.openDetail(item)
                            } label: {
                                PosterCardView(item: item, api: vm.api, width: 108)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 96)
                }
                .refreshable {
                    await vm.refreshHome()
                }
            }
        }
    }
}

// MARK: - Downloads

struct DownloadsView: View {
    @EnvironmentObject var vm: MainViewModel

    private var groupedEntries: [(key: String, title: String, items: [OfflineDownloadItem])] {
        let map = Dictionary(grouping: vm.offline.entries) { $0.groupKey }
        return map.map { key, items in
            let sorted = items.sorted { $0.episodeNum < $1.episodeNum }
            let title = sorted.first?.title ?? "Загрузка"
            return (key: key, title: title, items: sorted)
        }
        .sorted { ($0.items.first?.addedAt ?? 0) > ($1.items.first?.addedAt ?? 0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Офлайн-загрузки")
                        .font(.system(size: 26, weight: .heavy))
                        .foregroundStyle(.white)
                    Spacer()
                    if !vm.offline.entries.isEmpty {
                        Button("Очистить") {
                            vm.offline.clearAll()
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.45))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                // Smart Offline Settings
                LiquidGlassCard(cornerRadius: 18) {
                    VStack(spacing: 12) {
                        HStack {
                            Image(systemName: vm.offline.isUnmetered ? "wifi" : "antenna.radiowaves.left.and.right")
                                .foregroundStyle(vm.offline.isUnmetered ? Color.green : Color.orange)
                            Text(vm.offline.isUnmetered ? "Безлимитная сеть / Wi-Fi" : "Мобильная сеть (ограничено)")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                        }

                        Divider().overlay(Color.white.opacity(0.12))

                        Toggle("Только по Wi-Fi", isOn: Binding(
                            get: { vm.wifiOnlyDownloads },
                            set: { _ in vm.toggleWifiOnly() }
                        ))
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                        .tint(PfColors.accent)

                        Toggle("Удалять просмотренные серии", isOn: Binding(
                            get: { vm.smartAutoDeleteWatched },
                            set: { _ in vm.toggleSmartAutoDelete() }
                        ))
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                        .tint(PfColors.accent)

                        Toggle("Автоскачивание следующей серии", isOn: Binding(
                            get: { vm.smartAutoDownloadNext },
                            set: { _ in vm.toggleSmartAutoNext() }
                        ))
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                        .tint(PfColors.accent)
                    }
                    .padding(14)
                }
                .padding(.horizontal, 16)

                if groupedEntries.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "arrow.down.circle")
                            .font(.system(size: 38))
                            .foregroundStyle(PfColors.textSecondary)
                        Text("Нет скачанных фильмов или серий")
                            .font(.system(size: 14))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 48)
                } else {
                    ForEach(groupedEntries, id: \.key) { grp in
                        LiquidGlassCard(cornerRadius: 18) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(grp.title)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.white)

                                ForEach(grp.items) { entry in
                                    DownloadRowView(entry: entry, group: grp.items)
                                        .environmentObject(vm)
                                }
                            }
                            .padding(14)
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            .padding(.bottom, 96)
        }
    }
}

private struct DownloadRowView: View {
    @EnvironmentObject var vm: MainViewModel
    let entry: OfflineDownloadItem
    let group: [OfflineDownloadItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.subtitle.isEmpty ? entry.title : entry.subtitle)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(entry.error.isEmpty ? entry.stage : entry.error)
                        .font(.system(size: 11.5))
                        .foregroundStyle(entry.status == "FAILED" ? Color(red: 1.0, green: 0.45, blue: 0.45) : PfColors.textSecondary)
                        .lineLimit(1)
                }
                Spacer()

                if entry.status == "COMPLETED" {
                    Button {
                        vm.playOffline(entry, group: group)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.white)
                            .padding(9)
                            .background(PfColors.accent, in: Circle())
                    }
                    .buttonStyle(.plain)
                } else if entry.status == "DOWNLOADING" || entry.status == "PREPARING" || entry.status == "QUEUED" {
                    Button {
                        vm.offline.pause(entry.id)
                    } label: {
                        Image(systemName: "pause.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.white)
                            .padding(9)
                            .background(Color.white.opacity(0.14), in: Circle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        vm.offline.resume(entry.id)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13))
                            .foregroundStyle(.white)
                            .padding(9)
                            .background(PfColors.accent.opacity(0.85), in: Circle())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    vm.offline.delete(entry.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(9)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }

            if entry.status == "DOWNLOADING" || entry.status == "PREPARING" {
                ProgressView(value: min(1.0, max(0.0, entry.progress)))
                    .tint(PfColors.accent)
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Sheets (Profile Prefs & Party Join)

private struct ProfilePrefsSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var voice: String = ""
    @State private var quality: String = ""
    @State private var origSub: Bool = false

    private let qualities = ["", "1080p", "4k", "720p"]

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                Form {
                    Section("Предпочтения подбора торрентов") {
                        TextField("Озвучка (например: AniLiberty, HDRezka, Дубляж)", text: $voice)
                        Picker("Качество", selection: $quality) {
                            Text("Авто").tag("")
                            Text("1080p").tag("1080p")
                            Text("4K / 2160p").tag("4k")
                            Text("720p").tag("720p")
                        }
                        Toggle("Предпочитать оригинал + русские субтитры", isOn: $origSub)
                    }
                }
                .scrollContentBackground(.hidden)
                .navigationTitle("Профиль")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Сохранить") {
                            vm.saveProfilePrefs(voice: voice.trimmingCharacters(in: .whitespaces), quality: quality, origSub: origSub)
                            dismiss()
                        }
                    }
                }
            }
        }
        .onAppear {
            voice = vm.defaultVoice
            quality = vm.defaultQuality
            origSub = vm.preferOrigSub
        }
    }
}

private struct WatchPartyJoinSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var code: String
    let onJoin: (String) -> Void

    var body: some View {
        LiquidGlassBackdrop {
            VStack(spacing: 18) {
                Text("Watch Party")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(.white)
                Text("Введите 6-значный код комнаты, чтобы смотреть синхронно")
                    .font(.system(size: 13.5))
                    .foregroundStyle(PfColors.textSecondary)
                    .multilineTextAlignment(.center)

                TextField("КОД КОМНАТЫ", text: $code)
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                HStack(spacing: 12) {
                    GlassPillButton(title: "Отмена") { dismiss() }
                    GlassPillButton(title: "Войти", icon: "person.2.fill", primary: true) {
                        onJoin(code)
                    }
                }
            }
            .padding(24)
        }
        .presentationDetents([.height(270)])
    }
}

// MARK: - Detail Screen

struct DetailView: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss
    let item: CatalogItem

    @State private var torrentFilter: String = "all" // all | ru | 4k | 1080
    private let aniQualities = ["1080p", "720p", "480p"]

    private var filteredTorrents: [TorrentRelease] {
        vm.detailTorrents.filter { r in
            switch torrentFilter {
            case "ru": return r.is_ru == true
            case "4k": return (r.quality ?? "").lowercased().contains("4k") || (r.quality ?? "").lowercased().contains("2160")
            case "1080": return (r.quality ?? "").lowercased().contains("1080")
            default: return true
            }
        }
    }

    var body: some View {
        LiquidGlassBackdrop {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Backdrop + Close + Poster Header
                    ZStack(alignment: .topTrailing) {
                        ZStack(alignment: .bottomLeading) {
                            AsyncImage(url: vm.api.resolveImageUrl(vm.detailExtras?.backdrop ?? item.backdrop ?? item.poster, width: 780)) { phase in
                                switch phase {
                                case .success(let img): img.resizable().scaledToFill()
                                default: Color.white.opacity(0.08)
                                }
                            }
                            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 240, maxHeight: 240)
                            .clipped()

                            LinearGradient(
                                colors: [.clear, PfColors.bgTop.opacity(0.85), PfColors.bgTop],
                                startPoint: .top,
                                endPoint: .bottom
                            )

                            HStack(alignment: .bottom, spacing: 14) {
                                AsyncImage(url: vm.api.resolveImageUrl(item.poster, width: 400)) { phase in
                                    switch phase {
                                    case .success(let img): img.resizable().scaledToFill()
                                    default: Color.white.opacity(0.1)
                                    }
                                }
                                .frame(width: 96, height: 142)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.25), lineWidth: 1))

                                VStack(alignment: .leading, spacing: 6) {
                                    Text(item.displayTitle)
                                        .font(.system(size: 20, weight: .heavy))
                                        .foregroundStyle(.white)
                                        .lineLimit(3)
                                    if let orig = item.original_title, !orig.isEmpty, orig != item.displayTitle {
                                        Text(orig)
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(PfColors.textSecondary)
                                            .lineLimit(1)
                                    }
                                    HStack(spacing: 8) {
                                        if !item.yearText.isEmpty {
                                            Text(item.yearText).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                                        }
                                        if !item.ratingText.isEmpty {
                                            HStack(spacing: 3) {
                                                Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(.yellow)
                                                Text(item.ratingText).font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                                            }
                                        }
                                        if let rt = vm.detailExtras?.runtime, !rt.isEmpty {
                                            Text(rt).font(.system(size: 12)).foregroundStyle(PfColors.textSecondary)
                                        }
                                    }
                                }
                            }
                            .padding(16)
                        }

                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 34)
                                .background(.ultraThinMaterial, in: Circle())
                                .overlay(Circle().stroke(PfColors.glassBorder, lineWidth: 1))
                        }
                        .padding(14)
                    }

                    // Action Buttons
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            if !vm.detailTorrents.isEmpty {
                                GlassPillButton(title: "Быстрый старт", icon: "bolt.fill", primary: true) {
                                    vm.quickPlayBestTorrent(item, torrents: vm.detailTorrents)
                                }
                            }
                            let fav = vm.isFavorited(item)
                            GlassPillButton(title: fav ? "В избранном" : "В избранное", icon: fav ? "heart.fill" : "heart") {
                                vm.toggleFavorite(item)
                            }
                            GlassPillButton(title: "На ТВ", icon: "tv") {
                                vm.sendToTv(item)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    // Synopsis & Cast
                    if let ov = item.overview, !ov.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            if let genres = vm.detailExtras?.genres ?? item.genres, !genres.isEmpty {
                                Text(genres.joined(separator: " · "))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(PfColors.accent)
                            }
                            Text(ov)
                                .font(.system(size: 13.5))
                                .foregroundStyle(.white.opacity(0.86))
                                .lineSpacing(3)
                            if let dir = vm.detailExtras?.director, !dir.isEmpty {
                                Text("Режиссёр: \(dir)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                            if let cast = vm.detailExtras?.cast, !cast.isEmpty {
                                Text("В ролях: \(cast.prefix(6).joined(separator: ", "))")
                                    .font(.system(size: 12))
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    // AniLiberty Section
                    if vm.detailLoadingFast {
                        HStack(spacing: 10) {
                            ProgressView().tint(PfColors.accent)
                            Text("Загружаем серии AniLiberty…")
                                .font(.system(size: 13))
                                .foregroundStyle(PfColors.textSecondary)
                        }
                        .padding(.horizontal, 16)
                    } else if let ani = vm.detailAni, !ani.episodes.isEmpty {
                        LiquidGlassCard(cornerRadius: 20) {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text("AniLiberty (\(ani.episodes.count) сер.)")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Button {
                                        enqueueAllAni(ani)
                                    } label: {
                                        Label("Скачать все", systemImage: "arrow.down.circle.fill")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(PfColors.accent)
                                    }
                                    .buttonStyle(.plain)
                                }

                                HStack(spacing: 6) {
                                    ForEach(aniQualities, id: \.self) { q in
                                        let active = vm.aniQuality == q
                                        Button {
                                            vm.aniQuality = q
                                        } label: {
                                            Text(q)
                                                .font(.system(size: 12.5, weight: .bold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 6)
                                                .background(
                                                    Capsule().fill(active ? PfColors.accent : Color.white.opacity(0.08))
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                let epCols = [GridItem(.adaptive(minimum: 64, maximum: 88), spacing: 8)]
                                LazyVGrid(columns: epCols, spacing: 8) {
                                    ForEach(Array(ani.episodes.enumerated()), id: \.element.id) { idx, ep in
                                        let dlId = "ani:\(item.stableUid):\(ep.ordinal):\(vm.aniQuality)"
                                        let saved = vm.offline.findCompleted(dlId) != nil
                                        HStack(spacing: 4) {
                                            Button {
                                                vm.playAniLiberty(item, src: ani, index: idx)
                                            } label: {
                                                Text("\(ep.ordinal)")
                                                    .font(.system(size: 13.5, weight: .bold))
                                                    .foregroundStyle(.white)
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 8)
                                            }
                                            .buttonStyle(.plain)

                                            Button {
                                                let url = ep.streams[vm.aniQuality] ?? ep.streams.values.first ?? ""
                                                if !url.isEmpty {
                                                    if vm.offline.enqueue(id: dlId, groupKey: item.stableUid, uid: item.stableUid, title: item.displayTitle, subtitle: "Серия \(ep.ordinal)", type: "anime", episodeNum: ep.ordinal, mode: "aniliberty", url: url, posterUrl: item.poster ?? "", quality: vm.aniQuality) {
                                                        vm.showToast("Добавлено в очередь: серия \(ep.ordinal)")
                                                    }
                                                }
                                            } label: {
                                                Image(systemName: saved ? "checkmark.circle.fill" : "arrow.down.circle")
                                                    .font(.system(size: 13))
                                                    .foregroundStyle(saved ? Color.green : PfColors.textSecondary)
                                                    .padding(.trailing, 6)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
                                    }
                                }
                            }
                            .padding(14)
                        }
                        .padding(.horizontal, 16)
                    }

                    // Opened Torrent Pack Files
                    if let pack = vm.detailPack, !pack.files.isEmpty {
                        LiquidGlassCard(cornerRadius: 20) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(pack.title ?? "Файлы торрента")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(2)
                                    Spacer()
                                    if pack.files.count > 1 {
                                        Button("Скачать все") {
                                            enqueueAllPack(pack)
                                        }
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(PfColors.accent)
                                    }
                                }

                                ForEach(pack.files) { f in
                                    let dlId = "tor:\(pack.hash):\(f.id)"
                                    let saved = vm.offline.findCompleted(dlId) != nil
                                    HStack(spacing: 10) {
                                        Button {
                                            Task {
                                                await vm.startTorrentPlayback(item: item, hash: pack.hash, files: pack.files, file: f)
                                            }
                                        } label: {
                                            HStack {
                                                Image(systemName: "play.fill")
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(PfColors.accent)
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(f.episode != nil ? "Серия \(f.episode!) · \(f.name)" : f.name)
                                                        .font(.system(size: 13, weight: .semibold))
                                                        .foregroundStyle(.white)
                                                        .lineLimit(2)
                                                    if f.size > 0 {
                                                        Text(formatBytesShort(f.size))
                                                            .font(.system(size: 11))
                                                            .foregroundStyle(PfColors.textSecondary)
                                                    }
                                                }
                                                Spacer()
                                            }
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            if vm.offline.enqueue(id: dlId, groupKey: item.stableUid, uid: item.stableUid, title: item.displayTitle, subtitle: f.episode != nil ? "Серия \(f.episode!)" : f.name, type: item.type ?? "movie", episodeNum: f.episode ?? 0, mode: "torrent", hash: pack.hash, fileId: f.id, posterUrl: item.poster ?? "") {
                                                vm.showToast("Торрент-файл добавлен в загрузки")
                                            }
                                        } label: {
                                            Image(systemName: saved ? "checkmark.circle.fill" : "arrow.down.circle")
                                                .font(.system(size: 18))
                                                .foregroundStyle(saved ? Color.green : PfColors.textSecondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(10)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                            .padding(14)
                        }
                        .padding(.horizontal, 16)
                    }

                    // Torrents List
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Торрент-раздачи")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(.white)
                            Spacer()
                            if vm.detailLoadingTorrents {
                                ProgressView().tint(PfColors.accent)
                            }
                        }
                        .padding(.horizontal, 16)

                        if !vm.detailTorrents.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    FilterChip(title: "Все (\(vm.detailTorrents.count))", active: torrentFilter == "all") { torrentFilter = "all" }
                                    FilterChip(title: "RU", active: torrentFilter == "ru") { torrentFilter = "ru" }
                                    FilterChip(title: "4K", active: torrentFilter == "4k") { torrentFilter = "4k" }
                                    FilterChip(title: "1080p", active: torrentFilter == "1080") { torrentFilter = "1080" }
                                }
                                .padding(.horizontal, 16)
                            }
                        }

                        if !vm.detailLoadingTorrents && filteredTorrents.isEmpty {
                            Text("Раздачи по выбранному фильтру не найдены")
                                .font(.system(size: 13))
                                .foregroundStyle(PfColors.textSecondary)
                                .padding(.horizontal, 16)
                        } else {
                            ForEach(filteredTorrents) { rel in
                                Button {
                                    vm.openTorrent(item, release: rel, autoPlayMulti: false)
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(rel.title)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .multilineTextAlignment(.leading)

                                        HStack(spacing: 8) {
                                            if let q = rel.quality, !q.isEmpty {
                                                BadgeText(text: q, color: PfColors.accent)
                                            }
                                            if let s = rel.seeders {
                                                BadgeText(text: "↑ \(s)", color: s > 5 ? .green : .orange)
                                            }
                                            if let sz = rel.size, sz > 0 {
                                                Text(formatBytesShort(sz))
                                                    .font(.system(size: 11.5))
                                                    .foregroundStyle(PfColors.textSecondary)
                                            }
                                            if let voices = rel.voices, !voices.isEmpty {
                                                Text(voices.prefix(2).joined(separator: ", "))
                                                    .font(.system(size: 11.5))
                                                    .foregroundStyle(PfColors.textSecondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .padding(.horizontal, 16)
                            }
                        }
                    }

                    // Franchise & Similar
                    if let fr = vm.detailExtras?.franchise, !fr.isEmpty {
                        RelatedShelf(title: "Франшиза", items: fr, api: vm.api) { vm.openDetail($0) }
                    }
                    if let sim = vm.detailExtras?.similar, !sim.isEmpty {
                        RelatedShelf(title: "Похожее", items: sim, api: vm.api) { vm.openDetail($0) }
                    }
                }
                .padding(.bottom, 36)
            }
        }
    }

    private func enqueueAllAni(_ ani: AniLibertySource) {
        var added = 0
        for ep in ani.episodes {
            let url = ep.streams[vm.aniQuality] ?? ep.streams.values.first ?? ""
            guard !url.isEmpty else { continue }
            let dlId = "ani:\(item.stableUid):\(ep.ordinal):\(vm.aniQuality)"
            if vm.offline.enqueue(id: dlId, groupKey: item.stableUid, uid: item.stableUid, title: item.displayTitle, subtitle: "Серия \(ep.ordinal)", type: "anime", episodeNum: ep.ordinal, mode: "aniliberty", url: url, posterUrl: item.poster ?? "", quality: vm.aniQuality) {
                added += 1
            }
        }
        vm.showToast(added > 0 ? "Добавлено в очередь: \(added) сер." : "Все серии уже скачаны или в очереди")
    }

    private func enqueueAllPack(_ pack: TorrentOpenResponse) {
        var added = 0
        for f in pack.files {
            let dlId = "tor:\(pack.hash):\(f.id)"
            if vm.offline.enqueue(id: dlId, groupKey: item.stableUid, uid: item.stableUid, title: item.displayTitle, subtitle: f.episode != nil ? "Серия \(f.episode!)" : f.name, type: item.type ?? "movie", episodeNum: f.episode ?? 0, mode: "torrent", hash: pack.hash, fileId: f.id, posterUrl: item.poster ?? "") {
                added += 1
            }
        }
        vm.showToast(added > 0 ? "Добавлено файлов: \(added)" : "Файлы уже в загрузках")
    }
}

private struct FilterChip: View {
    let title: String
    let active: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(active ? PfColors.accent : Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }
}

private struct BadgeText: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.32), in: Capsule())
    }
}

private struct RelatedShelf: View {
    let title: String
    let items: [CatalogItem]
    let api: PanderFlixAPI
    let onTap: (CatalogItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(items, id: \.stableUid) { it in
                        Button { onTap(it) } label: {
                            PosterCardView(item: it, api: api, width: 112)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}
