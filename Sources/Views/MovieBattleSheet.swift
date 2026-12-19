import SwiftUI
import UIKit

private struct BattleSourceSpec: Identifiable, Hashable {
    let id: String
    let label: String
    let icon: String
}

/// Native SwiftUI Liquid Glass «Кино-Турнир на вечер» (8 -> 4 -> 2 -> Champion).
struct MovieBattleSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var selectedSourceId: String = "all"
    @State private var roundItems: [CatalogItem] = []
    @State private var nextRoundWinners: [CatalogItem] = []
    @State private var pairIndex: Int = 0
    @State private var champion: CatalogItem? = nil
    @State private var isLoading: Bool = true
    @State private var errorMessage: String? = nil
    @State private var selectedSide: Int? = nil
    @State private var isAdvancing: Bool = false
    @State private var matchKey: Int = 0
    @State private var totalMatches: Int = 7
    @State private var completedMatches: Int = 0
    @State private var loadGeneration: Int = 0

    private let sources: [BattleSourceSpec] = [
        BattleSourceSpec(id: "all", label: "Весь каталог", icon: "sparkles"),
        BattleSourceSpec(id: "theme_winter_cozy", label: "Зимний уют", icon: "snowflake"),
        BattleSourceSpec(id: "movies", label: "Фильмы", icon: "film.fill"),
        BattleSourceSpec(id: "series", label: "Сериалы", icon: "tv.fill"),
        BattleSourceSpec(id: "anime_top", label: "Аниме", icon: "sparkles.tv.fill"),
        BattleSourceSpec(id: "theme_cyberpunk_noir", label: "Киберпанк", icon: "cpu.fill"),
        BattleSourceSpec(id: "theme_cozy_ghibli", label: "Ghibli", icon: "leaf.fill"),
    ]

    private var currentPairCount: Int {
        roundItems.count / 2
    }

    private var currentLeft: CatalogItem? {
        let idx = pairIndex * 2
        return idx < roundItems.count ? roundItems[idx] : nil
    }

    private var currentRight: CatalogItem? {
        let idx = pairIndex * 2 + 1
        return idx < roundItems.count ? roundItems[idx] : nil
    }

    private var isFinalRound: Bool {
        roundItems.count == 2
    }

    private var roundStageIndex: Int {
        if champion != nil { return 3 }
        if roundItems.count <= 2 { return 2 }
        if roundItems.count <= 4 { return 1 }
        return 0
    }

    private var roundTitle: String {
        if roundItems.count <= 2 { return "🏆 ФИНАЛ" }
        if roundItems.count <= 4 { return "Полуфинал" }
        return "1/4 финала"
    }

    private var roundMatchSubtitle: String {
        if roundItems.count <= 2 { return "Решающий выбор вечера" }
        return "Матч \(pairIndex + 1) из \(max(1, currentPairCount))"
    }

    var body: some View {
        NavigationStack {
            LiquidGlassBackdrop {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        sourcePillsStrip

                        if isLoading {
                            loadingStateView
                        } else if let winner = champion {
                            championPodiumView(winner)
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.90).combined(with: .opacity),
                                    removal: .opacity
                                ))
                        } else if let left = currentLeft, let right = currentRight {
                            roundProgressHeader
                            duelArenaView(left: left, right: right)
                                .id(matchKey)
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.94).combined(with: .opacity),
                                    removal: .scale(scale: 1.04).combined(with: .opacity)
                                ))
                            arenaFooterControls
                        } else {
                            emptyErrorView
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 34)
                }
            }
            .navigationTitle("Кино-Турнир на вечер")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
                if !isLoading {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            triggerHaptic(.light)
                            Task { await loadTournament(sourceId: selectedSourceId) }
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 14, weight: .bold))
                        }
                    }
                }
            }
            .task {
                if roundItems.isEmpty && champion == nil {
                    await loadTournament(sourceId: selectedSourceId)
                }
            }
        }
    }

    // MARK: - Source Filter Pills

    private var sourcePillsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(sources) { src in
                    let active = (selectedSourceId == src.id)
                    Button {
                        guard selectedSourceId != src.id || errorMessage != nil else { return }
                        triggerHaptic(.light)
                        selectedSourceId = src.id
                        Task { await loadTournament(sourceId: src.id) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: src.icon)
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(src.label)
                                .font(.system(size: 12.5, weight: .bold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7.5)
                        .background(
                            Capsule().fill(
                                active
                                    ? LinearGradient(
                                        colors: [PfColors.accent, Color(hexString: "#6366F1")],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                    : LinearGradient(
                                        colors: [Color.white.opacity(0.10), Color.white.opacity(0.08)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                            )
                        )
                        .overlay(
                            Capsule().stroke(
                                active ? Color.white.opacity(0.55) : PfColors.glassBorder,
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Round Progress Indicator

    private var roundProgressHeader: some View {
        LiquidGlassCard(cornerRadius: 18) {
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    roundStepBadge(title: "1/4 финала", step: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.35))
                    roundStepBadge(title: "Полуфинал", step: 1)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.35))
                    roundStepBadge(title: "🏆 ФИНАЛ", step: 2, isGold: true)
                }

                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: isFinalRound ? "crown.fill" : "trophy.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(isFinalRound ? Color(hexString: "#FBBF24") : PfColors.accent)
                        Text(roundTitle)
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(isFinalRound ? Color(hexString: "#FDE047") : .white)
                    }
                    Spacer()
                    Text(roundMatchSubtitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(PfColors.textSecondary)
                }

                GeometryReader { geo in
                    let pct = totalMatches > 0 ? min(1.0, Double(completedMatches) / Double(totalMatches)) : 0.0
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.12))
                            .frame(height: 5)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: isFinalRound
                                        ? [Color(hexString: "#FDE047"), Color(hexString: "#F59E0B")]
                                        : [PfColors.accent, Color(hexString: "#A855F7")],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(12, geo.size.width * CGFloat(pct)), height: 5)
                            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: completedMatches)
                    }
                }
                .frame(height: 5)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func roundStepBadge(title: String, step: Int, isGold: Bool = false) -> some View {
        let isActive = (roundStageIndex == step)
        let isDone = (roundStageIndex > step)
        HStack(spacing: 3) {
            if isDone {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .black))
                    .foregroundStyle(Color(hexString: "#34D399"))
            }
            Text(title)
                .font(.system(size: 10.5, weight: isActive ? .heavy : .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .foregroundStyle(
            isActive
                ? (isGold ? Color(hexString: "#FEF08A") : Color.white)
                : (isDone ? Color.white.opacity(0.72) : Color.white.opacity(0.45))
        )
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background(
            Capsule().fill(
                isActive
                    ? (isGold ? Color(hexString: "#F59E0B").opacity(0.28) : PfColors.accent.opacity(0.28))
                    : Color.white.opacity(0.06)
            )
        )
        .overlay(
            Capsule().stroke(
                isActive
                    ? (isGold ? Color(hexString: "#FBBF24").opacity(0.85) : PfColors.accent.opacity(0.85))
                    : Color.white.opacity(0.12),
                lineWidth: isActive ? 1.1 : 0.7
            )
        )
    }

    // MARK: - Duel Arena (2 Liquid Glass Cards + VS Badge)

    @ViewBuilder
    private func duelArenaView(left: CatalogItem, right: CatalogItem) -> some View {
        VStack(spacing: 12) {
            Text("Нажмите на фильм, который хотите оставить в сетке")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(PfColors.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)

            ZStack {
                HStack(alignment: .top, spacing: 12) {
                    BattleContenderCard(
                        item: left,
                        api: vm.api,
                        isSelected: selectedSide == 0,
                        isDimmed: selectedSide == 1,
                        isFinal: isFinalRound
                    ) {
                        chooseWinner(left, side: 0)
                    }

                    BattleContenderCard(
                        item: right,
                        api: vm.api,
                        isSelected: selectedSide == 1,
                        isDimmed: selectedSide == 0,
                        isFinal: isFinalRound
                    ) {
                        chooseWinner(right, side: 1)
                    }
                }
                .frame(maxWidth: 580)

                // Centered floating VS badge
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: isFinalRound
                                    ? [Color(hexString: "#FBBF24"), Color(hexString: "#EA580C")]
                                    : [Color(hexString: "#0284C7"), Color(hexString: "#7C3AED")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 44, height: 44)
                        .shadow(color: (isFinalRound ? Color(hexString: "#F59E0B") : PfColors.accent).opacity(0.55), radius: 12, y: 2)
                    Circle()
                        .stroke(Color.white.opacity(0.75), lineWidth: 1.5)
                        .frame(width: 44, height: 44)
                    Text("VS")
                        .font(.system(size: 13.5, weight: .black))
                        .kerning(0.6)
                        .foregroundStyle(.white)
                }
                .offset(y: -36)
                .allowsHitTesting(false)
            }
            .padding(.horizontal, 16)
        }
    }

    private var arenaFooterControls: some View {
        HStack(spacing: 10) {
            GlassPillButton(title: "Новая сетка из 8", icon: "shuffle") {
                triggerHaptic(.light)
                Task { await loadTournament(sourceId: selectedSourceId) }
            }
        }
        .padding(.top, 4)
    }

    // MARK: - Champion Podium

    @ViewBuilder
    private func championPodiumView(_ winner: CatalogItem) -> some View {
        VStack(spacing: 18) {
            // Golden Crown Emblem
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(hexString: "#FBBF24").opacity(0.45), Color.clear],
                                center: .center,
                                startRadius: 6,
                                endRadius: 56
                            )
                        )
                        .frame(width: 108, height: 108)
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color(hexString: "#FDE047"), Color(hexString: "#F59E0B"), Color(hexString: "#B45309")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 64, height: 64)
                        .overlay(Circle().stroke(Color.white.opacity(0.75), lineWidth: 1.5))
                        .shadow(color: Color(hexString: "#F59E0B").opacity(0.65), radius: 14, y: 4)
                    Image(systemName: "crown.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(.white)
                }

                Text("ЧЕМПИОН ВЕЧЕРА")
                    .font(.system(size: 11.5, weight: .black))
                    .kerning(1.2)
                    .foregroundStyle(Color(hexString: "#FDE047"))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
                    .background(Color(hexString: "#F59E0B").opacity(0.22), in: Capsule())
                    .overlay(Capsule().stroke(Color(hexString: "#FBBF24").opacity(0.65), lineWidth: 1))
            }

            // Champion Liquid Glass Card
            VStack(spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    BattlePosterStage(item: winner, api: vm.api, stageHeight: 286, posterCornerRadius: 15)

                    if winner.numericRating > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.yellow)
                            Text(winner.ratingText)
                                .font(.system(size: 12.5, weight: .heavy))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.72), in: Capsule())
                        .overlay(Capsule().stroke(Color.yellow.opacity(0.55), lineWidth: 0.9))
                        .padding(12)
                    }
                }

                VStack(spacing: 8) {
                    Text(winner.displayTitle)
                        .font(.system(size: 21, weight: .heavy))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)

                    let metaParts = [winner.yearText, winner.typeDisplay]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    if !metaParts.isEmpty {
                        Text(metaParts)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color(hexString: "#FDE047").opacity(0.92))
                    }

                    if let genres = winner.genres, !genres.isEmpty {
                        Text(genres.prefix(3).joined(separator: " · "))
                            .font(.system(size: 12))
                            .foregroundStyle(PfColors.textSecondary)
                            .lineLimit(1)
                    }

                    if let ov = winner.overview?.trimmingCharacters(in: .whitespacesAndNewlines), !ov.isEmpty {
                        Text(ov)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.white.opacity(0.82))
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                            .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [Color(hexString: "#FDE047").opacity(0.85), Color(hexString: "#F59E0B").opacity(0.45), Color.white.opacity(0.22)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.5
                    )
            )
            .shadow(color: Color(hexString: "#F59E0B").opacity(0.24), radius: 20, y: 8)
            .frame(maxWidth: 440)
            .padding(.horizontal, 16)

            // Action CTAs
            VStack(spacing: 10) {
                Button {
                    triggerHaptic(.medium)
                    dismiss()
                    vm.openDetail(winner)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 14, weight: .bold))
                        Text("Открыть и смотреть в 4K")
                            .font(.system(size: 15.5, weight: .heavy))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        LinearGradient(
                            colors: [PfColors.accent, Color(hexString: "#2563EB")],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        in: Capsule()
                    )
                    .overlay(Capsule().stroke(Color.white.opacity(0.50), lineWidth: 1))
                    .shadow(color: PfColors.accent.opacity(0.42), radius: 12, y: 4)
                }
                .buttonStyle(.plain)

                Button {
                    triggerHaptic(.medium)
                    Task { await loadTournament(sourceId: selectedSourceId) }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 13.5, weight: .bold))
                        Text("Новый турнир")
                            .font(.system(size: 14.5, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.white.opacity(0.11), in: Capsule())
                    .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: 440)
            .padding(.horizontal, 20)
        }
    }

    // MARK: - Loading & Error States

    private var loadingStateView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .tint(PfColors.accent)
                .scaleEffect(1.15)
            Text("Формируем турнирную сетку из 8 претендентов…")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(PfColors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 90)
        .padding(.horizontal, 24)
    }

    private var emptyErrorView: some View {
        LiquidGlassCard(cornerRadius: 20) {
            VStack(spacing: 12) {
                Image(systemName: "trophy")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(PfColors.accent)
                Text(errorMessage ?? "Не удалось собрать достаточно тайтлов для турнира")
                    .font(.system(size: 14))
                    .foregroundStyle(PfColors.textSecondary)
                    .multilineTextAlignment(.center)
                GlassPillButton(title: "Попробовать снова", icon: "arrow.clockwise", primary: true) {
                    Task { await loadTournament(sourceId: selectedSourceId) }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        }
        .padding(.horizontal, 16)
        .padding(.top, 24)
    }

    // MARK: - Tournament Logic

    private func triggerHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let gen = UIImpactFeedbackGenerator(style: style)
        gen.prepare()
        gen.impactOccurred()
    }

    @MainActor
    private func chooseWinner(_ winner: CatalogItem, side: Int) {
        guard !isAdvancing else { return }
        isAdvancing = true
        triggerHaptic(.medium)

        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
            selectedSide = side
        }

        let capturedGen = loadGeneration
        Task {
            try? await Task.sleep(nanoseconds: 210_000_000)
            await MainActor.run {
                guard capturedGen == loadGeneration else { return }
                var updatedWinners = nextRoundWinners
                updatedWinners.append(winner)

                withAnimation(.spring(response: 0.42, dampingFraction: 0.80)) {
                    completedMatches += 1
                    selectedSide = nil
                    if pairIndex + 1 < currentPairCount {
                        nextRoundWinners = updatedWinners
                        pairIndex += 1
                        matchKey += 1
                    } else if updatedWinners.count <= 1 {
                        champion = updatedWinners.first ?? winner
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    } else {
                        roundItems = updatedWinners
                        nextRoundWinners = []
                        pairIndex = 0
                        matchKey += 1
                    }
                    isAdvancing = false
                }
            }
        }
    }

    @MainActor
    private func loadTournament(sourceId: String) async {
        loadGeneration += 1
        let myGen = loadGeneration
        isLoading = true
        errorMessage = nil
        selectedSide = nil
        isAdvancing = false
        champion = nil
        nextRoundWinners = []
        pairIndex = 0
        completedMatches = 0

        var pool: [CatalogItem] = []

        if sourceId == "all" {
            let pMov = Int.random(in: 1...3)
            let pSer = Int.random(in: 1...2)
            async let movReq = try? vm.api.fetchCatalog(tab: "movies", page: pMov)
            async let serReq = try? vm.api.fetchCatalog(tab: "series", page: pSer)
            async let aniReq = try? vm.api.fetchCatalog(tab: "anime_top", page: 1)

            for resp in [await movReq, await serReq, await aniReq] {
                if let r = resp {
                    pool.append(contentsOf: extractItems(from: r))
                }
            }
            if pool.count < 8 {
                pool.append(contentsOf: vm.homeSections.flatMap(\.items))
                pool.append(contentsOf: vm.homeDiscoverItems)
            }
        } else if ["movies", "series", "anime_top"].contains(sourceId) {
            let randPage = Int.random(in: 1...3)
            if let r = try? await vm.api.fetchCatalog(tab: sourceId, page: randPage) {
                pool.append(contentsOf: extractItems(from: r))
            }
            if pool.count < 8 && randPage != 1 {
                if let r1 = try? await vm.api.fetchCatalog(tab: sourceId, page: 1) {
                    pool.append(contentsOf: extractItems(from: r1))
                }
            }
        } else {
            // Curated theme collection (theme_winter_cozy, theme_cyberpunk_noir, theme_cozy_ghibli)
            if let r = try? await vm.api.fetchCatalog(tab: sourceId, page: 1) {
                pool.append(contentsOf: extractItems(from: r))
            }
            if pool.count < 8 {
                if let cached = vm.curatedCollections.first(where: { $0.id == sourceId })?.items {
                    pool.append(contentsOf: cached)
                } else if let allCols = try? await vm.api.fetchCuratedCollections(),
                          let found = allCols.first(where: { $0.id == sourceId })?.items {
                    pool.append(contentsOf: found)
                }
            }
        }

        // Deduplicate & prefer items with posters
        var seen = Set<String>()
        var withPosters: [CatalogItem] = []
        var withoutPosters: [CatalogItem] = []
        for it in pool {
            let key = it.stableUid
            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            if it.nonEmptyPoster != nil {
                withPosters.append(it)
            } else {
                withoutPosters.append(it)
            }
        }

        var uniquePool = withPosters.shuffled() + withoutPosters.shuffled()

        // Fallback padding from home sections if a niche theme returned < 8
        if uniquePool.count < 8 {
            let fallbackItems = (vm.homeSections.flatMap(\.items) + vm.homeDiscoverItems).shuffled()
            for it in fallbackItems {
                if uniquePool.count >= 8 { break }
                let key = it.stableUid
                if !key.isEmpty, !seen.contains(key), it.nonEmptyPoster != nil {
                    seen.insert(key)
                    uniquePool.append(it)
                }
            }
        }

        guard myGen == loadGeneration else { return }

        let bracketSize: Int
        if uniquePool.count >= 8 {
            bracketSize = 8
        } else if uniquePool.count >= 4 {
            bracketSize = 4
        } else if uniquePool.count >= 2 {
            bracketSize = 2
        } else {
            bracketSize = 0
        }

        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            if bracketSize >= 2 {
                roundItems = Array(uniquePool.prefix(bracketSize))
                totalMatches = bracketSize - 1
                matchKey += 1
            } else {
                roundItems = []
                errorMessage = "Не удалось загрузить претендентов для этой категории"
            }
            isLoading = false
        }
    }

    private func extractItems(from response: CatalogResponse) -> [CatalogItem] {
        var out: [CatalogItem] = []
        if let items = response.items { out.append(contentsOf: items) }
        if let sections = response.sections {
            for s in sections { out.append(contentsOf: s.items) }
        }
        return out
    }
}

