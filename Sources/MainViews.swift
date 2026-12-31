import SwiftUI
import WebKit

private let pfTvHmFormatter: DateFormatter = {
    let df = DateFormatter()
    df.locale = Locale(identifier: "ru_RU")
    df.dateFormat = "HH:mm"
    return df
}()

private func pfTvLocalHm(_ ts: Int64?, fallback: String?) -> String {
    guard let ts = ts, ts > 0 else { return fallback ?? "" }
    return pfTvHmFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
}

private struct PlayerModalHostView: View {
    @EnvironmentObject var vm: MainViewModel

    var body: some View {
        if let launch = vm.playerLaunch {
            if launch.mode == "embed" {
                EmbedPlayerView(launch: launch)
            } else {
                PlayerView(launch: launch)
            }
        } else {
            Color.black.ignoresSafeArea()
        }
    }
}

struct RootContentView: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(WhatsNewSheet.storageKey) private var seenWhatsNewVer: String = ""
    @State private var showWhatsNewSheet: Bool = false

    private func triggerWhatsNewIfNeeded() {
        guard vm.isLoggedIn, seenWhatsNewVer != WhatsNewSheet.currentVersion else { return }
        guard vm.playerLaunch == nil, vm.activeDetailItem == nil, !showWhatsNewSheet else { return }
        seenWhatsNewVer = WhatsNewSheet.currentVersion
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
            if vm.isLoggedIn && vm.playerLaunch == nil && vm.activeDetailItem == nil {
                showWhatsNewSheet = true
            }
        }
    }

    var body: some View {
        ZStack {
            if vm.isLoggedIn {
                MainTabView()
            } else {
                LoginView()
            }

            if vm.isLoggedIn, let cmd = vm.incomingConnectCommand {
                VStack {
                    PanderConnectIncomingBanner(
                        command: cmd,
                        api: vm.api,
                        onOpen: { vm.acceptConnectCommand(cmd) },
                        onDismiss: { vm.dismissIncomingConnectCommand() }
                    )
                    .padding(.top, 8)
                    Spacer()
                }
                .zIndex(50)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            if vm.startingPlay || vm.openingTorrent {
                ZStack {
                    Color.black.opacity(0.60).ignoresSafeArea()
                    LiquidGlassCard(cornerRadius: 20) {
                        VStack(spacing: 12) {
                            ProgressView()
                                .tint(PfColors.accent)
                                .scaleEffect(1.2)
                            Text(vm.openingTorrent ? "Загружаем файлы раздачи…" : "Запуск потока…")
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
                        .shadow(color: .black.opacity(0.45), radius: 12, y: 4)
                        .padding(.bottom, vm.isLoggedIn ? 88 : 36)
                }
                .allowsHitTesting(false)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: vm.toastText)
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: vm.incomingConnectCommand)
        .onAppear {
            PanderNotificationService.shared.onDeepLink = { url in
                vm.handleIncomingUrl(url)
            }
            if vm.isLoggedIn && scenePhase == .active {
                vm.startPanderConnectLoops()
                PanderNotificationService.shared.requestAndScheduleAll(api: vm.api)
            }
            triggerWhatsNewIfNeeded()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active && vm.isLoggedIn {
                vm.startPanderConnectLoops()
                Task { await PanderNotificationService.shared.syncServerNotifications(api: vm.api) }
            } else {
                vm.stopPanderConnectLoops()
            }
        }
        .onChange(of: vm.isLoggedIn) { authed in
            if authed && scenePhase == .active {
                vm.startPanderConnectLoops()
                PanderNotificationService.shared.requestAndScheduleAll(api: vm.api)
            } else {
                vm.stopPanderConnectLoops()
            }
            if authed {
                triggerWhatsNewIfNeeded()
            }
        }
        .sheet(isPresented: $showWhatsNewSheet) {
            WhatsNewSheet()
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $vm.showTvCodeSheet) {
            TvQrPairingSheet(initialCode: vm.tvCodeInitialValue)
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .fullScreenCover(isPresented: $vm.showWrapped2026) {
            Wrapped2026View()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(item: $vm.activeDetailItem) { item in
            DetailView(item: item)
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .fullScreenCover(
            isPresented: Binding(
                get: { vm.playerLaunch != nil },
                set: { presented in
                    if !presented && vm.playerLaunch != nil {
                        vm.closePlayer()
                    }
                }
            )
        ) {
            PlayerModalHostView()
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
    @State private var confirmPassword: String = ""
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
                                AuthField(title: "Повторите пароль", text: $confirmPassword, placeholder: "••••••••", isSecure: true)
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
        if isRegisterMode && password != confirmPassword {
            errorText = "Пароли не совпадают"
            return
        }
        loading = true
        let srv = serverUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let usr = username.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            defer { loading = false }
            do {
                if isRegisterMode {
                    try await vm.register(server: srv, user: usr, pass: password, confirm: confirmPassword)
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
                    case .local:
                        LocalLibraryView()
                    case .downloads:
                        DownloadsView()
                    case .search:
                        SearchView()
                    case .favorites:
                        FavoritesView()
                    case .profile:
                        ProfileView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Floating Liquid Glass Pill Bar
                HStack(spacing: 2) {
                    ForEach(AppTab.allCases, id: \.self) { tab in
                        let selected = vm.selectedTab == tab
                        Button {
                            vm.selectTab(tab)
                        } label: {
                            VStack(spacing: 3) {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: tab.icon)
                                        .font(.system(size: 16, weight: selected ? .bold : .medium))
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
                                    .font(.system(size: 9, weight: selected ? .bold : .medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(selected ? .white : PfColors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(
                                Capsule().fill(selected ? PfColors.accent.opacity(0.32) : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            }
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.openURL) private var openURL
    @State private var showProfileSheet = false
    @State private var showPartySheet = false
    @State private var showRemoteSheet = false
    @State private var showFunSheet = false
    @State private var showConciergeSheet = false
    @State private var showAIConciergeSheet = false
    @State private var showBattleSheet = false
    @State private var showTvCfgSheet = false
    @State private var showFlowReels = false
    @State private var showGroupMatchSheet = false
    @State private var showWatchClubsSheet = false
    @State private var showKidsPinUnlock = false
    @State private var showKidsPinSetup = false
    @State private var updateBannerDismissed = false
    @State private var tvM3uDraft = ""
    @State private var tvEpgDraft = ""
    @State private var tvQuery = ""
    @State private var tvVisibleLimit: Int = 40
    @State private var partyCodeInput = ""
    @State private var heroIndex: Int = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                HStack(spacing: 5) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("PanderFlix")
                            .font(.system(size: 21.5, weight: .heavy))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Button {
                            vm.selectTab(.profile)
                        } label: {
                            Text(vm.username.isEmpty ? "Онлайн-кинотеатр" : "Профиль: \(vm.username) ›")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(PfColors.accent)
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                        }
                        .buttonStyle(.plain)
                    }
                    .layoutPriority(1)
                    Spacer(minLength: 4)

                    // 1-Click Kids Mode Toggle Pill (+ Parent PIN guard on OFF)
                    Button {
                        if vm.kidsMode {
                            if !vm.kidsPin.isEmpty {
                                showKidsPinUnlock = true
                            } else {
                                vm.applyKidsSettings(mode: false, tier: vm.kidsTier, newAge: 0)
                            }
                        } else {
                            vm.applyKidsSettings(mode: true, tier: "5-8", newAge: 8)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: vm.kidsMode ? (vm.kidsPin.isEmpty ? "face.smiling.fill" : "lock.fill") : "face.smiling")
                                .font(.system(size: 11, weight: .bold))
                            Text("Дети")
                                .font(.system(size: 11.5, weight: .heavy))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .frame(height: 32)
                        .background(
                            Capsule().fill(vm.kidsMode ? Color(hexString: "#10B981").opacity(0.90) : Color.white.opacity(0.11))
                        )
                        .overlay(
                            Capsule().stroke(vm.kidsMode ? Color(hexString: "#6EE7B7").opacity(0.85) : Color.white.opacity(0.20), lineWidth: 1)
                        )
                        .shadow(color: vm.kidsMode ? Color(hexString: "#10B981").opacity(0.45) : .clear, radius: 8)
                    }
                    .buttonStyle(.plain)

                    if vm.rollingRandom {
                        ProgressView()
                            .tint(PfColors.accent)
                            .frame(width: 32, height: 32)
                            .background(.ultraThinMaterial, in: Circle())
                    } else {
                        IconCircleButton(icon: "trophy.fill", size: 32) { showBattleSheet = true }
                        IconCircleButton(icon: "wand.and.stars", size: 32) { showConciergeSheet = true }
                        IconCircleButton(icon: "dice.fill", size: 32) { showFunSheet = true }
                    }
                    IconCircleButton(icon: "person.2.fill", size: 32) { showPartySheet = true }
                    Menu {
                        Button {
                            vm.refreshRemoteState()
                            showRemoteSheet = true
                        } label: {
                            Label("Пульт для ТВ", systemImage: "dot.radiowaves.left.and.right")
                        }
                        Button {
                            showProfileSheet = true
                        } label: {
                            Label("Настройки плеера", systemImage: "slider.horizontal.3")
                        }
                        Divider()
                        Button(role: .destructive) {
                            vm.logout()
                        } label: {
                            Label("Выйти из аккаунта", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)

                // Active Kids Mode Compact Control Strip (Parent PIN setup/remove)
                if vm.kidsMode {
                    HStack(spacing: 10) {
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color(hexString: "#34D399"))
                        Text("Режим «Дети» активен · до \(vm.ageLimit > 0 ? vm.ageLimit : 8)+")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            showKidsPinSetup = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: vm.kidsPin.isEmpty ? "lock.open" : "lock.fill")
                                    .font(.system(size: 10.5, weight: .bold))
                                Text(vm.kidsPin.isEmpty ? "Задать PIN" : "PIN вкл.")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color(hexString: "#10B981").opacity(0.32), in: Capsule())
                            .overlay(Capsule().stroke(Color(hexString: "#34D399").opacity(0.65), lineWidth: 0.9))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(Color(hexString: "#10B981").opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hexString: "#34D399").opacity(0.45), lineWidth: 1))
                    .padding(.horizontal, 16)
                }

                // App Update Banner
                if !updateBannerDismissed, let upd = vm.availableIosUpdate {
                    LiquidGlassCard(cornerRadius: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "arrow.down.app.fill")
                                    .font(.system(size: 22))
                                    .foregroundStyle(PfColors.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Доступно обновление v\(upd.versionName ?? "")")
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundStyle(.white)
                                    if let ch = upd.changelog, !ch.isEmpty {
                                        Text(ch)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(PfColors.textSecondary)
                                            .lineLimit(2)
                                    }
                                }
                                Spacer()
                                Button {
                                    updateBannerDismissed = true
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(PfColors.textSecondary)
                                        .frame(width: 26, height: 26)
                                        .background(Color.white.opacity(0.08), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                            HStack(spacing: 8) {
                                GlassPillButton(title: "AltStore", icon: "arrow.down.circle.fill", primary: true) {
                                    let base = vm.api.userSession.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                                    let srcUrl = "\(base)\(vm.altstoreUrl)"
                                    UIPasteboard.general.string = srcUrl
                                    let encSrc = srcUrl.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? srcUrl
                                    if let altUrl = URL(string: "altstore://source?url=\(encSrc)") {
                                        openURL(altUrl)
                                    }
                                    vm.showToast("Открываем AltStore (ссылка скопирована)")
                                }
                                if let dlRaw = upd.downloadUrl, !dlRaw.isEmpty, let dlUrl = URL(string: vm.api.resolveUrl(dlRaw)) {
                                    GlassPillButton(title: "Скачать IPA", icon: "safari.fill") {
                                        openURL(dlUrl)
                                    }
                                }
                            }
                        }
                        .padding(14)
                    }
                    .padding(.horizontal, 16)
                }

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

                // Category Tabs (Всё | Подборки | Аниме | Свежие серии | Топ Аниме | Фильмы | Сериалы | Календарь | ТВ-каналы | Смотрю | В планах)
                let catTabs: [(String, String)] = [
                    ("all", "Всё"),
                    ("curated", "Подборки"),
                    ("anime", "Аниме"),
                    ("anime_new", "Свежие серии"),
                    ("anime_top", "Топ Аниме"),
                    ("movies", "Фильмы"),
                    ("quick_evening", "На вечер <2ч"),
                    ("mood", "По настроению"),
                    ("series", "Сериалы"),
                    ("calendar", "Календарь"),
                    ("tv_live", "ТВ-каналы"),
                    ("shiki_watching", "Смотрю"),
                    ("shiki_planned", "В планах"),
                ]
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button {
                            vm.openWrapped2026()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(Color(hexString: "#FDE047"))
                                Text("Итоги 2026")
                                    .font(.system(size: 12.5, weight: .heavy))
                            }
                            .foregroundStyle(Color(hexString: "#FEF3C7"))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .background {
                                ZStack {
                                    Capsule().fill(.ultraThinMaterial)
                                    Capsule().fill(
                                        LinearGradient(
                                            colors: [
                                                Color(hexString: "#F59E0B").opacity(0.45),
                                                Color(hexString: "#A855F7").opacity(0.48),
                                                Color(hexString: "#38BDF8").opacity(0.38)
                                            ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                }
                            }
                            .overlay(Capsule().stroke(Color(hexString: "#FDE047").opacity(0.65), lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        Button {
                            showAIConciergeSheet = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 11.5, weight: .bold))
                                Text("AI-Консьерж")
                                    .font(.system(size: 12.5, weight: .heavy))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .background {
                                ZStack {
                                    Capsule().fill(.ultraThinMaterial)
                                    Capsule().fill(
                                        LinearGradient(
                                            colors: [Color(hexString: "#A855F7").opacity(0.86), PfColors.accent.opacity(0.86)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                }
                            }
                            .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 1))
                            .shadow(color: Color(hexString: "#A855F7").opacity(0.36), radius: 8, y: 2)
                        }
                        .buttonStyle(.plain)

                        Button {
                            showFlowReels = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 11.5, weight: .bold))
                                Text("Поток")
                                    .font(.system(size: 12.5, weight: .heavy))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .background(
                                LinearGradient(
                                    colors: [Color(hexString: "#A855F7").opacity(0.90), Color(hexString: "#0EA5E9").opacity(0.90)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                in: Capsule()
                            )
                            .overlay(Capsule().stroke(Color.white.opacity(0.42), lineWidth: 1))
                            .shadow(color: Color(hexString: "#A855F7").opacity(0.38), radius: 8, y: 2)
                        }
                        .buttonStyle(.plain)

                        Button {
                            showGroupMatchSheet = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "person.2.fill")
                                    .font(.system(size: 11.5, weight: .bold))
                                Text("Кино-мэтч")
                                    .font(.system(size: 12.5, weight: .heavy))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .background(
                                LinearGradient(
                                    colors: [Color(hexString: "#10B981").opacity(0.88), Color(hexString: "#06B6D4").opacity(0.88)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                in: Capsule()
                            )
                            .overlay(Capsule().stroke(Color.white.opacity(0.42), lineWidth: 1))
                            .shadow(color: Color(hexString: "#10B981").opacity(0.35), radius: 8, y: 2)
                        }
                        .buttonStyle(.plain)

                        Button {
                            showWatchClubsSheet = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "person.3.fill")
                                    .font(.system(size: 11.5, weight: .bold))
                                Text("Кино-клубы")
                                    .font(.system(size: 12.5, weight: .heavy))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .background(
                                LinearGradient(
                                    colors: [Color(hexString: "#6366F1").opacity(0.88), Color(hexString: "#A855F7").opacity(0.88)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                in: Capsule()
                            )
                            .overlay(Capsule().stroke(Color.white.opacity(0.42), lineWidth: 1))
                            .shadow(color: Color(hexString: "#6366F1").opacity(0.35), radius: 8, y: 2)
                        }
                        .buttonStyle(.plain)

                        ForEach(catTabs, id: \.0) { tabKey, title in
                            let chipIcon: String? = (tabKey == "tv_live") ? "tv" : (tabKey == "curated" ? "square.grid.2x2.fill" : nil)
                            FilterChip(title: title, icon: chipIcon, active: vm.homeCategoryTab == tabKey) {
                                vm.switchHomeCategory(tab: tabKey)
                            }
                        }
                        if !vm.gpuOnline && vm.gpuWolAvailable {
                            FilterChip(title: "Разбудить ПК (PanderVision)", icon: "bolt.fill", active: false) {
                                vm.wakeGpuPc()
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if vm.homeCategoryTab == "all" {
                    // Hero Slider (cleanly separated dots BELOW card — never overlapping overview!)
                if !vm.heroSlides.isEmpty {
                    let slideCount = min(8, vm.heroSlides.count)
                    VStack(spacing: 10) {
                        TabView(selection: $heroIndex) {
                            ForEach(0..<slideCount, id: \.self) { idx in
                                let slide = vm.heroSlides[idx]
                                HeroSlideCard(item: slide, api: vm.api) {
                                    vm.openDetail(slide)
                                }
                                .padding(.horizontal, 16)
                                .tag(idx)
                            }
                        }
                        .frame(height: 256)
                        .tabViewStyle(.page(indexDisplayMode: .never))

                        if slideCount > 1 {
                            HStack(spacing: 8) {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.25)) {
                                        heroIndex = heroIndex == 0 ? (slideCount - 1) : (heroIndex - 1)
                                    }
                                } label: {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 26, height: 26)
                                        .background(.ultraThinMaterial, in: Circle())
                                        .overlay(Circle().stroke(PfColors.glassBorder, lineWidth: 0.8))
                                }
                                .buttonStyle(.plain)

                                HStack(spacing: 5) {
                                    ForEach(0..<slideCount, id: \.self) { i in
                                        Capsule()
                                            .fill(i == heroIndex ? PfColors.accent : Color.white.opacity(0.28))
                                            .frame(width: i == heroIndex ? 18 : 6, height: 6)
                                            .animation(.easeInOut(duration: 0.2), value: heroIndex)
                                    }
                                }

                                Button {
                                    withAnimation(.easeInOut(duration: 0.25)) {
                                        heroIndex = (heroIndex + 1) % slideCount
                                    }
                                } label: {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 26, height: 26)
                                        .background(.ultraThinMaterial, in: Circle())
                                        .overlay(Circle().stroke(PfColors.glassBorder, lineWidth: 0.8))
                                }
                                .buttonStyle(.plain)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                } else if vm.homeLoading {
                    HStack {
                        Spacer()
                        ProgressView().tint(PfColors.accent)
                        Spacer()
                    }
                    .frame(height: 180)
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

                // MUBI-Style Film of the Day ("Фильм дня · PanderFlix")
                if let fotd = vm.filmOfTheDay, fotd.item != nil {
                    FilmOfTheDayCard(
                        data: fotd,
                        api: vm.api,
                        onWatch: { it in vm.quickPlaySmart(it) },
                        onDetail: { it in vm.openDetail(it) }
                    )
                }

                // CineVerse v2.6.0: Live TV "Сейчас в эфире" Shelf
                HomeLiveTvShelf(channels: vm.homeLiveTvChannels) {
                    vm.switchHomeCategory(tab: "tv_live")
                }

                // CineVerse v2.6.0: Interactive 3-Step "Киноподбор" Banner
                HomeKinopodborBanner(
                    onStartQuiz: { showConciergeSheet = true },
                    onOpenCurated: { vm.switchHomeCategory(tab: "curated") },
                    onOpenBattle: { showBattleSheet = true }
                )

                // CineVerse v2.6.0: "Вселенные и студии" Colorful Vector Cards
                HomeUniversesShelf { tab, title, subtitle in
                    vm.openCollectionTab(tab: tab, title: title, subtitle: subtitle, returnTo: "all")
                }

                // CineVerse v2.6.0: "Популярные жанры" Colorful Vector Cards
                HomeGenresShelf { genre, title in
                    vm.openCollectionTab(tab: "movies", genre: genre, title: "Жанр: \(title)", subtitle: "Лучшие фильмы и хиты в жанре «\(title)»", returnTo: "all")
                }

                // Catalog Sections
                ForEach(vm.homeSections) { section in
                    if !section.items.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(section.title)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(alignment: .top, spacing: 12) {
                                    if section.id == "top_week" {
                                        ForEach(Array(section.items.prefix(10).enumerated()), id: \.element.stableUid) { idx, item in
                                            Button {
                                                vm.openDetail(item)
                                            } label: {
                                                Top10PosterCardView(rank: idx + 1, item: item, api: vm.api, width: 120, listBadge: vm.badgeFor(item))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    } else {
                                        ForEach(section.items, id: \.stableUid) { item in
                                            Button {
                                                vm.openDetail(item)
                                            } label: {
                                                PosterCardView(item: item, api: vm.api, width: 122, listBadge: vm.badgeFor(item))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                }
                    // Infinite Discovery Feed at bottom of "Всё"
                    if !vm.homeDiscoverItems.isEmpty || !vm.homeSections.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Бесконечная лента")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)

                            let dCols = [
                                GridItem(.flexible(), spacing: 10),
                                GridItem(.flexible(), spacing: 10),
                                GridItem(.flexible(), spacing: 10),
                            ]
                            LazyVGrid(columns: dCols, spacing: 14) {
                                ForEach(vm.homeDiscoverItems, id: \.stableUid) { item in
                                    Button {
                                        vm.openDetail(item)
                                    } label: {
                                        PosterCardView(item: item, api: vm.api, width: 108, listBadge: vm.badgeFor(item))
                                    }
                                    .buttonStyle(.plain)
                                    .onAppear {
                                        vm.loadMoreHomeDiscoverIfNeeded(currentItem: item)
                                    }
                                }
                            }
                            .padding(.horizontal, 16)

                            if vm.homeDiscoverHasMore {
                                HStack {
                                    Spacer()
                                    ProgressView()
                                        .tint(PfColors.accent)
                                        .onAppear { vm.loadMoreHomeDiscover() }
                                    Spacer()
                                }
                                .padding(.vertical, 8)
                            }
                        }
                    }
                } else if vm.homeCategoryTab == "curated" {
                    CuratedCollectionsView()
                } else if vm.homeCategoryTab == "calendar" {
                    UnifiedCalendarView()
                } else if vm.homeCategoryTab == "tv_live" {
                    let qLow = tvQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    let tvList = vm.liveTvChannels.filter { ch in
                        return (!vm.kidsMode || vm.isChannelKidsSafe(ch)) &&
                            (!vm.liveTvFavOnly || (ch.is_favorite ?? false)) &&
                            (!vm.liveTvDvrOnly || (ch.dvr ?? false)) &&
                            (!vm.liveTvMovieNowOnly || pfIsMovieChannel(ch)) &&
                            (vm.liveTvGroup == "Все" || (ch.group ?? "Эфир") == vm.liveTvGroup) &&
                            (qLow.isEmpty || ch.name.lowercased().contains(qLow) || (ch.number ?? "").contains(qLow))
                    }
                    let hasTvFilter = vm.liveTvDvrOnly || vm.liveTvMovieNowOnly || vm.liveTvFavOnly || vm.liveTvGroup != "Все" || !qLow.isEmpty
                    let visibleTvList = Array(tvList.prefix(tvVisibleLimit))

                    VStack(alignment: .leading, spacing: 12) {
                        // Row 1: Back to Home + Title + Channel Count + Gear + Refresh
                        HStack(spacing: 8) {
                            Button {
                                vm.switchHomeCategory(tab: "all")
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 11.5, weight: .bold))
                                    Text("Главная")
                                        .font(.system(size: 12, weight: .bold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6.5)
                                .background(Color(hexString: "#10192D").opacity(0.92), in: Capsule())
                                .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 0.9))
                            }
                            .buttonStyle(.plain)

                            Text("ТВ-каналы и EPG")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                            if !tvList.isEmpty {
                                Text("\(tvList.count)")
                                    .font(.system(size: 11, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(PfColors.accent)
                                    .padding(.horizontal, 7.5)
                                    .padding(.vertical, 3)
                                    .background(PfColors.accent.opacity(0.18), in: Capsule())
                                    .overlay(Capsule().stroke(PfColors.accent.opacity(0.45), lineWidth: 0.8))
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            Spacer(minLength: 4)
                            Button {
                                tvM3uDraft = vm.liveTvCustomM3u
                                tvEpgDraft = vm.liveTvCustomEpg
                                showTvCfgSheet = true
                            } label: {
                                Image(systemName: "gearshape.fill")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 32, height: 32)
                                    .background(Color(hexString: "#10192D").opacity(0.92), in: Circle())
                                    .overlay(Circle().stroke(PfColors.glassBorder, lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                            Button {
                                Task { await vm.loadLiveTv(force: true) }
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(PfColors.accent)
                                    .frame(width: 32, height: 32)
                                    .background(Color(hexString: "#10192D").opacity(0.92), in: Circle())
                                    .overlay(Circle().stroke(PfColors.glassBorder, lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 16)

                        // Row 2: Dedicated horizontal filter bar (zero crushing on 390pt iPhone)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                FilterChip(title: "Архив", icon: "clock.arrow.circlepath", active: vm.liveTvDvrOnly) {
                                    vm.liveTvDvrOnly.toggle()
                                }
                                FilterChip(title: "Кино", icon: "film", active: vm.liveTvMovieNowOnly) {
                                    vm.liveTvMovieNowOnly.toggle()
                                }
                                FilterChip(title: "Избранные", icon: "star.fill", active: vm.liveTvFavOnly) {
                                    vm.liveTvFavOnly.toggle()
                                }
                                if hasTvFilter {
                                    FilterChip(title: "Сбросить", icon: "xmark.circle.fill", active: false) {
                                        vm.liveTvDvrOnly = false
                                        vm.liveTvMovieNowOnly = false
                                        vm.liveTvFavOnly = false
                                        vm.liveTvGroup = "Все"
                                        tvQuery = ""
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                        }

                        if !vm.liveTvGroups.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(["Все"] + vm.liveTvGroups, id: \.self) { g in
                                        FilterChip(title: g, active: vm.liveTvGroup == g) { vm.liveTvGroup = g }
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }

                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(PfColors.textSecondary)
                            TextField("Поиск канала или номера…", text: $tvQuery)
                                .textInputAutocapitalization(.never)
                                .foregroundStyle(.white)
                            if !tvQuery.isEmpty {
                                Button { tvQuery = "" } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(PfColors.textSecondary)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color(hexString: "#10192D").opacity(0.94), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
                        .padding(.horizontal, 16)

                        if vm.liveTvLoading && vm.liveTvChannels.isEmpty {
                            HStack { Spacer(); ProgressView().tint(PfColors.accent); Spacer() }.frame(height: 180)
                        } else if tvList.isEmpty {
                            Text("Нет доступных каналов в этой категории")
                                .font(.system(size: 14))
                                .foregroundStyle(PfColors.textSecondary)
                                .padding(20)
                        } else {
                            if qLow.isEmpty, let spotlight = pfSelectLiveTvSpotlight(from: tvList) {
                                LiveTvSpotlightCard(
                                    channel: spotlight,
                                    api: vm.api,
                                    onPlay: { vm.playLiveTvChannel(spotlight) },
                                    onEpg: { vm.openLiveTvEpg(spotlight) }
                                )
                                .padding(.horizontal, 16)
                            }
                            LazyVStack(spacing: 12) {
                                ForEach(visibleTvList, id: \.id) { ch in
                                    LiveTvChannelCardView(
                                        ch: ch,
                                        api: vm.api,
                                        onPlay: { vm.playLiveTvChannel(ch) },
                                        onToggleFav: { vm.toggleLiveTvFav(chId: ch.id) },
                                        onOpenEpg: { vm.openLiveTvEpg(ch) }
                                    )
                                }
                                if tvList.count > tvVisibleLimit {
                                    let remain = tvList.count - tvVisibleLimit
                                    let step = min(40, remain)
                                    Button {
                                        tvVisibleLimit += 40
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: "plus.circle.fill")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundStyle(PfColors.accent)
                                            Text("Показать ещё \(step) каналов (осталось \(remain))")
                                                .font(.system(size: 13.5, weight: .bold))
                                                .monospacedDigit()
                                                .foregroundStyle(.white)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 13)
                                        .background(Color(hexString: "#10192D").opacity(0.94), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .stroke(PfColors.accent.opacity(0.45), lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.top, 4)
                                }
                            }
                            .transaction { $0.animation = nil }
                            .padding(.horizontal, 16)
                        }
                    }
                } else {
                    if !vm.homeCollectionTitle.isEmpty {
                        LiquidGlassCard(cornerRadius: 18) {
                            HStack(spacing: 10) {
                                Button {
                                    vm.switchHomeCategory(tab: vm.homeCollectionReturnTab)
                                } label: {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 32, height: 32)
                                        .background(Color.white.opacity(0.11), in: Circle())
                                        .overlay(Circle().stroke(PfColors.glassBorder, lineWidth: 0.9))
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(vm.homeCollectionTitle)
                                        .font(.system(size: 17, weight: .heavy))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    if !vm.homeCollectionSubtitle.isEmpty {
                                        Text(vm.homeCollectionSubtitle)
                                            .font(.system(size: 12))
                                            .foregroundStyle(PfColors.textSecondary)
                                            .lineLimit(2)
                                    }
                                }
                                Spacer()
                            }
                            .padding(12)
                        }
                        .padding(.horizontal, 16)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            FilterChip(title: vm.categoryGridWide ? "16:9 Плитка" : "Постеры", active: vm.categoryGridWide) {
                                vm.categoryGridWide.toggle()
                            }
                            FilterChip(title: vm.homeCategoryHideWatched ? "Просмотренные скрыты" : "Скрыть просмотренные", icon: vm.homeCategoryHideWatched ? "checkmark" : nil, active: vm.homeCategoryHideWatched) {
                                vm.toggleHomeHideWatched()
                            }
                            ForEach([("cozy", "Уютно"), ("mindbend", "Детектив/Тайна"), ("adrenaline", "Экшен"), ("scifi", "Sci-Fi"), ("family", "Семейное")], id: \.0) { mk, ml in
                                FilterChip(title: ml, active: vm.homeCategoryMood == mk) { vm.updateHomeMood(mk) }
                            }
                            ForEach([("россия", "Россия"), ("япония", "Япония"), ("сша", "США"), ("корея", "Корея")], id: \.0) { ck, cl in
                                FilterChip(title: cl, active: vm.homeCategoryCountry == ck) { vm.updateHomeCountry(ck) }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    if !vm.homeCategoryGenres.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                FilterChip(title: "Все жанры", active: vm.homeCategoryGenre.isEmpty) {
                                    vm.switchHomeCategory(tab: vm.homeCategoryTab, genre: "")
                                }
                                ForEach(vm.homeCategoryGenres, id: \.self) { g in
                                    FilterChip(title: g, active: vm.homeCategoryGenre == g) {
                                        let next = vm.homeCategoryGenre == g ? "" : g
                                        vm.switchHomeCategory(tab: vm.homeCategoryTab, genre: next)
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    if vm.homeCategoryLoading && vm.homeCategoryItems.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView().tint(PfColors.accent)
                            Spacer()
                        }
                        .frame(height: 220)
                    } else if vm.homeCategoryItems.isEmpty {
                        Text("Ничего не найдено в категории")
                            .font(.system(size: 14))
                            .foregroundStyle(PfColors.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 32)
                    } else {
                        let gridCols = vm.categoryGridWide
                            ? [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
                            : [
                                GridItem(.flexible(), spacing: 10),
                                GridItem(.flexible(), spacing: 10),
                                GridItem(.flexible(), spacing: 10),
                            ]
                        let cardW: CGFloat = vm.categoryGridWide ? 172 : 108
                        LazyVGrid(columns: gridCols, spacing: 14) {
                            ForEach(vm.homeCategoryItems, id: \.stableUid) { item in
                                Button {
                                    vm.openDetail(item)
                                } label: {
                                    PosterCardView(
                                        item: item,
                                        api: vm.api,
                                        width: cardW,
                                        listBadge: vm.badgeFor(item),
                                        wideAspect: vm.categoryGridWide,
                                        onQuickPlay: { vm.quickPlaySmart(item) }
                                    )
                                }
                                .buttonStyle(.plain)
                                .onAppear {
                                    vm.loadMoreHomeCategoryIfNeeded(currentItem: item)
                                }
                            }
                        }
                        .padding(.horizontal, 16)

                        if vm.homeCategoryHasMore {
                            HStack {
                                Spacer()
                                ProgressView()
                                    .tint(PfColors.accent)
                                    .onAppear { vm.loadMoreHomeCategory() }
                                Spacer()
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
            }
            .padding(.bottom, 128)
        }
        .id(vm.homeCategoryTab)
        .refreshable {
            await vm.refreshHome()
        }
        .onChange(of: vm.homeCategoryTab) { newTab in
            if newTab == "tv_live" {
                tvVisibleLimit = 40
            }
        }
        .onChange(of: tvQuery) { _ in tvVisibleLimit = 40 }
        .onChange(of: vm.liveTvGroup) { _ in tvVisibleLimit = 40 }
        .onChange(of: vm.liveTvDvrOnly) { _ in tvVisibleLimit = 40 }
        .onChange(of: vm.liveTvMovieNowOnly) { _ in tvVisibleLimit = 40 }
        .onChange(of: vm.liveTvFavOnly) { _ in tvVisibleLimit = 40 }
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
        .sheet(isPresented: $showRemoteSheet) {
            RemoteControlSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showFunSheet) {
            RouletteAndSwipeSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showConciergeSheet) {
            KinopodborConciergeSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showAIConciergeSheet) {
            AIConciergeSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showBattleSheet) {
            MovieBattleSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .fullScreenCover(isPresented: $showFlowReels) {
            FlowReelsView()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showGroupMatchSheet) {
            GroupMatchSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showWatchClubsSheet) {
            WatchClubsSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showKidsPinUnlock) {
            KidsPinSheet(
                mode: .unlock,
                currentPin: vm.kidsPin,
                onUnlocked: {
                    vm.applyKidsSettings(mode: false, tier: vm.kidsTier, newAge: 0)
                },
                onSavePin: { pin in
                    vm.setKidsPin(pin)
                }
            )
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showKidsPinSetup) {
            KidsPinSheet(
                mode: .setup,
                currentPin: vm.kidsPin,
                onUnlocked: {},
                onSavePin: { pin in
                    vm.setKidsPin(pin)
                }
            )
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showTvCfgSheet) {
            NavigationStack {
                Form {
                    Section("Пользовательский IPTV / EPG") {
                        TextField("URL плейлиста (.m3u / .m3u8)", text: $tvM3uDraft)
                        TextField("URL XMLTV EPG (.xml.gz)", text: $tvEpgDraft)
                    }
                }
                .navigationTitle("Настройка IPTV")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { showTvCfgSheet = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Сохранить") {
                            vm.saveLiveTvConfig(m3u: tvM3uDraft.trimmingCharacters(in: .whitespaces), epg: tvEpgDraft.trimmingCharacters(in: .whitespaces))
                            showTvCfgSheet = false
                        }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(item: Binding(
            get: { vm.liveTvEpgSheet.map { LiveTvEpgWrapper(resp: $0) } },
            set: { if $0 == nil { vm.liveTvEpgSheet = nil } }
        )) { wrap in
            LiveTvEpgSheetView(resp: wrap.resp)
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
    }
}

private let pfTvMovieKeywords: [String] = [
    "фильм", "кино", "боевик", "комед", "драм", "трилл", "фантаст", "ужас", "детектив", "сериал"
]

private func pfIsMovieChannel(_ ch: LiveTvChannel) -> Bool {
    let hay = "\(ch.program_now?.title ?? "") \(ch.program_now?.description ?? "") \(ch.group ?? "")".lowercased()
    for kw in pfTvMovieKeywords {
        if hay.contains(kw) { return true }
    }
    return false
}

private struct LiveTvChannelCardView: View {
    let ch: LiveTvChannel
    let api: PanderFlixAPI
    let onPlay: () -> Void
    let onToggleFav: () -> Void
    let onOpenEpg: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onPlay) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 10) {
                        if let lg = ch.logo, !lg.isEmpty, let lu = api.resolveImageUrl(lg, width: 160) {
                            AsyncImage(url: lu) { phase in
                                if case .success(let img) = phase {
                                    img.resizable().scaledToFit()
                                } else {
                                    Color.white.opacity(0.12)
                                }
                            }
                            .frame(width: 48, height: 32)
                            .padding(2)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 5) {
                                if let num = ch.number, !num.isEmpty {
                                    Text(num)
                                        .font(.system(size: 11, weight: .bold))
                                        .monospacedDigit()
                                        .foregroundStyle(PfColors.textSecondary)
                                }
                                HStack(spacing: 3) {
                                    Circle()
                                        .fill(Color(hexString: "#FF453A"))
                                        .frame(width: 5, height: 5)
                                    Text("LIVE")
                                        .font(.system(size: 9, weight: .heavy))
                                        .foregroundStyle(Color(hexString: "#FCA5A5"))
                                }
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(Color(hexString: "#EF4444").opacity(0.20), in: Capsule())
                                .overlay(Capsule().stroke(Color(hexString: "#EF4444").opacity(0.45), lineWidth: 0.7))
                            }
                            Text(ch.name)
                                .font(.system(size: 15.5, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        if ch.dvr ?? false {
                            Label("Архив", systemImage: "clock.arrow.circlepath")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color(hexString: "#93C5FD"))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(PfColors.accent.opacity(0.22), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        Button(action: onToggleFav) {
                            Image(systemName: (ch.is_favorite ?? false) ? "star.fill" : "star")
                                .foregroundStyle((ch.is_favorite ?? false) ? .yellow : PfColors.textSecondary)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                    }

                    if let pNow = ch.program_now {
                        ZStack(alignment: .bottomLeading) {
                            ZStack {
                                Color(hexString: "#0F172A")
                                if let th = pNow.thumb, !th.isEmpty, let tu = api.resolveImageUrl(th, width: 640) {
                                    AsyncImage(url: tu) { phase in
                                        if case .success(let img) = phase {
                                            img.resizable().scaledToFill()
                                        } else {
                                            Color(hexString: "#0F172A")
                                        }
                                    }
                                } else {
                                    LinearGradient(
                                        colors: [Color(hexString: "#1E293B"), Color(hexString: "#0F172A")],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                    if let lg = ch.logo, !lg.isEmpty, let lu = api.resolveImageUrl(lg, width: 160) {
                                        AsyncImage(url: lu) { phase in
                                            if case .success(let img) = phase {
                                                img.resizable().scaledToFit()
                                            }
                                        }
                                        .frame(width: 82, height: 52)
                                        .opacity(0.35)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 170)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                            Image(systemName: "play.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(.white)
                                .frame(width: 42, height: 42)
                                .background(Color.black.opacity(0.6), in: Circle())
                                .frame(maxWidth: .infinity, maxHeight: .infinity)

                            VStack(alignment: .leading, spacing: 6) {
                                let locStart = pfTvLocalHm(pNow.start_ts, fallback: pNow.start)
                                let locStop = pfTvLocalHm(pNow.stop_ts, fallback: pNow.stop)
                                let timeLabel = (!locStart.isEmpty && !locStop.isEmpty) ? "\(locStart) – \(locStop)" : locStart
                                if !timeLabel.isEmpty {
                                    Text(timeLabel)
                                        .font(.system(size: 11, weight: .bold))
                                        .monospacedDigit()
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .padding(.leading, 8)
                                }
                                let liveProg: Double = {
                                    if let st = pNow.start_ts, let sp = pNow.stop_ts, st > 0, sp > st {
                                        let nowS = Int64(Date().timeIntervalSince1970)
                                        return min(1.0, max(0.0, Double(nowS - st) / Double(max(60, sp - st))))
                                    }
                                    return min(1.0, max(0.0, pNow.progress ?? 0.0))
                                }()
                                ProgressView(value: liveProg)
                                    .tint(PfColors.accent)
                            }
                        }
                        .frame(height: 170)

                        Text(pNow.title ?? "")
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if let pNxt = ch.program_next {
                            let dynRem: Int? = {
                                if let sp = pNow.stop_ts, sp > 0 {
                                    let r = Int((sp - Int64(Date().timeIntervalSince1970)) / 60)
                                    if r >= 0 { return r }
                                }
                                return pNow.remain_min
                            }()
                            let remStr = dynRem.map { " · Через \($0) мин" } ?? ""
                            Text("\(pfTvLocalHm(pNxt.start_ts, fallback: pNxt.start))\(remStr)")
                                .font(.system(size: 12))
                                .monospacedDigit()
                                .foregroundStyle(PfColors.textSecondary)
                            Text(pNxt.title ?? "")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.white.opacity(0.84))
                                .lineLimit(1)
                        }
                    } else {
                        Text("Прямой эфир HLS")
                            .font(.system(size: 12))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                }
            }
            .buttonStyle(.plain)

            Divider().background(Color.white.opacity(0.12))
            Button(action: onOpenEpg) {
                HStack {
                    Text("Программа передач")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(PfColors.textSecondary)
                }
                .padding(.vertical, 2)
            }
            .buttonStyle(.plain)
        }
        .padding(13)
        .background {
            ZStack {
                shape.fill(Color(hexString: "#10192D").opacity(0.94))
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.08), Color.clear],
                        startPoint: .top,
                        endPoint: .center
                    )
                )
            }
        }
        .overlay(shape.stroke(PfColors.glassBorder, lineWidth: 1))
    }
}

private struct LiveTvEpgWrapper: Identifiable {
    var id: String { resp.channel?.id ?? "epg" }
    let resp: LiveTvEpgResponse
}

struct LiveTvEpgSheetView: View {
    @EnvironmentObject var vm: MainViewModel
    let resp: LiveTvEpgResponse
    var isLoadingOverride: Bool? = nil
    var onDismiss: (() -> Void)? = nil
    var onPlayChannel: ((LiveTvChannel, LiveTvEpgProgram?) -> Void)? = nil
    @State private var tab: String = "epg"
    @State private var selectedDayIdx: Int = 0
    @State private var initializedDay: Bool = false

    var body: some View {
        let ch = resp.channel
        let pNow = resp.program_now ?? ch?.program_now
        let days = resp.days ?? []
        NavigationStack {
            VStack(spacing: 0) {
                if let ch = ch {
                    HStack(spacing: 12) {
                        if let lg = ch.logo, !lg.isEmpty, let lu = vm.api.resolveImageUrl(lg, width: 160) {
                            AsyncImage(url: lu) { img in img.resizable().scaledToFit() } placeholder: { Color.white.opacity(0.1) }
                                .frame(width: 56, height: 38)
                                .padding(3)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 8))
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(ch.name)
                                .font(.system(size: 19, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if let pn = pNow {
                                Text("● \(pfTvLocalHm(pn.start_ts, fallback: pn.start))–\(pfTvLocalHm(pn.stop_ts, fallback: pn.stop)) · \(pn.title ?? "")")
                                    .font(.system(size: 12))
                                    .foregroundStyle(PfColors.accent)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        Button {
                            if let onDismiss {
                                onDismiss()
                            } else {
                                vm.liveTvEpgSheet = nil
                            }
                            if let onPlayChannel {
                                onPlayChannel(ch, nil)
                            } else {
                                vm.playLiveTvChannel(ch)
                            }
                        } label: {
                            Text("Смотреть")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(PfColors.accent, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .padding(14)
                    .background(Color(hexString: "#111827"))
                }

                HStack(spacing: 10) {
                    FilterChip(title: "Программа передач", active: tab == "epg") { tab = "epg" }
                    FilterChip(title: "О канале", active: tab == "about") { tab = "about" }
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)

                if tab == "about" {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(ch?.description?.isEmpty == false ? (ch?.description ?? "") : "Телеканал \(ch?.name ?? "")")
                                .font(.system(size: 14))
                                .foregroundStyle(.white.opacity(0.9))
                            Text((ch?.dvr ?? false) ? "Архив передач и перемотка включены" : "Только прямой эфир")
                                .font(.system(size: 12.5))
                                .foregroundStyle(PfColors.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                    }
                } else if (isLoadingOverride ?? vm.liveTvEpgLoading) && days.isEmpty {
                    Spacer()
                    ProgressView().tint(PfColors.accent)
                    Spacer()
                } else {
                    if !days.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(days.enumerated()), id: \.offset) { idx, d in
                                    Button {
                                        selectedDayIdx = idx
                                    } label: {
                                        VStack(spacing: 2) {
                                            Text(d.weekday)
                                                .font(.system(size: 13, weight: .bold))
                                                .foregroundStyle(.white)
                                            Text(d.date_label)
                                                .font(.system(size: 11))
                                                .foregroundStyle(PfColors.textSecondary)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(selectedDayIdx == idx ? PfColors.accent.opacity(0.24) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(selectedDayIdx == idx ? PfColors.accent : Color.white.opacity(0.12), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                        }
                    }

                    let safeIdx = min(max(0, selectedDayIdx), max(0, days.count - 1))
                    let progs = days.indices.contains(safeIdx) ? days[safeIdx].programs : []
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(progs) { pr in
                                let playable = (pr.is_live ?? false) || (pr.has_archive ?? false)
                                Button {
                                    guard playable, let chObj = ch else { return }
                                    if let onDismiss {
                                        onDismiss()
                                    } else {
                                        vm.liveTvEpgSheet = nil
                                    }
                                    let targetProg = (pr.is_live ?? false) ? nil : pr
                                    if let onPlayChannel {
                                        onPlayChannel(chObj, targetProg)
                                    } else {
                                        vm.playLiveTvChannel(chObj, program: targetProg)
                                    }
                                } label: {
                                    HStack(alignment: .top, spacing: 10) {
                                        Text(pfTvLocalHm(pr.start_ts, fallback: pr.start))
                                            .font(.system(size: 13, weight: .bold))
                                            .monospacedDigit()
                                            .foregroundStyle(.white)
                                            .frame(width: 44, alignment: .leading)
                                        if let th = pr.thumb, !th.isEmpty, let tu = vm.api.resolveImageUrl(th, width: 320) {
                                            AsyncImage(url: tu) { img in img.resizable().scaledToFill() } placeholder: { Color(hexString: "#1E293B") }
                                                .frame(width: 96, height: 56)
                                                .clipped()
                                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                        }
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(pr.title)
                                                .font(.system(size: 14, weight: .bold))
                                                .foregroundStyle(.white)
                                                .multilineTextAlignment(.leading)
                                                .lineLimit(2)
                                            if let desc = pr.description, !desc.isEmpty {
                                                Text(desc)
                                                    .font(.system(size: 11.5))
                                                    .foregroundStyle(PfColors.textSecondary)
                                                    .multilineTextAlignment(.leading)
                                                    .lineLimit(2)
                                            }
                                            let bTxt: String = (pr.is_live ?? false) ? "В ЭФИРЕ · Смотреть" : ((pr.has_archive ?? false) ? "Смотреть из архива" : ((pr.is_past ?? false) ? "Архив недоступен" : "\(pfTvLocalHm(pr.start_ts, fallback: pr.start))–\(pfTvLocalHm(pr.stop_ts, fallback: pr.stop))"))
                                            Text(bTxt)
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle((pr.is_live ?? false) ? PfColors.accent : ((pr.has_archive ?? false) ? Color(hexString: "#93C5FD") : PfColors.textSecondary))
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(10)
                                    .background((pr.is_live ?? false) ? PfColors.accent.opacity(0.16) : Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                                .disabled(!playable)
                            }
                        }
                        .padding(14)
                    }
                }
            }
            .background(Color(hexString: "#0B1120"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") {
                        if let onDismiss {
                            onDismiss()
                        } else {
                            vm.liveTvEpgSheet = nil
                        }
                    }
                }
            }
            .onAppear {
                if !initializedDay {
                    initializedDay = true
                    if let tIdx = days.firstIndex(where: { $0.is_today ?? false }) {
                        selectedDayIdx = tIdx
                    } else if !days.isEmpty {
                        selectedDayIdx = days.count - 1
                    }
                }
            }
            .onChange(of: days.count) { _ in
                if let tIdx = days.firstIndex(where: { $0.is_today ?? false }) {
                    selectedDayIdx = tIdx
                }
            }
        }
    }
}

struct IconCircleButton: View {
    let icon: String
    var size: CGFloat = 36
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size <= 34 ? 13.5 : 14.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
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
                FallbackAsyncImage(
                    primaryUrl: api.resolveImageUrl(item.nonEmptyBackdrop, item: item, width: 1400),
                    fallbackUrl: api.resolveImageUrl(item.nonEmptyPoster, item: item, width: 800)
                )
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 252, maxHeight: 252)
                .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.45), .black.opacity(0.92)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("ОНЛАЙН · \(item.typeDisplay.uppercased())")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(PfColors.accent.opacity(0.88), in: Capsule())

                        if !item.yearText.isEmpty {
                            Text(item.yearText)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        if item.numericRating > 0.0 {
                            HStack(spacing: 3) {
                                Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(.yellow)
                                Text(item.ratingText).font(.system(size: 12, weight: .bold))
                            }
                            .foregroundStyle(.white)
                        }
                    }

                    Text(item.displayTitle)
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineLimit(2)

                    if let ov = item.overview, !ov.isEmpty {
                        Text(ov)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.76))
                            .lineLimit(2)
                    }

                    HStack(spacing: 5) {
                        Image(systemName: "play.fill").font(.system(size: 11, weight: .bold))
                        Text("Открыть").font(.system(size: 12.5, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(PfColors.accent.opacity(0.88), in: Capsule())
                    .padding(.top, 2)
                }
                .padding(16)
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 252, maxHeight: 252)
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
        let item = entry.item ?? CatalogItem(uid: entry.uid, id: entry.uid, type: "movie", title: entry.resolvedTitle)
        Button(action: onTap) {
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 6) {
                    ZStack(alignment: .bottomLeading) {
                        FallbackAsyncImage(
                            primaryUrl: api.resolveImageUrl(item.nonEmptyBackdrop, item: item, width: 480),
                            fallbackUrl: api.resolveImageUrl(item.nonEmptyPoster, item: item, width: 400)
                        )
                        .frame(width: 206, height: 116)
                        .clipped()

                        LinearGradient(
                            colors: [.clear, .black.opacity(0.25), .black.opacity(0.88)],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        VStack(alignment: .leading, spacing: 5) {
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
                                    Capsule().fill(Color.white.opacity(0.28))
                                    Capsule().fill(PfColors.accent).frame(width: g.size.width * pct)
                                }
                            }
                            .frame(height: 3.5)
                        }
                        .padding(9)
                    }
                    .frame(width: 206, height: 116)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 1))

                    Text(entry.resolvedTitle)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .frame(width: 206, alignment: .leading)

                    let displaySub: String = {
                        let raw = (entry.subtitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        let low = raw.lowercased()
                        if item.type == "movie" {
                            if low == "серия 1" || low.hasPrefix("серия 1 ") {
                                return item.typeDisplay
                            }
                            if low.hasPrefix("серия 1 · ") {
                                return String(raw.dropFirst("серия 1 · ".count))
                            }
                            if low.hasPrefix("серия ") {
                                return item.typeDisplay
                            }
                        }
                        return raw
                    }()
                    if !displaySub.isEmpty {
                        Text(displaySub)
                            .font(.system(size: 11))
                            .foregroundStyle(PfColors.textSecondary)
                            .lineLimit(1)
                            .frame(width: 206, alignment: .leading)
                    }
                }

                Button(action: onDelete) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 0.75))
                }
                .buttonStyle(.plain)
                .padding(7)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Local Jellyfin Library

struct LocalLibraryView: View {
    @EnvironmentObject var vm: MainViewModel
    private let cols = [
        GridItem(.adaptive(minimum: 108, maximum: 150), spacing: 12)
    ]

    private var filteredItems: [CatalogItem] {
        let q = vm.localQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return vm.localItems.filter { it in
            let catOk = vm.localCategory == "all" || it.local_cat == vm.localCategory
            let qOk = q.isEmpty || it.displayTitle.lowercased().contains(q) || (it.original_title ?? "").lowercased().contains(q)
            return catOk && qOk
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Локальная библиотека")
                    .font(.system(size: 24, weight: .heavy))
                    .foregroundStyle(.white)
                Spacer()
                IconCircleButton(icon: "arrow.clockwise") {
                    Task { await vm.refreshLocalLibrary() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            let allCnt = vm.localItems.count
            let movCnt = vm.localItems.filter { $0.local_cat == "movies" }.count
            let serCnt = vm.localItems.filter { $0.local_cat == "series" }.count
            let aniCnt = vm.localItems.filter { $0.local_cat == "anime" }.count

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FilterChip(title: "Все (\(allCnt))", active: vm.localCategory == "all") { vm.localCategory = "all" }
                    FilterChip(title: "Фильмы (\(movCnt))", active: vm.localCategory == "movies") { vm.localCategory = "movies" }
                    FilterChip(title: "Сериалы (\(serCnt))", active: vm.localCategory == "series") { vm.localCategory = "series" }
                    FilterChip(title: "Аниме (\(aniCnt))", active: vm.localCategory == "anime") { vm.localCategory = "anime" }
                }
                .padding(.horizontal, 16)
            }

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(PfColors.textSecondary)
                TextField("Поиск по серверной медиатеке…", text: $vm.localQuery)
                    .font(.system(size: 14.5))
                    .foregroundStyle(.white)
                if !vm.localQuery.isEmpty {
                    Button { vm.localQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(PfColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
            .padding(.horizontal, 16)

            if vm.localLoading && !vm.localLoaded {
                Spacer()
                HStack { Spacer(); ProgressView().tint(PfColors.accent); Spacer() }
                Spacer()
            } else if filteredItems.isEmpty {
                Spacer()
                HStack {
                    Spacer()
                    Text("В этой категории пока пусто")
                        .font(.system(size: 14))
                        .foregroundStyle(PfColors.textSecondary)
                    Spacer()
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(filteredItems, id: \.stableUid) { item in
                            Button {
                                vm.openDetail(item)
                            } label: {
                                PosterCardView(item: item, api: vm.api, width: 108, listBadge: vm.badgeFor(item))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 98)
                }
                .refreshable {
                    await vm.refreshLocalLibrary()
                }
            }
        }
    }
}

// MARK: - Search

struct SearchView: View {
    @EnvironmentObject var vm: MainViewModel
    @State private var query: String = ""
    @State private var searchMode: String = "classic" // "classic" | "vibe"
    @State private var debounceTask: Task<Void, Never>? = nil
    @State private var showAIConciergeSheet: Bool = false

    private let cols = [
        GridItem(.adaptive(minimum: 108, maximum: 150), spacing: 12)
    ]

    private let searchTypes: [(key: String, label: String)] = [
        ("all", "Всё"),
        ("movies", "Фильмы"),
        ("series", "Сериалы"),
        ("anime", "Аниме"),
    ]

    private let vibePrompts: [String] = [
        "Уютное аниме на вечер",
        "Мрачный детектив с неожиданным финалом",
        "Космос, одиночество и философия",
        "Фильм со сломом реальности",
        "Лёгкая комедия для компании",
        "Киберпанк, неон и дождь",
    ]

    var body: some View {
        VStack(spacing: 12) {
            // Segmented Mode Toggle: Поиск | По сюжету
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { searchMode = "classic" }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12.5, weight: .bold))
                        Text("Поиск")
                            .font(.system(size: 13.5, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(searchMode == "classic" ? PfColors.accent.opacity(0.88) : Color.clear)
                    )
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { searchMode = "vibe" }
                    let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
                    if q.count >= 2 && vm.vibeResults.isEmpty {
                        Task { await vm.runVibeSearch(query: q) }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12.5, weight: .bold))
                        Text("По сюжету")
                            .font(.system(size: 13.5, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                searchMode == "vibe"
                                    ? LinearGradient(
                                        colors: [Color(hexString: "#A855F7").opacity(0.90), Color(hexString: "#0EA5E9").opacity(0.90)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                    : LinearGradient(colors: [.clear, .clear], startPoint: .leading, endPoint: .trailing)
                            )
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(4)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
            .padding(.horizontal, 16)
            .padding(.top, 12)

            // AI-Киноконсьерж Frosted Liquid Glass Banner Button (v3.2.0)
            Button {
                showAIConciergeSheet = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(
                            LinearGradient(
                                colors: [Color(hexString: "#A855F7").opacity(0.85), PfColors.accent.opacity(0.85)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: Circle()
                        )
                        .overlay(Circle().stroke(Color.white.opacity(0.42), lineWidth: 0.9))

                    VStack(alignment: .leading, spacing: 1) {
                        Text("AI-Консьерж")
                            .font(.system(size: 13.5, weight: .heavy))
                            .foregroundStyle(.white)
                        Text("Подбор по описанию без просмотренного")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(PfColors.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background {
                    ZStack {
                        Capsule().fill(.ultraThinMaterial)
                        Capsule().fill(
                            LinearGradient(
                                colors: [Color(hexString: "#A855F7").opacity(0.22), PfColors.accent.opacity(0.18)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    }
                }
                .overlay(Capsule().stroke(Color(hexString: "#A855F7").opacity(0.48), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)

            HStack(spacing: 10) {
                Image(systemName: searchMode == "vibe" ? "sparkles" : "magnifyingglass")
                    .foregroundStyle(searchMode == "vibe" ? Color(hexString: "#C084FC") : PfColors.textSecondary)
                TextField(
                    searchMode == "vibe" ? "Опишите сюжет, вайб или настроение…" : "Фильмы, сериалы, аниме, актёры…",
                    text: $query
                )
                    .font(.system(size: 15))
                    .foregroundStyle(.white)
                    .submitLabel(.search)
                    .onSubmit {
                        if searchMode == "vibe" {
                            Task { await vm.runVibeSearch(query: query) }
                        } else {
                            Task { await vm.runSearch(query: query) }
                        }
                    }
                    .onChange(of: query) { val in
                        debounceTask?.cancel()
                        if searchMode == "vibe" {
                            if val.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                vm.vibeResults = []
                                vm.vibeMatchedThemes = []
                            }
                            return
                        }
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
                        vm.vibeResults = []
                        vm.vibeMatchedThemes = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(PfColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
                if searchMode == "vibe" {
                    Button {
                        Task { await vm.runVibeSearch(query: query) }
                    } label: {
                        Text("Найти")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Color(hexString: "#A855F7").opacity(0.88), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(searchMode == "vibe" ? Color(hexString: "#A855F7").opacity(0.50) : PfColors.glassBorder, lineWidth: 1)
            )
            .padding(.horizontal, 16)

            if searchMode == "vibe" {
                vibeSearchContent
            } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(searchTypes, id: \.key) { st in
                        FilterChip(title: st.label, active: vm.searchType == st.key) {
                            Task { await vm.runSearch(query: query, mediaType: st.key) }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }

            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.count < 2 {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if !vm.recentSearches.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Недавние запросы")
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundStyle(PfColors.textSecondary)
                                    Spacer()
                                    Button("Очистить") {
                                        vm.clearRecentSearches()
                                    }
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(PfColors.accent)
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 16)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(vm.recentSearches, id: \.self) { rs in
                                            HStack(spacing: 6) {
                                                Button {
                                                    query = rs
                                                    Task { await vm.runSearch(query: rs) }
                                                } label: {
                                                    Text(rs)
                                                        .font(.system(size: 12.5, weight: .semibold))
                                                        .foregroundStyle(.white)
                                                }
                                                .buttonStyle(.plain)
                                                Button {
                                                    vm.removeRecentSearch(rs)
                                                } label: {
                                                    Image(systemName: "xmark")
                                                        .font(.system(size: 9.5, weight: .bold))
                                                        .foregroundStyle(PfColors.textSecondary)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(.ultraThinMaterial, in: Capsule())
                                            .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 1))
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        }
                        if !vm.localItems.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Рекомендации с вашего сервера")
                                    .font(.system(size: 16.5, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 16)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(alignment: .top, spacing: 12) {
                                        ForEach(vm.localItems.prefix(12), id: \.stableUid) { item in
                                            Button { vm.openDetail(item) } label: {
                                                PosterCardView(item: item, api: vm.api, width: 112, listBadge: vm.badgeFor(item))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        }

                        if !vm.onlineSuggestions.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("Онлайн-рекомендации")
                                        .font(.system(size: 16.5, weight: .bold))
                                        .foregroundStyle(.white)
                                    Button {
                                        vm.rebuildOnlineSuggestions()
                                    } label: {
                                        Image(systemName: "arrow.clockwise")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(PfColors.accent)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 16)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(alignment: .top, spacing: 12) {
                                        ForEach(vm.onlineSuggestions, id: \.stableUid) { item in
                                            Button { vm.openDetail(item) } label: {
                                                PosterCardView(item: item, api: vm.api, width: 112, listBadge: vm.badgeFor(item))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        }
                        if !vm.searchTrendingPeople.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Персоны в тренде")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 16)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 10) {
                                        ForEach(vm.searchTrendingPeople) { pr in
                                            let pname = pr.name ?? ""
                                            let prole = (pr.role ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                            Button {
                                                if !pname.isEmpty { vm.openPersonCredits(pname, role: "cast") }
                                            } label: {
                                                HStack(spacing: 9) {
                                                    ZStack {
                                                        Circle()
                                                            .fill(PfColors.accent.opacity(0.18))
                                                            .frame(width: 40, height: 40)
                                                        if let photoRaw = pr.photo, !photoRaw.isEmpty,
                                                           let pUrl = vm.api.resolveImageUrl(photoRaw, width: 160) {
                                                            AsyncImage(url: pUrl) { phase in
                                                                if case .success(let img) = phase {
                                                                    img.resizable().scaledToFill()
                                                                } else {
                                                                    Image(systemName: "person.fill")
                                                                        .font(.system(size: 16))
                                                                        .foregroundStyle(.white.opacity(0.75))
                                                                }
                                                            }
                                                            .frame(width: 40, height: 40)
                                                            .clipShape(Circle())
                                                        } else {
                                                            Image(systemName: "person.fill")
                                                                .font(.system(size: 16))
                                                                .foregroundStyle(.white.opacity(0.75))
                                                        }
                                                    }
                                                    .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 1))

                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text(pname)
                                                            .font(.system(size: 12.5, weight: .bold))
                                                            .foregroundStyle(.white)
                                                            .lineLimit(1)
                                                        if !prole.isEmpty {
                                                            Text(prole)
                                                                .font(.system(size: 10.5))
                                                                .foregroundStyle(PfColors.textSecondary)
                                                                .lineLimit(1)
                                                        }
                                                    }
                                                }
                                                .padding(.leading, 6)
                                                .padding(.trailing, 12)
                                                .padding(.vertical, 6)
                                                .background(.ultraThinMaterial, in: Capsule())
                                                .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 1))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        }
                        if !vm.searchTrendingItems.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Часто ищут сейчас")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 16)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(alignment: .top, spacing: 12) {
                                        ForEach(vm.searchTrendingItems, id: \.stableUid) { item in
                                            Button { vm.openDetail(item) } label: {
                                                PosterCardView(item: item, api: vm.api, width: 112, listBadge: vm.badgeFor(item))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 98)
                    .onAppear { vm.loadSearchTrending() }
                }
            } else if vm.searchLoading {
                Spacer()
                ProgressView().tint(PfColors.accent)
                Spacer()
            } else {
                let localHits = vm.localItems.filter {
                    $0.displayTitle.localizedCaseInsensitiveContains(trimmed) || ($0.original_title ?? "").localizedCaseInsensitiveContains(trimmed)
                }
                let merged: [CatalogItem] = {
                    var seen = Set<String>()
                    var list: [CatalogItem] = []
                    for it in localHits + vm.searchResults {
                        if !seen.contains(it.stableUid) {
                            seen.insert(it.stableUid)
                            list.append(it)
                        }
                    }
                    return list
                }()

                if merged.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "film.stack")
                            .font(.system(size: 38))
                            .foregroundStyle(PfColors.textSecondary)
                        Text("Ничего не найдено")
                            .font(.system(size: 14))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: cols, spacing: 14) {
                            ForEach(merged, id: \.stableUid) { item in
                                Button {
                                    vm.openDetail(item)
                                } label: {
                                    PosterCardView(item: item, api: vm.api, width: 108, listBadge: vm.badgeFor(item))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 98)
                    }
                }
            }
            }
        }
        .onAppear {
            vm.ensureSearchSuggestions()
        }
        .sheet(isPresented: $showAIConciergeSheet) {
            AIConciergeSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
    }

    @ViewBuilder
    private var vibeSearchContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Clickable Vibe Prompt Chips
                VStack(alignment: .leading, spacing: 8) {
                    Text("Идеи запросов")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(PfColors.textSecondary)
                        .padding(.horizontal, 16)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(vibePrompts, id: \.self) { prompt in
                                Button {
                                    query = prompt
                                    Task { await vm.runVibeSearch(query: prompt) }
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "sparkles")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(Color(hexString: "#C084FC"))
                                        Text(prompt)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(.white)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(.ultraThinMaterial, in: Capsule())
                                    .overlay(Capsule().stroke(Color(hexString: "#A855F7").opacity(0.40), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }

                if !vm.vibeMatchedThemes.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(vm.vibeMatchedThemes, id: \.self) { th in
                                let cleanTh = pfStripEmojis(th)
                                if !cleanTh.isEmpty {
                                    BadgeText(text: "#\(cleanTh)", color: Color(hexString: "#22D3EE"))
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }

                if vm.vibeLoading {
                    HStack {
                        Spacer()
                        VStack(spacing: 10) {
                            ProgressView().tint(Color(hexString: "#C084FC")).scaleEffect(1.2)
                            Text("ИИ подбирает тайтлы по атмосфере…")
                                .font(.system(size: 13))
                                .foregroundStyle(PfColors.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 44)
                } else if vm.vibeResults.isEmpty {
                    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                    VStack(spacing: 8) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 36))
                            .foregroundStyle(Color(hexString: "#C084FC").opacity(0.8))
                        Text(trimmed.count >= 2 ? "По этому описанию ничего не нашлось — попробуйте другой запрос" : "Опишите сюжет или выберите идею выше")
                            .font(.system(size: 13.5))
                            .foregroundStyle(PfColors.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(vm.vibeResults, id: \.stableUid) { item in
                            Button {
                                vm.openDetail(item)
                            } label: {
                                LiquidGlassCard(cornerRadius: 18) {
                                    HStack(alignment: .top, spacing: 12) {
                                        FallbackAsyncImage(
                                            primaryUrl: vm.api.resolveImageUrl(item.nonEmptyPoster, item: item, width: 260),
                                            fallbackUrl: vm.api.resolveImageUrl(item.nonEmptyBackdrop, item: item, width: 260)
                                        )
                                        .frame(width: 74, height: 110)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 0.9))

                                        VStack(alignment: .leading, spacing: 6) {
                                            HStack(alignment: .top, spacing: 6) {
                                                Text(item.displayTitle)
                                                    .font(.system(size: 15, weight: .bold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(2)
                                                    .multilineTextAlignment(.leading)
                                                Spacer(minLength: 4)
                                                if let pct = item.match_pct, pct > 0 {
                                                    let matchColor = pct >= 85 ? Color(hexString: "#34D399") : Color(hexString: "#22D3EE")
                                                    Text("\(pct)%")
                                                        .font(.system(size: 11.5, weight: .heavy))
                                                        .monospacedDigit()
                                                        .foregroundStyle(.white)
                                                        .padding(.horizontal, 8)
                                                        .padding(.vertical, 3.5)
                                                        .background(matchColor.opacity(0.28), in: Capsule())
                                                        .overlay(Capsule().stroke(matchColor.opacity(0.80), lineWidth: 1))
                                                }
                                            }

                                            HStack(spacing: 6) {
                                                BadgeText(text: item.typeDisplay, color: Color.white.opacity(0.5))
                                                if !item.yearText.isEmpty {
                                                    BadgeText(text: item.yearText, color: Color.white.opacity(0.5))
                                                }
                                                if item.numericRating > 0 {
                                                    BadgeText(text: "★ \(item.ratingText)", color: PfColors.accent)
                                                }
                                            }

                                            if let whyRaw = item.why_match, !pfStripEmojis(whyRaw).isEmpty {
                                                Text(pfStripEmojis(whyRaw))
                                                    .font(.system(size: 12.5, weight: .medium))
                                                    .foregroundStyle(Color(hexString: "#BAE6FD"))
                                                    .multilineTextAlignment(.leading)
                                                    .lineLimit(3)
                                            } else if let ov = item.overview, !ov.isEmpty {
                                                Text(ov)
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(PfColors.textSecondary)
                                                    .multilineTextAlignment(.leading)
                                                    .lineLimit(2)
                                            }
                                        }
                                    }
                                    .padding(11)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 102)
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
                                PosterCardView(item: item, api: vm.api, width: 108, listBadge: vm.badgeFor(item))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 98)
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
    @AppStorage("pf_smart_downloads_wifi") private var smartDownloadsWifi: Bool = false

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
                            Image(systemName: vm.offline.isWifiConnected ? "wifi" : (vm.offline.isUnmetered ? "network" : "antenna.radiowaves.left.and.right"))
                                .foregroundStyle(vm.offline.isWifiConnected ? Color.green : (vm.offline.isUnmetered ? PfColors.accent : Color.orange))
                            Text(vm.offline.isWifiConnected ? "Подключено по Wi-Fi" : (vm.offline.isUnmetered ? "Безлимитная сеть" : "Мобильная сеть (ограничено)"))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                        }

                        Divider().overlay(Color.white.opacity(0.12))

                        VStack(alignment: .leading, spacing: 3) {
                            Toggle("Умные загрузки по Wi-Fi", isOn: $smartDownloadsWifi)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .tint(PfColors.accent)
                            Text("Автозагрузка следующей серии по Wi-Fi после 50% просмотра")
                                .font(.system(size: 11.5))
                                .foregroundStyle(PfColors.textSecondary)
                        }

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

                        Toggle("Автоскачивание в конце серии", isOn: Binding(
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
            .padding(.bottom, 98)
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
    @AppStorage("pf_smart_downloads_wifi") private var smartDownloadsWifi: Bool = false
    @State private var voice: String = ""
    @State private var quality: String = ""
    @State private var origSub: Bool = false
    @State private var transcodeProfile: String = "auto"
    @State private var showWhatsNewSheet: Bool = false

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                Form {
                    Section("Предпочитаемая студия / озвучка") {
                        TextField("Озвучка (например: ТО Дубляжная, DreamCast)", text: $voice)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(["", "ТО Дубляжная", "DreamCast", "Studio Band", "AniLibria", "AniDUB", "AniBaza", "AnimeVost", "SHIZA", "Дубляж", "LostFilm", "HDRezka"], id: \.self) { v in
                                    Button {
                                        voice = v
                                    } label: {
                                        Text(v.isEmpty ? "Любая" : v)
                                            .font(.system(size: 11.5, weight: .bold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Capsule().fill(voice == v ? PfColors.accent : Color.white.opacity(0.10)))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        Picker("Качество", selection: $quality) {
                            Text("Авто").tag("")
                            Text("1080p").tag("1080p")
                            Text("4K / 2160p").tag("4k")
                            Text("720p").tag("720p")
                        }
                        Picker("Стриминг по умолчанию (LTE / Wi-Fi)", selection: $transcodeProfile) {
                            Text("Авто (без потерь)").tag("auto")
                            Text("PanderVision 4K").tag("4k")
                            Text("1080p").tag("1080p")
                            Text("720p (LTE эконом.)").tag("720p")
                            Text("480p (слабая сеть)").tag("480p")
                        }
                        Toggle("Авто PanderVision 4K для онлайн-плееров", isOn: Binding(
                            get: { vm.rx9070AutoEnabled },
                            set: { vm.setRx9070Auto($0) }
                        ))
                        Toggle("60 FPS интерполяция (PanderVision)", isOn: Binding(
                            get: { vm.rx9070Fps60 },
                            set: { vm.setRx9070Fps60($0) }
                        ))
                        Toggle("Предпочитать оригинал + русские субтитры", isOn: $origSub)
                    }
                    Section("Умные офлайн-загрузки") {
                        Toggle("Умные загрузки по Wi-Fi", isOn: $smartDownloadsWifi)
                        Toggle("Удалять просмотренные офлайн-серии", isOn: Binding(
                            get: { vm.smartAutoDeleteWatched },
                            set: { _ in vm.toggleSmartAutoDelete() }
                        ))
                    }
                    Section("Детский режим и возраст") {
                        Picker("Ограничение", selection: Binding<String>(
                            get: {
                                if vm.kidsMode { return "kids:\(vm.kidsTier)" }
                                return vm.ageLimit == 16 ? "16" : "off"
                            },
                            set: { v in
                                if v == "off" { vm.applyKidsSettings(mode: false, tier: "5-8", newAge: 0) }
                                else if v == "16" { vm.applyKidsSettings(mode: false, tier: "5-8", newAge: 16) }
                                else if v.hasPrefix("kids:") {
                                    let t = String(v.dropFirst(5))
                                    let a = t == "0-4" ? 4 : (t == "5-8" ? 8 : 12)
                                    vm.applyKidsSettings(mode: true, tier: t, newAge: a)
                                }
                            }
                        )) {
                            Text("Без ограничений (18+)").tag("off")
                            Text("До 16+").tag("16")
                            Text("Детям 9–13 лет").tag("kids:9-13")
                            Text("Детям 5–8 лет").tag("kids:5-8")
                            Text("Малыши 0–4 года").tag("kids:0-4")
                        }
                    }
                    Section("О приложении") {
                        Button {
                            showWhatsNewSheet = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Color(hexString: "#C084FC"))
                                    .frame(width: 26, height: 26)
                                    .background(Color(hexString: "#A855F7").opacity(0.22), in: Circle())
                                Text("Что нового в v\(WhatsNewSheet.currentVersion)")
                                    .foregroundStyle(.white)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                        }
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
                            vm.saveProfilePrefs(voice: voice.trimmingCharacters(in: .whitespaces), quality: quality, origSub: origSub, transcodeProfile: transcodeProfile)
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
            transcodeProfile = vm.defaultTranscodeProfile
        }
        .sheet(isPresented: $showWhatsNewSheet) {
            WhatsNewSheet()
                .preferredColorScheme(.dark)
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

    @State private var torrentFilterQuality: String = "all"
    @State private var torrentFilterVoice: String = "all"
    @State private var torrentHideCam: Bool = false
    @State private var packSeasonFilter: String = "all"
    @State private var selectedEmbedSeason: Int = 1
    @State private var selectedLocalSeason: Int = 1
    @State private var showMarkUpToAlert: Bool = false
    @State private var markUpToInput: String = ""
    @State private var noteDraft: String = ""
    @State private var revText: String = ""
    @State private var revScore: Int = 0
    @State private var revSpoiler: Bool = false
    @State private var revealedSpoilerIds: Set<String> = []
    @State private var revealedFactIndices: Set<Int> = []
    @State private var showRecapSheet: Bool = false
    @State private var activeJournalArticle: TitleInsightArticle? = nil
    @State private var photoLightbox: PhotoLightboxRequest? = nil
    @State private var hideFillers: Bool = false
    @State private var torrentsCollapsed: Bool = true
    private let aniQualities = ["1080p", "720p", "480p"]

    private var detailGalleryUrls: [String] {
        var result: [String] = []
        var seen: Set<String> = []
        func appendUnique(_ raw: String?) {
            guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return }
            if seen.insert(s).inserted {
                result.append(s)
            }
        }
        appendUnique(item.nonEmptyPoster)
        for s in vm.detailExtras?.gallery?.stills ?? [] { appendUnique(s) }
        for p in vm.detailExtras?.gallery?.posters ?? [] { appendUnique(p) }
        return result
    }

    private func openGalleryLightbox(url rawUrl: String?) {
        let all = detailGalleryUrls
        guard !all.isEmpty else { return }
        let idx = rawUrl.flatMap { u in all.firstIndex(of: u.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0
        photoLightbox = PhotoLightboxRequest(urls: all, initialIndex: idx)
    }

    private var topVoices: [String] {
        var counts: [String: Int] = [:]
        for rel in vm.detailTorrents {
            for v in rel.voices ?? [] where !v.isEmpty {
                counts[v, default: 0] += 1
            }
        }
        return counts.sorted { $0.value > $1.value }.prefix(20).map { $0.key }
    }

    private var availableQualities: [String] {
        ["4K", "1080p", "720p"].filter { q in
            vm.detailTorrents.contains { ($0.quality ?? "") == q }
        }
    }

    private var filteredTorrents: [TorrentRelease] {
        vm.detailTorrents
            .filter { r in
                let qOk = torrentFilterQuality == "all" || (r.quality ?? "") == torrentFilterQuality
                let vOk = torrentFilterVoice == "all" || (r.voices ?? []).contains(torrentFilterVoice)
                let cOk = !torrentHideCam || !(r.is_cam ?? false)
                return qOk && vOk && cOk
            }
            .sorted { a, b in
                let a3d = a.is_3d ?? false
                let b3d = b.is_3d ?? false
                if a3d != b3d { return !a3d }
                let aRu = a.is_ru ?? false
                let bRu = b.is_ru ?? false
                if aRu != bRu { return aRu }
                return (a.seeders ?? 0) > (b.seeders ?? 0)
            }
    }

    private var backdropUrl: URL? {
        let raw = (vm.detailExtras?.backdrop?.isEmpty == false ? vm.detailExtras?.backdrop : nil)
            ?? item.nonEmptyBackdrop
        return vm.api.resolveImageUrl(raw, item: item, width: 1440)
    }

    private var currentEpisodeNum: Int? {
        if let cw = vm.continueItems.first(where: { $0.uid == item.stableUid }),
           let ep = cw.episode_num, ep > 0 {
            return cw.isEpisodeFinished ? (ep + 1) : ep
        }
        if let next = vm.detailNextUnwatchedEp, next > 0 {
            return next
        }
        return nil
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 18) {
                    // Clean Nav Bar
                    HStack {
                        GlassPillButton(title: "Назад", icon: "chevron.left") {
                            dismiss()
                        }
                        Spacer()
                        if vm.openingTorrent || vm.startingPlay {
                            HStack(spacing: 8) {
                                ProgressView().tint(PfColors.accent)
                                Text(vm.openingTorrent ? "Открываем…" : "Запуск…")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                        } else if let encodedUid = item.stableUid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                                  let shareUrl = URL(string: "https://kino.gamepander.ru/watch/\(encodedUid)") {
                            ShareLink(item: shareUrl) {
                                HStack(spacing: 6) {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.system(size: 13, weight: .semibold))
                                    Text("Поделиться")
                                        .font(.system(size: 13, weight: .bold))
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Color.white.opacity(0.11)))
                                .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)

                    // Liquid Glass 2.0 Detail Hero Stage
                    LiquidGlassCard(cornerRadius: 24) {
                        VStack(alignment: .leading, spacing: 0) {
                            // Top Backdrop Stage with Deep Gradient Scrim + PanderVision 4K Status Badge
                            ZStack(alignment: .topTrailing) {
                                FallbackAsyncImage(
                                    primaryUrl: backdropUrl,
                                    fallbackUrl: vm.api.resolveImageUrl(item.nonEmptyPoster, item: item, width: 560)
                                )
                                .frame(maxWidth: .infinity)
                                .frame(height: 158)
                                .clipped()
                                .overlay(
                                    LinearGradient(
                                        colors: [
                                            Color.black.opacity(0.18),
                                            Color(hexString: "#0A101E").opacity(0.62),
                                            Color(hexString: "#0A101E").opacity(0.96)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )

                                if vm.gpuOnline {
                                    let pvOn = vm.rx9070AutoEnabled
                                    let pvTint = pvOn ? Color(hexString: "#34D399") : Color(hexString: "#94A3B8")
                                    Button {
                                        vm.setRx9070Auto(!vm.rx9070AutoEnabled)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "bolt.fill")
                                                .font(.system(size: 10.5, weight: .bold))
                                                .foregroundStyle(pvTint)
                                            Text(pvOn ? "PanderVision 4K HEVC" : "PanderVision: Выкл")
                                                .font(.system(size: 10.5, weight: .heavy))
                                                .foregroundStyle(.white)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(.ultraThinMaterial, in: Capsule())
                                        .overlay(
                                            Capsule().stroke(pvTint.opacity(pvOn ? 0.80 : 0.40), lineWidth: 1)
                                        )
                                        .shadow(color: pvOn ? pvTint.opacity(0.35) : .clear, radius: 8)
                                    }
                                    .buttonStyle(.plain)
                                    .padding(12)
                                }
                            }
                            .frame(height: 158)
                            .clipped()

                            VStack(alignment: .leading, spacing: 14) {
                                HStack(alignment: .bottom, spacing: 14) {
                                    Button {
                                        openGalleryLightbox(url: item.nonEmptyPoster)
                                    } label: {
                                        ZStack(alignment: .bottomTrailing) {
                                            FallbackAsyncImage(
                                                primaryUrl: vm.api.resolveImageUrl(item.nonEmptyPoster, item: item, width: 400),
                                                fallbackUrl: vm.api.resolveImageUrl(item.nonEmptyBackdrop, item: item, width: 400)
                                            )
                                            .frame(width: 112, height: 168)
                                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                    .stroke(
                                                        LinearGradient(
                                                            colors: [Color.white.opacity(0.45), Color.white.opacity(0.14)],
                                                            startPoint: .topLeading,
                                                            endPoint: .bottomTrailing
                                                        ),
                                                        lineWidth: 1.2
                                                    )
                                            )
                                            .shadow(color: .black.opacity(0.55), radius: 14, x: 0, y: 8)

                                            if !detailGalleryUrls.isEmpty {
                                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .foregroundStyle(.white.opacity(0.92))
                                                    .frame(width: 22, height: 22)
                                                    .background(.ultraThinMaterial, in: Circle())
                                                    .overlay(Circle().stroke(Color.white.opacity(0.32), lineWidth: 0.75))
                                                    .padding(6)
                                            }
                                        }
                                    }
                                    .buttonStyle(.plain)

                                    VStack(alignment: .leading, spacing: 7) {
                                        Text(item.displayTitle)
                                            .font(.system(size: 20, weight: .heavy))
                                            .foregroundStyle(.white)
                                            .lineLimit(3)
                                            .shadow(color: .black.opacity(0.5), radius: 4, y: 1)

                                        if let orig = item.original_title, !orig.isEmpty, orig != item.displayTitle {
                                            Text(orig)
                                                .font(.system(size: 12.5, weight: .medium))
                                                .foregroundStyle(PfColors.textSecondary)
                                                .lineLimit(2)
                                        }

                                        // Metadata badges
                                        HStack(spacing: 6) {
                                            BadgeText(text: item.typeDisplay, color: Color.white.opacity(0.5))
                                            if !item.yearText.isEmpty {
                                                BadgeText(text: item.yearText, color: Color.white.opacity(0.5))
                                            }
                                            if item.numericRating > 0.0 {
                                                BadgeText(text: "★ \(item.ratingText)", color: PfColors.accent)
                                            }
                                            if !vm.detailFastDubBadge.isEmpty {
                                                BadgeText(text: "RU · \(vm.detailFastDubBadge)", color: .green)
                                            }
                                        }

                                        if let rt = vm.detailExtras?.runtime, !rt.isEmpty {
                                            Text(rt)
                                                .font(.system(size: 12))
                                                .foregroundStyle(PfColors.textSecondary)
                                        }
                                        if let genres = vm.detailExtras?.genres ?? item.genres, !genres.isEmpty {
                                            Text(genres.prefix(4).joined(separator: " · "))
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(PfColors.accent)
                                                .lineLimit(2)
                                        }
                                    }
                                    .padding(.bottom, 4)
                                }
                                .padding(.top, -74)

                            // Universal List Status + 1..10 Score for Movies, Series, and Anime
                            let curListSt = (vm.detailListEntry?.status?.isEmpty == false ? vm.detailListEntry?.status : nil) ?? vm.detailShikiRate?.rate?.status ?? ""
                            let curListSc = (vm.detailListEntry?.score ?? 0) > 0 ? (vm.detailListEntry?.score ?? 0) : (vm.detailShikiRate?.rate?.score ?? 0)
                            VStack(alignment: .leading, spacing: 6) {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach([
                                            ("watching", "Смотрю"),
                                            ("planned", "В планах"),
                                            ("completed", "Просмотрено"),
                                            ("rewatching", "Пересматриваю"),
                                            ("on_hold", "Отложено"),
                                            ("dropped", "Брошено"),
                                        ], id: \.0) { st, lbl in
                                            FilterChip(title: lbl, active: curListSt == st) {
                                                vm.updateItemListEntry(item, status: st)
                                            }
                                        }
                                        Menu {
                                            Button("Сбросить оценку") {
                                                vm.updateItemListEntry(item, score: 0)
                                            }
                                            ForEach((1...10).reversed(), id: \.self) { sc in
                                                Button {
                                                    vm.updateItemListEntry(item, score: sc)
                                                } label: {
                                                    Label("\(sc) / 10", systemImage: curListSc == sc ? "checkmark" : "star.fill")
                                                }
                                            }
                                        } label: {
                                            FilterChip(
                                                title: curListSc > 0 ? "\(curListSc) / 10" : "Оценить",
                                                icon: "star.fill",
                                                active: curListSc > 0
                                            ) {}
                                            .allowsHitTesting(false)
                                        }
                                        if !curListSt.isEmpty || curListSc > 0 {
                                            FilterChip(title: "Убрать", active: false) {
                                                vm.updateItemListEntry(item, remove: true)
                                            }
                                        }
                                    }
                                }
                                let curReact = vm.detailExtras?.user_reaction?.reaction ?? vm.detailListEntry?.reaction ?? ""
                                let curTags = vm.detailExtras?.user_reaction?.tags ?? vm.detailListEntry?.reaction_tags ?? []
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach([("love", "Превосходно", "flame.fill"), ("like", "Нравится", "hand.thumbsup.fill"), ("dislike", "Не моё", "hand.thumbsdown.fill")], id: \.0) { rk, rl, ri in
                                            FilterChip(title: rl, icon: ri, active: curReact == rk) {
                                                vm.reactToTitle(item, reaction: curReact == rk ? "" : rk, tags: curTags)
                                            }
                                        }
                                        ForEach([("plot", "Сюжет"), ("visual", "Картинка"), ("sound", "Саундтрек")], id: \.0) { tk, tl in
                                            let on = curTags.contains(tk)
                                            FilterChip(title: "+ \(tl)", active: on) {
                                                let nxt = on ? curTags.filter { $0 != tk } : (curTags + [tk])
                                                vm.reactToTitle(item, reaction: curReact.isEmpty ? "like" : curReact, tags: nxt)
                                            }
                                        }
                                    }
                                }
                                HStack(spacing: 8) {
                                    TextField("Личная заметка (сезон/мысль)…", text: $noteDraft)
                                        .font(.system(size: 13))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                                    FilterChip(title: "Сохранить", active: !noteDraft.isEmpty) {
                                        let st = curListSt.isEmpty && !noteDraft.isEmpty ? "planned" : (curListSt.isEmpty ? nil : curListSt)
                                        vm.updateItemListEntry(item, status: st, note: noteDraft.trimmingCharacters(in: .whitespacesAndNewlines))
                                    }
                                }
                                .onAppear { noteDraft = vm.detailListEntry?.note ?? "" }
                                .onChange(of: vm.detailListEntry?.note ?? "") { val in
                                    if noteDraft.isEmpty && !val.isEmpty { noteDraft = val }
                                }
                            }

                            if let dir = vm.detailExtras?.director, !dir.isEmpty {
                                let dirRole = item.type == "anime" ? "studio" : "director"
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        Text(item.type == "anime" ? "Студия:" : "Режиссёр:")
                                            .font(.system(size: 12))
                                            .foregroundStyle(PfColors.textSecondary)
                                        ForEach(dir.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }, id: \.self) { dn in
                                            FilterChip(title: dn, active: false) {
                                                vm.openPersonCredits(dn, role: dirRole)
                                            }
                                        }
                                    }
                                }
                            }
                            if let cast = vm.detailExtras?.cast, !cast.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        Text("В ролях:")
                                            .font(.system(size: 12))
                                            .foregroundStyle(PfColors.textSecondary)
                                        ForEach(cast.prefix(6), id: \.self) { actor in
                                            FilterChip(title: actor, active: false) {
                                                vm.openPersonCredits(actor, role: "cast")
                                            }
                                        }
                                    }
                                }
                            }

                            let desc = (item.overview?.isEmpty == false ? item.overview : nil) ?? vm.detailAni?.description
                            if let ov = desc, !ov.isEmpty {
                                Text(ov)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(.white.opacity(0.86))
                                    .lineSpacing(3)
                            }

                            // Primary Action Buttons (Glowing Primary Play Pill + Secondary Actions)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    if let lid = item.local_id, !lid.isEmpty {
                                        Button {
                                            if let first = vm.detailLocalEpisodes.first {
                                                vm.playLocalItem(item, playId: first.id, subtitle: "Серия \(first.IndexNumber ?? 1)", episodeNum: first.IndexNumber ?? 1, allEpisodes: vm.detailLocalEpisodes, epIndex: 0)
                                            } else {
                                                vm.playLocalItem(item, playId: lid, subtitle: item.typeDisplay, episodeNum: nil)
                                            }
                                        } label: {
                                            HStack(spacing: 6) {
                                                Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                                                Text("Смотреть с сервера").font(.system(size: 13.5, weight: .heavy))
                                            }
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 9)
                                            .background(
                                                LinearGradient(
                                                    colors: [Color(hexString: "#0EA5E9"), PfColors.accent],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                ),
                                                in: Capsule()
                                            )
                                            .overlay(Capsule().stroke(Color.white.opacity(0.50), lineWidth: 1))
                                            .shadow(color: PfColors.accent.opacity(0.48), radius: 10, x: 0, y: 3)
                                        }
                                        .buttonStyle(.plain)
                                        if vm.detailLocalEpisodes.isEmpty {
                                            let dlId = "loc:\(lid)"
                                            let saved = vm.offline.findCompleted(dlId) != nil
                                            GlassPillButton(title: saved ? "Скачано" : "Скачать", icon: saved ? "checkmark.circle.fill" : "arrow.down.circle") {
                                                vm.downloadLocalItem(item, playId: lid)
                                            }
                                        }
                                    } else {
                                        if vm.detailUnreleased {
                                            GlassPillButton(title: vm.detailUnreleasedReason.isEmpty ? "Скоро выйдет" : vm.detailUnreleasedReason, icon: "clock") {
                                                vm.toggleHdAlert(item)
                                            }
                                        } else {
                                            Button {
                                                vm.quickPlaySmart(item)
                                            } label: {
                                                HStack(spacing: 6) {
                                                    Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                                                    Text("Смотреть сразу").font(.system(size: 13.5, weight: .heavy))
                                                }
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 16)
                                                .padding(.vertical, 9)
                                                .background(
                                                    LinearGradient(
                                                        colors: [Color(hexString: "#0EA5E9"), PfColors.accent],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    ),
                                                    in: Capsule()
                                                )
                                                .overlay(Capsule().stroke(Color.white.opacity(0.50), lineWidth: 1))
                                                .shadow(color: PfColors.accent.opacity(0.48), radius: 10, x: 0, y: 3)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        GlassPillButton(title: "Трейлер", icon: "film.fill") {
                                            vm.playTrailer(item)
                                        }
                                        let recapItemType = (item.type ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                                        if recapItemType == "series" || recapItemType == "anime" || item.stableUid.hasPrefix("shiki:") {
                                            GlassPillButton(title: "Что было ранее", icon: "clock.arrow.circlepath") {
                                                showRecapSheet = true
                                            }
                                        }
                                        if !vm.detailUnreleased {
                                            GlassPillButton(title: "На ТВ", icon: "tv") {
                                                vm.sendToTv(item)
                                            }
                                        }
                                        if vm.gpuOnline {
                                            FilterChip(title: vm.rx9070AutoEnabled ? "PanderVision 4K HEVC: Вкл" : "PanderVision: Выкл", icon: "bolt.fill", active: vm.rx9070AutoEnabled) {
                                                vm.setRx9070Auto(!vm.rx9070AutoEnabled)
                                            }
                                        }
                                    }

                                    let inTop4 = vm.isInTop4(item)
                                    GlassPillButton(
                                        title: inTop4 ? "В Топ-4" : "Закрепить в Топ-4",
                                        icon: inTop4 ? "pin.fill" : "pin",
                                        activeTint: inTop4 ? Color(hexString: "#FBBF24") : nil
                                    ) {
                                        vm.toggleTop4(item)
                                    }

                                    let fav = vm.isFavorited(item)
                                    GlassPillButton(
                                        title: fav ? "В избранном" : "В избранное",
                                        icon: fav ? "heart.fill" : "heart",
                                        activeTint: fav ? Color(red: 0.98, green: 0.44, blue: 0.52) : nil
                                    ) {
                                        vm.toggleFavorite(item)
                                    }

                                    Menu {
                                        if vm.userCollections.isEmpty {
                                            Text("Создайте коллекцию в Профиле")
                                        } else {
                                            ForEach(vm.userCollections) { col in
                                                let has = col.items?.contains(where: { $0.stableUid == item.stableUid }) == true
                                                Button {
                                                    vm.toggleCollectionItem(collectionId: col.id, item: item)
                                                } label: {
                                                    Label(col.name, systemImage: has ? "checkmark" : "plus")
                                                }
                                            }
                                        }
                                    } label: {
                                        GlassPillButton(title: "В коллекцию", icon: "text.badge.plus") {}
                                            .allowsHitTesting(false)
                                    }

                                    if !vm.watchClubs.isEmpty {
                                        Menu {
                                            ForEach(vm.watchClubs) { club in
                                                let inClub = club.items?.contains(where: { $0.uid == item.stableUid }) == true
                                                Button {
                                                    Task { await vm.addTitleToWatchClub(code: club.code, item: item) }
                                                } label: {
                                                    Label(club.displayName, systemImage: inClub ? "checkmark" : "plus")
                                                }
                                            }
                                        } label: {
                                            GlassPillButton(title: "В Кино-клуб", icon: "person.3.fill", activeTint: Color(hexString: "#A855F7")) {}
                                                .allowsHitTesting(false)
                                        }
                                    }
                                    let isEpisodicItem = ["anime", "series"].contains((item.type ?? "").lowercased())
                                    if isEpisodicItem {
                                        let isEpSub = vm.isSubscribedToEpisodes(item)
                                        GlassPillButton(
                                            title: isEpSub ? "Уведомления вкл." : "Уведомлять о сериях",
                                            icon: isEpSub ? "bell.fill" : "bell",
                                            primary: isEpSub,
                                            activeTint: isEpSub ? PfColors.accent : nil
                                        ) {
                                            vm.toggleEpisodeSubscription(item)
                                        }
                                    } else if (item.local_id ?? "").isEmpty {
                                        let hasHdAlert = vm.hdAlerts.contains(item.stableUid)
                                        GlassPillButton(
                                            title: hasHdAlert ? "Жду HD" : "Уведомить о HD",
                                            icon: hasHdAlert ? "bell.fill" : "bell",
                                            primary: hasHdAlert
                                        ) {
                                            vm.toggleHdAlert(item)
                                        }
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                            }
                            .padding(16)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(.horizontal, 16)
                    .sheet(item: $vm.personCreditsDialog) { pRes in
                        LiquidGlassBackdrop {
                            NavigationStack {
                                ScrollView {
                                    VStack(alignment: .leading, spacing: 14) {
                                        if vm.personCreditsLoading {
                                            HStack { Spacer(); ProgressView().tint(PfColors.accent); Spacer() }.frame(height: 160)
                                        } else if let bio = pRes.person?.bio, !bio.isEmpty {
                                            Text(bio)
                                                .font(.system(size: 12.5))
                                                .foregroundStyle(PfColors.textSecondary)
                                                .padding(.horizontal, 16)
                                        }
                                        let cols = [GridItem(.adaptive(minimum: 108, maximum: 144), spacing: 12)]
                                        LazyVGrid(columns: cols, spacing: 14) {
                                            ForEach(pRes.items ?? [], id: \.stableUid) { pIt in
                                                Button {
                                                    vm.personCreditsDialog = nil
                                                    vm.openDetail(pIt)
                                                } label: {
                                                    PosterCardView(item: pIt, api: vm.api, width: 108, listBadge: vm.badgeFor(pIt))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                        .padding(.horizontal, 16)
                                    }
                                    .padding(.vertical, 16)
                                }
                                .navigationTitle(pRes.person?.name ?? "Фильмография")
                                .navigationBarTitleDisplayMode(.inline)
                                .toolbar {
                                    ToolbarItem(placement: .cancellationAction) {
                                        Button("Закрыть") { vm.personCreditsDialog = nil }
                                    }
                                }
                            }
                        }
                    }

                    // Editorial Insights: "3 причины посмотреть" + Badges + In-App Киножурнал
                    if let ins = vm.detailInsights {
                        DetailInsightsCard(
                            insights: ins,
                            onOpenArticle: { art in
                                activeJournalArticle = art
                            },
                            onOpenCollection: { col in
                                dismiss()
                                vm.openCollectionTab(
                                    tab: col.id,
                                    title: pfStripEmojis(col.title ?? col.id),
                                    subtitle: "Подборка PanderFlix",
                                    returnTo: "all"
                                )
                            }
                        )
                    }

                    // Local Server Series Episodes (with strictly ascending Season 1..N tabs)
                    if !(item.local_id ?? "").isEmpty, !vm.detailLocalEpisodes.isEmpty {
                        localEpisodesCardView
                    }

                    // Unreleased banner OR Unified Studios & Episodes + Third-Party Players
                    if vm.detailUnreleased {
                        LiquidGlassCard(cornerRadius: 20) {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("Тайтл ещё не вышел", systemImage: "hourglass")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(PfColors.accent)
                                Text(vm.detailUnreleasedReason.isEmpty ? "Релиз ожидается позже. Нажмите «Уведомить о HD», чтобы получить уведомление сразу после выхода." : vm.detailUnreleasedReason)
                                    .font(.system(size: 13))
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                            .padding(14)
                        }
                        .padding(.horizontal, 16)
                    } else if item.type == "anime" || !(vm.detailEmbedPack?.studios ?? []).isEmpty || (vm.detailLoadingFast && (item.local_id ?? "").isEmpty) {
                        studiosAndEpisodesCardView
                    }

                    // Opened Torrent Pack Files & Torrents List Card (hidden when unreleased)
                    if !vm.detailUnreleased {
                    if let pack = vm.detailPack, !pack.files.isEmpty {
                        packSectionView(pack)
                    }

                    // Torrents List Card
                    LiquidGlassCard(cornerRadius: 20) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        torrentsCollapsed.toggle()
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text("Торрент-раздачи (\(filteredTorrents.count))")
                                            .font(.system(size: 16.5, weight: .bold))
                                            .foregroundStyle(.white)
                                        Image(systemName: torrentsCollapsed ? "chevron.down" : "chevron.up")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(PfColors.textSecondary)
                                    }
                                }
                                .buttonStyle(.plain)
                                Spacer()
                                if vm.detailLoadingTorrents {
                                    ProgressView().tint(PfColors.accent)
                                } else if !vm.detailTorrents.isEmpty {
                                    GlassPillButton(title: "Быстрый старт", icon: "bolt.fill", primary: true) {
                                        vm.quickPlayBestTorrent(item, torrents: vm.detailTorrents)
                                    }
                                }
                                FilterChip(title: torrentsCollapsed ? "Развернуть" : "Свернуть", active: !torrentsCollapsed) {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        torrentsCollapsed.toggle()
                                    }
                                }
                            }

                            if !torrentsCollapsed {
                                if !availableQualities.isEmpty || !topVoices.isEmpty || vm.detailTorrents.contains(where: { $0.is_cam == true }) {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 6) {
                                            if vm.detailTorrents.contains(where: { $0.is_cam == true }) {
                                                FilterChip(title: "Без экранок", active: torrentHideCam) {
                                                    torrentHideCam.toggle()
                                                }
                                            }
                                            if !availableQualities.isEmpty {
                                                FilterChip(title: "Любое качество", active: torrentFilterQuality == "all") { torrentFilterQuality = "all" }
                                                ForEach(availableQualities, id: \.self) { q in
                                                    FilterChip(title: q, active: torrentFilterQuality == q) { torrentFilterQuality = q }
                                                }
                                            }
                                            ForEach(topVoices, id: \.self) { v in
                                                FilterChip(title: v, active: torrentFilterVoice == v) {
                                                    torrentFilterVoice = (torrentFilterVoice == v) ? "all" : v
                                                }
                                            }
                                        }
                                    }
                                }

                                if !vm.detailLoadingTorrents && filteredTorrents.isEmpty {
                                    Text("Подходящие раздачи не найдены")
                                        .font(.system(size: 13))
                                        .foregroundStyle(PfColors.textSecondary)
                                } else {
                                    ForEach(filteredTorrents.prefix(25)) { rel in
                                        HStack(spacing: 8) {
                                            Button {
                                                vm.openTorrent(item, release: rel, autoPlayMulti: false)
                                            } label: {
                                                VStack(alignment: .leading, spacing: 6) {
                                                    Text(rel.title)
                                                    .font(.system(size: 13, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .multilineTextAlignment(.leading)
                                                    .lineLimit(2)

                                                HStack(spacing: 6) {
                                                    if let idx = rel.indexer, !idx.isEmpty {
                                                        BadgeText(text: idx, color: (rel.is_ru == true) ? PfColors.accent : Color.white.opacity(0.4))
                                                    }
                                                    if let q = rel.quality, !q.isEmpty {
                                                        BadgeText(text: q, color: PfColors.accent)
                                                    }
                                                    let codecHay = "\(rel.title) \(rel.quality ?? "") \((rel.voices ?? []).joined(separator: " "))"
                                                    if codecHay.range(of: "\\b(dv|dolby\\s*vision|dovi|hdr10\\+?|hlg)\\b", options: [.regularExpression, .caseInsensitive]) != nil {
                                                        BadgeText(text: "HDR/DV · PanderVision", color: PfColors.accent)
                                                    } else if codecHay.range(of: "\\b(10[\\s._-]?bit|hi10p?|hevc|x265|h\\.?265)\\b", options: [.regularExpression, .caseInsensitive]) != nil {
                                                        BadgeText(text: "HEVC · PanderVision", color: PfColors.accent)
                                                    } else if codecHay.range(of: "\\b(ac3|eac3|ddp|dts|truehd|atmos)\\b", options: [.regularExpression, .caseInsensitive]) != nil {
                                                        BadgeText(text: "AC3/DTS · PanderVision", color: PfColors.accent)
                                                    }
                                                    if let er = rel.ep_range_label, !er.isEmpty {
                                                        let nextEp = vm.detailNextUnwatchedEp ?? 0
                                                        let isNext = nextEp > 0 && (rel.ep_range?.count ?? 0) == 2 && nextEp >= (rel.ep_range?[0] ?? 0) && nextEp <= (rel.ep_range?[1] ?? 0)
                                                        BadgeText(text: isNext ? "След. \(er)" : er, color: isNext ? .green : Color.purple)
                                                    }
                                                    if let s = rel.seeders {
                                                        BadgeText(text: "Сиды: \(s)", color: s > 5 ? .green : PfColors.accent)
                                                    }
                                                    if let sz = rel.size, sz > 0 {
                                                        Text(formatBytesShort(sz))
                                                            .font(.system(size: 11))
                                                            .foregroundStyle(PfColors.textSecondary)
                                                    }
                                                    if let voices = rel.voices, !voices.isEmpty {
                                                        Text(voices.prefix(2).joined(separator: ", "))
                                                            .font(.system(size: 11))
                                                            .foregroundStyle(PfColors.textSecondary)
                                                            .lineLimit(1)
                                                    }
                                                }
                                                if (rel.audio_preview?.isEmpty == false) || (rel.subs_preview?.isEmpty == false) {
                                                    HStack(spacing: 6) {
                                                        if let ap = rel.audio_preview, !ap.isEmpty {
                                                            BadgeText(text: ap.prefix(3).joined(separator: " · "), color: PfColors.accent)
                                                        }
                                                        if let sp = rel.subs_preview, !sp.isEmpty {
                                                            BadgeText(text: "CC \(sp.prefix(2).joined(separator: ", "))", color: .mint)
                                                        }
                                                    }
                                                }
                                            }
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(10)
                                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)

                                        VStack(spacing: 6) {
                                            Button {
                                                vm.probeTorrentRelease(item, release: rel)
                                            } label: {
                                                Group {
                                                    if vm.probingTorrentId == rel.id {
                                                        ProgressView().scaleEffect(0.65).tint(PfColors.accent)
                                                    } else {
                                                        Text("MKV")
                                                            .font(.system(size: 9.5, weight: .bold))
                                                            .foregroundStyle(.white)
                                                    }
                                                }
                                                .frame(width: 34, height: 28)
                                                .background(Color.white.opacity(0.10), in: Capsule())
                                            }
                                            .buttonStyle(.plain)

                                            Button {
                                                vm.downloadTorrentRelease(item, release: rel)
                                            } label: {
                                                Image(systemName: "arrow.down.circle")
                                                    .font(.system(size: 15, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .frame(width: 34, height: 34)
                                                    .background(Color.white.opacity(0.10), in: Circle())
                                            }
                                            .buttonStyle(.plain)

                                            Button {
                                                vm.sendToTv(item, release: rel)
                                            } label: {
                                                Image(systemName: "tv")
                                                    .font(.system(size: 13, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .frame(width: 34, height: 34)
                                                    .background(Color.white.opacity(0.10), in: Circle())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                            }
                        }
                        .padding(14)
                    }
                    .padding(.horizontal, 16)
                    }

                    charactersAndGallerySection

                    // Franchise & Similar
                    if let fr = vm.detailExtras?.franchise, !fr.isEmpty {
                        RelatedShelf(title: "Франшиза и порядок просмотра", items: fr, api: vm.api) { vm.openDetail($0) }
                    }
                    if let sim = vm.detailExtras?.similar, !sim.isEmpty {
                        RelatedShelf(title: "Похожее", items: sim, api: vm.api) { vm.openDetail($0) }
                    }

                    EpisodeCommentsSection(item: item, defaultEpisode: currentEpisodeNum)

                    reviewsSection
                }
                .frame(width: geo.size.width, alignment: .leading)
                .padding(.bottom, 36)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .background {
                LiquidGlassBackdrop {
                    if let bUrl = backdropUrl {
                        FallbackAsyncImage(
                            primaryUrl: bUrl,
                            fallbackUrl: vm.api.resolveImageUrl(item.nonEmptyPoster, item: item, width: 400)
                        )
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .ignoresSafeArea()
                        .blur(radius: 36)
                        .opacity(0.30)
                    }
                }
            }
            .onAppear {
                if vm.watchClubs.isEmpty && !vm.watchClubsLoading {
                    Task { await vm.loadWatchClubs() }
                }
            }
            .onChange(of: item.stableUid) { _ in
                selectedEmbedSeason = 1
                selectedLocalSeason = 1
                packSeasonFilter = "all"
                revealedFactIndices = []
                hideFillers = false
            }
            .onChange(of: vm.detailSelectedEmbedStudio) { _ in
                selectedEmbedSeason = 1
            }
            .sheet(isPresented: $showRecapSheet) {
                RecapSheetView(
                    item: item,
                    season: max(1, selectedEmbedSeason),
                    episode: max(2, currentEpisodeNum ?? 2)
                )
                .environmentObject(vm)
                .preferredColorScheme(.dark)
            }
            .sheet(item: $activeJournalArticle) { art in
                JournalArticleSheet(articleRef: art) { mentioned in
                    vm.openDetail(mentioned)
                }
                .environmentObject(vm)
                .preferredColorScheme(.dark)
            }
            .fullScreenCover(item: $photoLightbox) { req in
                FullscreenPhotoLightbox(urls: req.urls, initialIndex: req.initialIndex, api: vm.api)
                    .preferredColorScheme(.dark)
            }
        }
    }

    private struct IndexedLocalEp: Identifiable {
        let origIdx: Int
        let ep: JellyfinItem
        var id: String { ep.id }
    }

    private struct IndexedEmbedEp: Identifiable {
        let origIdx: Int
        let ep: EmbedEpisodeInfo
        var id: Int { origIdx }
    }

    @ViewBuilder
    private var localEpisodesCardView: some View {
        let indexedLocal: [IndexedLocalEp] = vm.detailLocalEpisodes.enumerated().map {
            IndexedLocalEp(origIdx: $0.offset, ep: $0.element)
        }
        let localSeasonGroups: [Int: [IndexedLocalEp]] = Dictionary(grouping: indexedLocal) { row in
            pfExtractSeasonNumber(explicitSeason: row.ep.ParentIndexNumber, name: row.ep.Name)
        }
        let localSeasonNums = localSeasonGroups.keys.sorted()
        let activeLocalSeason = localSeasonNums.contains(selectedLocalSeason) ? selectedLocalSeason : (localSeasonNums.first ?? 1)
        let visibleLocalRows: [IndexedLocalEp] = localSeasonNums.count > 1
            ? (localSeasonGroups[activeLocalSeason] ?? [])
            : indexedLocal

        LiquidGlassCard(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Серии на сервере (\(vm.detailLocalEpisodes.count))")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Button {
                        for (idx, ep) in vm.detailLocalEpisodes.enumerated() {
                            let eNum = ep.IndexNumber ?? (idx + 1)
                            let lbl = (ep.ParentIndexNumber != nil ? "S\(ep.ParentIndexNumber!)E\(eNum)" : "Серия \(eNum)") + " · \(ep.Name ?? "")"
                            vm.downloadLocalItem(item, playId: ep.id, subtitle: lbl, episodeNum: eNum)
                        }
                    } label: {
                        Label("Скачать все", systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(PfColors.accent)
                    }
                    .buttonStyle(.plain)
                }

                if localSeasonNums.count > 1 {
                    SeasonTabsBar(
                        seasons: localSeasonNums,
                        selectedSeason: activeLocalSeason,
                        countForSeason: { sn in (localSeasonGroups[sn] ?? []).count },
                        isSeasonCompleted: { sn in
                            let rows = localSeasonGroups[sn] ?? []
                            return !rows.isEmpty && rows.allSatisfy { row in
                                vm.isEpisodeWatched(item, epNum: row.ep.IndexNumber ?? (row.origIdx + 1))
                            }
                        },
                        onSelect: { sn in selectedLocalSeason = sn }
                    )
                }

                ForEach(visibleLocalRows) { row in
                    let idx = row.origIdx
                    let ep = row.ep
                    let eNum = ep.IndexNumber ?? (idx + 1)
                    let numTag = ep.ParentIndexNumber != nil ? "S\(ep.ParentIndexNumber!)E\(eNum)" : "\(eNum)"
                    let lbl = (ep.ParentIndexNumber != nil ? "S\(ep.ParentIndexNumber!)E\(eNum)" : "Серия \(eNum)") + ((ep.Name?.isEmpty == false) ? " · \(ep.Name!)" : "")
                    let dlId = "loc:\(ep.id)"
                    let saved = vm.offline.findCompleted(dlId) != nil
                    let watched = vm.isEpisodeWatched(item, epNum: eNum)
                    let isCurrent = !watched && (currentEpisodeNum == eNum)
                    let emerald = Color(hexString: "#34D399")
                    HStack(spacing: 10) {
                        Button {
                            vm.playLocalItem(item, playId: ep.id, subtitle: lbl, episodeNum: eNum, allEpisodes: vm.detailLocalEpisodes, epIndex: idx)
                        } label: {
                            HStack(spacing: 10) {
                                Text(numTag)
                                    .font(.system(size: 12.5, weight: .heavy))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .frame(minWidth: 34, minHeight: 28)
                                    .background(
                                        (isCurrent ? PfColors.accent.opacity(0.28) : Color.white.opacity(0.10)),
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    )
                                Text((ep.Name?.isEmpty == false) ? ep.Name! : "Серия \(eNum)")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                if watched {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(emerald)
                                        .padding(3)
                                        .background(emerald.opacity(0.16), in: Circle())
                                } else if isCurrent {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 24, height: 24)
                                        .background(Color(hexString: "#22D3EE"), in: Circle())
                                        .shadow(color: Color(hexString: "#22D3EE").opacity(0.65), radius: 6)
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        Button {
                            vm.downloadLocalItem(item, playId: ep.id, subtitle: lbl, episodeNum: eNum)
                        } label: {
                            Image(systemName: saved ? "checkmark.circle.fill" : "arrow.down.circle")
                                .font(.system(size: 18))
                                .foregroundStyle(saved ? Color.green : PfColors.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(10)
                    .background(
                        (watched ? emerald.opacity(0.10) : (isCurrent ? PfColors.accent.opacity(0.14) : Color.white.opacity(0.06))),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(watched ? emerald.opacity(0.36) : (isCurrent ? Color(hexString: "#22D3EE").opacity(0.55) : Color.white.opacity(0.10)), lineWidth: 1)
                    )
                }
            }
            .padding(14)
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var studiosAndEpisodesCardView: some View {
        let ani = vm.detailAni
        let voicesPool: [AniLibertySource] = vm.detailAnimeVoices.isEmpty ? (ani.map { [$0] } ?? []) : vm.detailAnimeVoices
        let onlineKeys = voicesPool.map { ($0.name ?? "").lowercased() }
        let embedPack = vm.detailEmbedPack
        let embedStudios = embedPack?.studios ?? []
        let activeEmbedEps = embedPack?.studio_episodes?[vm.detailSelectedEmbedStudio] ?? embedPack?.episodes ?? []
        let studioCounts = vm.detailTorrents.reduce(into: [String: Int]()) { acc, rel in
            for v in (rel.voices ?? []) { acc[v, default: 0] += 1 }
        }
        let torrentStudios = Array(studioCounts
            .sorted { $0.value > $1.value }
            .map { $0.key }
            .filter { st in
                let low = st.lowercased()
                return !onlineKeys.contains { ok in
                    (ok.contains("anilib") && low.contains("anilib")) || (ok.contains("animevost") && low.contains("animevost"))
                }
            }
            .prefix(14))

        LiquidGlassCard(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    if !vm.detailSelectedEmbedStudio.isEmpty {
                        Label(vm.detailSelectedEmbedStudio, systemImage: "globe")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                    } else if !vm.detailSelectedStudioVoice.isEmpty {
                        Text("Озвучка: \(vm.detailSelectedStudioVoice)")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                    } else if let a = ani {
                        Text("\((a.name ?? "").isEmpty ? "AniLiberty HLS" : a.name!) (\(a.episodes.count) сер.)")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                    } else {
                        Text("Студии и озвучки")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    if let a = ani, !a.episodes.isEmpty {
                        Button("До серии…") {
                            markUpToInput = "\(a.episodes.count)"
                            showMarkUpToAlert = true
                        }
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.10), in: Capsule())
                    }
                    if vm.detailSelectedEmbedStudio.isEmpty && vm.detailSelectedStudioVoice.isEmpty, let a = ani, !a.episodes.isEmpty {
                        Button {
                            enqueueAllAni(a)
                        } label: {
                            Label("Скачать все", systemImage: "arrow.down.circle.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(PfColors.accent)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !voicesPool.isEmpty || !torrentStudios.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(voicesPool.enumerated()), id: \.offset) { _, v in
                                let isAct = vm.detailSelectedEmbedStudio.isEmpty && vm.detailSelectedStudioVoice.isEmpty && ((ani != nil) && ((v.alias == ani?.alias && !(v.alias ?? "").isEmpty) || (v.name == ani?.name)))
                                FilterChip(title: "\((v.name ?? "Озвучка")) (\(v.episodes.count))", icon: "bolt.fill", active: isAct) {
                                    vm.selectAnimeVoice(v)
                                }
                            }
                            ForEach(torrentStudios, id: \.self) { st in
                                let isAct = vm.detailSelectedEmbedStudio.isEmpty && vm.detailSelectedStudioVoice.caseInsensitiveCompare(st) == .orderedSame
                                FilterChip(title: st, active: isAct) {
                                    vm.detailSelectedEmbedStudio = ""
                                    torrentFilterVoice = isAct ? "all" : st
                                    vm.selectTorrentStudio(item, studio: st)
                                }
                            }
                        }
                    }
                }

                if !embedStudios.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Сторонние плееры (Kodik · \(embedStudios.count) озвучек / субтитров):", systemImage: "globe")
                            .font(.system(size: 12))
                            .foregroundStyle(PfColors.textSecondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(Array(embedStudios.enumerated()), id: \.offset) { _, st in
                                    let stName = (st.team?.isEmpty == false ? st.team! : (st.player ?? "Озвучка"))
                                    let isAct = vm.detailSelectedEmbedStudio.caseInsensitiveCompare(stName) == .orderedSame
                                    FilterChip(title: stName, icon: "film", active: isAct) {
                                        vm.selectEmbedStudio(stName)
                                    }
                                }
                            }
                        }
                    }
                }

                if !vm.detailSelectedEmbedStudio.isEmpty, !activeEmbedEps.isEmpty {
                    embedEpisodesSection(activeEmbedEps)
                } else if !vm.detailSelectedStudioVoice.isEmpty {
                    if vm.openingTorrent {
                        HStack(spacing: 8) {
                            ProgressView().tint(PfColors.accent)
                            Text("Открываем релиз для «\(vm.detailSelectedStudioVoice)»…")
                                .font(.system(size: 13))
                                .foregroundStyle(PfColors.textSecondary)
                        }
                    } else if vm.detailPack != nil {
                        Text("Открыты серии с автовыбором дорожки «\(vm.detailSelectedStudioVoice)» ↓")
                            .font(.system(size: 13))
                            .foregroundStyle(PfColors.accent)
                    } else {
                        Text("Выберите нужную раздачу в списке ниже ↓")
                            .font(.system(size: 13))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                } else if vm.detailLoadingFast {
                    HStack(spacing: 10) {
                        ProgressView().tint(PfColors.accent)
                        Text("Загружаем доступные студии, сторонние плееры и серии…")
                            .font(.system(size: 13.5))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                } else if let ani = ani, !ani.episodes.isEmpty {
                    aniEpisodesSection(ani)
                } else if torrentStudios.isEmpty && embedStudios.isEmpty && !vm.detailLoadingTorrents {
                    Text("Напрямую в AniLiberty / AnimeVost не найдено — выберите нужную студию в торрент-раздачах ниже (ТО Дубляжная, DreamCast, Studio Band и др.).")
                        .font(.system(size: 13))
                        .foregroundStyle(PfColors.textSecondary)
                }
            }
            .padding(14)
        }
        .padding(.horizontal, 16)
        .alert("Отметить просмотренным до серии №", isPresented: $showMarkUpToAlert) {
            TextField("Номер серии (1–2000)", text: $markUpToInput)
                .keyboardType(.numberPad)
            Button("Отметить") {
                if let n = Int(markUpToInput.trimmingCharacters(in: .whitespacesAndNewlines)), n > 0 {
                    vm.markEpisodesUpTo(item, upTo: n)
                }
            }
            Button("Отмена", role: .cancel) {}
        }
    }

    @ViewBuilder
    private func embedEpisodesSection(_ activeEmbedEps: [EmbedEpisodeInfo]) -> some View {
        let sortedEps = pfSortEmbedEpisodesAscending(activeEmbedEps)
        let indexedEps: [IndexedEmbedEp] = sortedEps.enumerated().map {
            IndexedEmbedEp(origIdx: $0.offset, ep: $0.element)
        }
        let seasonGroups: [Int: [IndexedEmbedEp]] = Dictionary(grouping: indexedEps) { row in
            pfExtractSeasonNumber(explicitSeason: row.ep.season, name: row.ep.name)
        }
        let seasonNums = seasonGroups.keys.sorted()
        let multiSeason = (item.type != "movie") && (seasonNums.count > 1)
        let activeSeason = seasonNums.contains(selectedEmbedSeason) ? selectedEmbedSeason : (seasonNums.first ?? 1)
        let fillerSet = Set(vm.detailInsights?.filler_episodes ?? [])
        let baseRows: [IndexedEmbedEp] = multiSeason
            ? (seasonGroups[activeSeason] ?? [])
            : indexedEps
        let visibleRows: [IndexedEmbedEp] = hideFillers && !fillerSet.isEmpty
            ? baseRows.filter { !fillerSet.contains($0.ep.ordinal ?? ($0.origIdx + 1)) }
            : baseRows

        if !fillerSet.isEmpty && item.type != "movie" {
            HStack(spacing: 8) {
                FilterChip(
                    title: hideFillers ? "Филлеры скрыты (\(fillerSet.count))" : "Скрыть филлеры (\(fillerSet.count))",
                    icon: "line.3.horizontal.decrease.circle.fill",
                    active: hideFillers
                ) {
                    hideFillers.toggle()
                }
                Spacer()
            }
        }

        if multiSeason {
            SeasonTabsBar(
                seasons: seasonNums,
                selectedSeason: activeSeason,
                countForSeason: { sn in (seasonGroups[sn] ?? []).count },
                isSeasonCompleted: { sn in
                    let rows = seasonGroups[sn] ?? []
                    return !rows.isEmpty && rows.allSatisfy { row in
                        vm.isEpisodeWatched(item, epNum: row.ep.ordinal ?? (row.origIdx + 1))
                    }
                },
                onSelect: { sn in selectedEmbedSeason = sn }
            )
        }

        let epCols = [GridItem(.adaptive(minimum: item.type == "movie" ? 156 : 92, maximum: item.type == "movie" ? 260 : 126), spacing: 8)]
        let emerald = Color(hexString: "#34D399")
        let cyan = Color(hexString: "#22D3EE")
        LazyVGrid(columns: epCols, spacing: 8) {
            ForEach(visibleRows) { row in
                let idx = row.origIdx
                let ep = row.ep
                let ord = ep.ordinal ?? (idx + 1)
                let watched = vm.isEpisodeWatched(item, epNum: ord)
                let isCurrent = !watched && (currentEpisodeNum == ord)
                let isFiller = fillerSet.contains(ord)
                let showCanonTag = !fillerSet.isEmpty && item.type != "movie"
                let lbl = (item.type == "movie")
                    ? ((ep.name?.isEmpty == false) ? ep.name! : "Смотреть онлайн")
                    : "\(ord)"
                Button {
                    vm.playEmbedEpisode(item, studio: vm.detailSelectedEmbedStudio, index: idx, episodesOverride: sortedEps)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(lbl)
                                .font(.system(size: 13.5, weight: .heavy))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .padding(.horizontal, item.type == "movie" ? 8 : 0)
                                .frame(minWidth: item.type == "movie" ? nil : 30, minHeight: 28)
                                .background(
                                    Color.white.opacity(isCurrent ? 0.16 : 0.10),
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                )

                            Spacer(minLength: 2)

                            if watched {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 15.5, weight: .semibold))
                                    .foregroundStyle(emerald)
                                    .padding(3)
                                    .background(emerald.opacity(0.16), in: Circle())
                            } else if isCurrent {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(cyan, in: Circle())
                                    .shadow(color: cyan.opacity(0.70), radius: 6)
                            } else {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(0.32))
                                    .frame(width: 22, height: 22)
                            }
                        }
                        if showCanonTag {
                            Text(isFiller ? "Филлер" : "Канон")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(isFiller ? Color(hexString: "#FBBF24") : emerald)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    (isFiller ? Color(hexString: "#FBBF24") : emerald).opacity(0.18),
                                    in: Capsule()
                                )
                        }
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 7)
                    .background(
                        (watched ? emerald.opacity(0.12) : (isCurrent ? cyan.opacity(0.16) : Color.white.opacity(0.07))),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(watched ? emerald.opacity(0.45) : (isCurrent ? cyan.opacity(0.68) : Color.white.opacity(0.13)), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button {
                        vm.playEmbedEpisode(item, studio: vm.detailSelectedEmbedStudio, index: idx, episodesOverride: sortedEps)
                    } label: {
                        Label("Смотреть", systemImage: "play.fill")
                    }
                    Button {
                        vm.downloadEmbedEpisode(item, studio: vm.detailSelectedEmbedStudio, ep: ep, index: idx, rx9070_4k: false)
                    } label: {
                        Label("Скачать офлайн", systemImage: "arrow.down.circle")
                    }
                    if vm.gpuOnline {
                        Button {
                            vm.downloadEmbedEpisode(item, studio: vm.detailSelectedEmbedStudio, ep: ep, index: idx, rx9070_4k: true)
                        } label: {
                            Label("Скачать PanderVision 4K", systemImage: "sparkles.tv")
                        }
                    }
                }
            }
        }
        if sortedEps.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    GlassPillButton(title: "След. 5", icon: "arrow.down.circle") {
                        vm.downloadEmbedBatch(item, studio: vm.detailSelectedEmbedStudio, episodes: sortedEps, maxCount: 5, rx9070_4k: false)
                    }
                    GlassPillButton(title: "Скачать все (\(sortedEps.count))", icon: "arrow.down.circle") {
                        vm.downloadEmbedBatch(item, studio: vm.detailSelectedEmbedStudio, episodes: sortedEps, maxCount: 0, rx9070_4k: false)
                    }
                    if vm.gpuOnline {
                        GlassPillButton(title: "Все в 4K", icon: "sparkles.tv", primary: true) {
                            vm.downloadEmbedBatch(item, studio: vm.detailSelectedEmbedStudio, episodes: sortedEps, maxCount: 0, rx9070_4k: true)
                        }
                    }
                }
            }
        } else if let firstEp = sortedEps.first, item.type == "movie" {
            HStack(spacing: 8) {
                GlassPillButton(title: "Скачать", icon: "arrow.down.circle") {
                    vm.downloadEmbedEpisode(item, studio: vm.detailSelectedEmbedStudio, ep: firstEp, index: 0, rx9070_4k: false)
                }
                if vm.gpuOnline {
                    GlassPillButton(title: "Скачать 4K", icon: "sparkles.tv", primary: true) {
                        vm.downloadEmbedEpisode(item, studio: vm.detailSelectedEmbedStudio, ep: firstEp, index: 0, rx9070_4k: true)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func aniEpisodesSection(_ ani: AniLibertySource) -> some View {
        let quals = aniQualities.filter { q in ani.episodes.first?.streams[q] != nil }
        if !quals.isEmpty {
            HStack(spacing: 6) {
                ForEach(quals, id: \.self) { q in
                    let active = vm.aniQuality == q
                    Button {
                        vm.aniQuality = q
                    } label: {
                        Text(q)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(active ? PfColors.accent : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        let fillerSet = Set(vm.detailInsights?.filler_episodes ?? [])
        if !fillerSet.isEmpty {
            HStack(spacing: 8) {
                FilterChip(
                    title: hideFillers ? "Филлеры скрыты (\(fillerSet.count))" : "Скрыть филлеры (\(fillerSet.count))",
                    icon: "line.3.horizontal.decrease.circle.fill",
                    active: hideFillers
                ) {
                    hideFillers.toggle()
                }
                Spacer()
            }
        }
        let indexedAni = Array(ani.episodes.enumerated()).filter { _, ep in
            !hideFillers || !fillerSet.contains(ep.ordinal)
        }
        let epCols = [GridItem(.adaptive(minimum: 102, maximum: 136), spacing: 8)]
        LazyVGrid(columns: epCols, spacing: 8) {
            ForEach(indexedAni, id: \.element.id) { idx, ep in
                aniEpTile(ani: ani, idx: idx, ep: ep, fillerSet: fillerSet)
            }
        }
    }

    @ViewBuilder
    private func aniEpTile(ani: AniLibertySource, idx: Int, ep: AniEpisode, fillerSet: Set<Int>) -> some View {
        let dlId = "ani:\(item.stableUid):\(ep.ordinal):\(vm.aniQuality)"
        let saved = vm.offline.findCompleted(dlId) != nil
        let watched = vm.isEpisodeWatched(item, epNum: ep.ordinal)
        let isCurrent = !watched && (currentEpisodeNum == ep.ordinal)
        let isFiller = fillerSet.contains(ep.ordinal)
        let showCanonTag = !fillerSet.isEmpty
        let prog = vm.episodeProgressRatio(item, epNum: ep.ordinal)
        let emerald = Color(hexString: "#34D399")
        let cyan = Color(hexString: "#22D3EE")

        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Button {
                    vm.playAniLiberty(item, src: ani, index: idx)
                } label: {
                    HStack(spacing: 5) {
                        Text("\(ep.ordinal)")
                            .font(.system(size: 13.5, weight: .heavy))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .frame(minWidth: 30, minHeight: 28)
                            .background(
                                Color.white.opacity(isCurrent ? 0.16 : 0.10),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )

                        Spacer(minLength: 2)

                        if watched {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(emerald)
                                .padding(2.5)
                                .background(emerald.opacity(0.16), in: Circle())
                        } else if isCurrent {
                            Image(systemName: "play.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 21, height: 21)
                                .background(cyan, in: Circle())
                                .shadow(color: cyan.opacity(0.70), radius: 5)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    let url = ep.streams[vm.aniQuality] ?? ep.streams.values.first ?? ""
                    if !url.isEmpty {
                        if vm.offline.enqueue(id: dlId, groupKey: item.stableUid, uid: item.stableUid, title: item.displayTitle, subtitle: "Серия \(ep.ordinal)", type: "anime", episodeNum: ep.ordinal, mode: "aniliberty", url: url, posterUrl: item.nonEmptyPoster ?? "", quality: vm.aniQuality) {
                            vm.showToast("Добавлено в очередь: серия \(ep.ordinal)")
                        }
                    }
                } label: {
                    Image(systemName: saved ? "arrow.down.circle.fill" : "arrow.down.circle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(saved ? emerald : PfColors.textSecondary.opacity(0.8))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)

            if showCanonTag {
                HStack {
                    Text(isFiller ? "Филлер" : "Канон")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(isFiller ? Color(hexString: "#FBBF24") : emerald)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            (isFiller ? Color(hexString: "#FBBF24") : emerald).opacity(0.18),
                            in: Capsule()
                        )
                    Spacer()
                }
                .padding(.horizontal, 7)
                .padding(.bottom, 5)
            }

            if !watched && prog > 0.02 {
                GeometryReader { pGeo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12)).frame(height: 3)
                        Capsule().fill(cyan).frame(width: max(6, pGeo.size.width * CGFloat(min(1.0, prog))), height: 3)
                    }
                }
                .frame(height: 3)
                .padding(.horizontal, 7)
                .padding(.bottom, 4)
            }
        }
        .background(
            (watched ? emerald.opacity(0.12) : (isCurrent ? cyan.opacity(0.16) : Color.white.opacity(0.07))),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(watched ? emerald.opacity(0.45) : (isCurrent ? cyan.opacity(0.68) : Color.white.opacity(0.13)), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func packSectionView(_ pack: TorrentOpenResponse) -> some View {
        let seasons = Array(Set(pack.files.compactMap { $0.season })).sorted()
        let shownFiles = packSeasonFilter == "all" ? pack.files : pack.files.filter { String($0.season ?? -1) == packSeasonFilter }
        let headerTitle = vm.detailSelectedStudioVoice.isEmpty
            ? "Файлы раздачи (\(pack.files.count))"
            : "Файлы раздачи (\(pack.files.count)) · \(vm.detailSelectedStudioVoice)"

        LiquidGlassCard(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(headerTitle)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Spacer()
                    if shownFiles.count > 1 {
                        Button("Скачать все") {
                            enqueueFiles(shownFiles, hash: pack.hash)
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(PfColors.accent)
                    }
                    Button("Свернуть") {
                        vm.detailPack = nil
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PfColors.textSecondary)
                }

                if seasons.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            FilterChip(title: "Все", active: packSeasonFilter == "all") { packSeasonFilter = "all" }
                            ForEach(seasons, id: \.self) { sn in
                                FilterChip(title: "Сезон \(sn)", active: packSeasonFilter == String(sn)) { packSeasonFilter = String(sn) }
                            }
                        }
                    }
                }

                ForEach(shownFiles) { f in
                    packFileRow(pack: pack, file: f)
                }
            }
            .padding(14)
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func packFileRow(pack: TorrentOpenResponse, file f: TorrentFileEntry) -> some View {
        let dlId = "tor:\(pack.hash):\(f.id)"
        let saved = vm.offline.findCompleted(dlId) != nil
        let fileTitle = f.episode.map { "Серия \($0) · \(f.name)" } ?? f.name
        HStack(spacing: 10) {
            Button {
                Task {
                    await vm.startTorrentPlayback(item: item, hash: pack.hash, files: pack.files, file: f, quality: vm.defaultTranscodeProfile)
                }
            } label: {
                HStack {
                    if pack.recommended_file_id == f.id {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11))
                            .foregroundStyle(.green)
                    } else {
                        Image(systemName: "play.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(PfColors.accent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(fileTitle)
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
                vm.downloadTorrentFile(item, hash: pack.hash, file: f)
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

    @ViewBuilder
    private var charactersAndGallerySection: some View {
        if let chars = vm.detailExtras?.characters, !chars.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Герои и актёры")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(chars.prefix(12).enumerated()), id: \.offset) { _, ch in
                            let person = (ch.actor ?? "").isEmpty ? (ch.character ?? "") : (ch.actor ?? "")
                            Button {
                                if !person.isEmpty { vm.openPersonCredits(person, role: "cast") }
                            } label: {
                                LiquidGlassCard(cornerRadius: 14) {
                                    HStack(spacing: 9) {
                                        let img = (ch.photo ?? "").isEmpty ? (ch.actor_photo ?? "") : (ch.photo ?? "")
                                        if !img.isEmpty, let iu = vm.api.resolveImageUrl(img, width: 160) ?? URL(string: img) {
                                            AsyncImage(url: iu) { p in
                                                p.resizable().scaledToFill()
                                            } placeholder: { Color.white.opacity(0.12) }
                                            .frame(width: 44, height: 44)
                                            .clipShape(Circle())
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(ch.character ?? ch.actor ?? "")
                                                .font(.system(size: 12.5, weight: .bold))
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                            if let act = ch.actor, !act.isEmpty, act != ch.character {
                                                Text(act)
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(PfColors.accent)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                    .padding(9)
                                    .frame(width: 175, alignment: .leading)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }

        let facts = vm.detailExtras?.facts ?? []
        let stills = vm.detailExtras?.gallery?.stills ?? []
        let posters = vm.detailExtras?.gallery?.posters ?? []
        if !facts.isEmpty || !stills.isEmpty || !posters.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("Кадры и интересные факты")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                    if !stills.isEmpty || !posters.isEmpty {
                        Text("\(stills.count + posters.count)")
                            .font(.system(size: 11, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(PfColors.accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(PfColors.accent.opacity(0.18), in: Capsule())
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                if !facts.isEmpty {
                    LiquidGlassCard(cornerRadius: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(facts.enumerated()), id: \.offset) { idx, fc in
                                let isSpoilerFact = fc.range(
                                    of: "спойлер|финал|концовк|умр|умер|погиб|убийц|предат|твист|смерт|выжил|оказал|на самом деле|раскрыва|поворот|тайна|камео|пасхалк|в конце",
                                    options: [.regularExpression, .caseInsensitive]
                                ) != nil
                                let revealed = revealedFactIndices.contains(idx)

                                if isSpoilerFact && !revealed {
                                    Button {
                                        withAnimation(Animation.easeInOut(duration: 0.22)) {
                                            _ = revealedFactIndices.insert(idx)
                                        }
                                    } label: {
                                        ZStack {
                                            Text("• \(fc)")
                                                .font(.system(size: 12.5))
                                                .foregroundStyle(.white.opacity(0.80))
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .blur(radius: 6)
                                            HStack(spacing: 6) {
                                                Image(systemName: "eye.slash.fill")
                                                    .font(.system(size: 11, weight: .bold))
                                                    .foregroundStyle(Color(hexString: "#FBBF24"))
                                                Text("Спойлер · Нажмите, чтобы открыть")
                                                    .font(.system(size: 11.5, weight: .bold))
                                                    .foregroundStyle(.white)
                                            }
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 6)
                                            .background(.ultraThinMaterial, in: Capsule())
                                            .overlay(Capsule().stroke(Color(hexString: "#FBBF24").opacity(0.55), lineWidth: 1))
                                        }
                                        .padding(.vertical, 2)
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Text("• \(fc)")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.white.opacity(0.86))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 16)
                }
                if !stills.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(stills.enumerated()), id: \.offset) { _, su in
                                if let u = vm.api.resolveImageUrl(su, width: 480) ?? URL(string: su) {
                                    Button {
                                        openGalleryLightbox(url: su)
                                    } label: {
                                        AsyncImage(url: u) { img in
                                            img.resizable().scaledToFill()
                                        } placeholder: { Color.white.opacity(0.08) }
                                        .frame(width: 210, height: 118)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                if !posters.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(posters.enumerated()), id: \.offset) { _, pu in
                                if let u = vm.api.resolveImageUrl(pu, width: 420) ?? URL(string: pu) {
                                    Button {
                                        openGalleryLightbox(url: pu)
                                    } label: {
                                        AsyncImage(url: u) { img in
                                            img.resizable().scaledToFill()
                                        } placeholder: { Color.white.opacity(0.08) }
                                        .frame(width: 102, height: 150)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var reviewsSection: some View {
        LiquidGlassCard(cornerRadius: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Отзывы сообщества (\(vm.titleReviews.count))")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                TextField("Напишите мини-рецензию…", text: $revText, axis: .vertical)
                    .lineLimit(2...4)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .padding(9)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                HStack(spacing: 8) {
                    FilterChip(title: "Спойлер", icon: revSpoiler ? "checkmark" : "eye.slash", active: revSpoiler) { revSpoiler.toggle() }
                    FilterChip(title: revScore > 0 ? "\(revScore)" : "Оценка", icon: "star.fill", active: revScore > 0) {
                        revScore = revScore >= 10 ? 0 : (revScore + 1)
                    }
                    Spacer()
                    GlassPillButton(title: "Отправить", icon: "paperplane.fill") {
                        let t = revText.trimmingCharacters(in: .whitespacesAndNewlines)
                        if t.count >= 3 {
                            vm.postTitleReview(uid: item.stableUid, text: t, score: revScore, spoiler: revSpoiler)
                            revText = ""
                        } else {
                            vm.showToast("Напишите хотя бы пару слов")
                        }
                    }
                }
                if vm.titleReviewsLoading {
                    ProgressView().tint(PfColors.accent)
                } else if vm.titleReviews.isEmpty {
                    Text("Пока нет отзывов — будьте первым!")
                        .font(.system(size: 12.5))
                        .foregroundStyle(PfColors.textSecondary)
                } else {
                    ForEach(vm.titleReviews) { rv in
                        let isSp = (rv.spoiler ?? false) && !revealedSpoilerIds.contains(rv.id)
                        let authorLine = (rv.score ?? 0) > 0
                            ? "\(rv.username ?? "Зритель") · ★ \(rv.score ?? 0)"
                            : (rv.username ?? "Зритель")
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(authorLine)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                                Spacer()
                                if rv.is_mine ?? false {
                                    Button("Удалить") { vm.deleteTitleReview(uid: item.stableUid, id: rv.id) }
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.red)
                                }
                            }
                            Text(isSp ? "Спойлер — нажмите, чтобы открыть" : (rv.text ?? ""))
                                .font(.system(size: 13))
                                .foregroundStyle(isSp ? .yellow : .white.opacity(0.88))
                                .onTapGesture { if isSp { revealedSpoilerIds.insert(rv.id) } }
                            FilterChip(title: "Полезно (\(rv.helpful_count ?? 0))", icon: "hand.thumbsup.fill", active: rv.helpful_by_me ?? false) {
                                vm.toggleReviewHelpful(uid: item.stableUid, id: rv.id)
                            }
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(14)
        }
        .padding(.horizontal, 16)
    }

    private func enqueueAllAni(_ ani: AniLibertySource) {
        var added = 0
        for ep in ani.episodes {
            let url = ep.streams[vm.aniQuality] ?? ep.streams.values.first ?? ""
            guard !url.isEmpty else { continue }
            let dlId = "ani:\(item.stableUid):\(ep.ordinal):\(vm.aniQuality)"
            if vm.offline.enqueue(id: dlId, groupKey: item.stableUid, uid: item.stableUid, title: item.displayTitle, subtitle: "Серия \(ep.ordinal)", type: "anime", episodeNum: ep.ordinal, mode: "aniliberty", url: url, posterUrl: item.nonEmptyPoster ?? "", quality: vm.aniQuality) {
                added += 1
            }
        }
        vm.showToast(added > 0 ? "Добавлено в очередь: \(added) сер." : "Все серии уже скачаны или в очереди")
    }

    private func enqueueFiles(_ files: [TorrentFileEntry], hash: String) {
        var added = 0
        for f in files {
            let dlId = "tor:\(hash):\(f.id)"
            if vm.offline.enqueue(id: dlId, groupKey: item.stableUid, uid: item.stableUid, title: item.displayTitle, subtitle: f.episode != nil ? "Серия \(f.episode!)" : f.name, type: item.type ?? "movie", episodeNum: f.episode ?? 0, mode: "torrent", hash: hash, fileId: f.id, posterUrl: item.nonEmptyPoster ?? "") {
                added += 1
            }
        }
        vm.showToast(added > 0 ? "Добавлено файлов: \(added)" : "Файлы уже в загрузках")
    }
}

struct FilterChip: View {
    let title: String
    var icon: String? = nil
    let active: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(active ? PfColors.accent : Color.white.opacity(0.08)))
            .overlay(Capsule().stroke(active ? Color.white.opacity(0.4) : PfColors.glassBorder, lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}

struct BadgeText: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(color.opacity(0.32), in: Capsule())
    }
}

private struct RelatedShelf: View {
    @EnvironmentObject var vm: MainViewModel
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
                            PosterCardView(item: it, api: api, width: 112, listBadge: vm.badgeFor(it))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

struct EmbedPlayerView: View {
    @EnvironmentObject var vm: MainViewModel
    let launch: PlayerLaunch
    @State private var aiMode: String = "off" // "off" | "anime4k" | "kino"

    private var aiLabel: String {
        switch aiMode {
        case "anime4k": return "Anime4K"
        case "kino": return "Кино+"
        default: return "Картинка"
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            EmbedWebRepresentable(
                urlString: launch.streamUrl,
                baseUrl: vm.api.userSession.serverUrl,
                resumeSec: Int(launch.resumePosSec),
                aiMode: aiMode,
                onProgress: { pos, dur in
                    vm.saveEmbedContinueProgress(launch: launch, posSec: pos, durSec: dur)
                },
                onEnded: {
                    vm.onPlaybackEnded(launch)
                }
            )
            .ignoresSafeArea(edges: .bottom)

            VStack {
                HStack(spacing: 8) {
                    GlassPillButton(title: "Закрыть", icon: "xmark") {
                        vm.closePlayer()
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(launch.title)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(launch.subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(PfColors.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        switch aiMode {
                        case "off": aiMode = launch.isAnimeContent ? "anime4k" : "kino"
                        case "anime4k": aiMode = "kino"
                        case "kino": aiMode = "off"
                        default: aiMode = "off"
                        }
                    } label: {
                        Label(aiLabel, systemImage: "wand.and.stars")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(aiMode == "off" ? Color.white.opacity(0.14) : PfColors.accent.opacity(0.8)))
                    }
                    .buttonStyle(.plain)
                    if launch.embedIndex > 0 {
                        IconCircleButton(icon: "chevron.left") {
                            vm.playEmbedEpisode(launch.item, studio: launch.embedStudio, index: launch.embedIndex - 1, episodesOverride: launch.embedEpisodes)
                        }
                    }
                    if launch.embedIndex + 1 < launch.embedEpisodes.count {
                        IconCircleButton(icon: "chevron.right") {
                            vm.playEmbedEpisode(launch.item, studio: launch.embedStudio, index: launch.embedIndex + 1, episodesOverride: launch.embedEpisodes)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.75))

                Spacer()
            }
        }
    }
}

private struct EmbedWebRepresentable: UIViewRepresentable {
    let urlString: String
    let baseUrl: String
    let resumeSec: Int
    let aiMode: String
    let onProgress: (Double, Double) -> Void
    let onEnded: () -> Void

    func makeCoordinator() -> Coordinator {
        let srvHost = URL(string: baseUrl)?.host?.lowercased() ?? "kino.gamepander.ru"
        return Coordinator(serverHost: srvHost, onProgress: onProgress, onEnded: onEnded)
    }

    private var resolvedBaseUrl: URL? {
        URL(string: baseUrl.isEmpty ? "https://kino.gamepander.ru/" : baseUrl)
    }

    private func buildWrapperHtml(url: String, seekSec: Int) -> String {
        let escaped = url.replacingOccurrences(of: "\"", with: "&quot;")
        return """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
        <style>html,body,#wrap,iframe{margin:0;padding:0;width:100%;height:100%;background:#000;border:0;overflow:hidden;}</style>
        </head><body>
        <svg width="0" height="0" style="position:absolute">
          <defs>
            <filter id="pfEmbedAnime4K" color-interpolation-filters="sRGB">
              <feConvolveMatrix order="3" kernelMatrix="0 -0.65 0 -0.65 3.6 -0.65 0 -0.65 0" preserveAlpha="true" result="s"/>
              <feColorMatrix in="s" type="saturate" values="1.10"/>
            </filter>
            <filter id="pfEmbedKino" color-interpolation-filters="sRGB">
              <feConvolveMatrix order="3" kernelMatrix="0 -0.45 0 -0.45 2.8 -0.45 0 -0.45 0" preserveAlpha="true" result="c"/>
              <feColorMatrix in="c" type="saturate" values="1.14"/>
            </filter>
          </defs>
        </svg>
        <div id="wrap"><iframe id="fr" src="\(escaped)" allow="autoplay; fullscreen; encrypted-media; picture-in-picture" allowfullscreen></iframe></div>
        <script>
          var lastSend = 0, curPos = 0, curDur = 0, seekTarget = \(seekSec);
          window.setPfAi = function(m) {
            var w = document.getElementById('wrap');
            var f = document.getElementById('fr');
            var val = '';
            if (m === 'anime4k') val = 'contrast(1.12) saturate(1.26) brightness(1.03)';
            else if (m === 'kino') val = 'contrast(1.18) saturate(1.14) brightness(0.98)';
            if (w) { w.style.filter = val; w.style.webkitFilter = val; }
            if (f) { f.style.filter = val; f.style.webkitFilter = val; }
          };
          window.addEventListener('message', function(ev) {
            var d = ev && ev.data;
            if (typeof d === 'string') { try { d = JSON.parse(d); } catch(e) { return; } }
            if (!d || typeof d !== 'object') return;
            var k = String(d.key || d.event || '');
            if (k === 'kodik_player_duration_change' && Number(d.value) > 0) curDur = Number(d.value);
            else if (k === 'kodik_player_time_update') {
              var t = Number(d.value != null ? d.value : d.time);
              if (t >= 0) {
                curPos = t;
                var now = Date.now();
                if (now - lastSend > 7000 && window.webkit && window.webkit.messageHandlers.pfEmbedProgress) {
                  lastSend = now;
                  window.webkit.messageHandlers.pfEmbedProgress.postMessage({pos: curPos, dur: curDur});
                }
              }
            } else if (k === 'kodik_player_play' && seekTarget > 5) {
              var f = document.getElementById('fr');
              if (f && f.contentWindow) {
                try { f.contentWindow.postMessage(JSON.stringify({key:'kodik_player_seek', value: seekTarget}), '*'); } catch(e) {}
              }
              seekTarget = 0;
            } else if (k === 'kodik_player_pause' && window.webkit && window.webkit.messageHandlers.pfEmbedProgress) {
              window.webkit.messageHandlers.pfEmbedProgress.postMessage({pos: curPos, dur: curDur});
            } else if (k === 'kodik_player_video_ended' && window.webkit && window.webkit.messageHandlers.pfEmbedProgress) {
              window.webkit.messageHandlers.pfEmbedProgress.postMessage({pos: curDur > 0 ? curDur : curPos, dur: curDur, ended: true});
            }
          });
        </script></body></html>
        """
    }

    func makeUIView(context: Context) -> WKWebView {
        let ucc = WKUserContentController()
        ucc.add(context.coordinator, name: "pfEmbedProgress")
        let cfg = WKWebViewConfiguration()
        cfg.userContentController = ucc
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.allowsPictureInPictureMediaPlayback = true
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.backgroundColor = .black
        wv.isOpaque = false
        wv.navigationDelegate = context.coordinator
        wv.uiDelegate = context.coordinator
        context.coordinator.loadedUrl = urlString
        context.coordinator.lastAiMode = aiMode
        wv.loadHTMLString(buildWrapperHtml(url: urlString, seekSec: resumeSec), baseURL: resolvedBaseUrl)
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.onProgress = onProgress
        context.coordinator.onEnded = onEnded
        if context.coordinator.loadedUrl != urlString {
            context.coordinator.loadedUrl = urlString
            uiView.loadHTMLString(buildWrapperHtml(url: urlString, seekSec: resumeSec), baseURL: resolvedBaseUrl)
        }
        if context.coordinator.lastAiMode != aiMode {
            context.coordinator.lastAiMode = aiMode
            uiView.evaluateJavaScript("window.setPfAi && window.setPfAi('\(aiMode)');", completionHandler: nil)
        }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.stopLoading()
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "pfEmbedProgress")
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var onProgress: (Double, Double) -> Void
        var onEnded: () -> Void
        var loadedUrl: String = ""
        var lastAiMode: String = "off"
        private let allowedHosts: [String]

        init(serverHost: String, onProgress: @escaping (Double, Double) -> Void, onEnded: @escaping () -> Void) {
            self.onProgress = onProgress
            self.onEnded = onEnded
            self.allowedHosts = [
                "kodikplayer.com", "kodik.info", "kodik.biz", "kodik.cc", "kodik.online",
                "aniqit.com", "aniboom.one", "sovetromantica.com", "sibnet.ru",
                "vk.com", "vkvideo.ru", "rutube.ru", "youtube.com", "youtu.be",
                "collaps.org", "collaps.cc", "alloha.tv", "vibix.org",
                "kino.gamepander.ru", serverHost
            ]
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "pfEmbedProgress", let dict = message.body as? [String: Any] else { return }
            let pos = (dict["pos"] as? Double) ?? Double(dict["pos"] as? Int ?? 0)
            let dur = (dict["dur"] as? Double) ?? Double(dict["dur"] as? Int ?? 0)
            let ended = (dict["ended"] as? Bool) ?? false
            DispatchQueue.main.async {
                self.onProgress(pos, dur)
                if ended { self.onEnded() }
            }
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            return nil
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let host = navigationAction.request.url?.host?.lowercased() else {
                decisionHandler(.allow)
                return
            }
            if navigationAction.navigationType == .linkActivated || navigationAction.targetFrame?.isMainFrame == true {
                let ok = allowedHosts.contains { host == $0 || host.hasSuffix("." + $0) }
                    || ["collaps", "alloha", "vibix", "kodik"].contains { host.contains($0) }
                decisionHandler(ok ? .allow : .cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}

private struct RemoteControlSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                VStack(alignment: .leading, spacing: 14) {
                    if let rs = vm.remoteState, rs.active == true {
                        LiquidGlassCard(cornerRadius: 18) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(rs.title ?? "Активный плеер")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.white)
                                if let sub = rs.subtitle, !sub.isEmpty {
                                    Text(sub).font(.system(size: 13)).foregroundStyle(PfColors.textSecondary)
                                }
                                HStack(spacing: 5) {
                                    Image(systemName: (rs.paused == true) ? "pause.fill" : "play.fill")
                                        .font(.system(size: 11))
                                    Text("\((rs.paused == true) ? "Пауза" : "Играет") · \(formatSecondsClock(rs.position_sec ?? 0)) / \(formatSecondsClock(rs.duration_sec ?? 0))")
                                }
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(PfColors.accent)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                        }
                    } else {
                        LiquidGlassCard(cornerRadius: 18) {
                            Text("Нет активного плеера. Запустите воспроизведение на ТВ или ПК.")
                                .font(.system(size: 13))
                                .foregroundStyle(PfColors.textSecondary)
                                .padding(14)
                        }
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        GlassPillButton(title: (vm.remoteState?.paused == true) ? "Старт" : "Пауза", icon: (vm.remoteState?.paused == true) ? "play.fill" : "pause.fill", primary: true) {
                            vm.sendRemoteCommand("toggle_pause")
                        }
                        GlassPillButton(title: "-15 с", icon: "gobackward.15") {
                            vm.sendRemoteCommand("seek_rel", value: -15)
                        }
                        GlassPillButton(title: "+15 с", icon: "goforward.15") {
                            vm.sendRemoteCommand("seek_rel", value: 15)
                        }
                        GlassPillButton(title: "Пред.", icon: "backward.end.fill") {
                            vm.sendRemoteCommand("prev_ep")
                        }
                        GlassPillButton(title: "След.", icon: "forward.end.fill") {
                            vm.sendRemoteCommand("next_ep")
                        }
                        GlassPillButton(title: "Стоп", icon: "stop.fill") {
                            vm.sendRemoteCommand("stop")
                        }
                    }

                    HStack(spacing: 10) {
                        GlassPillButton(title: "-10%", icon: "speaker.minus.fill") {
                            vm.sendRemoteCommand("volume_rel", value: -0.10)
                        }
                        Text("Звук \(Int(round(min(max(vm.remoteState?.volume ?? 1.0, 0.0), 1.0) * 100)))%")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .frame(minWidth: 82)
                        GlassPillButton(title: "+10%", icon: "speaker.plus.fill") {
                            vm.sendRemoteCommand("volume_rel", value: 0.10)
                        }
                    }
                    Spacer()
                }
                .padding(16)
                .navigationTitle("Пульт ТВ / ПК")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { dismiss() }
                    }
                }
                .task {
                    while !Task.isCancelled {
                        vm.refreshRemoteState()
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                    }
                }
            }
        }
    }
}

private struct RouletteAndSwipeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var vm: MainViewModel
    @State private var tab: String = "roulette"
    @State private var rType: String = "all"
    @State private var rGenre: String = ""
    @State private var rEra: String = "all"
    @State private var rMinRate: Double = 7.0
    @State private var swipeCodeIn: String = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        FilterChip(title: "Умная рулетка", icon: "dice.fill", active: tab == "roulette") { tab = "roulette" }
                        FilterChip(title: "Swipe Match", icon: "flame.fill", active: tab == "swipe") { tab = "swipe" }
                    }
                    if tab == "roulette" {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach([("all", "Всё"), ("movie", "Фильм"), ("series", "Сериал"), ("anime", "Аниме")], id: \.0) { k, l in
                                    FilterChip(title: l, active: rType == k) { rType = k }
                                }
                                ForEach([("all", "Любой год"), ("recent", "2022+"), ("2010s", "2010-е"), ("classic", "Классика")], id: \.0) { k, l in
                                    FilterChip(title: l, active: rEra == k) { rEra = k }
                                }
                            }
                        }
                        HStack(spacing: 6) {
                            ForEach([0.0, 7.0, 8.0], id: \.self) { mr in
                                FilterChip(title: mr > 0 ? "\(Int(mr))+" : "Любой", icon: "star.fill", active: rMinRate == mr) { rMinRate = mr }
                            }
                        }
                        TextField("Жанр (необязательно)", text: $rGenre)
                            .padding(10)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(.white)
                        HStack(spacing: 10) {
                            GlassPillButton(title: "Подобрать", icon: "sparkles") {
                                vm.rollSmartRoulette(type: rType, genre: rGenre.trimmingCharacters(in: .whitespaces), era: rEra, minRating: rMinRate, unwatchedOnly: true)
                            }
                            GlassPillButton(title: "Быстрый бросок", icon: "dice.fill") {
                                dismiss()
                                vm.rollRandomTitle()
                            }
                        }
                        if vm.smartRouletteLoading {
                            ProgressView().tint(PfColors.accent)
                        } else if !vm.smartRouletteItems.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 12) {
                                    ForEach(vm.smartRouletteItems, id: \.stableUid) { it in
                                        Button {
                                            dismiss()
                                            vm.openDetail(it)
                                        } label: {
                                            PosterCardView(item: it, api: vm.api, width: 112)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    } else {
                        if let sw = vm.swipeSession {
                            Text("Комната: \(sw.code ?? "") · Участников: \(sw.participants?.count ?? 1)")
                                .font(.headline)
                                .foregroundStyle(.white)
                            if let match = sw.matches?.last {
                                GlassPillButton(title: "Матч: \(match.displayTitle) — Открыть", icon: "sparkles", primary: true) {
                                    dismiss()
                                    vm.openDetail(match)
                                }
                            }
                            if let cur = sw.pool?.first {
                                Text("\(cur.displayTitle) (\(cur.yearText))")
                                    .font(.title3.bold())
                                    .foregroundStyle(.white)
                                HStack(spacing: 12) {
                                    GlassPillButton(title: "Пропуск", icon: "xmark") {
                                        vm.voteSwipe(code: sw.code ?? "", item: cur, like: false)
                                    }
                                    GlassPillButton(title: "Хочу", icon: "heart.fill", primary: true) {
                                        vm.voteSwipe(code: sw.code ?? "", item: cur, like: true)
                                    }
                                    IconCircleButton(icon: "arrow.clockwise") {
                                        vm.refreshSwipeSession(code: sw.code ?? "")
                                    }
                                }
                            } else {
                                Text("Карточки в сессии закончились.")
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                        } else {
                            TextField("Код комнаты (пусто = создать новую)", text: $swipeCodeIn)
                                .padding(10)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                                .foregroundStyle(.white)
                            GlassPillButton(title: "Создать / Войти", icon: "heart.circle.fill") {
                                vm.startSwipeSession(code: swipeCodeIn)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("Рулетка и Swipe Match")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
            }
        }
    }
}
