import SwiftUI

// MARK: - CineVerse v2.6.0: Home "Сейчас в эфире" Live TV Shelf

struct HomeLiveTvShelf: View {
    @EnvironmentObject var vm: MainViewModel
    let channels: [LiveTvChannel]
    let onOpenAll: () -> Void

    var body: some View {
        if !channels.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    HStack(spacing: 7) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [Color(hexString: "#EF4444").opacity(0.32), Color(hexString: "#F97316").opacity(0.22)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(Color(hexString: "#FB7185").opacity(0.45), lineWidth: 0.9)
                                )
                                .frame(width: 28, height: 28)
                            Image(systemName: "tv.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Color(hexString: "#FB7185"))
                        }
                        Text("Сейчас в эфире")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                        Circle()
                            .fill(Color(hexString: "#FF453A"))
                            .frame(width: 7, height: 7)
                    }
                    Spacer()
                    Button(action: onOpenAll) {
                        HStack(spacing: 3) {
                            Text("Все каналы")
                                .font(.system(size: 12.5, weight: .semibold))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10.5, weight: .bold))
                        }
                        .foregroundStyle(PfColors.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(channels) { ch in
                            Button {
                                vm.playLiveTvChannel(ch)
                            } label: {
                                HomeLiveTvCard(channel: ch, api: vm.api)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }
}

struct HomeLiveTvCard: View {
    let channel: LiveTvChannel
    let api: PanderFlixAPI

    private var liveProgress: Double {
        guard let p = channel.program_now else { return 0 }
        if let st = p.start_ts, let sp = p.stop_ts, st > 0, sp > st {
            let nowS = Int64(Date().timeIntervalSince1970)
            return min(1.0, max(0.03, Double(nowS - st) / Double(max(60, sp - st))))
        }
        return min(1.0, max(0.03, p.progress ?? 0.05))
    }

    private var remainMinutes: Int? {
        guard let p = channel.program_now else { return nil }
        if let sp = p.stop_ts, sp > 0 {
            let rem = Int((sp - Int64(Date().timeIntervalSince1970)) / 60)
            if rem > 0 { return rem }
        }
        if let r = p.remain_min, r > 0 { return r }
        return nil
    }

    private var initials: String {
        let letters = channel.name.filter { $0.isLetter || $0.isNumber }
        let pref = String(letters.prefix(2)).uppercased()
        return pref.isEmpty ? "TV" : pref
    }

    var body: some View {
        let cardW: CGFloat = 232
        let stageH: CGFloat = 130
        let pNow = channel.program_now
        let thumbUrl = (pNow?.thumb?.isEmpty == false) ? api.resolveImageUrl(pNow?.thumb, width: 460) : nil
        let logoUrl = (channel.logo?.isEmpty == false) ? api.resolveImageUrl(channel.logo, width: 140) : nil

        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .bottomLeading) {
                // 16:9 Backdrop / Channel fallback
                ZStack {
                    LinearGradient(
                        colors: [Color(hexString: "#1E293B"), Color(hexString: "#0F172A")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    if let lu = logoUrl {
                        AsyncImage(url: lu) { phase in
                            if case .success(let img) = phase {
                                img.resizable().scaledToFit()
                                    .frame(width: 74, height: 48)
                                    .opacity(0.32)
                            } else {
                                Color.clear
                            }
                        }
                    } else {
                        Text(initials)
                            .font(.system(size: 24, weight: .black))
                            .foregroundStyle(.white.opacity(0.18))
                    }

                    if let tu = thumbUrl {
                        AsyncImage(url: tu) { phase in
                            if case .success(let img) = phase {
                                img.resizable().scaledToFill()
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: cardW, height: stageH)
                        .clipped()
                    }
                }
                .frame(width: cardW, height: stageH)
                .clipped()

                // Scrim for badges & progress readability
                LinearGradient(
                    colors: [Color.black.opacity(0.38), Color.clear, Color.black.opacity(0.72)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: cardW, height: stageH)

                // Top badges: LIVE + "ещё X мин"
                VStack {
                    HStack(spacing: 6) {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 5, height: 5)
                            Text("LIVE")
                                .font(.system(size: 9.5, weight: .heavy))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color(hexString: "#EF4444").opacity(0.92), in: Capsule())

                        Spacer()

                        if let rem = remainMinutes {
                            Text("ещё \(rem) мин")
                                .font(.system(size: 10, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.black.opacity(0.68), in: Capsule())
                                .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 0.7))
                        }
                    }
                    .padding(8)
                    Spacer()
                }
                .frame(width: cardW, height: stageH)

                // Center Play orb
                Image(systemName: "play.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Color.black.opacity(0.55), in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
                    .frame(width: cardW, height: stageH)

                // Live orange progress bar
                if pNow != nil {
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.white.opacity(0.22))
                            .frame(width: cardW, height: 3.5)
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [Color(hexString: "#FDBA74"), Color(hexString: "#F97316")],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(8, cardW * CGFloat(liveProgress)), height: 3.5)
                    }
                }
            }
            .frame(width: cardW, height: stageH)
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )

            // Meta row: Circular Channel Logo + Channel Name + Program Title
            HStack(alignment: .center, spacing: 9) {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 34, height: 34)
                        .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 1))
                    if let lu = logoUrl {
                        AsyncImage(url: lu) { phase in
                            switch phase {
                            case .success(let img):
                                img.resizable().scaledToFit()
                                    .frame(width: 24, height: 24)
                            default:
                                Text(initials)
                                    .font(.system(size: 11, weight: .heavy))
                                    .foregroundStyle(Color(hexString: "#0F172A"))
                            }
                        }
                    } else {
                        Text(initials)
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(Color(hexString: "#0F172A"))
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(channel.name)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(PfColors.textSecondary)
                        .lineLimit(1)
                    Text((pNow?.title?.isEmpty == false) ? (pNow!.title!) : "Прямой эфир HLS")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if let grp = channel.group, !grp.isEmpty, grp != "Все" {
                        Text(grp)
                            .font(.system(size: 10.5))
                            .foregroundStyle(PfColors.accent.opacity(0.9))
                            .lineLimit(1)
                    }
                }
            }
            .frame(width: cardW, alignment: .leading)
        }
        .padding(8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 19, style: .continuous)
                .stroke(PfColors.glassBorder, lineWidth: 0.9)
        )
    }
}

