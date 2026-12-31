import SwiftUI

private let pfProfileStatuses: [(key: String, label: String)] = [
    ("all", "Все"),
    ("watching", "Смотрю"),
    ("planned", "В планах"),
    ("completed", "Просмотрено"),
    ("rewatching", "Пересматриваю"),
    ("on_hold", "Отложено"),
    ("dropped", "Брошено"),
    ("favorites", "Избранное"),
]

private let pfEditStatuses: [(key: String, label: String)] = [
    ("watching", "Смотрю"),
    ("planned", "В планах"),
    ("completed", "Просмотрено"),
    ("rewatching", "Пересматриваю"),
    ("on_hold", "Отложено"),
    ("dropped", "Брошено"),
]

struct ProfileView: View {
    @EnvironmentObject var vm: MainViewModel
    @State private var showEditProfile = false
    @State private var showAdminSheet = false
    @State private var showTelegramSheet = false
    @State private var showImportSheet = false
    @State private var showKinoPassportSheet = false
    @State private var showWhatsNewSheet = false
    @State private var showFamilyProfilesSheet = false
    @State private var showWatchClubsSheet = false
    @State private var editingItem: ProfileListItem? = nil

    private var filteredItems: [ProfileListItem] {
        let raw = vm.profileData?.items ?? []
        let q = vm.profileSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return raw.filter { it in
            let stOk: Bool
            switch vm.profileStatusFilter {
            case "all":
                stOk = !(it.status ?? "").isEmpty || (it.score ?? 0) > 0
            case "favorites":
                stOk = it.favorite == true
            default:
                stOk = (it.status ?? "") == vm.profileStatusFilter
            }
            let tpOk = vm.profileTypeFilter == "all" || (it.type ?? "movie") == vm.profileTypeFilter
            let qOk = q.isEmpty
                || (it.title ?? "").lowercased().contains(q)
                || (it.original_title ?? "").lowercased().contains(q)
            return stOk && tpOk && qOk
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if vm.profileLoading && vm.profileData == nil {
                    HStack {
                        Spacer()
                        ProgressView().tint(PfColors.accent)
                        Spacer()
                    }
                    .frame(height: 260)
                } else {
                    profileHeaderCard
                    ProfileTop4Card(items: vm.profileTop4)
                    inviteReferralCard
                    communitySocialCard
                    statsStrip
                    profileSubTabStrip
                    if vm.profileSubTab == "lists" {
                        statusFilterStrip
                        typeAndSearchControls
                        itemsSection
                    } else if vm.profileSubTab == "diary" {
                        ProfileDiarySection(entries: vm.profileDiary)
                    } else if vm.profileSubTab == "moments" {
                        ProfileMomentsSection(moments: vm.savedMoments)
                    } else if vm.profileSubTab == "collections" {
                        collectionsSection
                    } else {
                        socialSection
                    }
                }
            }
            .padding(.top, 10)
            .padding(.bottom, 100)
        }
        .refreshable {
            await vm.refreshProfile()
        }
        .onAppear {
            if vm.profileData == nil && !vm.profileLoading {
                Task { await vm.refreshProfile() }
            }
            if vm.adminHealth == nil {
                vm.loadAdminHealth()
            }
        }
        .sheet(isPresented: $showAdminSheet) {
            ServerDiagnosticsSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showTelegramSheet) {
            TelegramSettingsSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showImportSheet) {
            ImportListSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showEditProfile) {
            EditProfileSheet(
                initialBio: vm.profileData?.profile?.bio ?? "",
                initialBanner: vm.profileData?.profile?.banner_url ?? ""
            ) { bio, banner in
                vm.updateProfileSettings(bio: bio, bannerUrl: banner)
                showEditProfile = false
            }
        }
        .sheet(item: $editingItem) { target in
            EditListItemSheet(item: target) { st, sc, rem in
                if rem {
                    vm.updateItemListEntry(target.toCatalogItem(), remove: true)
                } else {
                    vm.updateItemListEntry(target.toCatalogItem(), status: st, score: sc)
                }
                editingItem = nil
            }
        }
        .sheet(item: $vm.activeTasteMatchFriend) { friend in
            FriendTasteMatchSheet(friend: friend)
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showKinoPassportSheet) {
            KinoPassportWrappedSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showWhatsNewSheet) {
            WhatsNewSheet()
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showFamilyProfilesSheet) {
            FamilyProfilesSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showWatchClubsSheet) {
            WatchClubsSheet()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
        }
    }

    @ViewBuilder
    private func profileHeaderActionTile(title: String, icon: String, primary: Bool = false, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(.system(size: 12.5, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    Capsule().fill(
                        tint?.opacity(0.32) ?? (primary ? PfColors.accent.opacity(0.82) : Color.white.opacity(0.10))
                    )
                }
            }
            .overlay(
                Capsule().stroke(
                    tint?.opacity(0.70) ?? (primary ? Color.white.opacity(0.48) : PfColors.glassBorder),
                    lineWidth: 0.9
                )
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var profileHeaderCard: some View {
        let prof = vm.profileData?.profile
        let links = vm.profileData?.links
        let shikiLinked = links?.shikimori?.linked == true
        let tgLinked = links?.telegram?.linked == true
        let secondaryCols = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
        ]

        LiquidGlassCard(cornerRadius: 24) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(PfColors.accent.opacity(0.24))
                            .frame(width: 62, height: 62)
                        if let avRaw = prof?.avatar_url, !avRaw.isEmpty, let avUrl = vm.api.resolveImageUrl(avRaw, width: 256) {
                            AsyncImage(url: avUrl) { img in
                                img.resizable().scaledToFill()
                            } placeholder: {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 26))
                                    .foregroundStyle(.white)
                            }
                            .frame(width: 62, height: 62)
                            .clipShape(Circle())
                        } else {
                            Image(systemName: "person.fill")
                                .font(.system(size: 26))
                                .foregroundStyle(.white)
                        }
                    }
                    .overlay(Circle().stroke(Color.white.opacity(0.48), lineWidth: 1.5))

                    VStack(alignment: .leading, spacing: 5) {
                        Text((prof?.username?.isEmpty == false ? prof?.username : nil) ?? (vm.username.isEmpty ? "Профиль" : vm.username))
                            .font(.system(size: 21, weight: .heavy))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                            .shadow(color: .black.opacity(0.6), radius: 4, y: 1)

                        if let bio = prof?.bio, !bio.isEmpty {
                            Text(bio)
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.86))
                                .lineLimit(2)
                        }

                        HStack(spacing: 6) {
                            let shikiNick = links?.shikimori?.nickname ?? ""
                            LinkPill(
                                label: shikiLinked ? "Shikimori: \(shikiNick.isEmpty ? "подкл." : shikiNick)" : "Shikimori",
                                active: shikiLinked
                            )
                            LinkPill(
                                label: tgLinked ? "Telegram" : "Telegram выкл.",
                                active: tgLinked
                            )
                        }
                    }
                    Spacer(minLength: 0)
                }

                // Row 1: 2 balanced full-width primary action pills (zero edge clipping)
                HStack(spacing: 8) {
                    profileHeaderActionTile(title: "Редактировать", icon: "pencil") {
                        showEditProfile = true
                    }
                    if shikiLinked {
                        profileHeaderActionTile(
                            title: vm.profileSyncing ? "Синхр…" : "Синхр. Shikimori",
                            icon: "arrow.triangle.2.circlepath",
                            primary: true
                        ) {
                            if !vm.profileSyncing {
                                Task { await vm.refreshProfile(syncShiki: true) }
                            }
                        }
                    } else {
                        profileHeaderActionTile(title: "Обновить", icon: "arrow.clockwise", primary: true) {
                            Task { await vm.refreshProfile(syncShiki: false) }
                        }
                    }
                }

                // Row 1.5: Family Profiles & Watch Clubs Liquid Glass Pills (v3.3.0)
                HStack(spacing: 8) {
                    let activeFamilyName: String = {
                        if let active = vm.activeFamilyProfile, active.is_main != true {
                            return "Профиль: \(active.name)"
                        }
                        return "Семейные профили"
                    }()
                    profileHeaderActionTile(
                        title: activeFamilyName,
                        icon: "person.2.crop.square.stack.fill",
                        tint: Color(hexString: "#38BDF8")
                    ) {
                        showFamilyProfilesSheet = true
                    }
                    profileHeaderActionTile(
                        title: vm.watchClubs.isEmpty ? "Кино-клубы" : "Кино-клубы (\(vm.watchClubs.count))",
                        icon: "person.3.fill",
                        tint: Color(hexString: "#10B981")
                    ) {
                        showWatchClubsSheet = true
                    }
                }

                // Row 1.6: Wrapped 2026, Kino-Passport, Notifications & Smart TV QR (v3.5.0)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    profileHeaderActionTile(
                        title: "Итоги 2026",
                        icon: "sparkles",
                        tint: Color(hexString: "#F59E0B")
                    ) {
                        vm.openWrapped2026()
                    }
                    profileHeaderActionTile(
                        title: "Уведомления",
                        icon: "bell.badge.fill",
                        tint: Color(hexString: "#A855F7")
                    ) {
                        PanderNotificationService.shared.requestAndScheduleAll(api: vm.api, showTestBanner: true) { granted in
                            if granted {
                                vm.showToast("Уведомления активны · 00:00 МСК запланировано")
                            } else {
                                vm.showToast("Разрешите уведомления в Настройках iOS")
                            }
                        }
                    }
                    profileHeaderActionTile(
                        title: "Кино-паспорт",
                        icon: "person.text.rectangle.fill",
                        tint: Color.purple
                    ) {
                        showKinoPassportSheet = true
                    }
                    profileHeaderActionTile(
                        title: "Вход на ТВ (QR)",
                        icon: "qrcode.viewfinder",
                        tint: Color(hexString: "#0EA5E9")
                    ) {
                        vm.openTvCodeSheet()
                    }
                }

                // Row 2: Clean wrapping 3-column Liquid Glass action grid (fits 390pt portrait cleanly)
                LazyVGrid(columns: secondaryCols, spacing: 8) {
                    if shikiLinked {
                        profileHeaderActionTile(title: "Обновить", icon: "arrow.clockwise") {
                            Task { await vm.refreshProfile(syncShiki: false) }
                        }
                    }
                    profileHeaderActionTile(
                        title: "Telegram",
                        icon: tgLinked ? "checkmark.circle.fill" : "bell.fill",
                        tint: tgLinked ? Color(hexString: "#10B981") : nil
                    ) {
                        vm.loadTelegramStatus()
                        showTelegramSheet = true
                    }
                    profileHeaderActionTile(title: "Импорт", icon: "square.and.arrow.down.on.square") {
                        showImportSheet = true
                    }
                    if vm.adminHealth != nil {
                        profileHeaderActionTile(title: "Сервер", icon: "server.rack") {
                            vm.loadAdminHealth()
                            showAdminSheet = true
                        }
                    }
                    profileHeaderActionTile(title: "AltStore", icon: "square.and.arrow.down") {
                        let base = vm.api.userSession.serverUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                        let u = "\(base)\(vm.altstoreUrl)"
                        UIPasteboard.general.string = u
                        vm.showToast("Ссылка AltStore скопирована: \(u)")
                    }
                    profileHeaderActionTile(
                        title: "Что нового",
                        icon: "sparkles",
                        tint: Color(hexString: "#A855F7")
                    ) {
                        showWhatsNewSheet = true
                    }
                }
            }
            .padding(16)
            .background {
                if let bRaw = prof?.banner_url, !bRaw.isEmpty, let bUrl = vm.api.resolveImageUrl(bRaw, width: 1440) {
                    ZStack {
                        AsyncImage(url: bUrl) { img in
                            img.resizable().scaledToFill()
                        } placeholder: {
                            Color.clear
                        }
                        LinearGradient(
                            stops: [
                                .init(color: .black.opacity(0.22), location: 0.0),
                                .init(color: .black.opacity(0.72), location: 0.52),
                                .init(color: .black.opacity(0.94), location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    .clipped()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var inviteReferralCard: some View {
        let refUser = ((vm.profileData?.profile?.username?.isEmpty == false ? vm.profileData?.profile?.username : nil) ?? vm.username)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !refUser.isEmpty,
           let encodedRef = refUser.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let refUrl = URL(string: "https://kino.gamepander.ru/register?ref=\(encodedRef)") {
            let invitedCnt = vm.profileData?.profile?.invited_count ?? vm.profileData?.invited_count ?? 0
            LiquidGlassCard(cornerRadius: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "person.badge.plus.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(PfColors.accent)
                        Text("Пригласить друзей")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                        if invitedCnt > 0 {
                            BadgeText(text: "Приглашено: \(invitedCnt)", color: PfColors.accent)
                        }
                    }
                    Text(refUrl.absoluteString)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(PfColors.textSecondary)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        ShareLink(item: refUrl) {
                            HStack(spacing: 6) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("Поделиться")
                                    .font(.system(size: 13.5, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(PfColors.accent.opacity(0.85)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        GlassPillButton(title: "Копировать", icon: "doc.on.doc") {
                            UIPasteboard.general.string = refUrl.absoluteString
                            vm.showToast("Ссылка-приглашение скопирована")
                        }
                    }
                }
                .padding(14)
            }
            .padding(.horizontal, 16)
        }
    }

    private struct CommunityLinkItem: Identifiable {
        let id: String
        let title: String
        let icon: String
        let tint: Color
        let urlString: String
    }

    private var communityLinks: [CommunityLinkItem] {
        [
            CommunityLinkItem(id: "tg_channel", title: "Telegram-канал", icon: "paperplane.fill", tint: Color(hexString: "#2AABEE"), urlString: "https://t.me/panderflix_kino"),
            CommunityLinkItem(id: "tg_bot", title: "Telegram-бот", icon: "paperplane.circle.fill", tint: Color(hexString: "#38BDF8"), urlString: "https://t.me/panderflix_bot"),
            CommunityLinkItem(id: "discord", title: "Discord 4K", icon: "gamecontroller.fill", tint: Color(hexString: "#5865F2"), urlString: "https://discord.gg/gT5V2Edd5V"),
            CommunityLinkItem(id: "vk", title: "ВКонтакте", icon: "person.3.fill", tint: Color(hexString: "#0077FF"), urlString: "https://vk.com/panderflix"),
            CommunityLinkItem(id: "youtube", title: "YouTube", icon: "play.rectangle.fill", tint: Color(hexString: "#FF3B30"), urlString: "https://www.youtube.com/@PanderFlix"),
            CommunityLinkItem(id: "instagram", title: "Instagram", icon: "camera.fill", tint: Color(hexString: "#E1306C"), urlString: "https://www.instagram.com/panderflix/"),
            CommunityLinkItem(id: "tiktok", title: "TikTok", icon: "music.note", tint: Color(hexString: "#2DD4BF"), urlString: "https://www.tiktok.com/@panderflix"),
            CommunityLinkItem(id: "x", title: "X", icon: "at", tint: Color(hexString: "#E5E7EB"), urlString: "https://x.com/PanderFlix"),
            CommunityLinkItem(id: "pinterest", title: "Pinterest", icon: "pin.fill", tint: Color(hexString: "#E60023"), urlString: "https://www.pinterest.com/panderflix/"),
        ]
    }

    @ViewBuilder
    private var communitySocialCard: some View {
        let cols = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
        ]
        LiquidGlassCard(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "megaphone.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(PfColors.accent)
                    Text("Сообщество PanderFlix")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text("Официально")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(PfColors.textSecondary)
                }

                LazyVGrid(columns: cols, spacing: 8) {
                    ForEach(communityLinks) { link in
                        if let dest = URL(string: link.urlString) {
                            Link(destination: dest) {
                                VStack(spacing: 6) {
                                    ZStack {
                                        Circle()
                                            .fill(link.tint.opacity(0.22))
                                            .frame(width: 32, height: 32)
                                        Image(systemName: link.icon)
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundStyle(link.tint)
                                    }
                                    Text(link.title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .padding(.horizontal, 4)
                                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(link.tint.opacity(0.32), lineWidth: 0.9)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(14)
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var profileSubTabStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(title: "Списки", active: vm.profileSubTab == "lists") {
                    vm.profileSubTab = "lists"
                }
                FilterChip(title: "Дневник (\(vm.profileDiary.count))", icon: "book.closed.fill", active: vm.profileSubTab == "diary") {
                    vm.profileSubTab = "diary"
                }
                FilterChip(title: "Моменты (\(vm.savedMoments.count))", icon: "bookmark.fill", active: vm.profileSubTab == "moments") {
                    vm.profileSubTab = "moments"
                }
                FilterChip(title: "Коллекции (\(vm.userCollections.count))", active: vm.profileSubTab == "collections") {
                    vm.profileSubTab = "collections"
                }
                FilterChip(title: "Друзья", active: vm.profileSubTab == "social") {
                    vm.profileSubTab = "social"
                    vm.viewedPublicProfile = nil
                    if vm.socialUsers.isEmpty && !vm.socialLoading {
                        vm.loadSocialProfiles()
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    @State private var newCollectionName: String = ""

    @ViewBuilder
    private var collectionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TextField("Новая коллекция…", text: $newCollectionName)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                GlassPillButton(title: "Создать", icon: "plus", primary: true) {
                    if !newCollectionName.trimmingCharacters(in: .whitespaces).isEmpty {
                        vm.createCollection(newCollectionName)
                        newCollectionName = ""
                    }
                }
            }
            .padding(.horizontal, 16)

            if vm.userCollections.isEmpty {
                Text("Пока нет коллекций — добавляйте тайтлы через «В коллекцию».")
                    .font(.system(size: 13))
                    .foregroundStyle(PfColors.textSecondary)
                    .padding(.horizontal, 16)
            } else {
                ForEach(vm.userCollections) { col in
                    LiquidGlassCard(cornerRadius: 20) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("\(col.name) (\(col.items?.count ?? 0))")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.white)
                                Spacer()
                                IconCircleButton(icon: "trash") {
                                    vm.deleteCollection(col.id)
                                }
                            }
                            if let items = col.items, !items.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    LazyHStack(spacing: 10) {
                                        ForEach(items, id: \.stableUid) { cItem in
                                            Button { vm.openDetail(cItem) } label: {
                                                PosterCardView(item: cItem, api: vm.api, width: 108, listBadge: vm.badgeFor(cItem))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(14)
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    @ViewBuilder
    private var socialSection: some View {
        if let viewed = vm.viewedPublicProfile {
            VStack(alignment: .leading, spacing: 12) {
            LiquidGlassCard(cornerRadius: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(viewed.profile?.username ?? "Профиль") · \(viewed.match_pct ?? 0)%")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(.white)
                            if let st = viewed.stats {
                                Text("Тайтлов: \(st.total ?? 0) · ★ \((st.avg_score ?? 0) > 0 ? String(format: "%.1f", st.avg_score ?? 0) : "—") · \(String(format: "%.1f ч", st.hours_watched ?? 0))")
                                    .font(.system(size: 12))
                                    .foregroundStyle(PfColors.accent)
                            }
                        }
                        Spacer()
                        GlassPillButton(title: "К друзьям", icon: "chevron.left") {
                            vm.viewedPublicProfile = nil
                        }
                    }
                    if let bio = viewed.profile?.bio, !bio.isEmpty {
                        Text(bio)
                            .font(.system(size: 13))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                }
                .padding(14)
            }
            .padding(.horizontal, 16)

                ForEach(viewed.items ?? []) { pItem in
                    let cat = pItem.toCatalogItem()
                    Button { vm.openDetail(cat) } label: {
                        HStack(spacing: 10) {
                            FallbackAsyncImage(
                                primaryUrl: vm.api.resolveImageUrl(cat.nonEmptyPoster, item: cat, width: 180),
                                fallbackUrl: nil
                            )
                            .frame(width: 44, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(cat.displayTitle).font(.system(size: 14, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                                HStack(spacing: 6) {
                                    if let sc = pItem.score, sc > 0 { BadgeText(text: "★ \(sc)", color: PfColors.accent) }
                                    Text(cat.typeDisplay).font(.system(size: 11)).foregroundStyle(PfColors.textSecondary)
                                }
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                }
            }
        } else if vm.socialLoading && vm.socialUsers.isEmpty {
            HStack { Spacer(); ProgressView().tint(PfColors.accent); Spacer() }.frame(height: 140)
        } else {
            LazyVStack(spacing: 10) {
                let friends = vm.socialUsers.filter { $0.is_self != true }
                if !friends.isEmpty {
                    LiquidGlassCard(cornerRadius: 20) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Что посмотреть вдвоём")
                                    .font(.system(size: 15.5, weight: .bold))
                                    .foregroundStyle(.white)
                                Spacer()
                                GlassPillButton(title: vm.socialMatchLoading ? "Подбор…" : "Подобрать", icon: "sparkles", primary: true) {
                                    vm.runSocialMatch()
                                }
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(friends) { fr in
                                        let isSel = vm.socialMatchPartners.contains(fr.id)
                                        FilterChip(title: "\(fr.username) · \(fr.match_pct ?? 0)%", active: isSel) {
                                            vm.toggleSocialMatchPartner(fr.id)
                                        }
                                    }
                                }
                            }
                            if let mRes = vm.socialMatchResult {
                                if (mRes.items ?? []).isEmpty {
                                    Text("Общих запланированных тайтлов не найдено")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(PfColors.textSecondary)
                                } else {
                                    Text((mRes.mutual_count ?? 0) > 0 ? "Взаимных совпадений: \(mRes.mutual_count ?? 0)" : "Общие рекомендации друзей:")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(PfColors.accent)
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        LazyHStack(alignment: .top, spacing: 10) {
                                            ForEach(mRes.items ?? []) { mi in
                                                let cat = mi.toCatalogItem()
                                                Button { vm.openDetail(cat) } label: {
                                                    PosterCardView(item: cat, api: vm.api, width: 104, listBadge: vm.badgeFor(cat))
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

                if !vm.socialActivity.isEmpty {
                    LiquidGlassCard(cornerRadius: 18) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Лента активности друзей")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                            let verbs = [
                                "watching": "Смотрит",
                                "planned": "В планах",
                                "completed": "Посмотрел(а)",
                                "rewatching": "Пересматривает",
                                "on_hold": "Отложил(а)",
                                "dropped": "Бросил(а)",
                            ]
                            ForEach(vm.socialActivity.prefix(8)) { ev in
                                Button {
                                    if let uid = ev.user_id, !uid.isEmpty { vm.openPublicProfile(uid) }
                                } label: {
                                    Text("\(ev.username ?? "Друг"): \(verbs[ev.status ?? ""] ?? "Обновил(а)") «\(ev.title ?? "")»" + ((ev.score ?? 0) > 0 ? " · ★ \(ev.score ?? 0)" : ""))
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(PfColors.textSecondary)
                                        .multilineTextAlignment(.leading)
                                        .lineLimit(2)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                    }
                    .padding(.horizontal, 16)
                }

                ForEach(vm.socialUsers) { su in
                    LiquidGlassCard(cornerRadius: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                Button { vm.openPublicProfile(su.id) } label: {
                                    HStack(spacing: 6) {
                                        Text(su.username + (su.is_self == true ? " (Вы)" : ""))
                                            .font(.system(size: 15.5, weight: .bold))
                                            .foregroundStyle(.white)
                                        if (su.avg_score ?? 0) > 0 {
                                            HStack(spacing: 2) {
                                                Image(systemName: "star.fill")
                                                    .font(.system(size: 10, weight: .bold))
                                                Text(String(format: "%.1f", su.avg_score ?? 0))
                                                    .font(.system(size: 11.5, weight: .semibold))
                                            }
                                            .foregroundStyle(PfColors.textSecondary)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                                Spacer()
                                if su.is_self != true {
                                    Button {
                                        vm.openFriendTasteMatch(su)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "sparkles")
                                                .font(.system(size: 11, weight: .bold))
                                            Text("Вкусы · \(su.match_pct ?? 0)%")
                                                .font(.system(size: 12, weight: .bold))
                                        }
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(PfColors.accent.opacity(0.24), in: Capsule())
                                        .overlay(Capsule().stroke(PfColors.accent.opacity(0.55), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            if let top = su.top_items, !top.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(top, id: \.stableUid) { ti in
                                            Button { vm.openDetail(ti) } label: {
                                                PosterCardView(item: ti, api: vm.api, width: 88)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(14)
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    @ViewBuilder
    private var statsStrip: some View {
        if let s = vm.profileData?.stats {
            ProfileWrappedBentoCard(stats: s)
                .padding(.horizontal, 16)
            ProfileInsightsCard(stats: s)
                .padding(.horizontal, 16)
        }
        if let achs = vm.profileData?.achievements, !achs.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Достижения")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(achs) { a in
                            LiquidGlassCard(cornerRadius: 16) {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(a.title ?? "")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle((a.unlocked ?? false) ? Color.yellow : Color.white)
                                            .lineLimit(1)
                                        Spacer()
                                        Text((a.unlocked ?? false) ? "✓" : "\(a.progress ?? 0)/\(a.target ?? 1)")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle((a.unlocked ?? false) ? Color.green : PfColors.textSecondary)
                                    }
                                    Text(a.desc ?? "")
                                        .font(.system(size: 11))
                                        .foregroundStyle(PfColors.textSecondary)
                                        .lineLimit(2)
                                    let tgt = Double(max(1, a.target ?? 1))
                                    ProgressView(value: min(1.0, Double(a.progress ?? 0) / tgt))
                                        .tint((a.unlocked ?? false) ? Color.yellow : PfColors.accent)
                                }
                                .padding(11)
                                .frame(width: 190, alignment: .leading)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    private var statusFilterStrip: some View {
        let counts = vm.profileData?.counts
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(pfProfileStatuses, id: \.key) { st in
                    let cnt: Int = {
                        switch st.key {
                        case "all": return counts?.all ?? 0
                        case "watching": return counts?.watching ?? 0
                        case "planned": return counts?.planned ?? 0
                        case "completed": return counts?.completed ?? 0
                        case "rewatching": return counts?.rewatching ?? 0
                        case "on_hold": return counts?.on_hold ?? 0
                        case "dropped": return counts?.dropped ?? 0
                        case "favorites": return counts?.favorites ?? 0
                        default: return 0
                        }
                    }()
                    FilterChip(title: "\(st.label) (\(cnt))", active: vm.profileStatusFilter == st.key) {
                        vm.profileStatusFilter = st.key
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var typeAndSearchControls: some View {
        VStack(spacing: 10) {
            HStack {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach([("all", "Все типы"), ("movie", "Фильмы"), ("series", "Сериалы"), ("anime", "Аниме")], id: \.0) { key, lbl in
                            FilterChip(title: lbl, active: vm.profileTypeFilter == key) {
                                vm.profileTypeFilter = key
                            }
                        }
                    }
                }

                IconCircleButton(icon: vm.profileViewMode == "grid" ? "list.bullet" : "square.grid.2x2") {
                    let next = vm.profileViewMode == "grid" ? "list" : "grid"
                    vm.profileViewMode = next
                    vm.updateProfileSettings(viewMode: next)
                }
            }
            .padding(.horizontal, 16)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(PfColors.textSecondary)
                TextField("Поиск по вашему списку…", text: $vm.profileSearchQuery)
                    .foregroundStyle(.white)
                    .autocorrectionDisabled()
                if !vm.profileSearchQuery.isEmpty {
                    Button { vm.profileSearchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(PfColors.textSecondary)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private var itemsSection: some View {
        if filteredItems.isEmpty {
            Text("В этой вкладке пока пусто — ставьте статусы и оценки на карточках фильмов, сериалов и аниме.")
                .font(.system(size: 13.5))
                .foregroundStyle(PfColors.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 28)
        } else if vm.profileViewMode == "grid" {
            let cols = [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10),
            ]
            LazyVGrid(columns: cols, spacing: 14) {
                ForEach(filteredItems) { pItem in
                    let cat = pItem.toCatalogItem()
                    let stTxt = pfProfileStatuses.first(where: { $0.key == (pItem.status ?? "") })?.label ?? "Список"
                    VStack(spacing: 5) {
                        Button { vm.openDetail(cat) } label: {
                            PosterCardView(
                                item: cat,
                                api: vm.api,
                                width: 108,
                                listBadge: ListBadgeInfo(status: pItem.status, score: pItem.score),
                                onQuickPlay: { vm.quickPlaySmart(cat) }
                            )
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 4) {
                            Button {
                                editingItem = pItem
                            } label: {
                                Text(stTxt)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .frame(maxWidth: .infinity)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 4)
                                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 7))
                            }
                            .buttonStyle(.plain)

                            let epTot = Int(pItem.episodes_total?.value ?? "") ?? 0
                            let epCur = epTot > 0 ? min(pItem.episodes ?? 0, epTot) : (pItem.episodes ?? 0)
                            let canPlusOne = (pItem.type ?? "") != "movie" && (epTot <= 0 || epCur < epTot) && !((pItem.status ?? "") == "completed" && epTot > 0)
                            if canPlusOne {
                                Button {
                                    vm.updateItemListEntry(cat, episodes: epCur + 1)
                                } label: {
                                    Text("+1")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(Color(hexString: "#93C5FD"))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 4)
                                        .background(Color.blue.opacity(0.24), in: RoundedRectangle(cornerRadius: 7))
                                }
                                .buttonStyle(.plain)
                            }

                            Button {
                                vm.updateItemListEntry(cat, remove: true)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Color(hexString: "#FCA5A5"))
                                    .padding(5)
                                    .background(Color.red.opacity(0.22), in: RoundedRectangle(cornerRadius: 7))
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(width: 108)
                    }
                    .contextMenu {
                        ForEach(pfEditStatuses, id: \.key) { st in
                            Button(st.label) {
                                vm.updateItemListEntry(cat, status: st.key)
                            }
                        }
                        Divider()
                        Button("Изменить статус / оценку") {
                            editingItem = pItem
                        }
                        Button("Убрать из списка", role: .destructive) {
                            vm.updateItemListEntry(cat, remove: true)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        } else {
            LazyVStack(spacing: 10) {
                ForEach(filteredItems) { pItem in
                    let cat = pItem.toCatalogItem()
                    let badge = ListBadgeInfo(status: pItem.status, score: pItem.score)
                    HStack(spacing: 12) {
                        Button { vm.openDetail(cat) } label: {
                            HStack(spacing: 12) {
                                FallbackAsyncImage(
                                    primaryUrl: vm.api.resolveImageUrl(cat.nonEmptyPoster, item: cat, width: 220),
                                    fallbackUrl: vm.api.resolveImageUrl(cat.nonEmptyBackdrop, item: cat, width: 220)
                                )
                                .frame(width: 54, height: 80)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(cat.displayTitle)
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)

                                    Text([cat.typeDisplay, cat.yearText].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(PfColors.textSecondary)

                                    HStack(spacing: 6) {
                                        if !badge.shortLabel.isEmpty {
                                            BadgeText(text: badge.shortLabel, color: PfColors.accent)
                                        }
                                        if let sc = pItem.score, sc > 0 {
                                            BadgeText(text: "★ \(sc)", color: PfColors.accent)
                                        }
                                        let epTotR = Int(pItem.episodes_total?.value ?? "") ?? 0
                                        let epCurR = epTotR > 0 ? min(pItem.episodes ?? 0, epTotR) : (pItem.episodes ?? 0)
                                        if (pItem.type ?? "") != "movie" && (epCurR > 0 || epTotR > 0) {
                                            Text(epTotR > 0 ? "\(epCurR) / \(epTotR) эп." : "\(epCurR) эп.")
                                                .font(.system(size: 11))
                                                .foregroundStyle(PfColors.textSecondary)
                                        }
                                    }
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)

                        IconCircleButton(icon: "slider.horizontal.3") {
                            editingItem = pItem
                        }
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

private struct LinkPill: View {
    let label: String
    let active: Bool

    var body: some View {
        Text(label)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(active ? Color(red: 0.65, green: 0.95, blue: 0.81) : PfColors.textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background((active ? Color.green.opacity(0.22) : Color.white.opacity(0.10)), in: Capsule())
            .overlay(Capsule().stroke((active ? Color.green.opacity(0.55) : Color.white.opacity(0.2)), lineWidth: 0.8))
    }
}

private struct EditProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var bio: String
    @State private var banner: String
    let onSave: (String, String) -> Void

    init(initialBio: String, initialBanner: String, onSave: @escaping (String, String) -> Void) {
        _bio = State(initialValue: initialBio)
        _banner = State(initialValue: initialBanner)
        self.onSave = onSave
    }

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                Form {
                    Section("О себе") {
                        TextField("Краткое описание профиля", text: $bio, axis: .vertical)
                            .lineLimit(2...4)
                    }
                    Section("Обложка (URL)") {
                        TextField("https://…", text: $banner)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                }
                .scrollContentBackground(.hidden)
                .navigationTitle("Редактировать профиль")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Отмена") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Сохранить") {
                            onSave(
                                String(bio.trimmingCharacters(in: .whitespacesAndNewlines).prefix(240)),
                                banner.trimmingCharacters(in: .whitespacesAndNewlines)
                            )
                        }
                    }
                }
            }
        }
    }
}

private struct EditListItemSheet: View {
    @Environment(\.dismiss) private var dismiss
    let item: ProfileListItem
    let onApply: (String?, Int?, Bool) -> Void

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Статус")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(PfColors.textSecondary)
                        FlowChipsWrap {
                            ForEach(pfEditStatuses, id: \.key) { st in
                                FilterChip(title: st.label, active: (item.status ?? "") == st.key) {
                                    onApply(st.key, nil, false)
                                }
                            }
                        }

                        Text("Ваша оценка ★")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(PfColors.textSecondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 54), spacing: 8)], spacing: 8) {
                            FilterChip(title: "Сброс", active: (item.score ?? 0) <= 0) {
                                onApply(nil, 0, false)
                            }
                            ForEach((1...10).reversed(), id: \.self) { sc in
                                FilterChip(title: "★ \(sc)", active: (item.score ?? 0) == sc) {
                                    onApply(nil, sc, false)
                                }
                            }
                        }

                        GlassPillButton(title: "Убрать из списка", icon: "trash") {
                            onApply(nil, nil, true)
                        }
                        .padding(.top, 8)
                    }
                    .padding(16)
                }
                .navigationTitle(item.title ?? "Редактировать")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { dismiss() }
                    }
                }
            }
        }
    }
}

private struct FlowChipsWrap<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], spacing: 8) {
            content()
        }
    }
}

private struct ServerDiagnosticsSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if vm.adminLoading {
                            HStack { Spacer(); ProgressView().tint(PfColors.accent); Spacer() }.padding(.vertical, 12)
                        }
                        if let h = vm.adminHealth {
                            LiquidGlassCard(cornerRadius: 18) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Диски и активность")
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundStyle(.white)
                                    ForEach(h.disks ?? []) { d in
                                        HStack {
                                            Text(d.drive ?? "Диск").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                                            Spacer()
                                            Text("\(String(format: "%.1f", d.free_gb ?? 0)) / \(String(format: "%.1f", d.total_gb ?? 0)) ГБ свобод.")
                                                .font(.system(size: 12))
                                                .foregroundStyle(PfColors.textSecondary)
                                        }
                                    }
                                    if let c = h.caches {
                                        Text("Постеры \(String(format: "%.1f", c.img_mb ?? 0)) МБ · HLS \(String(format: "%.1f", c.hls_mb ?? 0)) МБ · Фид \(c.feed_entries ?? 0) · Раздачи \(c.torrent_entries ?? 0) · MKV \(c.probe_entries ?? 0)")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(PfColors.textSecondary)
                                    }
                                }
                                .padding(14)
                            }

                            LiquidGlassCard(cornerRadius: 18) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Службы")
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundStyle(.white)
                                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                                        ForEach(h.services ?? []) { svc in
                                            BadgeText(text: "\((svc.ok == true) ? "●" : "○") \(svc.name ?? "")", color: (svc.ok == true) ? .green : .red)
                                        }
                                    }
                                    if let idx = h.prowlarr_indexers, !idx.isEmpty {
                                        Text("Prowlarr (\(idx.count)): \(idx.joined(separator: ", "))")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(PfColors.textSecondary)
                                    }
                                }
                                .padding(14)
                            }

                            LiquidGlassCard(cornerRadius: 18) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Точечная очистка кеша")
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundStyle(.white)
                                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                                        GlassPillButton(title: "Сбросить поиск", icon: "magnifyingglass") {
                                            vm.runAdminCleanup(scope: "search")
                                        }
                                        GlassPillButton(title: "Очистить раздачи", icon: "externaldrive.badge.xmark") {
                                            vm.runAdminCleanup(scope: "torrents")
                                        }
                                        GlassPillButton(title: "Очистить превью", icon: "photo") {
                                            vm.runAdminCleanup(scope: "thumbs")
                                        }
                                        GlassPillButton(title: "Сбросить всё", icon: "trash", primary: true) {
                                            vm.runAdminCleanup(scope: "all")
                                        }
                                    }
                                }
                                .padding(14)
                            }
                        }

                        if !vm.heavyMedia.isEmpty {
                            LiquidGlassCard(cornerRadius: 18) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Крупные файлы (Radarr / Sonarr)")
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundStyle(.white)
                                    ForEach(vm.heavyMedia.prefix(20)) { hm in
                                        HStack(spacing: 8) {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(hm.title ?? "Файл")
                                                    .font(.system(size: 13, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)
                                                Text("\(hm.source ?? "") · \(String(format: "%.1f", hm.size_gb ?? 0.0)) ГБ\(hm.played == true ? " · Просмотрено" : "")")
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(hm.played == true ? Color.green : PfColors.textSecondary)
                                            }
                                            Spacer()
                                            GlassPillButton(title: "Удалить", icon: "trash") {
                                                vm.deleteHeavyMedia(hm)
                                            }
                                        }
                                    }
                                }
                                .padding(14)
                            }
                        }
                    }
                    .padding(16)
                }
                .navigationTitle("Диагностика сервера")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Обновить") { vm.loadAdminHealth() }
                    }
                }
            }
        }
    }
}

private struct TelegramSettingsSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var chatIdDraft: String = ""
    @State private var notifyEp: Bool = true
    @State private var notifyDl: Bool = true
    @State private var seeded: Bool = false

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                Form {
                    if vm.telegramLoading && vm.telegramStatus == nil {
                        ProgressView().tint(PfColors.accent)
                    } else if let tg = vm.telegramStatus {
                        if tg.bot_configured == true {
                            Section("Быстрая привязка") {
                                Button {
                                    Task {
                                        if let u = await vm.createTelegramDeepLink() {
                                            openURL(u)
                                            vm.showToast("Нажмите Start в Telegram-боте")
                                        }
                                    }
                                } label: {
                                    Label((tg.chat_id ?? "").isEmpty ? "Привязать Telegram в 1 клик" : "Перепривязать в 1 клик", systemImage: "paperplane.fill")
                                        .foregroundStyle(PfColors.accent)
                                }
                            }
                        }
                        Section("Параметры и уведомления") {
                            TextField("Chat ID (узнать через /id у бота)", text: $chatIdDraft)
                                .keyboardType(.numbersAndPunctuation)
                            Toggle("Новые серии и выход 1080p/4K", isOn: $notifyEp)
                            Toggle("Завершение загрузок в медиатеку", isOn: $notifyDl)
                        }
                        Section("Проверка") {
                            Button("Отправить тестовое сообщение") {
                                vm.sendTelegramTest()
                            }
                            if !(tg.chat_id ?? "").isEmpty {
                                Button("Отвязать Telegram", role: .destructive) {
                                    vm.saveTelegramSettings(chatId: "")
                                    dismiss()
                                }
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .navigationTitle("Telegram-бот")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Сохранить") {
                            vm.saveTelegramSettings(
                                chatId: chatIdDraft.trimmingCharacters(in: .whitespacesAndNewlines),
                                notifyEpisodes: notifyEp,
                                notifyDownloads: notifyDl
                            )
                            dismiss()
                        }
                    }
                }
            }
        }
        .onAppear { syncDraft() }
        .onChange(of: vm.telegramStatus?.chat_id ?? "") { _ in
            if !seeded { syncDraft() }
        }
    }

    private func syncDraft() {
        guard let tg = vm.telegramStatus else { return }
        chatIdDraft = tg.chat_id ?? ""
        notifyEp = tg.notify_episodes ?? true
        notifyDl = tg.notify_downloads ?? true
        seeded = true
    }
}

private struct ProfileWrappedBentoCard: View {
    let stats: ProfileStats

    private let animeViolet = Color(hexString: "#A855F7")
    private let movieCyan = Color(hexString: "#22D3EE")
    private let seriesEmerald = Color(hexString: "#10B981")

    var body: some View {
        let hoursVal = (stats.hours_watched ?? 0.0) > 0 ? String(format: "%.1f ч", stats.hours_watched ?? 0.0) : "0 ч"
        let avgVal = (stats.avg_score ?? 0.0) > 0 ? String(format: "%.1f", stats.avg_score ?? 0.0) : "—"
        let totalVal = "\(stats.total ?? 0)"
        let epsVal = "\(stats.episodes ?? 0)"

        let animeCnt = max(0, stats.anime ?? 0)
        let moviesCnt = max(0, stats.movies ?? 0)
        let seriesCnt = max(0, stats.series ?? 0)
        let catSum = max(1, animeCnt + moviesCnt + seriesCnt)

        let bentoCols = [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10),
        ]

        LiquidGlassCard(cornerRadius: 22) {
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(animeViolet.opacity(0.14))
                    .frame(width: 140, height: 140)
                    .blur(radius: 26)
                    .offset(x: 40, y: -50)

                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [animeViolet.opacity(0.32), movieCyan.opacity(0.28)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 30, height: 30)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(Color.white.opacity(0.24), lineWidth: 0.9)
                                )
                            Image(systemName: "sparkles")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Киностатистика")
                                .font(.system(size: 16, weight: .heavy))
                                .foregroundStyle(.white)
                            Text("SPATIAL WRAPPED")
                                .font(.system(size: 9.5, weight: .heavy))
                                .kerning(0.8)
                                .foregroundStyle(movieCyan.opacity(0.9))
                        }
                        Spacer()
                    }

                    LazyVGrid(columns: bentoCols, spacing: 10) {
                        bentoTile(
                            value: hoursVal,
                            label: "Часов просмотрено",
                            icon: "clock.fill",
                            tint: movieCyan
                        )
                        bentoTile(
                            value: avgVal,
                            label: "Средняя оценка ★",
                            icon: "star.fill",
                            tint: Color(hexString: "#FBBF24")
                        )
                        bentoTile(
                            value: totalVal,
                            label: "Всего тайтлов",
                            icon: "film.stack.fill",
                            tint: animeViolet
                        )
                        bentoTile(
                            value: epsVal,
                            label: "Отмечено серий",
                            icon: "checkmark.circle.fill",
                            tint: seriesEmerald
                        )
                    }

                    // Proportional 3-Segment Distribution Bar (Anime / Movies / Series)
                    VStack(alignment: .leading, spacing: 8) {
                        GeometryReader { geo in
                            let w = max(1, geo.size.width)
                            let activeParts = [animeCnt, moviesCnt, seriesCnt].filter { $0 > 0 }.count
                            let gapTotal = CGFloat(max(0, activeParts - 1)) * 3.0
                            let availW = max(1, w - gapTotal)
                            let hasAny = (animeCnt + moviesCnt + seriesCnt) > 0

                            if !hasAny {
                                Capsule()
                                    .fill(Color.white.opacity(0.10))
                                    .frame(height: 10)
                            } else {
                                HStack(spacing: 3) {
                                    if animeCnt > 0 {
                                        Capsule()
                                            .fill(
                                                LinearGradient(
                                                    colors: [animeViolet, Color(hexString: "#C084FC")],
                                                    startPoint: .leading,
                                                    endPoint: .trailing
                                                )
                                            )
                                            .frame(width: max(8, availW * CGFloat(animeCnt) / CGFloat(catSum)), height: 10)
                                    }
                                    if moviesCnt > 0 {
                                        Capsule()
                                            .fill(
                                                LinearGradient(
                                                    colors: [movieCyan, Color(hexString: "#38BDF8")],
                                                    startPoint: .leading,
                                                    endPoint: .trailing
                                                )
                                            )
                                            .frame(width: max(8, availW * CGFloat(moviesCnt) / CGFloat(catSum)), height: 10)
                                    }
                                    if seriesCnt > 0 {
                                        Capsule()
                                            .fill(
                                                LinearGradient(
                                                    colors: [seriesEmerald, Color(hexString: "#34D399")],
                                                    startPoint: .leading,
                                                    endPoint: .trailing
                                                )
                                            )
                                            .frame(width: max(8, availW * CGFloat(seriesCnt) / CGFloat(catSum)), height: 10)
                                    }
                                }
                            }
                        }
                        .frame(height: 10)

                        HStack(spacing: 12) {
                            legendDot(label: "Аниме", count: animeCnt, color: animeViolet)
                            legendDot(label: "Фильмы", count: moviesCnt, color: movieCyan)
                            legendDot(label: "Сериалы", count: seriesCnt, color: seriesEmerald)
                            Spacer(minLength: 0)
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(14)
            }
        }
    }

    @ViewBuilder
    private func bentoTile(value: String, label: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 26, height: 26)
                    .background(tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Spacer()
            }
            Text(value)
                .font(.system(size: 20, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(PfColors.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(Color.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(tint.opacity(0.24), lineWidth: 0.9)
        )
    }

    @ViewBuilder
    private func legendDot(label: String, count: Int, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(PfColors.textSecondary)
            Text("\(count)")
                .font(.system(size: 11.5, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(.white)
        }
    }
}

private struct ProfileInsightsCard: View {
    let stats: ProfileStats

    var body: some View {
        let genres = stats.top_genres ?? []
        let voices = stats.top_voices ?? []
        let hist = stats.score_hist ?? [:]
        if !genres.isEmpty || !voices.isEmpty || !hist.isEmpty {
            LiquidGlassCard(cornerRadius: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Ваши итоги")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                    if !genres.isEmpty {
                        Text("Топ жанры: " + genres.prefix(4).compactMap { g in
                            guard let name = g.genre else { return nil }
                            return "\(name) (\(g.count ?? 0))"
                        }.joined(separator: " · "))
                        .font(.system(size: 12))
                        .foregroundStyle(PfColors.textSecondary)
                    }
                    if !voices.isEmpty {
                        Text("Озвучки: " + voices.prefix(3).compactMap { v in
                            guard let name = v.voice else { return nil }
                            return "\(name) (\(v.count ?? 0))"
                        }.joined(separator: " · "))
                        .font(.system(size: 12))
                        .foregroundStyle(PfColors.accent)
                    }
                    if !hist.isEmpty {
                        let maxVal = max(1, hist.values.max() ?? 1)
                        HStack(alignment: .bottom, spacing: 4) {
                            ForEach(1...10, id: \.self) { score in
                                let cnt = hist[String(score)] ?? 0
                                let h = max(3.0, 26.0 * Double(cnt) / Double(maxVal))
                                VStack(spacing: 2) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(cnt > 0 ? PfColors.accent : Color.white.opacity(0.15))
                                        .frame(width: 14, height: h)
                                    Text("\(score)")
                                        .font(.system(size: 9))
                                        .foregroundStyle(PfColors.textSecondary)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            }
        }
    }
}

private struct ImportListSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var rawText: String = ""

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Вставьте содержимое экспорта MyAnimeList XML, IMDb CSV или Кинопоиск CSV:")
                        .font(.system(size: 13))
                        .foregroundStyle(PfColors.textSecondary)
                    TextEditor(text: $rawText)
                        .font(.system(size: 12, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    GlassPillButton(title: "Импортировать", icon: "square.and.arrow.down.on.square", primary: true) {
                        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        vm.importUserList(content: trimmed)
                        dismiss()
                    }
                }
                .padding(16)
                .navigationTitle("Импорт списка")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { dismiss() }
                    }
                }
            }
        }
    }
}

private struct FriendTasteMatchSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss
    let friend: SocialUserCard

    private var matchPct: Int {
        max(0, min(100, vm.tasteMatchResult?.match_pct ?? friend.match_pct ?? 0))
    }

    private var matchHeadline: String {
        if matchPct >= 80 { return "Идеальная совместимость вкусов" }
        if matchPct >= 55 { return "Много общих любимых жанров" }
        if matchPct >= 30 { return "Есть общие точки соприкосновения" }
        return "Разные вкусы — отличный повод для открытий"
    }

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        LiquidGlassCard(cornerRadius: 22) {
                            HStack(spacing: 16) {
                                ZStack {
                                    Circle()
                                        .stroke(Color.white.opacity(0.12), lineWidth: 8)
                                        .frame(width: 78, height: 78)
                                    Circle()
                                        .trim(from: 0, to: CGFloat(matchPct) / 100.0)
                                        .stroke(
                                            LinearGradient(
                                                colors: [PfColors.accent, Color(red: 0.45, green: 0.85, blue: 1.0)],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            ),
                                            style: StrokeStyle(lineWidth: 8, lineCap: .round)
                                        )
                                        .rotationEffect(.degrees(-90))
                                        .frame(width: 78, height: 78)
                                    VStack(spacing: 1) {
                                        Text("\(matchPct)%")
                                            .font(.system(size: 19, weight: .heavy))
                                            .foregroundStyle(.white)
                                        Image(systemName: "sparkles")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(PfColors.accent)
                                    }
                                }

                                VStack(alignment: .leading, spacing: 5) {
                                    Text(friend.username)
                                        .font(.system(size: 18, weight: .heavy))
                                        .foregroundStyle(.white)
                                    Text(matchHeadline)
                                        .font(.system(size: 13))
                                        .foregroundStyle(PfColors.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(16)
                        }

                        if vm.tasteMatchLoading {
                            HStack {
                                Spacer()
                                ProgressView()
                                    .tint(PfColors.accent)
                                    .padding(.vertical, 36)
                                Spacer()
                            }
                        } else if let err = vm.tasteMatchError {
                            LiquidGlassCard(cornerRadius: 16) {
                                HStack(spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(Color.orange)
                                    Text(err)
                                        .font(.system(size: 13))
                                        .foregroundStyle(PfColors.textSecondary)
                                }
                                .padding(14)
                            }
                        } else {
                            let genres = vm.tasteMatchResult?.shared_genres ?? []
                            if !genres.isEmpty {
                                LiquidGlassCard(cornerRadius: 18) {
                                    VStack(alignment: .leading, spacing: 10) {
                                        HStack(spacing: 6) {
                                            Image(systemName: "tag.fill")
                                                .font(.system(size: 12.5, weight: .semibold))
                                                .foregroundStyle(PfColors.accent)
                                            Text("Общие жанры")
                                                .font(.system(size: 14.5, weight: .bold))
                                                .foregroundStyle(.white)
                                        }
                                        ScrollView(.horizontal, showsIndicators: false) {
                                            HStack(spacing: 8) {
                                                ForEach(genres, id: \.self) { g in
                                                    Text(g)
                                                        .font(.system(size: 12, weight: .semibold))
                                                        .foregroundStyle(.white)
                                                        .padding(.horizontal, 12)
                                                        .padding(.vertical, 6)
                                                        .background(Color.white.opacity(0.10), in: Capsule())
                                                        .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 1))
                                                }
                                            }
                                        }
                                    }
                                    .padding(14)
                                }
                            }

                            let recs = vm.tasteMatchResult?.recommended ?? []
                            if !recs.isEmpty {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "film.stack")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(PfColors.accent)
                                        Text("Что посмотреть вместе")
                                            .font(.system(size: 15.5, weight: .bold))
                                            .foregroundStyle(.white)
                                    }
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        LazyHStack(alignment: .top, spacing: 10) {
                                            ForEach(recs, id: \.stableUid) { item in
                                                Button {
                                                    vm.activeTasteMatchFriend = nil
                                                    dismiss()
                                                    vm.openDetail(item)
                                                } label: {
                                                    PosterCardView(item: item, api: vm.api, width: 110, listBadge: vm.badgeFor(item))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                }
                            } else {
                                LiquidGlassCard(cornerRadius: 16) {
                                    HStack(spacing: 10) {
                                        Image(systemName: "sparkles.tv")
                                            .foregroundStyle(PfColors.accent)
                                        Text("Добавьте больше оценок и тайтлов в списки, чтобы подобрать общие рекомендации.")
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(PfColors.textSecondary)
                                    }
                                    .padding(14)
                                }
                            }
                        }
                    }
                    .padding(16)
                }
                .navigationTitle("Совместимость вкусов")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") {
                            vm.activeTasteMatchFriend = nil
                            dismiss()
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            vm.activeTasteMatchFriend = nil
                            dismiss()
                            vm.openPublicProfile(friend.id)
                        } label: {
                            Label("Профиль", systemImage: "person.crop.circle")
                        }
                    }
                }
            }
        }
    }
}
