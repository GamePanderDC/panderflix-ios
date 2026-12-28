import SwiftUI
import UIKit

// MARK: - 1. Home "Фильм дня · PanderFlix" (MUBI-Style Liquid Glass Card)

struct FilmOfTheDayCard: View {
    let data: FilmOfTheDayResponse
    let api: PanderFlixAPI
    let onWatch: (CatalogItem) -> Void
    let onDetail: (CatalogItem) -> Void

    var body: some View {
        if let item = data.item {
            let gold = Color(hexString: "#FBBF24")
            let cleanLaurel = pfStripEmojis(data.laurel ?? "")
            let cleanAwards = (data.awards ?? []).map(pfStripEmojis).filter { !$0.isEmpty }

            LiquidGlassCard(cornerRadius: 22) {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .bottomLeading) {
                        FallbackAsyncImage(
                            primaryUrl: api.resolveImageUrl(item.nonEmptyBackdrop, item: item, width: 820),
                            fallbackUrl: api.resolveImageUrl(item.nonEmptyPoster, item: item, width: 520)
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 192)
                        .clipped()

                        LinearGradient(
                            colors: [
                                Color.black.opacity(0.32),
                                Color.black.opacity(0.18),
                                Color(hexString: "#080D19").opacity(0.84),
                                Color(hexString: "#080D19").opacity(0.98)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 192)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                HStack(spacing: 5) {
                                    Image(systemName: "crown.fill")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(gold)
                                    Text("ФИЛЬМ ДНЯ · PANDERFLIX")
                                        .font(.system(size: 10, weight: .heavy))
                                        .kerning(0.6)
                                        .foregroundStyle(.white)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4.5)
                                .background(Color.black.opacity(0.58), in: Capsule())
                                .overlay(Capsule().stroke(gold.opacity(0.65), lineWidth: 1))

                                Spacer()

                                if let dt = data.date, !dt.isEmpty {
                                    Text(dt)
                                        .font(.system(size: 10.5, weight: .bold))
                                        .monospacedDigit()
                                        .foregroundStyle(.white.opacity(0.86))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(.ultraThinMaterial, in: Capsule())
                                }
                            }

                            Spacer()

                            HStack(alignment: .bottom, spacing: 12) {
                                FallbackAsyncImage(
                                    primaryUrl: api.resolveImageUrl(item.nonEmptyPoster, item: item, width: 320),
                                    fallbackUrl: api.resolveImageUrl(item.nonEmptyBackdrop, item: item, width: 320)
                                )
                                .frame(width: 68, height: 100)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(Color.white.opacity(0.32), lineWidth: 1)
                                )
                                .shadow(color: .black.opacity(0.6), radius: 10, y: 4)

                                VStack(alignment: .leading, spacing: 5) {
                                    if !cleanLaurel.isEmpty {
                                        HStack(spacing: 4) {
                                            Image(systemName: "trophy.fill")
                                                .font(.system(size: 9.5, weight: .bold))
                                                .foregroundStyle(gold)
                                            Text(cleanLaurel)
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(gold)
                                                .lineLimit(1)
                                        }
                                    }

                                    Text(item.displayTitle)
                                        .font(.system(size: 18, weight: .heavy))
                                        .foregroundStyle(.white)
                                        .lineLimit(2)

                                    HStack(spacing: 6) {
                                        if !item.yearText.isEmpty {
                                            BadgeText(text: item.yearText, color: Color.white.opacity(0.55))
                                        }
                                        if item.numericRating > 0 {
                                            HStack(spacing: 3) {
                                                Image(systemName: "star.fill")
                                                    .font(.system(size: 8.5, weight: .bold))
                                                    .foregroundStyle(gold)
                                                Text(item.ratingText)
                                                    .font(.system(size: 10.5, weight: .heavy))
                                                    .monospacedDigit()
                                                    .foregroundStyle(.white)
                                            }
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(gold.opacity(0.22), in: Capsule())
                                            .overlay(Capsule().stroke(gold.opacity(0.55), lineWidth: 0.8))
                                        }
                                    }
                                }
                            }
                        }
                        .padding(13)
                    }
                    .frame(height: 192)
                    .clipped()