// MARK: - Live TV 2.0: Featured "Сейчас в эфире · LIVE" Spotlight Card

private let pfSpotlightHmFormatter: DateFormatter = {
    let df = DateFormatter()
    df.locale = Locale(identifier: "ru_RU")
    df.dateFormat = "HH:mm"
    return df
}()

private func pfSpotlightLocalHm(_ ts: Int64?, fallback: String?) -> String {
    guard let ts = ts, ts > 0 else { return fallback ?? "" }
    return pfSpotlightHmFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
}

func pfSelectLiveTvSpotlight(from channels: [LiveTvChannel]) -> LiveTvChannel? {
    guard !channels.isEmpty else { return nil }
    var bestCh: LiveTvChannel? = nil
    var bestScore = Int.min
    for (idx, ch) in channels.enumerated() {
        var sc = 0
        if ch.is_favorite == true { sc += 150 }
        let pTitle = ch.program_now?.title ?? ""
        let pThumb = ch.program_now?.thumb ?? ""
        if !pTitle.isEmpty { sc += 55 }
        if !pThumb.isEmpty { sc += 75 }
        let hay = "\(pTitle) \(ch.program_now?.description ?? "") \(ch.group ?? "") \(ch.name)"
        if hay.range(of: "кино|фильм|боевик|комед|драм|трилл|фантаст|сериал|премьер", options: [.regularExpression, .caseInsensitive]) != nil {
            sc += 45
        }
        if ch.dvr == true { sc += 10 }
        let nm = ch.name.lowercased()
        if nm.contains("hd") || nm.contains("fhd") { sc += 12 }
        if nm.range(of: "\\+\\d", options: .regularExpression) != nil { sc -= 30 }
        // Tie-break slightly in favor of earlier channels
        let finalScore = sc * 1000 - idx
        if finalScore > bestScore {
            bestScore = finalScore
            bestCh = ch
        }
    }
    return bestCh
}

struct LiveTvSpotlightCard: View {
    let channel: LiveTvChannel
    let api: PanderFlixAPI
    let onPlay: () -> Void
    let onEpg: () -> Void

    @State private var pulseActive: Bool = false

    private var liveProgress: Double {
        guard let p = channel.program_now else { return 0 }
        if let st = p.start_ts, let sp = p.stop_ts, st > 0, sp > st {
            let nowS = Int64(Date().timeIntervalSince1970)
            return min(1.0, max(0.03, Double(nowS - st) / Double(max(60, sp - st))))
        }
        return min(1.0, max(0.03, p.progress ?? 0.05))
    }

    private var remainMinutes: Int? {
        guard let p = channel.program_now else { return nil }
        if let sp = p.stop_ts, sp > 0 {
            let rem = Int((sp - Int64(Date().timeIntervalSince1970)) / 60)
            if rem > 0 { return rem }
        }
        if let r = p.remain_min, r > 0 { return r }
        return nil
    }

    private var timeRangeLabel: String {
        guard let p = channel.program_now else { return "" }
        let st = pfSpotlightLocalHm(p.start_ts, fallback: p.start)
        let sp = pfSpotlightLocalHm(p.stop_ts, fallback: p.stop)
        if !st.isEmpty && !sp.isEmpty { return "\(st) – \(sp)" }
        return st
    }

    var body: some View {
        let pNow = channel.program_now
        let thumbUrl = (pNow?.thumb?.isEmpty == false) ? api.resolveImageUrl(pNow?.thumb, width: 1200) : nil
        let logoUrl = (channel.logo?.isEmpty == false) ? api.resolveImageUrl(channel.logo, width: 160) : nil

        LiquidGlassCard(cornerRadius: 22) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    // Live Program Cover / Channel Fallback
                    ZStack {
                        LinearGradient(
                            colors: [Color(hexString: "#1E293B"), Color(hexString: "#0F172A")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        if let lu = logoUrl {
                            AsyncImage(url: lu) { phase in
                                if case .success(let img) = phase {
                                    img.resizable().scaledToFit()
                                        .frame(width: 110, height: 68)
                                        .opacity(0.28)
                                }
                            }
                        }
                        if let tu = thumbUrl {
                            AsyncImage(url: tu) { phase in
                                if case .success(let img) = phase {
                                    img.resizable().scaledToFill()
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 196)
                            .clipped()
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 196)
                    .clipped()

                    // Deep Spotlight Scrim
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.42),
                            Color.black.opacity(0.14),
                            Color.black.opacity(0.76),
                            Color(hexString: "#070B14").opacity(0.96)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 196)

                    // Top Bar: Pulsing Red LIVE Badge + Remaining Time
                    VStack {
                        HStack(spacing: 8) {
                            HStack(spacing: 6) {
                                ZStack {
                                    Circle()
                                        .fill(Color(hexString: "#FF453A").opacity(pulseActive ? 0.15 : 0.65))
                                        .frame(width: 12, height: 12)
                                        .scaleEffect(pulseActive ? 1.45 : 0.85)
                                    Circle()
                                        .fill(Color.white)
                                        .frame(width: 6, height: 6)
                                }
                                Text("СЕЙЧАС В ЭФИРЕ · LIVE")
                                    .font(.system(size: 10, weight: .heavy))
                                    .kerning(0.5)
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(Color(hexString: "#EF4444").opacity(0.92), in: Capsule())
                            .shadow(color: Color(hexString: "#EF4444").opacity(0.5), radius: 8)

                            Spacer()

                            if let rem = remainMinutes {
                                Text("ещё \(rem) мин")
                                    .font(.system(size: 11, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Color.black.opacity(0.68), in: Capsule())
                                    .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 0.8))
                            }
                        }
                        .padding(12)
                        Spacer()
                    }
                    .frame(height: 196)

                    // Bottom Metadata inside Hero Cover
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            if let lu = logoUrl {
                                AsyncImage(url: lu) { phase in
                                    if case .success(let img) = phase {
                                        img.resizable().scaledToFit()
                                            .frame(width: 24, height: 24)
                                    }
                                }
                                .frame(width: 30, height: 30)
                                .background(Color.white, in: Circle())
                            }
                            Text(channel.name)
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                            if let grp = channel.group, !grp.isEmpty, grp != "Все" {
                                Text("· \(grp)")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(PfColors.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if !timeRangeLabel.isEmpty {
                                Text(timeRangeLabel)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(Color(hexString: "#BAE6FD"))
                            }
                        }

                        Text((pNow?.title?.isEmpty == false) ? pNow!.title! : "Прямой эфир HLS")
                            .font(.system(size: 17.5, weight: .heavy))
                            .foregroundStyle(.white)
                            .lineLimit(2)

                        if pNow != nil {
                            GeometryReader { barGeo in
                                let bw = max(1, barGeo.size.width)
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.white.opacity(0.22))
                                        .frame(height: 4)
                                    Capsule()
                                        .fill(
                                            LinearGradient(
                                                colors: [Color(hexString: "#FB923C"), Color(hexString: "#EF4444")],
                                                startPoint: .leading,
                                                endPoint: .trailing
                                            )
                                        )
                                        .frame(width: max(10, bw * CGFloat(liveProgress)), height: 4)
                                }
                            }
                            .frame(height: 4)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                }

                // Instant Play & EPG Action Bar
                HStack(spacing: 10) {
                    Button(action: onPlay) {
                        HStack(spacing: 7) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 13, weight: .bold))
                            Text("Смотреть эфир")
                                .font(.system(size: 13.5, weight: .heavy))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            LinearGradient(
                                colors: [Color(hexString: "#0EA5E9"), PfColors.accent],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: Capsule()
                        )
                        .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 1))
                        .shadow(color: PfColors.accent.opacity(0.42), radius: 10, x: 0, y: 3)
                    }
                    .buttonStyle(.plain)

                    GlassPillButton(title: "Программа", icon: "list.bullet.rectangle", action: onEpg)
                }
                .padding(12)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(hexString: "#EF4444").opacity(0.32), lineWidth: 1)
        )
        .onAppear {
            withAnimation(.easeInOut(duration: 1.15).repeatForever(autoreverses: true)) {
                pulseActive = true
            }
        }
    }
}

