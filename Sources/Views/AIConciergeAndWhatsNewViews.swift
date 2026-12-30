import SwiftUI

// MARK: - 1. AI-Киноконсьерж (Natural-Language Discovery + Watched Exclusion) (v3.2.0)

struct AIConciergeSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var query: String = ""
    @State private var excludeWatched: Bool = true
    @State private var loading: Bool = false
    @State private var errorText: String? = nil
    @State private var understoodText: String? = nil
    @State private var excludedCount: Int = 0
    @State private var items: [ConciergeRecommendItem] = []
    @State private var hasSearched: Bool = false

    private let quickPrompts: [String] = [
        "Мрачный детектив как Тетрадь смерти, рейтинг 8+",
        "Лёгкая комедия 2025",
        "Аниме фэнтези рейтинг 8+",
        "Космическая фантастика",
    ]

    private let gridColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    private func runConcierge(overrideQuery: String? = nil) {
        let raw = (overrideQuery ?? query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.count >= 2 else {
            errorText = "Опишите, что хотите посмотреть (минимум 2 символа)"
            return
        }
        if let oq = overrideQuery {
            query = oq
        }
        loading = true
        errorText = nil
        hasSearched = true
        Task {
            do {
                let resp = try await vm.api.conciergeRecommend(query: raw, excludeWatched: excludeWatched)
                await MainActor.run {
                    loading = false
                    if resp.ok == false {
                        errorText = resp.error ?? "Не удалось подобрать фильмы"
                        items = []
                        understoodText = nil
                        excludedCount = 0
                    } else {
                        understoodText = cleanDisplayText(resp.understood ?? "")
                        excludedCount = resp.excluded_count ?? 0
                        items = resp.items ?? []
                        errorText = nil
                    }
                }
            } catch {
                await MainActor.run {
                    loading = false
                    errorText = error.localizedDescription
                }
            }
        }
    }

    private func cleanDisplayText(_ raw: String) -> String {
        let stripped = pfStripEmojis(raw)
            .replacingOccurrences(of: "\u{2605}", with: "рейтинг")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped
    }

    var body: some View {
        NavigationStack {
            LiquidGlassBackdrop {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        headerHeroCard
                        promptInputSection
                        quickPromptChipsSection
                        excludeWatchedToggleCard

                        if let err = errorText, !err.isEmpty {
                            LiquidGlassCard(cornerRadius: 16) {
                                HStack(spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(.orange)
                                    Text(err)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.92))
                                    Spacer(minLength: 0)
                                }
                                .padding(13)
                            }
                        }

                        if loading {
                            LiquidGlassCard(cornerRadius: 20) {
                                VStack(spacing: 12) {
                                    ProgressView()
                                        .tint(PfColors.accent)
                                        .scaleEffect(1.2)
                                    Text("AI-Консьерж изучает каталог и ваши просмотры…")
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(PfColors.textSecondary)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 36)
                                .padding(.horizontal, 16)
                            }
                        } else if hasSearched {
                            if let understood = understoodText, !understood.isEmpty {
                                understoodSummaryBar(understood: understood)
                            }

                            if items.isEmpty {
                                LiquidGlassCard(cornerRadius: 20) {
                                    VStack(spacing: 10) {
                                        Image(systemName: "film.stack")
                                            .font(.system(size: 28, weight: .semibold))
                                            .foregroundStyle(PfColors.textSecondary)
                                        Text("Ничего не нашлось по этому запросу")
                                            .font(.system(size: 15, weight: .bold))
                                            .foregroundStyle(.white)
                                        Text("Попробуйте смягчить требования к рейтингу или отключить скрытие просмотренных.")
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(PfColors.textSecondary)
                                            .multilineTextAlignment(.center)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 28)
                                    .padding(.horizontal, 16)
                                }
                            } else {
                                LazyVGrid(columns: gridColumns, spacing: 14) {
                                    ForEach(items, id: \.stableId) { item in
                                        conciergePosterCard(item)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 36)
                }
            }
            .navigationTitle("AI-Консьерж")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
            }
        }
    }

    private var headerHeroCard: some View {
        LiquidGlassCard(cornerRadius: 22) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(hexString: "#A855F7").opacity(0.45), PfColors.accent.opacity(0.45)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 48, height: 48)
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(Color.white.opacity(0.35), lineWidth: 1)
                        )
                    Image(systemName: "sparkles")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("AI-Киноконсьерж")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("Опишите настроение, жанр, год или похожий тайтл на русском — подберём лучшие варианты.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(PfColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
        }
    }

    private var promptInputSection: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color(hexString: "#C084FC"))

                TextField("Например: мрачный детектив, рейтинг 8+", text: $query)
                    .font(.system(size: 14.5))
                    .foregroundStyle(.white)
                    .submitLabel(.search)
                    .onSubmit {
                        runConcierge()
                    }

                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color(hexString: "#A855F7").opacity(0.45), lineWidth: 1)
            )

            Button {
                runConcierge()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .bold))
                    Text(loading ? "Подбираем…" : "Подобрать с AI")
                        .font(.system(size: 14.5, weight: .bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    LinearGradient(
                        colors: [Color(hexString: "#A855F7").opacity(0.92), PfColors.accent.opacity(0.92)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: Capsule()
                )
                .overlay(Capsule().stroke(Color.white.opacity(0.38), lineWidth: 1))
                .shadow(color: Color(hexString: "#A855F7").opacity(0.32), radius: 12, y: 4)
            }
            .buttonStyle(.plain)
            .disabled(loading || query.trimmingCharacters(in: .whitespacesAndNewlines).count < 2)
            .opacity(query.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 ? 0.65 : 1.0)
        }
    }

    private var quickPromptChipsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(PfColors.accent)
                Text("Быстрые запросы")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(PfColors.textSecondary)
            }

            VStack(spacing: 8) {
                ForEach(quickPrompts, id: \.self) { prompt in
                    Button {
                        runConcierge(overrideQuery: prompt)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkle")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(Color(hexString: "#C084FC"))
                            Text(prompt)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(PfColors.textSecondary)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(query == prompt ? Color(hexString: "#A855F7").opacity(0.65) : PfColors.glassBorder, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var excludeWatchedToggleCard: some View {
        LiquidGlassCard(cornerRadius: 16) {
            Toggle(isOn: $excludeWatched) {
                HStack(spacing: 9) {
                    Image(systemName: "eye.slash.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(PfColors.accent)
                        .frame(width: 28, height: 28)
                        .background(PfColors.accent.opacity(0.18), in: Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Скрыть просмотренные")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(.white)
                        Text("Исключить тайтлы из вашей истории и списков")
                            .font(.system(size: 11.5))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                }
            }
            .tint(PfColors.accent)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .onChange(of: excludeWatched) { _ in
                if hasSearched && query.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 {
                    runConcierge()
                }
            }
        }
    }

    private func understoodSummaryBar(understood: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(hexString: "#38BDF8"))
                Text(understood)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    Capsule().fill(PfColors.accent.opacity(0.18))
                }
            }
            .overlay(Capsule().stroke(PfColors.accent.opacity(0.45), lineWidth: 1))

            if excludedCount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(hexString: "#34D399"))
                    Text("Скрыто просмотренных: \(excludedCount)")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color(hexString: "#A7F3D0"))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(Color(hexString: "#10B981").opacity(0.16), in: Capsule())
                .overlay(Capsule().stroke(Color(hexString: "#34D399").opacity(0.40), lineWidth: 0.9))
            }
        }
    }

    private func conciergePosterCard(_ item: ConciergeRecommendItem) -> some View {
        let cat = item.toCatalogItem()
        let cleanedReason = cleanDisplayText(item.reason ?? "")
        return Button {
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                vm.openDetail(cat)
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                ZStack {
                    Color.clear
                        .aspectRatio(2.0 / 3.0, contentMode: .fit)
                        .overlay(
                            FallbackAsyncImage(
                                primaryUrl: vm.api.resolveImageUrl(cat.nonEmptyPoster, item: cat, width: 420),
                                fallbackUrl: vm.api.resolveImageUrl(cat.nonEmptyBackdrop, item: cat, width: 420)
                            )
                        )
                        .clipped()

                    VStack {
                        HStack(alignment: .top, spacing: 4) {
                            HStack(spacing: 3) {
                                Image(systemName: typeSymbol(for: cat.type))
                                    .font(.system(size: 8.5, weight: .bold))
                                Text(cat.typeDisplay)
                                    .font(.system(size: 9.5, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background {
                                ZStack {
                                    Capsule().fill(.ultraThinMaterial)
                                    Capsule().fill(Color.black.opacity(0.45))
                                }
                            }
                            .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 0.8))

                            Spacer(minLength: 4)

                            if cat.numericRating > 0 {
                                HStack(spacing: 2.5) {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(.yellow)
                                    Text(cat.ratingText)
                                        .font(.system(size: 10, weight: .bold))
                                        .monospacedDigit()
                                        .foregroundStyle(.white)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3.5)
                                .background {
                                    ZStack {
                                        Capsule().fill(.ultraThinMaterial)
                                        Capsule().fill(Color.black.opacity(0.58))
                                    }
                                }
                                .overlay(Capsule().stroke(Color.yellow.opacity(0.50), lineWidth: 0.8))
                            }
                        }
                        .padding(7)
                        Spacer()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.white.opacity(0.18), lineWidth: 1)
                )

                Text(cat.displayTitle)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if !cat.yearText.isEmpty {
                    Text(cat.yearText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PfColors.textSecondary)
                }

                if !cleanedReason.isEmpty {
                    HStack(alignment: .top, spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(hexString: "#C084FC"))
                            .padding(.top, 1.5)
                        Text(cleanedReason)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(hexString: "#E0F2FE"))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color(hexString: "#A855F7").opacity(0.38), lineWidth: 0.8)
                    )
                }
            }
            .padding(8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(PfColors.glassBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func typeSymbol(for type: String?) -> String {
        switch (type ?? "").lowercased() {
        case "anime": return "sparkles.tv"
        case "series": return "tv.fill"
        default: return "film.fill"
        }
    }
}

// MARK: - 2. What's New Sheet ("Что нового в v3.3.0")

struct WhatsNewSheet: View {
    static let currentVersion = "3.3.0"
    static let storageKey = "pf_whats_new_ver"

    @Environment(\.dismiss) private var dismiss

    private struct FeatureHighlight: Identifiable {
        let id: String
        let icon: String
        let tint: Color
        let title: String
        let detail: String
    }

    private let highlights: [FeatureHighlight] = [
        FeatureHighlight(
            id: "hevc4k",
            icon: "bolt.fill",
            tint: Color(hexString: "#10B981"),
            title: "PanderVision 4K HEVC",
            detail: "Аппаратное декодирование HEVC Main 5.1 в Apple AVPlayer снижает трафик на 40%, уменьшает нагрев и бережёт заряд батареи в 4K и офлайне."
        ),
        FeatureHighlight(
            id: "family",
            icon: "person.2.crop.square.stack.fill",
            tint: Color(hexString: "#38BDF8"),
            title: "Семейные профили с PIN",
            detail: "Создавайте до 5 отдельных профилей на аккаунт с детским режимом 12+, защитой 4-значным PIN-кодом и Liquid Glass аватарами."
        ),
        FeatureHighlight(
            id: "clubs",
            icon: "person.3.fill",
            tint: Color(hexString: "#A855F7"),
            title: "Кино-клубы с друзьями",
            detail: "Собирайте общие списки фильмов и аниме на вечер, делитесь кодом клуба, добавляйте тайтлы из карточек и голосуйте за выбор вместе."
        ),
        FeatureHighlight(
            id: "recap",
            icon: "clock.arrow.circlepath",
            tint: Color(hexString: "#F59E0B"),
            title: "AI-пересказ для сериалов и аниме",
            detail: "Кнопка «Что было ранее» готовит краткий пересказ прошлых серий строго без спойлеров — теперь и для всех аниме из Shikimori."
        ),
    ]

    var body: some View {
        NavigationStack {
            LiquidGlassBackdrop {
                ScrollView {
                    VStack(spacing: 18) {
                        VStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [Color(hexString: "#A855F7").opacity(0.45), PfColors.accent.opacity(0.55)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 68, height: 68)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                                            .stroke(Color.white.opacity(0.45), lineWidth: 1.2)
                                    )
                                    .shadow(color: PfColors.accent.opacity(0.35), radius: 18, y: 6)
                                Image(systemName: "sparkles")
                                    .font(.system(size: 30, weight: .bold))
                                    .foregroundStyle(.white)
                            }

                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(PfColors.accent)
                                Text("Версия \(Self.currentVersion)")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.92))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(Capsule().stroke(PfColors.accent.opacity(0.45), lineWidth: 0.9))

                            Text("Что нового в v\(Self.currentVersion)")
                                .font(.system(size: 24, weight: .heavy))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)

                            Text("Новые инструменты для поиска кино, живых эмоций в плеере и синхронизации между устройствами.")
                                .font(.system(size: 13.5))
                                .foregroundStyle(PfColors.textSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 8)
                        }
                        .padding(.top, 8)

                        VStack(spacing: 11) {
                            ForEach(highlights) { item in
                                LiquidGlassCard(cornerRadius: 18) {
                                    HStack(alignment: .top, spacing: 12) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                                .fill(item.tint.opacity(0.24))
                                                .frame(width: 42, height: 42)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                                        .stroke(item.tint.opacity(0.58), lineWidth: 1)
                                                )
                                            Image(systemName: item.icon)
                                                .font(.system(size: 18, weight: .bold))
                                                .foregroundStyle(.white)
                                        }

                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(item.title)
                                                .font(.system(size: 15, weight: .bold))
                                                .foregroundStyle(.white)
                                            Text(item.detail)
                                                .font(.system(size: 12.5))
                                                .foregroundStyle(PfColors.textSecondary)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(14)
                                }
                            }
                        }

                        Button {
                            UserDefaults.standard.set(Self.currentVersion, forKey: Self.storageKey)
                            dismiss()
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 15, weight: .bold))
                                Text("Продолжить")
                                    .font(.system(size: 15.5, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                LinearGradient(
                                    colors: [PfColors.accent, Color(hexString: "#6366F1")],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                in: Capsule()
                            )
                            .overlay(Capsule().stroke(Color.white.opacity(0.42), lineWidth: 1))
                            .shadow(color: PfColors.accent.opacity(0.35), radius: 14, y: 6)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 28)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") {
                        UserDefaults.standard.set(Self.currentVersion, forKey: Self.storageKey)
                        dismiss()
                    }
                }
            }
            .onAppear {
                UserDefaults.standard.set(Self.currentVersion, forKey: Self.storageKey)
            }
        }
    }
}