                    VStack(alignment: .leading, spacing: 10) {
                        if !cleanAwards.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(cleanAwards.prefix(4), id: \.self) { aw in
                                        HStack(spacing: 4) {
                                            Image(systemName: "rosette")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(gold)
                                            Text(aw)
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(.white.opacity(0.92))
                                        }
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4.5)
                                        .background(gold.opacity(0.14), in: Capsule())
                                        .overlay(Capsule().stroke(gold.opacity(0.42), lineWidth: 0.8))
                                    }
                                }
                            }
                        }

                        if let ov = item.overview?.trimmingCharacters(in: .whitespacesAndNewlines), !ov.isEmpty {
                            Text(ov)
                                .font(.system(size: 12.5))
                                .foregroundStyle(.white.opacity(0.82))
                                .lineLimit(2)
                        }

                        HStack(spacing: 10) {
                            Button {
                                onWatch(item)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 12.5, weight: .bold))
                                    Text("Смотреть")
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
                                .shadow(color: PfColors.accent.opacity(0.42), radius: 10, y: 3)
                            }
                            .buttonStyle(.plain)

                            GlassPillButton(title: "Подробнее", icon: "info.circle") {
                                onDetail(item)
                            }
                        }
                    }
                    .padding(13)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(gold.opacity(0.32), lineWidth: 1)
            )
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - 2. Home "Кино-мэтч на двоих" (Group Swipe Match -> Watch)