// MARK: - CineVerse v2.6.0: "Вселенные и студии" Colorful Vector Cards

private struct UniverseTileSpec: Identifiable {
    let id: String
    let tag: String
    let title: String
    let subtitle: String
    let tab: String
    let icon: String
    let secondaryIcon: String
    let colors: [Color]
    let accent: Color
}

struct HomeUniversesShelf: View {
    let onSelect: (_ tab: String, _ title: String, _ subtitle: String) -> Void

    private let tiles: [UniverseTileSpec] = [
        UniverseTileSpec(
            id: "marvel_dc", tag: "ВСЕЛЕННАЯ", title: "Marvel & DC", subtitle: "Блокбастеры и сериалы",
            tab: "theme_superheroes", icon: "shield.lefthalf.filled", secondaryIcon: "bolt.fill",
            colors: [Color(hexString: "#B91C1C"), Color(hexString: "#1D4ED8"), Color(hexString: "#0C1222")],
            accent: Color(hexString: "#F87171")
        ),
        UniverseTileSpec(
            id: "soyuz", tag: "СТУДИЯ", title: "Союзмультфильм", subtitle: "Золотая классика",
            tab: "theme_soyuzmultfilm", icon: "paintpalette.fill", secondaryIcon: "sparkles",
            colors: [Color(hexString: "#D97706"), Color(hexString: "#0284C7"), Color(hexString: "#0C1222")],
            accent: Color(hexString: "#FDE047")
        ),
        UniverseTileSpec(
            id: "disney", tag: "ВСЕЛЕННАЯ", title: "Disney & Pixar", subtitle: "160+ фильмов и шоу",
            tab: "cartoons_disney", icon: "wand.and.stars", secondaryIcon: "star.fill",
            colors: [Color(hexString: "#0284C7"), Color(hexString: "#6D28D9"), Color(hexString: "#0C1222")],
            accent: Color(hexString: "#BAE6FD")
        ),
        UniverseTileSpec(
            id: "anime_4k", tag: "СТУДИИ", title: "Аниме 4K", subtitle: "Ghibli, MAPPA, A-1",
            tab: "anime_top", icon: "sparkles.tv.fill", secondaryIcon: "play.circle.fill",
            colors: [Color(hexString: "#9333EA"), Color(hexString: "#DB2777"), Color(hexString: "#0C1222")],
            accent: Color(hexString: "#F472B6")
        ),
        UniverseTileSpec(
            id: "jetix_2x2", tag: "КУЛЬТ", title: "Jetix × 2×2", subtitle: "Хиты 2000-х",
            tab: "cartoons_jetix", icon: "bolt.fill", secondaryIcon: "tv.fill",
            colors: [Color(hexString: "#EA580C"), Color(hexString: "#7E22CE"), Color(hexString: "#0C1222")],
            accent: Color(hexString: "#FDBA74")
        ),
        UniverseTileSpec(
            id: "cyber", tag: "ПОДБОРКА", title: "Киберпанк", subtitle: "Опасное будущее",
            tab: "theme_future_danger", icon: "cpu.fill", secondaryIcon: "waveform.path.ecg",
            colors: [Color(hexString: "#0891B2"), Color(hexString: "#4F46E5"), Color(hexString: "#0C1222")],
            accent: Color(hexString: "#22D3EE")
        ),
        UniverseTileSpec(
            id: "kdrama", tag: "АЗИЯ", title: "K-Drama", subtitle: "Корейские хиты",
            tab: "theme_kdrama", icon: "heart.circle.fill", secondaryIcon: "globe.asia.australia.fill",
            colors: [Color(hexString: "#E11D48"), Color(hexString: "#7E22CE"), Color(hexString: "#0C1222")],
            accent: Color(hexString: "#FDA4AF")
        ),
        UniverseTileSpec(
            id: "top250", tag: "РЕЙТИНГ", title: "Топ-250", subtitle: "Главные шедевры",
            tab: "theme_top250", icon: "trophy.fill", secondaryIcon: "star.circle.fill",
            colors: [Color(hexString: "#CA8A04"), Color(hexString: "#9A3412"), Color(hexString: "#0C1222")],
            accent: Color(hexString: "#FEF08A")
        ),
        UniverseTileSpec(
            id: "smeshariki", tag: "ВСЕЛЕННАЯ", title: "Смешарики", subtitle: "Все серии и фильмы",
            tab: "theme_smeshariki", icon: "face.smiling.fill", secondaryIcon: "sun.max.fill",
            colors: [Color(hexString: "#DB2777"), Color(hexString: "#0284C7"), Color(hexString: "#0C1222")],
            accent: Color(hexString: "#67E8F9")
        ),
        UniverseTileSpec(
            id: "oscar", tag: "ПРЕМИЯ", title: "Оскар", subtitle: "Лауреаты кинопремии",
            tab: "theme_oscar", icon: "crown.fill", secondaryIcon: "film.fill",
            colors: [Color(hexString: "#D97706"), Color(hexString: "#BE123C"), Color(hexString: "#0C1222")],
            accent: Color(hexString: "#FCD34D")
        ),
        UniverseTileSpec(
            id: "games", tag: "ГЕЙМИНГ", title: "По играм", subtitle: "Аркейн, Фоллаут, TLOU",
            tab: "theme_games_cinema", icon: "gamecontroller.fill", secondaryIcon: "bolt.fill",
            colors: [Color(hexString: "#DC2626"), Color(hexString: "#7C3AED"), Color(hexString: "#0C1222")],
            accent: Color(hexString: "#FB7185")
        ),
        UniverseTileSpec(
            id: "space", tag: "КОСМОС", title: "Галактики", subtitle: "Дюна и Интерстеллар",
            tab: "theme_space_odyssey", icon: "sparkles", secondaryIcon: "moon.stars.fill",
            colors: [Color(hexString: "#0284C7"), Color(hexString: "#4338CA"), Color(hexString: "#0C1222")],
            accent: Color(hexString: "#7DD3FC")
        ),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "globe.americas.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(PfColors.accent)
                    .frame(width: 28, height: 28)
                    .background(PfColors.accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text("Вселенные и студии")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(tiles) { tile in
                        Button {
                            onSelect(tile.tab, tile.title, tile.subtitle)
                        } label: {
                            ZStack(alignment: .topLeading) {
                                LinearGradient(
                                    colors: tile.colors,
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )

                                // Decorative vector artwork (right-aligned, never colliding with text)
                                LinearGradient(
                                    colors: [Color.black.opacity(0.46), Color.black.opacity(0.18), Color.clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )

                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 4) {
                                            Image(systemName: tile.secondaryIcon)
                                                .font(.system(size: 8.5, weight: .bold))
                                            Text(tile.tag)
                                                .font(.system(size: 9.5, weight: .heavy))
                                                .kerning(0.6)
                                        }
                                        .foregroundStyle(.white.opacity(0.94))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3.5)
                                        .background(Color.black.opacity(0.32), in: Capsule())
                                        .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 0.7))

                                        Spacer(minLength: 4)

                                        Text(tile.title)
                                            .font(.system(size: 15.5, weight: .heavy))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Text(tile.subtitle)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(.white.opacity(0.84))
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    ZStack {
                                        Circle()
                                            .fill(tile.accent.opacity(0.20))
                                            .frame(width: 52, height: 52)
                                        Circle()
                                            .stroke(tile.accent.opacity(0.42), lineWidth: 1.5)
                                            .frame(width: 52, height: 52)
                                        Image(systemName: tile.icon)
                                            .font(.system(size: 24, weight: .semibold))
                                            .foregroundStyle(
                                                LinearGradient(
                                                    colors: [.white, tile.accent],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            )
                                    }
                                }
                                .padding(.horizontal, 13)
                                .padding(.vertical, 12)
                            }
                            .frame(width: 222, height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

// MARK: - CineVerse v2.6.0: "Популярные жанры" Colorful Vector Cards

private struct GenreTileSpec: Identifiable {
    let id: String
    let title: String
    let genre: String
    let icon: String
    let colors: [Color]
    let glow: Color
}

struct HomeGenresShelf: View {
    let onSelectGenre: (_ genre: String, _ title: String) -> Void

    private let genres: [GenreTileSpec] = [
        GenreTileSpec(
            id: "detective", title: "Детектив", genre: "Детектив", icon: "magnifyingglass.circle.fill",
            colors: [Color(hexString: "#1E1B4B"), Color(hexString: "#0F766E"), Color(hexString: "#0F172A")],
            glow: Color(hexString: "#2DD4BF")
        ),
        GenreTileSpec(
            id: "comedy", title: "Комедия", genre: "Комедия", icon: "theatermasks.fill",
            colors: [Color(hexString: "#C2410C"), Color(hexString: "#D97706"), Color(hexString: "#431407")],
            glow: Color(hexString: "#FDE047")
        ),
        GenreTileSpec(
            id: "thriller", title: "Триллер", genre: "Триллер", icon: "eye.fill",
            colors: [Color(hexString: "#7F1D1D"), Color(hexString: "#9D174D"), Color(hexString: "#2B0C18")],
            glow: Color(hexString: "#F472B6")
        ),
        GenreTileSpec(
            id: "romance", title: "Романтика", genre: "Романтика", icon: "heart.fill",
            colors: [Color(hexString: "#9D174D"), Color(hexString: "#6D28D9"), Color(hexString: "#2E1065")],
            glow: Color(hexString: "#FB7185")
        ),
        GenreTileSpec(
            id: "scifi", title: "Фантастика", genre: "Фантастика", icon: "sparkles",
            colors: [Color(hexString: "#1D4ED8"), Color(hexString: "#0E7490"), Color(hexString: "#0F172A")],
            glow: Color(hexString: "#38BDF8")
        ),
        GenreTileSpec(
            id: "action", title: "Боевик", genre: "Боевик", icon: "flame.fill",
            colors: [Color(hexString: "#B91C1C"), Color(hexString: "#EA580C"), Color(hexString: "#3B0D11")],
            glow: Color(hexString: "#FBBF24")
        ),
        GenreTileSpec(
            id: "horror", title: "Ужасы", genre: "Ужасы", icon: "moon.stars.fill",
            colors: [Color(hexString: "#2E1065"), Color(hexString: "#881337"), Color(hexString: "#0F0A1A")],
            glow: Color(hexString: "#FB7185")
        ),
        GenreTileSpec(
            id: "fantasy", title: "Фэнтези", genre: "Фэнтези", icon: "wand.and.rays",
            colors: [Color(hexString: "#3730A3"), Color(hexString: "#86198F"), Color(hexString: "#1E1B4B")],
            glow: Color(hexString: "#C084FC")
        ),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "paintpalette.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color(hexString: "#F472B6"))
                    .frame(width: 28, height: 28)
                    .background(Color(hexString: "#F472B6").opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text("Популярные жанры")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 11) {
                    ForEach(genres) { g in
                        Button {
                            onSelectGenre(g.genre, g.title)
                        } label: {
                            ZStack(alignment: .bottomLeading) {
                                LinearGradient(
                                    colors: g.colors,
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )

                                // Crisp centered vector emblem
                                ZStack {
                                    Circle()
                                        .fill(g.glow.opacity(0.20))
                                        .frame(width: 68, height: 68)
                                    Image(systemName: g.icon)
                                        .font(.system(size: 34, weight: .semibold))
                                        .foregroundStyle(
                                            LinearGradient(
                                                colors: [.white, g.glow],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                                .padding(.top, 12)
                                .padding(.trailing, 12)

                                LinearGradient(
                                    colors: [.clear, Color.black.opacity(0.55)],
                                    startPoint: .center,
                                    endPoint: .bottom
                                )

                                Text(g.title)
                                    .font(.system(size: 15, weight: .heavy))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.bottom, 11)
                            }
                            .frame(width: 132, height: 118)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(Color.white.opacity(0.20), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

// MARK: - CineVerse v2.6.0: Home "Киноподбор" Interactive Entry Banner

struct HomeKinopodborBanner: View {
    let onStartQuiz: () -> Void
    let onOpenCurated: () -> Void
    var onOpenBattle: (() -> Void)? = nil

    var body: some View {
        ZStack(alignment: .leading) {
            LinearGradient(
                colors: [
                    Color(hexString: "#1E1B4B"),
                    Color(hexString: "#312E81").opacity(0.92),
                    Color(hexString: "#0F172A")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(Color(hexString: "#38BDF8").opacity(0.18))
                .frame(width: 140, height: 140)
                .offset(x: 240, y: -36)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hexString: "#38BDF8"), Color(hexString: "#A855F7")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 40, height: 40)
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("КИНОПОДБОР · 3 ШАГА")
                            .font(.system(size: 10, weight: .heavy))
                            .kerning(0.7)
                            .foregroundStyle(Color(hexString: "#7DD3FC"))
                        Text("Не знаете, что посмотреть?")
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                }

                Text("Ответьте на 3 вопроса — подберём Топ-6 идеальных тайтлов с процентом совпадения.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white.opacity(0.80))
                    .fixedSize(horizontal: false, vertical: true)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        GlassPillButton(title: "Пройти Киноподбор", icon: "sparkles", primary: true, action: onStartQuiz)
                        if let onOpenBattle {
                            GlassPillButton(title: "Кино-Турнир", icon: "trophy.fill", activeTint: Color(hexString: "#F59E0B"), action: onOpenBattle)
                        }
                        GlassPillButton(title: "Все подборки", icon: "square.grid.2x2.fill", action: onOpenCurated)
                    }
                }
            }
            .padding(14)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.22), lineWidth: 1)
        )
        .padding(.horizontal, 16)
    }
}

// MARK: - CineVerse v2.6.0: Curated Collections & 7 Category Filter Pills

private struct CuratedCategoryTab: Identifiable {
    let id: String
    let icon: String
    let label: String
}

struct CuratedCollectionsView: View {
    @EnvironmentObject var vm: MainViewModel

    private let categories: [CuratedCategoryTab] = [
        CuratedCategoryTab(id: "all", icon: "square.grid.2x2.fill", label: "Все"),
        CuratedCategoryTab(id: "top", icon: "trophy.fill", label: "Топ и кино"),
        CuratedCategoryTab(id: "kids", icon: "paintpalette.fill", label: "Детям и мультики"),
        CuratedCategoryTab(id: "series", icon: "tv.fill", label: "Сериалы и дорамы"),
        CuratedCategoryTab(id: "genre", icon: "bolt.fill", label: "Жанры"),
        CuratedCategoryTab(id: "mood", icon: "sparkles", label: "Настроение"),
        CuratedCategoryTab(id: "anime_hol", icon: "snowflake", label: "Аниме и праздники"),
    ]

    private func sfIcon(for col: CuratedCollection) -> String {
        switch col.id {
        case "theme_winter_cozy": return "snowflake"
        case "theme_cyberpunk_noir": return "cpu.fill"
        case "theme_cozy_ghibli": return "leaf.fill"
        case "theme_one_room": return "door.left.hand.closed"
        case "theme_dark_academia": return "book.closed.fill"
        case "theme_road_movie": return "car.fill"
        default: break
        }
        switch (col.icon ?? "").lowercased() {
        case "trophy": return "trophy.fill"
        case "palette": return "paintpalette.fill"
        case "sparkles": return "sparkles"
        case "heart_fill": return "heart.fill"
        case "bolt": return "bolt.fill"
        case "planet": return "globe.americas.fill"
        case "shield": return "shield.fill"
        case "tv": return "tv.fill"
        case "clock": return "clock.fill"
        case "flame": return "flame.fill"
        case "laugh": return "face.smiling.fill"
        case "wand": return "wand.and.stars"
        case "film": return "film.fill"
        case "crown": return "crown.fill"
        case "star": return "star.fill"
        case "eye": return "eye.fill"
        case "moon_stars": return "moon.stars.fill"
        case "globe": return "globe"
        case "snowflake": return "snowflake"
        case "cpu", "cyber", "cyberpunk", "chip": return "cpu.fill"
        case "leaf", "nature", "ghibli", "cozy": return "leaf.fill"
        case "door", "room", "lock", "chamber": return "door.left.hand.closed"
        case "book", "books", "academia", "graduation": return "book.closed.fill"
        case "car", "road", "compass", "map": return "car.fill"
        case "cup", "coffee", "mug": return "cup.and.saucer.fill"
        case "game", "gamepad": return "gamecontroller.fill"
        default:
            if col.id.hasPrefix("cartoons_") { return "paintpalette.fill" }
            if col.id.hasPrefix("holiday_") { return "snowflake" }
            if col.id.contains("series") { return "tv.fill" }
            return "sparkles"
        }
    }

    private func accentColor(for col: CuratedCollection) -> Color {
        switch col.resolvedCategory {
        case "top": return Color(hexString: "#FBBF24")
        case "kids": return Color(hexString: "#38BDF8")
        case "series": return Color(hexString: "#F472B6")
        case "genre": return Color(hexString: "#FB923C")
        case "mood": return Color(hexString: "#C084FC")
        case "anime_hol": return Color(hexString: "#67E8F9")
        default: return PfColors.accent
        }
    }

    var body: some View {
        let allCols = vm.curatedCollections
        let curCat = vm.curatedSelectedCat
        let counts: [String: Int] = allCols.reduce(into: ["all": allCols.count]) { acc, col in
            acc[col.resolvedCategory, default: 0] += 1
        }
        let filtered = curCat == "all" ? allCols : allCols.filter { $0.resolvedCategory == curCat }

        VStack(alignment: .leading, spacing: 14) {
            // Liquid Glass Header Card
            LiquidGlassCard(cornerRadius: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Color(hexString: "#FBBF24"))
                            .frame(width: 36, height: 36)
                            .background(Color(hexString: "#FBBF24").opacity(0.18), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Подборки и коллекции")
                                .font(.system(size: 18, weight: .heavy))
                                .foregroundStyle(.white)
                            if !allCols.isEmpty {
                                Text(curCat == "all" ? "\(allCols.count) тематических коллекций" : "Показано \(filtered.count) из \(allCols.count)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                        }
                        Spacer()
                        Button {
                            Task { await vm.loadCuratedCollections(force: true) }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(PfColors.accent)
                                .frame(width: 32, height: 32)
                                .background(Color.white.opacity(0.08), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }

                    // 7 Category Filter Pills
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(categories) { cat in
                                let cnt = counts[cat.id] ?? 0
                                let active = (curCat == cat.id)
                                Button {
                                    vm.curatedSelectedCat = cat.id
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: cat.icon)
                                            .font(.system(size: 11, weight: .semibold))
                                        Text(cat.label)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .lineLimit(1)
                                        if !allCols.isEmpty {
                                            Text("\(cnt)")
                                                .font(.system(size: 10.5, weight: .bold))
                                                .padding(.horizontal, 5.5)
                                                .padding(.vertical, 1.5)
                                                .background(
                                                    active ? Color.white.opacity(0.24) : Color.white.opacity(0.10),
                                                    in: Capsule()
                                                )
                                        }
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Capsule().fill(active ? PfColors.accent : Color.white.opacity(0.09)))
                                    .overlay(Capsule().stroke(active ? Color.white.opacity(0.50) : PfColors.glassBorder, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(14)
            }
            .padding(.horizontal, 16)

            if vm.curatedLoading && allCols.isEmpty {
                VStack(spacing: 10) {
                    ProgressView().tint(PfColors.accent)
                    Text("Собираем тематические подборки…")
                        .font(.system(size: 13))
                        .foregroundStyle(PfColors.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 48)
            } else if let err = vm.curatedError, allCols.isEmpty {
                VStack(spacing: 10) {
                    Text("Не удалось загрузить подборки: \(err)")
                        .font(.system(size: 13.5))
                        .foregroundStyle(PfColors.textSecondary)
                        .multilineTextAlignment(.center)
                    GlassPillButton(title: "Повторить", icon: "arrow.clockwise", primary: true) {
                        Task { await vm.loadCuratedCollections(force: true) }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .padding(.horizontal, 24)
            } else if filtered.isEmpty {
                Text("В этой категории пока нет подборок")
                    .font(.system(size: 14))
                    .foregroundStyle(PfColors.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
            } else {
                ForEach(filtered) { col in
                    let items = col.items ?? []
                    if !items.isEmpty {
                        VStack(alignment: .leading, spacing: 9) {
                            HStack(alignment: .center, spacing: 8) {
                                let tint = accentColor(for: col)
                                Image(systemName: sfIcon(for: col))
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(tint)
                                    .frame(width: 28, height: 28)
                                    .background(tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(col.title)
                                        .font(.system(size: 16.5, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    if let sub = col.subtitle, !sub.isEmpty {
                                        Text(sub)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(PfColors.textSecondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer()

                                if col.supportsDeepCatalog {
                                    Button {
                                        vm.openCollectionTab(
                                            tab: col.id,
                                            title: col.title,
                                            subtitle: col.subtitle ?? "",
                                            returnTo: "curated"
                                        )
                                    } label: {
                                        HStack(spacing: 3) {
                                            Text("Все")
                                                .font(.system(size: 12, weight: .bold))
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 10, weight: .bold))
                                        }
                                        .foregroundStyle(PfColors.accent)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color.white.opacity(0.08), in: Capsule())
                                        .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 0.8))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(alignment: .top, spacing: 12) {
                                    ForEach(items, id: \.stableUid) { item in
                                        Button {
                                            vm.openDetail(item)
                                        } label: {
                                            PosterCardView(item: item, api: vm.api, width: 122, listBadge: vm.badgeFor(item))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - CineVerse v2.6.0: Reusable Liquid Glass Season Tabs (1 -> N)

struct SeasonTabsBar: View {
    let seasons: [Int]
    let selectedSeason: Int
    let countForSeason: (Int) -> Int
    let isSeasonCompleted: (Int) -> Bool
    let onSelect: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(PfColors.accent)
                Text("Сезоны")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                Text("\(seasons.count)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PfColors.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(PfColors.accent.opacity(0.18), in: Capsule())
                Spacer()
                Text("В \(selectedSeason)-м сезоне: \(countForSeason(selectedSeason)) сер.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(PfColors.textSecondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(seasons, id: \.self) { sn in
                        let active = (sn == selectedSeason)
                        let done = isSeasonCompleted(sn)
                        Button {
                            onSelect(sn)
                        } label: {
                            HStack(spacing: 5) {
                                if done {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(active ? .white : .green)
                                }
                                Text("Сезон \(sn)")
                                    .font(.system(size: 13, weight: .bold))
                                Text("\(countForSeason(sn))")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 5.5)
                                    .padding(.vertical, 1.5)
                                    .background(active ? Color.white.opacity(0.24) : Color.white.opacity(0.10), in: Capsule())
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                Capsule().fill(active ? PfColors.accent : Color.white.opacity(0.09))
                            )
                            .overlay(
                                Capsule().stroke(
                                    active ? Color.white.opacity(0.55) : (done ? Color.green.opacity(0.45) : PfColors.glassBorder),
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

// MARK: - CineVerse v2.6.0: Interactive 3-Step "Киноподбор" Smart Concierge Quiz Sheet

private struct QuizOption: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let colors: [Color]
}

struct KinopodborConciergeSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var step: Int = 1 // 1..3 = quiz steps, 4 = Top-6 results
    @State private var selectedCompany: String = "solo"
    @State private var selectedFormat: String = "movie"
    @State private var selectedMood: String = "cozy"

    private let companyOptions: [QuizOption] = [
        QuizOption(id: "solo", title: "Один / одна", subtitle: "Глубокое погружение и личный выбор", icon: "person.fill", colors: [Color(hexString: "#1D4ED8"), Color(hexString: "#4338CA")]),
        QuizOption(id: "date", title: "Вдвоём", subtitle: "Романтика, эмоции и уютный вечер", icon: "heart.fill", colors: [Color(hexString: "#BE185D"), Color(hexString: "#7E22CE")]),
        QuizOption(id: "friends", title: "С друзьями", subtitle: "Драйв, юмор и яркие впечатления", icon: "person.3.fill", colors: [Color(hexString: "#EA580C"), Color(hexString: "#B91C1C")]),
        QuizOption(id: "family", title: "С семьёй", subtitle: "Добрые истории без лишней жести", icon: "figure.2.and.child.holdinghands", colors: [Color(hexString: "#0284C7"), Color(hexString: "#0D9488")]),
    ]

    private let formatOptions: [QuizOption] = [
        QuizOption(id: "movie", title: "Фильм на вечер", subtitle: "Полнометражное кино на 1.5–2.5 ч", icon: "film.fill", colors: [Color(hexString: "#2563EB"), Color(hexString: "#1E3A8A")]),
        QuizOption(id: "series", title: "Сериал / Дорама", subtitle: "Захватывающий сюжет на несколько вечеров", icon: "tv.fill", colors: [Color(hexString: "#9333EA"), Color(hexString: "#6D28D9")]),
        QuizOption(id: "anime", title: "Аниме", subtitle: "Японская анимация в 4K и дубляже", icon: "sparkles.tv.fill", colors: [Color(hexString: "#DB2777"), Color(hexString: "#7E22CE")]),
        QuizOption(id: "cartoon", title: "Мультфильм", subtitle: "Disney, Pixar, Союзмультфильм и хиты", icon: "paintpalette.fill", colors: [Color(hexString: "#D97706"), Color(hexString: "#0284C7")]),
        QuizOption(id: "any", title: "Неважно — удивите!", subtitle: "Микс лучшего кино, сериалов и аниме", icon: "dice.fill", colors: [Color(hexString: "#0F766E"), Color(hexString: "#1D4ED8")]),
    ]

    private let moodOptions: [QuizOption] = [
        QuizOption(id: "cozy", title: "Уютно и тепло", subtitle: "Комфортное кино для отдыха", icon: "cup.and.saucer.fill", colors: [Color(hexString: "#B45309"), Color(hexString: "#9A3412")]),
        QuizOption(id: "adrenaline", title: "Драйв и экшен", subtitle: "Погони, битвы и высокий темп", icon: "bolt.fill", colors: [Color(hexString: "#DC2626"), Color(hexString: "#EA580C")]),
        QuizOption(id: "mindbend", title: "Загадка и твисты", subtitle: "Детектив, интрига и сюжетные повороты", icon: "eye.fill", colors: [Color(hexString: "#4F46E5"), Color(hexString: "#0F766E")]),
        QuizOption(id: "scifi", title: "Космос и фантастика", subtitle: "Будущее, киберпанк и другие миры", icon: "globe.americas.fill", colors: [Color(hexString: "#0284C7"), Color(hexString: "#4338CA")]),
        QuizOption(id: "laugh", title: "Посмеяться", subtitle: "Остроумные комедии и лёгкое настроение", icon: "face.smiling.fill", colors: [Color(hexString: "#CA8A04"), Color(hexString: "#EA580C")]),
        QuizOption(id: "thrill", title: "Пощекотать нервы", subtitle: "Напряжённые триллеры и мистика", icon: "moon.stars.fill", colors: [Color(hexString: "#6D28D9"), Color(hexString: "#881337")]),
    ]

    var body: some View {
        NavigationStack {
            LiquidGlassBackdrop {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Step Progress Bar
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(step <= 3 ? "Шаг \(step) из 3" : "Топ-6 рекомендаций")
                                    .font(.system(size: 12.5, weight: .heavy))
                                    .foregroundStyle(PfColors.accent)
                                Spacer()
                                if step > 1 {
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            if step == 4 { step = 3 } else { step -= 1 }
                                        }
                                    } label: {
                                        Label("Назад", systemImage: "chevron.left")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(.white.opacity(0.85))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            HStack(spacing: 6) {
                                ForEach(1...3, id: \.self) { idx in
                                    Capsule()
                                        .fill(idx <= min(step, 3) ? PfColors.accent : Color.white.opacity(0.14))
                                        .frame(height: 5)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)

                        if step == 1 {
                            stepHeader(title: "С кем смотрите?", subtitle: "Учтём атмосферу и возрастные ограничения")
                            optionGrid(options: companyOptions, selectedId: selectedCompany) { id in
                                selectedCompany = id
                                withAnimation(.easeInOut(duration: 0.2)) { step = 2 }
                            }
                        } else if step == 2 {
                            stepHeader(title: "Какой формат?", subtitle: "Фильм на один вечер, сериал, аниме или мультфильм")
                            optionGrid(options: formatOptions, selectedId: selectedFormat) { id in
                                selectedFormat = id
                                withAnimation(.easeInOut(duration: 0.2)) { step = 3 }
                            }
                        } else if step == 3 {
                            stepHeader(title: "Какое настроение?", subtitle: "Подберём 6 лучших вариантов с процентом совпадения")
                            optionGrid(options: moodOptions, selectedId: selectedMood) { id in
                                selectedMood = id
                                withAnimation(.easeInOut(duration: 0.2)) { step = 4 }
                                Task {
                                    await vm.runKinopodborConcierge(
                                        company: selectedCompany,
                                        format: selectedFormat,
                                        mood: selectedMood,
                                        reroll: false
                                    )
                                }
                            }
                        } else {
                            resultsSection
                        }
                    }
                    .padding(.bottom, 32)
                }
            }
            .navigationTitle("Киноподбор")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func stepHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 24, weight: .heavy))
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.system(size: 13.5))
                .foregroundStyle(PfColors.textSecondary)
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func optionGrid(options: [QuizOption], selectedId: String, onPick: @escaping (String) -> Void) -> some View {
        let cols = [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12),
        ]
        LazyVGrid(columns: cols, spacing: 12) {
            ForEach(options) { opt in
                let isSel = (opt.id == selectedId)
                Button {
                    onPick(opt.id)
                } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: opt.icon)
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white.opacity(0.70))
                        }

                        Spacer(minLength: 4)

                        Text(opt.title)
                            .font(.system(size: 15.5, weight: .heavy))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.leading)
                        Text(opt.subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.80))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
                    .background(
                        LinearGradient(colors: opt.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(isSel ? Color.white.opacity(0.75) : Color.white.opacity(0.22), lineWidth: isSel ? 1.8 : 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var resultsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                GlassPillButton(title: "Ещё 6 вариантов", icon: "arrow.triangle.2.circlepath", primary: true) {
                    Task {
                        await vm.runKinopodborConcierge(
                            company: selectedCompany,
                            format: selectedFormat,
                            mood: selectedMood,
                            reroll: true
                        )
                    }
                }
                GlassPillButton(title: "Пройти заново", icon: "slider.horizontal.3") {
                    withAnimation(.easeInOut(duration: 0.2)) { step = 1 }
                }
            }
            .padding(.horizontal, 16)

            if vm.conciergeLoading {
                VStack(spacing: 12) {
                    ProgressView().tint(PfColors.accent)
                    Text("Подбираем Топ-6 под ваш запрос…")
                        .font(.system(size: 13.5))
                        .foregroundStyle(PfColors.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 52)
            } else if vm.conciergePicks.isEmpty {
                VStack(spacing: 12) {
                    Text("Не удалось собрать подборку — попробуйте другой формат")
                        .font(.system(size: 14))
                        .foregroundStyle(PfColors.textSecondary)
                        .multilineTextAlignment(.center)
                    GlassPillButton(title: "Попробовать снова", icon: "arrow.clockwise", primary: true) {
                        Task {
                            await vm.runKinopodborConcierge(
                                company: selectedCompany,
                                format: selectedFormat,
                                mood: selectedMood,
                                reroll: false
                            )
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 44)
                .padding(.horizontal, 20)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(Array(vm.conciergePicks.enumerated()), id: \.element.id) { idx, pick in
                        LiquidGlassCard(cornerRadius: 18) {
                            HStack(alignment: .top, spacing: 12) {
                                Button {
                                    dismiss()
                                    vm.openDetail(pick.item)
                                } label: {
                                    FallbackAsyncImage(
                                        primaryUrl: vm.api.resolveImageUrl(pick.item.nonEmptyPoster, item: pick.item, width: 320),
                                        fallbackUrl: vm.api.resolveImageUrl(pick.item.nonEmptyBackdrop, item: pick.item, width: 320)
                                    )
                                    .frame(width: 82, height: 122)
                                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .stroke(Color.white.opacity(0.20), lineWidth: 0.9)
                                    )
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 6) {
                                        Text("#\(idx + 1)")
                                            .font(.system(size: 11, weight: .black))
                                            .foregroundStyle(PfColors.textSecondary)
                                        Text("\(pick.matchPercent)% совпадение")
                                            .font(.system(size: 11, weight: .heavy))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(
                                                LinearGradient(
                                                    colors: [Color(hexString: "#10B981"), Color(hexString: "#0284C7")],
                                                    startPoint: .leading,
                                                    endPoint: .trailing
                                                ),
                                                in: Capsule()
                                            )
                                        Spacer()
                                        if pick.item.numericRating > 0 {
                                            HStack(spacing: 2) {
                                                Image(systemName: "star.fill")
                                                    .font(.system(size: 9.5))
                                                    .foregroundStyle(.yellow)
                                                Text(pick.item.ratingText)
                                                    .font(.system(size: 11.5, weight: .bold))
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                    }

                                    Text(pick.item.displayTitle)
                                        .font(.system(size: 15.5, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(2)

                                    Text(pick.reason)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(PfColors.accent)
                                        .lineLimit(1)

                                    let meta = [pick.item.yearText, pick.item.typeDisplay]
                                        .filter { !$0.isEmpty }
                                        .joined(separator: " · ")
                                    if !meta.isEmpty {
                                        Text(meta)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(PfColors.textSecondary)
                                    }

                                    HStack(spacing: 8) {
                                        GlassPillButton(title: "Смотреть", icon: "play.fill", primary: true) {
                                            dismiss()
                                            vm.openDetail(pick.item)
                                            vm.quickPlaySmart(pick.item)
                                        }
                                        GlassPillButton(title: "Подробнее", icon: "info.circle") {
                                            dismiss()
                                            vm.openDetail(pick.item)
                                        }
                                    }
                                    .padding(.top, 2)
                                }
                            }
                            .padding(11)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}