// MARK: - Contender Card & Uncropped 2:3 Poster over Blurred Backdrop

private struct BattleContenderCard: View {
    let item: CatalogItem
    let api: PanderFlixAPI
    let isSelected: Bool
    let isDimmed: Bool
    let isFinal: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    BattlePosterStage(item: item, api: api, stageHeight: 224, posterCornerRadius: 11)

                    if item.numericRating > 0 {
                        HStack(spacing: 2.5) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(.yellow)
                            Text(item.ratingText)
                                .font(.system(size: 10.5, weight: .heavy))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Color.black.opacity(0.72), in: Capsule())
                        .overlay(Capsule().stroke(Color.yellow.opacity(0.45), lineWidth: 0.75))
                        .padding(8)
                    }

                    if isSelected {
                        ZStack {
                            Color.black.opacity(0.22)
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 38, weight: .bold))
                                .foregroundStyle(isFinal ? Color(hexString: "#FDE047") : PfColors.accent)
                                .shadow(color: .black.opacity(0.5), radius: 8)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.displayTitle)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)

                    let meta = [item.yearText, item.typeDisplay]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    Text(meta.isEmpty ? "Каталог" : meta)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PfColors.textSecondary)
                        .lineLimit(1)

                    HStack(spacing: 4) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "hand.tap.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text(isSelected ? "Проходит дальше!" : "Выбрать")
                            .font(.system(size: 11, weight: .bold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? Color.white : PfColors.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        Capsule().fill(
                            isSelected
                                ? (isFinal ? Color(hexString: "#F59E0B").opacity(0.85) : PfColors.accent.opacity(0.85))
                                : Color.white.opacity(0.09)
                        )
                    )
                    .overlay(
                        Capsule().stroke(
                            isSelected ? Color.white.opacity(0.55) : Color.white.opacity(0.16),
                            lineWidth: 0.8
                        )
                    )
                    .padding(.top, 4)
                }
                .padding(10)
            }
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(
                        isSelected
                            ? (isFinal ? Color(hexString: "#FDE047") : PfColors.accent)
                            : PfColors.glassBorder,
                        lineWidth: isSelected ? 2 : 1
                    )
            )
            .shadow(
                color: isSelected
                    ? (isFinal ? Color(hexString: "#F59E0B") : PfColors.accent).opacity(0.45)
                    : Color.black.opacity(0.28),
                radius: isSelected ? 16 : 8,
                y: 4
            )
            .scaleEffect(isSelected ? 1.03 : (isDimmed ? 0.95 : 1.0))
            .opacity(isDimmed ? 0.56 : 1.0)
        }
        .buttonStyle(.plain)
    }
}