struct GroupMatchSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var selectedType: String = "all"
    @State private var joinCodeInput: String = ""
    @State private var dragOffset: CGFloat = 0
    @State private var pollTask: Task<Void, Never>? = nil

    private let matchTypes: [(key: String, label: String)] = [
        ("all", "Всё"),
        ("movie", "Фильмы"),
        ("series", "Сериалы"),
        ("anime", "Аниме"),
    ]

    private var nextCard: CatalogItem? {
        guard let st = vm.groupMatchState else { return nil }
        let voted = st.my_votes ?? [:]
        return (st.deck ?? []).first { voted[$0.stableUid] == nil }
    }

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let st = vm.groupMatchState, let code = st.code, !code.isEmpty {
                            activeRoomView(st: st, code: code)
                        } else {
                            lobbyView
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 24)
                }
                .navigationTitle("Кино-мэтч на двоих")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        if vm.groupMatchState != nil {
                            Button("Выйти") {
                                vm.groupMatchState = nil
                                pollTask?.cancel()
                            }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Закрыть") { dismiss() }
                            .fontWeight(.bold)
                    }
                }
            }
        }
        .onDisappear {
            pollTask?.cancel()
            pollTask = nil
        }
    }

    private var lobbyView: some View {
        VStack(alignment: .leading, spacing: 16) {
            LiquidGlassCard(cornerRadius: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "person.2.circle.fill")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(Color(hexString: "#38BDF8"))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Создать комнату")
                                .font(.system(size: 16.5, weight: .heavy))
                                .foregroundStyle(.white)
                            Text("Свайпайте тайтлы вместе — совпадения появятся мгновенно")
                                .font(.system(size: 12.5))
                                .foregroundStyle(PfColors.textSecondary)
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(matchTypes, id: \.key) { mt in
                                FilterChip(title: mt.label, active: selectedType == mt.key) {
                                    selectedType = mt.key
                                }
                            }
                        }
                    }

                    Button {
                        vm.createGroupMatch(type: selectedType)
                    } label: {
                        HStack(spacing: 7) {
                            if vm.groupMatchLoading {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 13.5, weight: .bold))
                                Text("Создать Кино-мэтч")
                                    .font(.system(size: 14.5, weight: .heavy))
                            }
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            LinearGradient(
                                colors: [Color(hexString: "#A855F7"), Color(hexString: "#0EA5E9")],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.40), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.groupMatchLoading)
                }
                .padding(14)
            }

            LiquidGlassCard(cornerRadius: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Войти по коду друга")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                    HStack(spacing: 8) {
                        TextField("6-значный код (напр. AB12CD)", text: $joinCodeInput)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        GlassPillButton(title: "Войти", icon: "arrow.right.circle.fill", primary: true) {
                            vm.joinOrRefreshGroupMatch(code: joinCodeInput)
                        }
                    }
                }
                .padding(14)
            }
        }
    }

    @ViewBuilder
    private func activeRoomView(st: GroupMatchResponse, code: String) -> some View {
        let parts = st.participants ?? []
        let matches = st.matches ?? []
        let shareText = "Присоединяйся к Кино-мэтч в PanderFlix! Код комнаты: \(code)"

        // Room Header Card
        LiquidGlassCard(cornerRadius: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("КОД КОМНАТЫ")
                            .font(.system(size: 10, weight: .heavy))
                            .kerning(0.7)
                            .foregroundStyle(PfColors.textSecondary)
                        Text(code)
                            .font(.system(size: 22, weight: .black, design: .monospaced))
                            .foregroundStyle(Color(hexString: "#38BDF8"))
                    }
                    Spacer()
                    Button {
                        UIPasteboard.general.string = code
                        vm.showToast("Код \(code) скопирован")
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)

                    ShareLink(item: shareText) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        vm.joinOrRefreshGroupMatch(code: code)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(PfColors.accent)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                }

                if !parts.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(parts, id: \.self) { p in
                                HStack(spacing: 4) {
                                    Image(systemName: "person.fill")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(Color(hexString: "#34D399"))
                                    Text(p)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.white)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.08), in: Capsule())
                            }
                        }
                    }
                }
            }
            .padding(13)
        }
        .onAppear {
            startPolling(code: code)
        }

        // Matches Shelf
        if !matches.isEmpty {
            let emerald = Color(hexString: "#34D399")
            LiquidGlassCard(cornerRadius: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 7) {
                        Image(systemName: "heart.circle.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(emerald)
                        Text("Совпадения (\(matches.count))")
                            .font(.system(size: 15.5, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(matches, id: \.stableUid) { mItem in
                                Button {
                                    dismiss()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                                        vm.openDetail(mItem)
                                    }
                                } label: {
                                    PosterCardView(item: mItem, api: vm.api, width: 108, listBadge: vm.badgeFor(mItem))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(13)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(emerald.opacity(0.55), lineWidth: 1.2)
            )
        }

        // Active Swipe Deck Card
        if let card = nextCard {
            LiquidGlassCard(cornerRadius: 24) {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .bottomLeading) {
                        FallbackAsyncImage(
                            primaryUrl: vm.api.resolveImageUrl(card.nonEmptyPoster, item: card, width: 560),
                            fallbackUrl: vm.api.resolveImageUrl(card.nonEmptyBackdrop, item: card, width: 560)
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 310)
                        .clipped()

                        LinearGradient(
                            colors: [.clear, Color.black.opacity(0.45), Color(hexString: "#080D19").opacity(0.96)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 310)

                        VStack(alignment: .leading, spacing: 6) {
                            Text(card.displayTitle)
                                .font(.system(size: 20, weight: .heavy))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                            HStack(spacing: 6) {
                                BadgeText(text: card.typeDisplay, color: Color.white.opacity(0.55))
                                if !card.yearText.isEmpty {
                                    BadgeText(text: card.yearText, color: Color.white.opacity(0.55))
                                }
                                if card.numericRating > 0 {
                                    HStack(spacing: 3) {
                                        Image(systemName: "star.fill").font(.system(size: 8.5)).foregroundStyle(Color(hexString: "#FBBF24"))
                                        Text(card.ratingText).font(.system(size: 10.5, weight: .bold)).monospacedDigit().foregroundStyle(.white)
                                    }
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color.black.opacity(0.60), in: Capsule())
                                }
                            }
                        }
                        .padding(14)
                    }
                    .frame(height: 310)
                    .clipped()

                    VStack(alignment: .leading, spacing: 12) {
                        if let genres = card.genres, !genres.isEmpty {
                            Text(genres.prefix(4).joined(separator: " · "))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(PfColors.accent)
                                .lineLimit(1)
                        }
                        if let ov = card.overview, !ov.isEmpty {
                            Text(ov)
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.84))
                                .lineLimit(3)
                        }

                        HStack(spacing: 12) {
                            Button {
                                voteCurrent(card: card, liked: false)
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 14, weight: .heavy))
                                    Text("Мимо")
                                        .font(.system(size: 14.5, weight: .heavy))
                                }
                                .foregroundStyle(Color(hexString: "#FCA5A5"))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Color(hexString: "#EF4444").opacity(0.20), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hexString: "#EF4444").opacity(0.55), lineWidth: 1))
                            }
                            .buttonStyle(.plain)

                            Button {
                                voteCurrent(card: card, liked: true)
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "heart.fill")
                                        .font(.system(size: 14, weight: .heavy))
                                    Text("Смотрим!")
                                        .font(.system(size: 14.5, weight: .heavy))
                                }
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Color(hexString: "#10B981").opacity(0.88), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hexString: "#6EE7B7").opacity(0.65), lineWidth: 1))
                                .shadow(color: Color(hexString: "#10B981").opacity(0.40), radius: 10, y: 3)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14)
                }
            }
            .offset(x: dragOffset)
            .rotationEffect(.degrees(Double(dragOffset) / 28.0))
            .gesture(
                DragGesture()
                    .onChanged { val in dragOffset = val.translation.width }
                    .onEnded { val in
                        if val.translation.width > 95 {
                            voteCurrent(card: card, liked: true)
                        } else if val.translation.width < -95 {
                            voteCurrent(card: card, liked: false)
                        } else {
                            withAnimation(.easeInOut(duration: 0.2)) { dragOffset = 0 }
                        }
                    }
            )
        } else {
            LiquidGlassCard(cornerRadius: 20) {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(Color(hexString: "#34D399"))
                    Text("Все карточки в этой колоде оценены")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                    Text("Дождитесь оценок партнёра или обновите комнату.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(PfColors.textSecondary)
                        .multilineTextAlignment(.center)
                    GlassPillButton(title: "Обновить совпадения", icon: "arrow.clockwise", primary: true) {
                        vm.joinOrRefreshGroupMatch(code: code)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(22)
            }
        }
    }

    private func voteCurrent(card: CatalogItem, liked: Bool) {
        withAnimation(.easeInOut(duration: 0.16)) { dragOffset = 0 }
        vm.voteGroupMatch(uid: card.stableUid, liked: liked)
    }

    private func startPolling(code: String) {
        pollTask?.cancel()
        pollTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if Task.isCancelled { break }
                await MainActor.run {
                    vm.joinOrRefreshGroupMatch(code: code, silent: true)
                }
            }
        }
    }
}

