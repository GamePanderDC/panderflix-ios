import SwiftUI
import UIKit

// MARK: - Киноитоги 2026 — Бегущие по вселенным (Adaptive Portrait & Landscape 13-Slide Experience)

struct Wrapped2026View: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var currentSlide: Int = 0
    @State private var passSkinIndex: Int = 0
    @State private var selectedSouvenir: Int = 0
    @State private var shareImage: UIImage? = nil
    @State private var showShareSheet: Bool = false
    @State private var animateBars: Bool = false
    @State private var boardPins: [String: CGPoint] = [:]

    private let totalSlides = 13

    private func openWrappedTitle(_ card: WrappedTitleCard?) {
        guard let uid = card?.uid?.trimmingCharacters(in: .whitespacesAndNewlines), !uid.isEmpty else { return }
        vm.showWrapped2026 = false
        dismiss()
        if let url = URL(string: "panderflix://watch/\(uid)") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) {
                vm.handleIncomingUrl(url)
            }
        }
    }

    private struct SouvenirItem {
        let id: String
        let icon: String
        let title: String
        let desc: String
        let accent: Color
    }

    private let souvenirs: [SouvenirItem] = [
        SouvenirItem(id: "cat", icon: "sparkles", title: "Котёнок-проводник", desc: "Главный хранитель ваших маршрутов между вселенными 2026 года", accent: Color(hexString: "#FDE047")),
        SouvenirItem(id: "medal", icon: "rosette", title: "Медаль первооткрывателя", desc: "За верность шедеврам, смелые открытия и сотни часов в 4K", accent: Color(hexString: "#F59E0B")),
        SouvenirItem(id: "ticket", icon: "ticket.fill", title: "Золотой билет PanderVision", desc: "Пропуск на безлимитные сеансы в 4K 60fps без рекламы", accent: Color(hexString: "#38BDF8")),
        SouvenirItem(id: "compass", icon: "safari.fill", title: "Компас киноэпох", desc: "Настроен на ваше любимое десятилетие и лучшие премьеры", accent: Color(hexString: "#22D3EE")),
        SouvenirItem(id: "lens", icon: "camera.aperture", title: "Окуляр критика", desc: "Точный прицел на высокие оценки и культовые сюжеты", accent: Color(hexString: "#C084FC")),
        SouvenirItem(id: "reel", icon: "film.stack.fill", title: "Катушка Зала славы", desc: "Хранит вашу золотую тройку лучших тайтлов этого года", accent: Color(hexString: "#34D399")),
    ]

    private let passSkins: [(name: String, bg: [Color], accent: Color, border: Color)] = [
        ("Стандарт", [Color(hexString: "#151A2C"), Color(hexString: "#0C1020")], Color(hexString: "#38BDF8"), Color.white.opacity(0.28)),
        ("Золотой", [Color(hexString: "#2D1F08"), Color(hexString: "#4E330B"), Color(hexString: "#171108")], Color(hexString: "#FACC15"), Color(hexString: "#FDE047").opacity(0.65)),
        ("Космос", [Color(hexString: "#0B132B"), Color(hexString: "#1D2B64"), Color(hexString: "#2E1065")], Color(hexString: "#38BDF8"), Color(hexString: "#7DD3FC").opacity(0.60)),
        ("Нуар", [Color(hexString: "#13151B"), Color(hexString: "#232836"), Color(hexString: "#090B10")], Color(hexString: "#FB7185"), Color(hexString: "#F43F5E").opacity(0.55)),
    ]

    private func artUrl(_ filename: String) -> URL? {
        URL(string: vm.api.resolveUrl("/pf-app/wrapped/\(filename)"))
    }

    private func slideArtName(_ idx: Int) -> String? {
        switch idx {
        case 0: return "intro_2026.webp"
        case 1: return "scene_time.webp"
        case 2: return "scene_genre.webp"
        case 3: return "souvenir_cat.webp"
        case 4: return "scene_temple.webp"
        case 5: return "scene_critic.webp"
        case 6: return "scene_decade.webp"
        case 7: return "scene_gallery.webp"
        case 8: return "scene_top250.webp"
        case 9: return "souvenir_medal.webp"
        case 10: return "scene_cabinet.webp"
        case 11: return "scene_cabinet.webp"
        default: return nil
        }
    }

    private func slideAccent(_ idx: Int) -> Color {
        switch idx {
        case 0, 1, 4: return Color(hexString: "#F7D794")
        case 2: return Color(hexString: "#E8EE00")
        case 3, 9: return Color(hexString: "#F5B73B")
        case 5, 12: return Color(hexString: "#D8B4FE")
        case 6, 7, 10: return Color(hexString: "#5ED4F3")
        case 8: return Color(hexString: "#FB7185")
        case 11: return Color(hexString: "#34D399")
        default: return Color(hexString: "#F7D794")
        }
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let isCompactH = geo.size.height < 460
            let hPad: CGFloat = isLandscape ? 20 : 16

            ZStack {
                Color.black

                // Foreground HUD + Stage strictly constrained to geo.size (background NEVER expands width!)
                VStack(spacing: 0) {
                    // Top Stories-style Progress Bar
                    HStack(spacing: 4) {
                        ForEach(0..<totalSlides, id: \.self) { idx in
                            Capsule()
                                .fill(
                                    idx == currentSlide
                                        ? slideAccent(currentSlide)
                                        : (idx < currentSlide ? Color.white.opacity(0.65) : Color.white.opacity(0.22))
                                )
                                .frame(height: 3.5)
                                .onTapGesture { jumpTo(idx) }
                        }
                    }
                    .padding(.horizontal, hPad)
                    .padding(.top, isCompactH ? 6 : 8)

                    // Top Brand & Close / Share Bar
                    HStack {
                        HStack(spacing: 8) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(slideAccent(currentSlide).opacity(0.22))
                                    .frame(width: isCompactH ? 26 : 30, height: isCompactH ? 26 : 30)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(slideAccent(currentSlide).opacity(0.55), lineWidth: 1)
                                    )
                                Image(systemName: "sparkles")
                                    .font(.system(size: isCompactH ? 12 : 14, weight: .bold))
                                    .foregroundStyle(slideAccent(currentSlide))
                            }
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Киноитоги")
                                    .font(.system(size: isCompactH ? 11.5 : 12.5, weight: .bold))
                                    .foregroundStyle(.white)
                                Text("2026 · \(String(format: "%02d/%02d", currentSlide + 1, totalSlides))")
                                    .font(.system(size: isCompactH ? 10 : 11, weight: .heavy, design: .rounded))
                                    .foregroundStyle(slideAccent(currentSlide))
                            }
                        }

                        Spacer()

                        HStack(spacing: 8) {
                            Button {
                                exportPngCard()
                            } label: {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: isCompactH ? 13 : 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: isCompactH ? 32 : 36, height: isCompactH ? 32 : 36)
                                    .background(.ultraThinMaterial, in: Circle())
                                    .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                            }
                            .buttonStyle(.plain)

                            Button {
                                vm.showWrapped2026 = false
                                dismiss()
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: isCompactH ? 13 : 14, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: isCompactH ? 32 : 36, height: isCompactH ? 32 : 36)
                                    .background(.ultraThinMaterial, in: Circle())
                                    .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, hPad)
                    .padding(.top, isCompactH ? 6 : 10)

                    // Center Slide Content (strictly bounded between top HUD & bottom controls)
                    Group {
                        if vm.wrappedLoading && vm.wrappedData == nil {
                            VStack(spacing: 14) {
                                Spacer()
                                ProgressView()
                                    .tint(Color(hexString: "#F7D794"))
                                    .scaleEffect(1.2)
                                Text("Собираем ваши киномиры 2026…")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.86))
                                Spacer()
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            slideContent(
                                index: currentSlide,
                                data: vm.wrappedData,
                                stageSize: geo.size,
                                isLandscape: isLandscape,
                                isCompactH: isCompactH
                            )
                            .id("slide_\(currentSlide)_\(isLandscape ? "L" : "P")")
                            .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                    // Bottom Controls (always pinned inside safe area, never cut off)
                    HStack(spacing: 10) {
                        if currentSlide > 0 {
                            Button {
                                jumpTo(currentSlide - 1)
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: isCompactH ? 38 : 44, height: isCompactH ? 38 : 44)
                                    .background(.ultraThinMaterial, in: Circle())
                                    .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer()

                        Button {
                            if currentSlide < totalSlides - 1 {
                                jumpTo(currentSlide + 1)
                            } else {
                                vm.showWrapped2026 = false
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Text(ctaLabel(currentSlide))
                                    .font(.system(size: isCompactH ? 13.5 : 14.5, weight: .bold))
                                Image(systemName: currentSlide == totalSlides - 1 ? "checkmark" : "chevron.right")
                                    .font(.system(size: 12.5, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, isCompactH ? 18 : 22)
                            .frame(height: isCompactH ? 38 : 44)
                            .background {
                                if currentSlide == 0 || currentSlide == totalSlides - 1 {
                                    Capsule().fill(
                                        LinearGradient(
                                            colors: [Color(hexString: "#F59E0B").opacity(0.62), Color(hexString: "#9333EA").opacity(0.68)],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                } else {
                                    Capsule().fill(.ultraThinMaterial)
                                }
                            }
                            .overlay(
                                Capsule().stroke(
                                    (currentSlide == 0 || currentSlide == totalSlides - 1)
                                        ? Color(hexString: "#FDE047").opacity(0.65)
                                        : Color.white.opacity(0.28),
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, hPad)
                    .padding(.top, isCompactH ? 4 : 8)
                    .padding(.bottom, isCompactH ? 6 : 12)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .background {
                    // Isolated full-bleed background layer: strictly clipped to screen bounds, NEVER expands parent ZStack!
                    ZStack {
                        slideBackgroundView(index: currentSlide, isLandscape: isLandscape)
                            .id("bg_\(currentSlide)")
                            .transition(.opacity)

                        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                            let t = timeline.date.timeIntervalSinceReferenceDate
                            Canvas { ctx, size in
                                let accent = slideAccent(currentSlide)
                                for i in 0..<36 {
                                    let seed = Double(i)
                                    let px = (sin(seed * 12.9898 + t * (0.06 + Double(i % 5) * 0.015)) * 0.5 + 0.5) * size.width
                                    let py = (cos(seed * 78.233 + t * (0.04 + Double(i % 4) * 0.012)) * 0.5 + 0.5) * size.height
                                    let r: CGFloat = (i % 4 == 0) ? 2.0 : 1.2
                                    let alpha = 0.14 + 0.24 * (sin(t * 1.4 + seed) * 0.5 + 0.5)
                                    let col = (i % 3 == 0) ? accent.opacity(alpha) : Color.white.opacity(alpha * 0.78)
                                    ctx.fill(Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)), with: .color(col))
                                }
                            }
                        }
                        .allowsHitTesting(false)

                        // Adaptive readability scrim (horizontal in landscape, vertical in portrait)
                        if isLandscape {
                            LinearGradient(
                                stops: [
                                    .init(color: Color.black.opacity(0.95), location: 0.0),
                                    .init(color: Color.black.opacity(0.84), location: 0.42),
                                    .init(color: Color.black.opacity(0.32), location: 0.64),
                                    .init(color: Color.black.opacity(0.08), location: 1.0),
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .allowsHitTesting(false)
                        } else {
                            LinearGradient(
                                stops: [
                                    .init(color: Color.black.opacity(0.45), location: 0.0),
                                    .init(color: Color.black.opacity(0.24), location: 0.30),
                                    .init(color: Color.black.opacity(0.84), location: 0.58),
                                    .init(color: Color.black.opacity(0.97), location: 1.0),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .allowsHitTesting(false)
                        }
                    }
                    .ignoresSafeArea()
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .background(Color.black.ignoresSafeArea())
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 36)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if abs(dx) > abs(dy) * 1.15 {
                        if dx < -36 && currentSlide < totalSlides - 1 {
                            jumpTo(currentSlide + 1)
                        } else if dx > 36 && currentSlide > 0 {
                            jumpTo(currentSlide - 1)
                        }
                    }
                }
        )
        .onAppear {
            Task { await vm.loadUserWrapped(force: false) }
            triggerBarAnimation()
        }
        .onChange(of: currentSlide) { _ in
            triggerBarAnimation()
        }
        .sheet(isPresented: $showShareSheet) {
            if let img = shareImage {
                WrappedShareActivitySheet(items: [
                    img,
                    "Мои Киноитоги 2026 на PanderFlix — Бегущие по вселенным! https://kino.gamepander.ru/wrapped"
                ])
            }
        }
    }

    private func triggerBarAnimation() {
        animateBars = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.spring(response: 0.72, dampingFraction: 0.84)) {
                animateBars = true
            }
        }
    }

    private func jumpTo(_ idx: Int) {
        let clamped = max(0, min(totalSlides - 1, idx))
        withAnimation(.easeInOut(duration: 0.26)) {
            currentSlide = clamped
        }
    }

    private func ctaLabel(_ idx: Int) -> String {
        switch idx {
        case 0: return "Начать путешествие"
        case 12: return "На главную"
        default: return "Дальше"
        }
    }

    // MARK: - Strictly Clipped Background Diorama (Zero Overflow Guarantee)

    @ViewBuilder
    private func slideBackgroundView(index: Int, isLandscape: Bool) -> some View {
        GeometryReader { bg in
            if let name = slideArtName(index), let url = artUrl(name) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable()
                            .scaledToFill()
                            .frame(
                                width: bg.size.width,
                                height: bg.size.height,
                                alignment: isLandscape ? .trailing : .topTrailing
                            )
                            .clipped()
                    default:
                        fallbackBackdrop(index)
                    }
                }
            } else {
                fallbackBackdrop(index)
            }
        }
    }

    private func fallbackBackdrop(_ index: Int) -> some View {
        LinearGradient(
            colors: [
                Color(hexString: "#05070F"),
                slideAccent(index).opacity(0.28),
                Color(hexString: "#070914"),
            ],
            startPoint: .topTrailing,
            endPoint: .bottomLeading
        )
    }

    // MARK: - Adaptive Split Container (Landscape 2-Col / Portrait Vertical)

    @ViewBuilder
    private func adaptiveStage<Left: View, Right: View>(
        isLandscape: Bool,
        isCompactH: Bool,
        hasRight: Bool,
        @ViewBuilder left: () -> Left,
        @ViewBuilder right: () -> Right
    ) -> some View {
        if isLandscape {
            HStack(alignment: .center, spacing: 18) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: isCompactH ? 7 : 11) {
                        left()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                }
                .frame(maxWidth: hasRight ? .infinity : 540, alignment: .leading)

                if hasRight {
                    VStack {
                        Spacer(minLength: 0)
                        right()
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Spacer(minLength: 0)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 20)
        } else {
            VStack(spacing: 10) {
                if hasRight {
                    VStack {
                        Spacer(minLength: 4)
                        right()
                        Spacer(minLength: 4)
                    }
                    .frame(maxWidth: .infinity)
                    .layoutPriority(0)
                } else {
                    Spacer(minLength: 16)
                }

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 10) {
                        left()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 6)
                }
                .frame(maxHeight: hasRight ? 340 : 480)
                .layoutPriority(1)
            }
            .padding(.horizontal, 18)
        }
    }

    // MARK: - Slide Content Router

    @ViewBuilder
    private func slideContent(
        index: Int,
        data: UserWrappedResponse?,
        stageSize: CGSize,
        isLandscape: Bool,
        isCompactH: Bool
    ) -> some View {
        let d = data
        let uname = (d?.username ?? (vm.username.isEmpty ? "Исследователь 4K" : vm.username))
        let hrs = max(12, d?.est_hours ?? 148)
        let days = max(1, Int(round(Double(hrs) / 24.0)))
        let totalTitles = max(1, d?.total_titles ?? 42)
        let completed = d?.completed ?? 0
        let episodes = d?.episodes_total ?? 0
        let topWorld = (d?.top_world?.label ?? "АНИМЕ").uppercased()
        let worldShare = d?.top_world?.share_pct ?? 18.4
        let genres = Array((d?.top_genres ?? []).prefix(4))
        let kw = d?.kept_word
        let critic = d?.critic
        let dec = d?.favorite_decade
        let hof = Array((d?.hall_of_fame ?? []).prefix(3))
        let top250 = d?.top250
        let explorer = d?.explorer
        let rawNext = (d?.next_2027 ?? []).filter { !($0.poster ?? "").isEmpty }
        let next2027: [WrappedTitleCard] = {
            if !rawNext.isEmpty { return Array(rawNext.prefix(3)) }
            var seen = Set<String>()
            var fallback: [WrappedTitleCard] = []
            for sec in vm.homeSections {
                for it in sec.items {
                    guard let p = it.poster, !p.isEmpty, !it.displayTitle.isEmpty, !seen.contains(it.displayTitle) else { continue }
                    if it.displayTitle == kw?.title { continue }
                    seen.insert(it.displayTitle)
                    fallback.append(WrappedTitleCard(uid: it.uid ?? it.id ?? "", title: it.displayTitle, poster: p, year: it.year, rating: nil, wait_days: nil, type: it.type))
                    if fallback.count >= 3 { return fallback }
                }
            }
            return fallback
        }()
        let tc = d?.type_counts ?? [:]

        let h1Size: CGFloat = isCompactH ? 21 : (isLandscape ? 28 : 26)
        let heroSize: CGFloat = isCompactH ? 28 : (isLandscape ? 38 : 38)
        let subSize: CGFloat = isCompactH ? 12.5 : 14

        switch index {
        case 0:
            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: false) {
                kickerBadge("PanderFlix · Киногод 2026", icon: "sparkles", color: Color(hexString: "#F7D794"))
                Text("Бегущие по вселенным")
                    .font(.system(size: isCompactH ? 26 : 34, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(uname), мы собрали все миры, оценки, эпохи и рекорды вашего 2026 года на PanderFlix.")
                    .font(.system(size: subSize, weight: .medium))
                    .foregroundStyle(.white.opacity(0.84))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    miniStatChip("\(fmtNum(hrs)) ч", icon: "clock.fill", color: Color(hexString: "#F7D794"))
                    miniStatChip("\(fmtNum(totalTitles)) тайтлов", icon: "film.fill", color: Color(hexString: "#5ED4F3"))
                }
                .padding(.top, 2)
            } right: { EmptyView() }

        case 1:
            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: false) {
                kickerBadge("Ваш киногод в цифрах", icon: "clock.fill", color: Color(hexString: "#F7D794"))
                Text("Вы провели в киномирах")
                    .font(.system(size: h1Size, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("\(fmtNum(hrs)) \(plural(hrs, "час", "часа", "часов"))")
                    .font(.system(size: heroSize, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hexString: "#F7D794"))
                    .minimumScaleFactor(0.68)
                    .lineLimit(1)
                Text("Это \(fmtNum(days)) \(plural(days, "день", "дня", "дней")) непрерывных эмоций, историй и приключений в 4K.")
                    .font(.system(size: subSize, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    kpiTile(val: fmtNum(days), label: plural(days, "день", "дня", "дней"), color: Color(hexString: "#F7D794"), compact: isCompactH)
                    kpiTile(val: fmtNum(completed), label: "завершено", color: Color(hexString: "#34D399"), compact: isCompactH)
                    kpiTile(val: episodes > 0 ? fmtNum(episodes) : fmtNum(totalTitles), label: episodes > 0 ? "эпизодов" : "в списке", color: Color(hexString: "#5ED4F3"), compact: isCompactH)
                }
                .padding(.top, 2)
            } right: { EmptyView() }

        case 2:
            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: false) {
                kickerBadge("Главная вселенная", icon: "globe.americas.fill", color: Color(hexString: "#E8EE00"))
                Text("Чаще всего вас притягивал мир")
                    .font(.system(size: h1Size, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(topWorld)
                    .font(.system(size: heroSize, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hexString: "#E8EE00"))
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)
                Text("Это направление выбрали \(String(format: "%.1f", worldShare))% исследователей PanderFlix.")
                    .font(.system(size: subSize, weight: .medium))
                    .foregroundStyle(.white.opacity(0.80))
                if !genres.isEmpty {
                    VStack(spacing: isCompactH ? 6 : 8) {
                        ForEach(Array(genres.enumerated()), id: \.offset) { idx, g in
                            let pct = max(8, min(100, g.pct))
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(g.name)
                                        .font(.system(size: isCompactH ? 11.5 : 12.5, weight: .bold))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Text("\(g.pct)%")
                                        .font(.system(size: isCompactH ? 11 : 12, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.78))
                                }
                                GeometryReader { gBar in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.12))
                                        Capsule()
                                            .fill(LinearGradient(
                                                colors: idx == 0 ? [Color(hexString: "#E8EE00"), Color(hexString: "#38BDF8")] : [Color(hexString: "#38BDF8"), Color(hexString: "#A855F7")],
                                                startPoint: .leading,
                                                endPoint: .trailing
                                            ))
                                            .frame(width: animateBars ? gBar.size.width * CGFloat(pct) / 100.0 : 0)
                                    }
                                }
                                .frame(height: 6.5)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            } right: { EmptyView() }

        case 3:
            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: false) {
                souvenirBlock(
                    kicker: "Сувенир #1 · Вселенная",
                    headline: "Вы получили артефакт путешественника",
                    item: souvenirs[0],
                    h1Size: h1Size
                )
            } right: { EmptyView() }

        case 4:
            let posterH: CGFloat = isLandscape
                ? min(210, max(130, stageSize.height * 0.54))
                : min(230, max(165, stageSize.height * 0.28))
            let posterW = posterH * (2.0 / 3.0)

            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: !(kw?.poster ?? "").isEmpty) {
                Text("Сюда вы вернулись, чтобы сдержать слово")
                    .font(.system(size: h1Size, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text((kw?.title ?? "Ваш главный тайтл").uppercased())
                    .font(.system(size: isCompactH ? 22 : 28, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hexString: "#F7D794"))
                    .lineLimit(3)
                    .minimumScaleFactor(0.72)
                let rtTxt = (kw?.rating ?? 0) > 0 ? "Оценка \(String(format: "%.1f", kw?.rating ?? 0)) / 10 — " : ""
                Text("\(rtTxt)главный тайтл, к которому вы вернулись в 2026 году.")
                    .font(.system(size: subSize, weight: .medium))
                    .foregroundStyle(.white.opacity(0.84))
                    .fixedSize(horizontal: false, vertical: true)
            } right: {
                if let poster = kw?.poster, !poster.isEmpty, let u = vm.api.resolveImageUrl(poster, width: 500) {
                    Button { openWrappedTitle(kw) } label: {
                        AsyncImage(url: u) { phase in
                            if case .success(let img) = phase {
                                img.resizable().scaledToFill()
                            } else {
                                Color.white.opacity(0.08)
                            }
                        }
                        .frame(width: posterW, height: posterH)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color(hexString: "#FDE047").opacity(0.65), lineWidth: 1.5)
                        )
                        .shadow(color: Color(hexString: "#F5B73B").opacity(0.45), radius: 22, y: 8)
                    }
                    .buttonStyle(.plain)
                    .offset(x: isLandscape ? -22 : 0, y: isLandscape ? -10 : 0)
                }
            }

        case 5:
            let cTitle = critic?.title ?? "ТОНКИЙ ЭСТЕТ"
            let cDesc = critic?.desc ?? "Вы цените сильную режиссуру, атмосферу и сюжетную глубину."
            let cAvg = critic?.avg_rating ?? d?.avg_rating ?? 0
            let dist = critic?.dist ?? [:]
            let d10 = dist["10"] ?? 0
            let d9 = dist["9"] ?? 0
            let d8 = dist["8"] ?? 0
            let dLow = dist["low"] ?? 0
            let dTot = max(1, d10 + d9 + d8 + dLow)
            let rows: [(String, Int, Color, Color)] = [
                ("10 / 10 — Шедевры", d10, Color(hexString: "#FDE047"), Color(hexString: "#F59E0B")),
                ("9 / 10 — Восторг", d9, Color(hexString: "#34D399"), Color(hexString: "#0EA5E9")),
                ("8 / 10 — Отлично", d8, Color(hexString: "#60A5FA"), Color(hexString: "#818CF8")),
                ("7 и ниже — Честный вердикт", dLow, Color(hexString: "#A78BFA"), Color(hexString: "#F472B6")),
            ]

            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: false) {
                kickerBadge("Профиль кинокритика", icon: "star.fill", color: Color(hexString: "#D8B4FE"))
                Text(cTitle)
                    .font(.system(size: h1Size, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text(cAvg > 0 ? String(format: "%.1f / 10", cAvg) : "4K ЭСТЕТ")
                    .font(.system(size: isCompactH ? 26 : 36, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hexString: "#D8B4FE"))
                Text(cDesc)
                    .font(.system(size: isCompactH ? 12 : 13.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
                if (critic?.rated_count ?? 0) > 0 {
                    VStack(spacing: isCompactH ? 5 : 7) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, rw in
                            let pct = Int(round(Double(rw.1) / Double(dTot) * 100.0))
                            VStack(alignment: .leading, spacing: 2.5) {
                                HStack {
                                    Text(rw.0).font(.system(size: isCompactH ? 11 : 12, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                                    Spacer()
                                    Text("\(rw.1) (\(pct)%)").font(.system(size: isCompactH ? 10.5 : 11.5, weight: .bold)).foregroundStyle(.white.opacity(0.75))
                                }
                                GeometryReader { gBar in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.11))
                                        Capsule()
                                            .fill(LinearGradient(colors: [rw.2, rw.3], startPoint: .leading, endPoint: .trailing))
                                            .frame(width: animateBars ? gBar.size.width * CGFloat(max(rw.1 > 0 ? 8 : 0, pct)) / 100.0 : 0)
                                    }
                                }
                                .frame(height: 6)
                            }
                        }
                    }
                }
            } right: { EmptyView() }

        case 6:
            let decLbl = dec?.label ?? "2020-е"
            let decShare = dec?.share_pct ?? 31.2
            let tl = dec?.timeline ?? [
                WrappedDecadeBucket(decade: 1980, label: "80-е", count: 4),
                WrappedDecadeBucket(decade: 1990, label: "90-е", count: 12),
                WrappedDecadeBucket(decade: 2000, label: "2000-е", count: 24),
                WrappedDecadeBucket(decade: 2010, label: "2010-е", count: 38),
                WrappedDecadeBucket(decade: 2020, label: "2020-е", count: 46),
            ]
            let maxCnt = max(1, tl.map { $0.count ?? 0 }.max() ?? 1)
            let barMaxH: CGFloat = isCompactH ? 34 : 52

            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: false) {
                kickerBadge("Машина времени", icon: "clock.arrow.circlepath", color: Color(hexString: "#5ED4F3"))
                Text("Вы путешествовали по эпохам")
                    .font(.system(size: h1Size, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(decLbl)
                    .font(.system(size: heroSize, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hexString: "#5ED4F3"))
                Text("Ваше любимое десятилетие · с вами \(String(format: "%.1f", decShare))% зрителей PanderFlix.")
                    .font(.system(size: subSize, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
                HStack(spacing: 6) {
                    ForEach(tl) { b in
                        let cnt = b.count ?? 0
                        let isPeak = b.decade == (dec?.decade ?? 2020)
                        let frac = cnt > 0 ? max(0.18, CGFloat(cnt) / CGFloat(maxCnt)) : 0.08
                        VStack(spacing: 4) {
                            ZStack(alignment: .bottom) {
                                Capsule().fill(Color.white.opacity(0.09))
                                Capsule()
                                    .fill(LinearGradient(
                                        colors: isPeak ? [Color(hexString: "#ECFEFF"), Color(hexString: "#38BDF8")] : [Color(hexString: "#7DD3FC"), Color(hexString: "#0284C7")],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ))
                                    .frame(height: animateBars ? barMaxH * frac : 4)
                            }
                            .frame(width: 10, height: barMaxH)

                            Text(b.label ?? "\(b.decade)")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(.white)
                            Text("\(cnt)")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.72))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, isCompactH ? 6 : 9)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isPeak ? Color(hexString: "#5ED4F3").opacity(0.20) : Color.white.opacity(0.07))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isPeak ? Color(hexString: "#5ED4F3").opacity(0.68) : Color.white.opacity(0.14), lineWidth: 1)
                        )
                    }
                }
            } right: { EmptyView() }

        case 7:
            let cardCenterW: CGFloat = isCompactH ? 92 : (isLandscape ? 124 : 112)
            let cardSideW: CGFloat = isCompactH ? 76 : (isLandscape ? 104 : 92)

            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: !hof.isEmpty) {
                kickerBadge("Зал славы 2026", icon: "trophy.fill", color: Color(hexString: "#FDE047"))
                Text("Ваша золотая тройка этого года")
                    .font(.system(size: h1Size, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("Тайтлы с самыми высокими оценками, которые определили ваш киногод на PanderFlix.")
                    .font(.system(size: subSize, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
                HStack(spacing: 8) {
                    kpiTile(val: fmtNum(tc["movie"] ?? 0), label: "фильмов", color: Color(hexString: "#38BDF8"), compact: isCompactH)
                    kpiTile(val: fmtNum(tc["series"] ?? 0), label: "сериалов", color: Color(hexString: "#34D399"), compact: isCompactH)
                    kpiTile(val: fmtNum(tc["anime"] ?? 0), label: "аниме", color: Color(hexString: "#C084FC"), compact: isCompactH)
                }
            } right: {
                if !hof.isEmpty {
                    let ordered: [(rank: Int, item: WrappedTitleCard)] = {
                        if hof.count >= 3 { return [(2, hof[1]), (1, hof[0]), (3, hof[2])] }
                        return hof.enumerated().map { ($0.offset + 1, $0.element) }
                    }()
                    HStack(spacing: isCompactH ? 6 : 10) {
                        ForEach(ordered, id: \.rank) { entry in
                            let isCenter = entry.rank == 1
                            let w = isCenter ? cardCenterW : cardSideW
                            Button { openWrappedTitle(entry.item) } label: {
                                ZStack(alignment: .bottomLeading) {
                                    if let p = entry.item.poster, !p.isEmpty, let u = vm.api.resolveImageUrl(p, width: 420) {
                                        AsyncImage(url: u) { ph in
                                            if case .success(let im) = ph { im.resizable().scaledToFill() }
                                            else { Color.white.opacity(0.08) }
                                        }
                                    } else {
                                        Color.white.opacity(0.08)
                                    }
                                    LinearGradient(colors: [.clear, Color.black.opacity(0.92)], startPoint: .center, endPoint: .bottom)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("#\(entry.rank)")
                                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                                            .foregroundStyle(Color(hexString: "#FDE68A"))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.black.opacity(0.75), in: Capsule())
                                        Spacer()
                                        Text(entry.item.title ?? "")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.white)
                                            .lineLimit(2)
                                    }
                                    .padding(6)
                                }
                                .frame(width: w, height: w * 1.5)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(isCenter ? Color(hexString: "#FDE047").opacity(0.72) : Color.white.opacity(0.24), lineWidth: isCenter ? 1.5 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                            .rotationEffect(.degrees(entry.rank == 2 ? -5 : (entry.rank == 3 ? 5 : 0)))
                            .offset(y: isCenter ? -6 : 6)
                            .shadow(color: isCenter ? Color(hexString: "#F5B73B").opacity(0.36) : Color.black.opacity(0.6), radius: 14, y: 6)
                        }
                    }
                    .offset(x: isLandscape ? -16 : 0)
                }
            }

        case 8:
            let hi = top250?.highlight
            let t250Count = max(1, top250?.count ?? 7)
            let t250Pct = top250?.better_than_pct ?? 78.4
            let bPosterW: CGFloat = isCompactH ? 92 : 114
            let bPolaroidW: CGFloat = isCompactH ? 76 : 92

            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: true) {
                Text("Воспользовались официальной картой лучших миров")
                    .font(.system(size: isCompactH ? 19 : 23, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                if let t = hi?.title, !t.isEmpty {
                    Text(t.uppercased())
                        .font(.system(size: isCompactH ? 21 : 26, weight: .black, design: .rounded))
                        .foregroundStyle(Color(hexString: "#F5B73B"))
                        .lineLimit(2)
                        .minimumScaleFactor(0.72)
                }
                Text("Вы посмотрели \(fmtNum(t250Count)) \(plural(t250Count, "шедевр", "шедевра", "шедевров")) с рейтингом 8+. Это больше, чем у \(String(format: "%.1f", t250Pct))% зрителей.")
                    .font(.system(size: subSize, weight: .medium))
                    .foregroundStyle(.white.opacity(0.84))
                    .fixedSize(horizontal: false, vertical: true)
            } right: {
                ZStack {
                    HStack(spacing: isCompactH ? 16 : 22) {
                        ZStack(alignment: .top) {
                            Button { openWrappedTitle(hi) } label: {
                                Group {
                                    if let p = hi?.poster, !p.isEmpty, let u = vm.api.resolveImageUrl(p, width: 400) {
                                        AsyncImage(url: u) { ph in
                                            if case .success(let im) = ph { im.resizable().scaledToFill() }
                                            else { Color.white.opacity(0.08) }
                                        }
                                    } else {
                                        Color.white.opacity(0.10)
                                    }
                                }
                                .frame(width: bPosterW, height: bPosterW * 1.48)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.white.opacity(0.75), lineWidth: 1.8))
                                .rotationEffect(.degrees(-3))
                            }
                            .buttonStyle(.plain)

                            Circle()
                                .fill(RadialGradient(colors: [Color(hexString: "#FDA4AF"), Color(hexString: "#DC2626")], center: .topLeading, startRadius: 1, endRadius: 7))
                                .frame(width: 12, height: 12)
                                .shadow(color: .black.opacity(0.7), radius: 3, y: 2)
                                .background(
                                    GeometryReader { g in
                                        let f = g.frame(in: .named("pfBoardSpace"))
                                        Color.clear.preference(key: WrappedPinCenterKey.self, value: ["A": CGPoint(x: f.midX, y: f.midY)])
                                    }
                                )
                                .offset(y: 6)
                        }

                        ZStack(alignment: .top) {
                            VStack(spacing: 5) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color(hexString: "#0B0F1A"))
                                        .frame(width: bPolaroidW, height: bPolaroidW * 0.94)
                                    VStack(spacing: 1) {
                                        Text("PANDERFLIX")
                                            .font(.system(size: 7.5, weight: .bold))
                                            .foregroundStyle(.white.opacity(0.7))
                                        Text("ТОП")
                                            .font(.system(size: isCompactH ? 16 : 19, weight: .black, design: .rounded))
                                            .foregroundStyle(Color(hexString: "#FACC15"))
                                        Text("250")
                                            .font(.system(size: isCompactH ? 17 : 21, weight: .black, design: .rounded))
                                            .foregroundStyle(Color(hexString: "#FACC15"))
                                    }
                                }
                                Text("Карта лучших")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Color(hexString: "#1E293B"))
                            }
                            .padding(7)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .rotationEffect(.degrees(4))
                            .shadow(color: .black.opacity(0.65), radius: 12, y: 6)

                            Circle()
                                .fill(RadialGradient(colors: [Color(hexString: "#FDA4AF"), Color(hexString: "#DC2626")], center: .topLeading, startRadius: 1, endRadius: 7))
                                .frame(width: 12, height: 12)
                                .shadow(color: .black.opacity(0.7), radius: 3, y: 2)
                                .background(
                                    GeometryReader { g in
                                        let f = g.frame(in: .named("pfBoardSpace"))
                                        Color.clear.preference(key: WrappedPinCenterKey.self, value: ["B": CGPoint(x: f.midX, y: f.midY)])
                                    }
                                )
                                .offset(y: 6)
                        }
                    }

                    // Pixel-exact curved volumetric red string snapped to Pin A & Pin B
                    if let p1 = boardPins["A"], let p2 = boardPins["B"] {
                        let sag = max(28, abs(p2.x - p1.x) * 0.24)
                        let mid = CGPoint(x: (p1.x + p2.x) / 2, y: max(p1.y, p2.y) + sag)
                        Path { p in
                            p.move(to: CGPoint(x: p1.x, y: p1.y + 3))
                            p.addQuadCurve(to: CGPoint(x: p2.x, y: p2.y + 3), control: CGPoint(x: mid.x, y: mid.y + 4))
                        }
                        .stroke(Color.black.opacity(0.55), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                        .allowsHitTesting(false)

                        Path { p in
                            p.move(to: p1)
                            p.addQuadCurve(to: p2, control: mid)
                        }
                        .stroke(Color(hexString: "#DC2626"), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
                        .allowsHitTesting(false)

                        Path { p in
                            p.move(to: p1)
                            p.addQuadCurve(to: p2, control: mid)
                        }
                        .stroke(Color(hexString: "#FCA5A5").opacity(0.45), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
                        .allowsHitTesting(false)
                    }
                }
                .coordinateSpace(name: "pfBoardSpace")
                .onPreferenceChange(WrappedPinCenterKey.self) { val in
                    if !val.isEmpty { boardPins = val }
                }
                .offset(x: isLandscape ? -14 : 0)
            }

        case 9:
            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: false) {
                souvenirBlock(
                    kicker: "Сувенир #2 · Рекорд",
                    headline: "Награда за точность маршрута",
                    item: souvenirs[1],
                    h1Size: h1Size
                )
            } right: { EmptyView() }

        case 10:
            let skin = passSkins[passSkinIndex % passSkins.count]
            let code = explorer?.code ?? "DIV.09"
            let serial = explorer?.serial ?? "09"
            let division = explorer?.division ?? "СЕКТОР PANDERFLIX · 4K"

            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: true) {
                Text("Ваш пропуск исследователя")
                    .font(.system(size: h1Size, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("Стиль: \(skin.name) — переключите скин или поделитесь готовой PNG-карточкой.")
                    .font(.system(size: subSize, weight: .medium))
                    .foregroundStyle(.white.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    GlassPillButton(title: "Стиль", icon: "paintpalette.fill") {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            passSkinIndex = (passSkinIndex + 1) % passSkins.count
                        }
                    }
                    GlassPillButton(title: "PNG", icon: "square.and.arrow.up", primary: true) {
                        exportPngCard()
                    }
                }
            } right: {
                VStack(alignment: .leading, spacing: isCompactH ? 9 : 13) {
                    HStack {
                        Text(code)
                            .font(.system(size: 11.5, weight: .black, design: .monospaced))
                            .foregroundStyle(skin.accent)
                        Spacer()
                        Text(division)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(skin.accent.opacity(0.18), in: Capsule())
                    }

                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(skin.accent.opacity(0.20))
                                .frame(width: isCompactH ? 48 : 58, height: isCompactH ? 48 : 58)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(skin.accent, lineWidth: 1.5)
                                )
                            Text(String(uname.prefix(1)).uppercased())
                                .font(.system(size: isCompactH ? 20 : 24, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(uname.uppercased())
                                .font(.system(size: isCompactH ? 16 : 19, weight: .black, design: .rounded))
                                .italic()
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(d?.archetype ?? "Бегущий по вселенным")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.76))
                                .lineLimit(1)
                            HStack(spacing: 6) {
                                Text(topWorld)
                                    .font(.system(size: 9.5, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(skin.accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                Text("\(fmtNum(hrs)) ч")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(skin.accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            }
                            .foregroundStyle(.white)
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.16))

                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(serial)
                                .font(.system(size: isCompactH ? 24 : 30, weight: .black, design: .rounded))
                                .foregroundStyle(skin.accent)
                            Text("PanderFlix Explorer Pass · 2026")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.66))
                        }
                        Spacer()
                        Image(systemName: "qrcode")
                            .font(.system(size: isCompactH ? 28 : 34, weight: .medium))
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(5)
                            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                .padding(isCompactH ? 13 : 16)
                .frame(maxWidth: 360)
                .background(
                    LinearGradient(colors: skin.bg, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(skin.border, lineWidth: 1.5)
                )
                .shadow(color: skin.accent.opacity(0.28), radius: 20, y: 8)
            }

        case 11:
            let active = souvenirs[selectedSouvenir % souvenirs.count]
            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: false) {
                kickerBadge("Витрина трофеев · 6 из 6", icon: "cabinet.fill", color: Color(hexString: "#34D399"))
                Text("Шкаф древностей 2026")
                    .font(.system(size: h1Size, weight: .black, design: .rounded))
                    .foregroundStyle(.white)

                HStack(spacing: 11) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(active.accent.opacity(0.22))
                            .frame(width: 44, height: 44)
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(active.accent.opacity(0.60), lineWidth: 1))
                        Image(systemName: active.icon)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(active.accent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(active.title)
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(.white)
                        Text(active.desc)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.78))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(active.accent.opacity(0.45), lineWidth: 1))

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                    ForEach(Array(souvenirs.enumerated()), id: \.offset) { idx, item in
                        let isSel = idx == selectedSouvenir
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { selectedSouvenir = idx }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(item.accent)
                                Text(item.title)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, isCompactH ? 7 : 9)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(isSel ? item.accent.opacity(0.22) : Color.white.opacity(0.08))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .stroke(isSel ? item.accent.opacity(0.72) : Color.white.opacity(0.14), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            } right: { EmptyView() }

        default:
            let cardW: CGFloat = isCompactH ? 88 : 104
            adaptiveStage(isLandscape: isLandscape, isCompactH: isCompactH, hasRight: !next2027.isEmpty) {
                kickerBadge("С наступающим 2027", icon: "sparkles", color: Color(hexString: "#D8B4FE"))
                Text("Новый 2027 год в PanderVision 4K")
                    .font(.system(size: h1Size, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Сохраните свою карточку Киноитогов 2026 и возвращайтесь за новыми премьерами без рекламы.")
                    .font(.system(size: subSize, weight: .medium))
                    .foregroundStyle(.white.opacity(0.84))
                    .fixedSize(horizontal: false, vertical: true)
                GlassPillButton(title: "Поделиться карточкой", icon: "square.and.arrow.up", primary: true) {
                    exportPngCard()
                }
                .padding(.top, 2)
            } right: {
                if !next2027.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(next2027) { item in
                            Button { openWrappedTitle(item) } label: {
                                ZStack(alignment: .bottomLeading) {
                                    if let p = item.poster, !p.isEmpty, let u = vm.api.resolveImageUrl(p, width: 380) {
                                        AsyncImage(url: u) { ph in
                                            if case .success(let im) = ph { im.resizable().scaledToFill() }
                                            else { Color.white.opacity(0.08) }
                                        }
                                    } else {
                                        Color.white.opacity(0.08)
                                    }
                                    LinearGradient(colors: [.clear, Color.black.opacity(0.92)], startPoint: .center, endPoint: .bottom)
                                    VStack(alignment: .leading) {
                                        HStack {
                                            Spacer()
                                            Image(systemName: "play.fill")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(.white)
                                                .frame(width: 22, height: 22)
                                                .background(Color.black.opacity(0.55), in: Circle())
                                                .overlay(Circle().stroke(Color.white.opacity(0.30), lineWidth: 0.9))
                                        }
                                        Spacer()
                                        Text(item.title ?? "")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.white)
                                            .lineLimit(2)
                                    }
                                    .padding(6)
                                }
                                .frame(width: cardW, height: cardW * 1.5)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.26), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Reusable Glass Subviews

    @ViewBuilder
    private func souvenirBlock(kicker: String, headline: String, item: SouvenirItem, h1Size: CGFloat) -> some View {
        kickerBadge(kicker, icon: item.icon, color: item.accent)
        Text(headline)
            .font(.system(size: h1Size, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(item.accent.opacity(0.22))
                    .frame(width: 46, height: 46)
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(item.accent.opacity(0.60), lineWidth: 1))
                Image(systemName: item.icon)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(item.accent)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(hexString: "#FEF3C7"))
                Text(item.desc)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(item.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(item.accent.opacity(0.45), lineWidth: 1))
    }

    private func kickerBadge(_ title: String, icon: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 11)
        .padding(.vertical, 5)
        .background(color.opacity(0.14), in: Capsule())
        .overlay(Capsule().stroke(color.opacity(0.42), lineWidth: 1))
    }

    private func miniStatChip(_ text: String, icon: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(color)
            Text(text).font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
    }

    private func kpiTile(val: String, label: String, color: Color, compact: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(val)
                .font(.system(size: compact ? 16 : 19, weight: .black, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: compact ? 10 : 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.74))
                .lineLimit(1)
        }
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 8 : 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1))
    }

    // MARK: - Native 1080x1350 PNG Share Card Export (ImageRenderer iOS 16+)

    @MainActor
    private func exportPngCard() {
        let card = WrappedExportCardView(data: vm.wrappedData, fallbackUsername: vm.username)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 1.0
        if let uiImg = renderer.uiImage {
            shareImage = uiImg
            showShareSheet = true
        } else {
            vm.showToast("Не удалось сформировать PNG-карточку")
        }
    }

    private func fmtNum(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = " "
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    private func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let m100 = abs(n) % 100
        let m10 = m100 % 10
        if m100 >= 11 && m100 <= 19 { return many }
        if m10 == 1 { return one }
        if m10 >= 2 && m10 <= 4 { return few }
        return many
    }
}