private struct BattlePosterStage: View {
    let item: CatalogItem
    let api: PanderFlixAPI
    var stageHeight: CGFloat = 224
    var posterCornerRadius: CGFloat = 11

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: stageHeight)
            .background {
                ZStack {
                    // Softly blurred atmospheric backdrop (layout-locked via background)
                    FallbackAsyncImage(
                        primaryUrl: api.resolveImageUrl(item.nonEmptyBackdrop ?? item.nonEmptyPoster, item: item, width: 480),
                        fallbackUrl: api.resolveImageUrl(item.nonEmptyPoster, item: item, width: 320)
                    )
                    .blur(radius: 14)
                    .scaleEffect(1.18)
                    .opacity(0.68)

                    LinearGradient(
                        colors: [Color.black.opacity(0.18), Color.black.opacity(0.48)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
            .overlay {
                // Uncropped 2:3 poster centered cleanly over the blurred backdrop
                FitPosterAsyncImage(
                    primaryUrl: api.resolveImageUrl(item.nonEmptyPoster, item: item, width: 420),
                    fallbackUrl: api.resolveImageUrl(nil, item: item, width: 420)
                )
                .aspectRatio(2.0 / 3.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: posterCornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: posterCornerRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.28), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.55), radius: 10, y: 4)
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
            }
            .clipped()
    }
}

private struct FitPosterAsyncImage: View {
    let primaryUrl: URL?
    let fallbackUrl: URL?

    var body: some View {
        if let pUrl = primaryUrl {
            AsyncImage(url: pUrl) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                case .failure:
                    if let fUrl = fallbackUrl, fUrl != pUrl {
                        AsyncImage(url: fUrl) { fbPhase in
                            switch fbPhase {
                            case .success(let fbImg):
                                fbImg.resizable().scaledToFit()
                            default:
                                placeholderView
                            }
                        }
                    } else {
                        placeholderView
                    }
                case .empty:
                    placeholderView
                @unknown default:
                    placeholderView
                }
            }
        } else if let fUrl = fallbackUrl {
            AsyncImage(url: fUrl) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                default:
                    placeholderView
                }
            }
        } else {
            placeholderView
        }
    }

    private var placeholderView: some View {
        ZStack {
            LinearGradient(
                colors: [Color.white.opacity(0.12), Color.white.opacity(0.04)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "film")
                .font(.system(size: 24))
                .foregroundStyle(.white.opacity(0.32))
        }
    }
}