// MARK: - 3. Save Moment Sheet ("Сохранить сцену")

struct SaveMomentSheet: View {
    let launch: PlayerLaunch
    let posSec: Double
    let onSave: (_ note: String, _ quote: String) -> Void
    let onDismiss: () -> Void

    @State private var quoteDraft: String = ""
    @State private var noteDraft: String = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 11) {
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Color(hexString: "#38BDF8"))
                            .frame(width: 38, height: 38)
                            .background(PfColors.accent.opacity(0.22), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(launch.title)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("Таймкод: \(formatSecondsClock(posSec))" + (launch.episodeNum.map { " · Серия \($0)" } ?? ""))
                                .font(.system(size: 12.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Color(hexString: "#7DD3FC"))
                        }
                        Spacer()
                    }
                    .padding(13)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Цитата из сцены (необязательно)")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(PfColors.textSecondary)
                        TextField("Например: «Я вернусь…»", text: $quoteDraft)
                            .font(.system(size: 14))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Личная заметка (необязательно)")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(PfColors.textSecondary)
                        TextField("Почему запомнился этот момент…", text: $noteDraft, axis: .vertical)
                            .lineLimit(2...4)
                            .font(.system(size: 14))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
                    }

                    Button {
                        onSave(noteDraft, quoteDraft)
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "bookmark.fill")
                                .font(.system(size: 13.5, weight: .bold))
                            Text("Сохранить в «Моменты»")
                                .font(.system(size: 14.5, weight: .heavy))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(PfColors.accent.opacity(0.90), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.42), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
            }
            .navigationTitle("Сохранить сцену")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { onDismiss() }
                }
            }
        }
    }
}