// MARK: - 1080x1350 Renderable PNG Card

private struct WrappedExportCardView: View {
    let data: UserWrappedResponse?
    let fallbackUsername: String

    private func fmt(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = " "
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    var body: some View {
        let uname = (data?.username ?? (fallbackUsername.isEmpty ? "ИССЛЕДОВАТЕЛЬ" : fallbackUsername)).uppercased()
        let archetype = data?.archetype ?? "Исследователь 4K"
        let criticTitle = data?.critic?.title ?? "ТОНКИЙ ЭСТЕТ"
        let hrs = max(12, data?.est_hours ?? 148)
        let days = max(1, Int(round(Double(hrs) / 24.0)))
        let world = (data?.top_world?.label ?? "АНИМЕ").uppercased()
        let decade = data?.favorite_decade?.label ?? "2020-е"
        let avg = data?.critic?.avg_rating ?? data?.avg_rating ?? 0
        let t250 = max(1, data?.top250?.count ?? 7)
        let t250Pct = data?.top250?.better_than_pct ?? 78.4
        let total = max(1, data?.total_titles ?? 42)
        let tens = data?.critic?.tens_count ?? 0
        let fav = data?.kept_word?.title ?? data?.hall_of_fame?.first?.title ?? ""
        let divCode = (data?.explorer?.code ?? "DIV.09") + " · 4K"

        ZStack {
            LinearGradient(
                colors: [Color(hexString: "#05070F"), Color(hexString: "#10162C"), Color(hexString: "#060812")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(colors: [Color(hexString: "#F5B73B").opacity(0.30), .clear], center: .topTrailing, startRadius: 20, endRadius: 620)
            RadialGradient(colors: [Color(hexString: "#38BDF8").opacity(0.26), .clear], center: .bottomLeading, startRadius: 20, endRadius: 620)

            VStack(alignment: .leading, spacing: 26) {
                HStack {
                    Text("PANDERFLIX · КИНОИТОГИ 2026")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Color(hexString: "#F7D794"))
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                        .background(Color(hexString: "#F7D794").opacity(0.12), in: Capsule())
                        .overlay(Capsule().stroke(Color(hexString: "#F7D794").opacity(0.38), lineWidth: 1.5))
                    Spacer()
                    Text(divCode)
                        .font(.system(size: 20, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.20), lineWidth: 1.5))
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(uname)
                        .font(.system(size: 58, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    Text("\(archetype) · \(criticTitle)")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible(), spacing: 24)], spacing: 24) {
                    exportTile("ВРЕМЯ В КИНОМИРАХ", "\(fmt(hrs)) Ч", "\(fmt(days)) дн. непрерывного кино", Color(hexString: "#F7D794"))
                    exportTile("ГЛАВНАЯ ВСЕЛЕННАЯ", world, "Любимое направление 2026", Color(hexString: "#E8EE00"))
                    exportTile("ЛЮБИМАЯ ЭПОХА", decade, "Золотое десятилетие", Color(hexString: "#5ED4F3"))
                    exportTile("СРЕДНЯЯ ОЦЕНКА", avg > 0 ? String(format: "%.1f / 10", avg) : "4K ЭСТЕТ", criticTitle, Color(hexString: "#D8B4FE"))
                    exportTile("ШЕДЕВРЫ ТОП-250", fmt(t250), "Выше \(String(format: "%.1f", t250Pct))% зрителей", Color(hexString: "#F5B73B"))
                    exportTile("ТАЙТЛОВ В СПИСКЕ", fmt(total), tens > 0 ? "\(fmt(tens)) десяток за год" : "В вашей коллекции", Color(hexString: "#34D399"))
                }

                if !fav.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("ГЛАВНЫЙ ФАВОРИТ 2026 ГОДА")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Color(hexString: "#F7D794"))
                        Text(fav)
                            .font(.system(size: 32, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.72)
                    }
                    .padding(28)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        LinearGradient(colors: [Color(hexString: "#F7D794").opacity(0.14), Color(hexString: "#8B5CF6").opacity(0.12)], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 28, style: .continuous)
                    )
                    .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color(hexString: "#F7D794").opacity(0.32), lineWidth: 1.5))
                }

                Spacer(minLength: 10)

                Divider().overlay(Color.white.opacity(0.16))

                HStack {
                    Text("kino.gamepander.ru/wrapped")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                    Spacer()
                    Text("PanderVision 4K · 2026")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Color(hexString: "#F7D794").opacity(0.82))
                }
            }
            .padding(76)
        }
        .frame(width: 1080, height: 1350)
    }

    private func exportTile(_ label: String, _ val: String, _ sub: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Capsule().fill(color).frame(width: 44, height: 5)
            Text(label)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white.opacity(0.66))
                .lineLimit(1)
            Text(val)
                .font(.system(size: 42, weight: .black, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            Text(sub)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.white.opacity(0.78))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .padding(28)
        .frame(maxWidth: .infinity, minHeight: 214, alignment: .leading)
        .background(Color.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1.5))
    }
}

private struct WrappedPinCenterKey: PreferenceKey {
    static var defaultValue: [String: CGPoint] = [:]
    static func reduce(value: inout [String: CGPoint], nextValue: () -> [String: CGPoint]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct WrappedShareActivitySheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