// MARK: - 4. Unified Calendar 2.0 + 7-Day Week View (Лента | Неделя Пн–Вс)

struct UnifiedCalendarView: View {
    @EnvironmentObject var vm: MainViewModel
    @State private var calMode: String = "feed" // "feed" | "week"
    @State private var selectedWeekdayIdx: Int = UnifiedCalendarView.todayMondayIndex()

    private let weekdayShort = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]

    private static func todayMondayIndex() -> Int {
        let wd = Calendar.current.component(.weekday, from: Date()) // 1=Sun, 2=Mon..7=Sat
        return (wd + 5) % 7 // 0=Mon..6=Sun
    }

    private static let isoDateParser: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()

    private func weekdayIndex(for item: CatalogItem, fallbackDayIdx: Int?) -> Int? {
        let raw = (item.air_date?.isEmpty == false ? item.air_date : item.release_date) ?? ""
        let prefix = String(raw.prefix(10))
        if prefix.count == 10, let dt = Self.isoDateParser.date(from: prefix) {
            let wd = Calendar.current.component(.weekday, from: dt)
            return (wd + 5) % 7
        }
        return fallbackDayIdx
    }

    private func buildWeekBuckets(cal: CalendarResponse?) -> [Int: [CatalogItem]] {
        let todayIdx = Self.todayMondayIndex()
        let tomorrowIdx = (todayIdx + 1) % 7
        let yesterdayIdx = (todayIdx + 6) % 7
        var map: [Int: [CatalogItem]] = [:]
        var seenPerDay: [Int: Set<String>] = [:]

        func appendItems(_ list: [CatalogItem], fallbackIdx: Int?) {
            for it in list {
                let dIdx = weekdayIndex(for: it, fallbackDayIdx: fallbackIdx) ?? todayIdx
                if seenPerDay[dIdx, default: []].contains(it.stableUid) { continue }
                seenPerDay[dIdx, default: []].insert(it.stableUid)
                map[dIdx, default: []].append(it)
            }
        }

        appendItems(cal?.today ?? [], fallbackIdx: todayIdx)
        appendItems(cal?.series_on_air ?? [], fallbackIdx: todayIdx)
        appendItems(cal?.tomorrow ?? [], fallbackIdx: tomorrowIdx)
        appendItems(cal?.yesterday ?? [], fallbackIdx: yesterdayIdx)
        appendItems(cal?.series_upcoming ?? [], fallbackIdx: nil)
        appendItems(cal?.movies_upcoming ?? [], fallbackIdx: nil)
        return map
    }

    var body: some View {
        if vm.calendarLoading && vm.calendarData == nil {
            HStack { Spacer(); ProgressView().tint(PfColors.accent); Spacer() }.frame(height: 220)
        } else {
            let cal = vm.calendarData
            let buckets: [(String, String, [CatalogItem])] = [
                ("Ваши сериалы (скоро)", "tv.fill", cal?.series_upcoming ?? []),
                ("Аниме · Сегодня", "sparkles", cal?.today ?? []),
                ("Сериалы в эфире", "dot.radiowaves.left.and.right", cal?.series_on_air ?? []),
                ("Скоро в кино", "film.fill", cal?.movies_upcoming ?? []),
                ("Аниме · Завтра", "calendar", cal?.tomorrow ?? []),
                ("Аниме · Вчера", "clock.arrow.circlepath", cal?.yesterday ?? []),
            ].filter { !$0.2.isEmpty }

            VStack(alignment: .leading, spacing: 14) {
                // Segmented Mode Toggle: Лента | Неделя Пн–Вс
                HStack(spacing: 6) {
                    calendarTabButton(title: "Лента", icon: "rectangle.stack.fill", active: calMode == "feed") {
                        withAnimation(.easeInOut(duration: 0.18)) { calMode = "feed" }
                    }
                    calendarTabButton(title: "Неделя Пн–Вс", icon: "calendar", active: calMode == "week") {
                        withAnimation(.easeInOut(duration: 0.18)) { calMode = "week" }
                    }
                }
                .padding(4)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
                .padding(.horizontal, 16)

                if buckets.isEmpty {
                    Text("Расписание выходов пока пусто")
                        .font(.system(size: 14))
                        .foregroundStyle(PfColors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 32)
                } else if calMode == "feed" {
                    ForEach(buckets, id: \.0) { bTitle, bIcon, bItems in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 7) {
                                Image(systemName: bIcon)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(PfColors.accent)
                                    .frame(width: 26, height: 26)
                                    .background(PfColors.accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                Text(bTitle)
                                    .font(.system(size: 17.5, weight: .bold))
                                    .foregroundStyle(.white)
                                Text("\(bItems.count)")
                                    .font(.system(size: 12, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                            .padding(.horizontal, 16)

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(alignment: .top, spacing: 12) {
                                    ForEach(bItems, id: \.stableUid) { item in
                                        calendarPosterCard(item: item)
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                } else {
                    let weekMap = buildWeekBuckets(cal: cal)
                    let todayIdx = Self.todayMondayIndex()

                    // 7-Day Mon-Sun Strip
                    HStack(spacing: 6) {
                        ForEach(0..<7, id: \.self) { dIdx in
                            let cnt = weekMap[dIdx]?.count ?? 0
                            let isSel = selectedWeekdayIdx == dIdx
                            let isToday = dIdx == todayIdx
                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) { selectedWeekdayIdx = dIdx }
                            } label: {
                                VStack(spacing: 4) {
                                    Text(weekdayShort[dIdx])
                                        .font(.system(size: 12, weight: .heavy))
                                        .foregroundStyle(isSel ? .white : (isToday ? PfColors.accent : PfColors.textSecondary))
                                    Text("\(cnt)")
                                        .font(.system(size: 11, weight: .bold))
                                        .monospacedDigit()
                                        .foregroundStyle(isSel ? .white : .white.opacity(cnt > 0 ? 0.85 : 0.35))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isSel ? PfColors.accent.opacity(0.88) : Color.white.opacity(isToday ? 0.12 : 0.06))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(isSel ? Color.white.opacity(0.45) : (isToday ? PfColors.accent.opacity(0.60) : Color.white.opacity(0.12)), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)

                    let dayItems = weekMap[selectedWeekdayIdx] ?? []
                    if dayItems.isEmpty {
                        Text("На \(weekdayShort[selectedWeekdayIdx]) релизов не запланировано")
                            .font(.system(size: 13.5))
                            .foregroundStyle(PfColors.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 28)
                    } else {
                        let gridCols = [
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10),
                        ]
                        LazyVGrid(columns: gridCols, spacing: 14) {
                            ForEach(dayItems, id: \.stableUid) { item in
                                calendarPosterCard(item: item, width: 108)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func calendarTabButton(title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .bold))
                Text(title).font(.system(size: 13, weight: .bold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(active ? PfColors.accent.opacity(0.88) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func calendarPosterCard(item: CatalogItem, width: CGFloat = 128) -> some View {
        Button { vm.openDetail(item) } label: {
            VStack(alignment: .leading, spacing: 4) {
                PosterCardView(item: item, api: vm.api, width: width, listBadge: vm.badgeFor(item))
                let nextEp = (item.next_episode?.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let airDt = ((item.air_date?.isEmpty == false ? item.air_date : item.release_date) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let epTit = (item.episode_title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !nextEp.isEmpty || !airDt.isEmpty {
                    HStack(spacing: 4) {
                        if !nextEp.isEmpty {
                            BadgeText(text: "Эп. \(nextEp)", color: PfColors.accent)
                        }
                        if !airDt.isEmpty {
                            Text(airDt)
                                .font(.system(size: 10, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(PfColors.accent)
                                .lineLimit(1)
                        }
                    }
                    .frame(width: width, alignment: .leading)
                }
                if !epTit.isEmpty {
                    Text(epTit)
                        .font(.system(size: 10.5))
                        .foregroundStyle(PfColors.textSecondary)
                        .lineLimit(1)
                        .frame(width: width, alignment: .leading)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 5. Profile 2.0: Letterboxd Top-4 + Кинодневник + Сохранённые моменты

struct ProfileTop4Card: View {
    @EnvironmentObject var vm: MainViewModel
    let items: [CatalogItem]

    var body: some View {
        let cols = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
        ]

        LiquidGlassCard(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(hexString: "#FBBF24"))
                        .frame(width: 26, height: 26)
                        .background(Color(hexString: "#FBBF24").opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Text("Топ-4 любимых")
                        .font(.system(size: 15.5, weight: .heavy))
                        .foregroundStyle(.white)
                    Spacer()
                    Text("\(min(items.count, 4)) / 4")
                        .font(.system(size: 11.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(PfColors.textSecondary)
                }

                LazyVGrid(columns: cols, spacing: 8) {
                    ForEach(0..<4, id: \.self) { idx in
                        if idx < items.count {
                            let it = items[idx]
                            Button {
                                vm.openDetail(it)
                            } label: {
                                VStack(spacing: 4) {
                                    FallbackAsyncImage(
                                        primaryUrl: vm.api.resolveImageUrl(it.nonEmptyPoster, item: it, width: 280),
                                        fallbackUrl: vm.api.resolveImageUrl(it.nonEmptyBackdrop, item: it, width: 280)
                                    )
                                    .aspectRatio(2.0 / 3.0, contentMode: .fill)
                                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .stroke(Color(hexString: "#FBBF24").opacity(0.45), lineWidth: 1)
                                    )
                                    Text(it.displayTitle)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                        } else {
                            VStack(spacing: 5) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(Color.white.opacity(0.05))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                                .foregroundStyle(Color.white.opacity(0.18))
                                        )
                                    Image(systemName: "pin")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(Color.white.opacity(0.24))
                                }
                                .aspectRatio(2.0 / 3.0, contentMode: .fit)
                                Text("Пусто")
                                    .font(.system(size: 10))
                                    .foregroundStyle(PfColors.textSecondary.opacity(0.6))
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

struct ProfileDiarySection: View {
    @EnvironmentObject var vm: MainViewModel
    let entries: [DiaryEntry]

    private func statusLabel(_ st: String?) -> String {
        switch st ?? "" {
        case "watching": return "Смотрю"
        case "planned": return "В планах"
        case "completed": return "Просмотрено"
        case "rewatching": return "Пересматриваю"
        case "on_hold": return "Отложено"
        case "dropped": return "Брошено"
        default: return ""
        }
    }

    var body: some View {
        if entries.isEmpty {
            Text("Кинодневник пока пуст — отмечайте просмотренные фильмы, сериалы и аниме с заметками и оценками.")
                .font(.system(size: 13.5))
                .foregroundStyle(PfColors.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 28)
        } else {
            LazyVStack(spacing: 10) {
                ForEach(entries) { entry in
                    let cat = entry.toCatalogItem()
                    Button {
                        vm.openDetail(cat)
                    } label: {
                        LiquidGlassCard(cornerRadius: 16) {
                            HStack(alignment: .top, spacing: 11) {
                                FallbackAsyncImage(
                                    primaryUrl: vm.api.resolveImageUrl(entry.poster, item: cat, width: 200),
                                    fallbackUrl: nil
                                )
                                .frame(width: 48, height: 70)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        if let dt = entry.date, !dt.isEmpty {
                                            Text(dt)
                                                .font(.system(size: 10.5, weight: .bold))
                                                .monospacedDigit()
                                                .foregroundStyle(PfColors.accent)
                                        }
                                        let stLbl = statusLabel(entry.status)
                                        if !stLbl.isEmpty {
                                            BadgeText(text: stLbl, color: Color.white.opacity(0.45))
                                        }
                                        Spacer()
                                        if let sc = entry.score, sc > 0 {
                                            HStack(spacing: 3) {
                                                Image(systemName: "star.fill")
                                                    .font(.system(size: 9))
                                                    .foregroundStyle(Color(hexString: "#FBBF24"))
                                                Text("\(sc)")
                                                    .font(.system(size: 11, weight: .heavy))
                                                    .monospacedDigit()
                                                    .foregroundStyle(.white)
                                            }
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2.5)
                                            .background(Color(hexString: "#FBBF24").opacity(0.20), in: Capsule())
                                        }
                                    }

                                    Text(cat.displayTitle)
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)

                                    if let nt = entry.note?.trimmingCharacters(in: .whitespacesAndNewlines), !nt.isEmpty {
                                        Text(nt)
                                            .font(.system(size: 12))
                                            .foregroundStyle(PfColors.textSecondary)
                                            .multilineTextAlignment(.leading)
                                            .lineLimit(3)
                                    }
                                }
                            }
                            .padding(11)
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                }
            }
        }
    }
}

struct ProfileMomentsSection: View {
    @EnvironmentObject var vm: MainViewModel
    let moments: [SavedMomentItem]

    var body: some View {
        if moments.isEmpty {
            Text("Сохранённых моментов пока нет — нажимайте «Сцена» в плеере, чтобы запоминать любимые цитаты и таймкоды.")
                .font(.system(size: 13.5))
                .foregroundStyle(PfColors.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 28)
        } else {
            LazyVStack(spacing: 12) {
                ForEach(moments) { m in
                    let cat = m.toCatalogItem()
                    LiquidGlassCard(cornerRadius: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top, spacing: 11) {
                                FallbackAsyncImage(
                                    primaryUrl: vm.api.resolveImageUrl(m.backdrop ?? m.poster, item: cat, width: 320),
                                    fallbackUrl: vm.api.resolveImageUrl(m.poster, item: cat, width: 220)
                                )
                                .frame(width: 86, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 0.9))

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(cat.displayTitle)
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)

                                    HStack(spacing: 6) {
                                        if let ep = m.episode_num, ep > 0 {
                                            BadgeText(text: "Эп. \(ep)", color: Color(hexString: "#A855F7"))
                                        }
                                        HStack(spacing: 4) {
                                            Image(systemName: "clock.fill")
                                                .font(.system(size: 9))
                                            Text(formatSecondsClock(m.position_sec ?? 0))
                                                .font(.system(size: 10.5, weight: .heavy))
                                                .monospacedDigit()
                                        }
                                        .foregroundStyle(Color(hexString: "#7DD3FC"))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(PfColors.accent.opacity(0.20), in: Capsule())
                                    }
                                }

                                Spacer()

                                Button {
                                    vm.deleteSavedMoment(id: m.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Color(hexString: "#FCA5A5"))
                                        .frame(width: 30, height: 30)
                                        .background(Color(hexString: "#EF4444").opacity(0.16), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }

                            if let q = m.quote?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty {
                                Text("«\(q)»")
                                    .font(.system(size: 13, weight: .semibold))
                                    .italic()
                                    .foregroundStyle(.white.opacity(0.92))
                            }

                            if let nt = m.note?.trimmingCharacters(in: .whitespacesAndNewlines), !nt.isEmpty {
                                Text(nt)
                                    .font(.system(size: 12))
                                    .foregroundStyle(PfColors.textSecondary)
                            }

                            Button {
                                vm.openSavedMoment(m)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 11, weight: .bold))
                                    Text("Открыть на \(formatSecondsClock(m.position_sec ?? 0))")
                                        .font(.system(size: 12.5, weight: .bold))
                                        .monospacedDigit()
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(PfColors.accent.opacity(0.84), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(12)
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }
}
