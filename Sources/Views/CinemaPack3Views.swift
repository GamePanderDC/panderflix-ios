import SwiftUI
import AVFoundation
import UIKit

// MARK: - 1. Flow Reels ("Поток") Full-Screen Vertical Swipe Feed

private final class FlowTrailerHostUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

private struct FlowTrailerVideoLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> FlowTrailerHostUIView {
        let v = FlowTrailerHostUIView()
        v.backgroundColor = .clear
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: FlowTrailerHostUIView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        uiView.playerLayer.videoGravity = .resizeAspectFill
    }
}

struct FlowReelsView: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var currentIdx: Int = 0
    @State private var isMuted: Bool = true

    private let flowTypes: [(key: String, label: String)] = [
        ("all", "Всё"),
        ("movie", "Фильмы"),
        ("series", "Сериалы"),
        ("anime", "Аниме"),
    ]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if vm.flowLoading && vm.flowItems.isEmpty {
                VStack(spacing: 14) {
                    ProgressView()
                        .tint(PfColors.accent)
                        .scaleEffect(1.3)
                    Text("Загружаем «Поток»…")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PfColors.textSecondary)
                }
            } else if vm.flowItems.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "play.rectangle.on.rectangle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(PfColors.accent)
                    Text("В этом разделе пока пусто")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                    GlassPillButton(title: "Обновить", icon: "arrow.clockwise", primary: true) {
                        Task { await vm.loadFlow(force: true) }
                    }
                }
            } else {
                GeometryReader { geo in
                    let w = max(1, geo.size.width)
                    let h = max(1, geo.size.height)
                    TabView(selection: $currentIdx) {
                        ForEach(Array(vm.flowItems.enumerated()), id: \.element.id) { idx, reel in
                            FlowReelPage(
                                reel: reel,
                                isActive: idx == currentIdx,
                                isMuted: $isMuted,
                                onPlay: {
                                    let cat = reel.toCatalogItem()
                                    dismiss()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                        vm.quickPlaySmart(cat)
                                    }
                                },
                                onOpenDetail: {
                                    let cat = reel.toCatalogItem()
                                    dismiss()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                        vm.openDetail(cat)
                                    }
                                }
                            )
                            .frame(width: w, height: h)
                            .rotationEffect(.degrees(-90))
                            .tag(idx)
                        }
                    }
                    .frame(width: h, height: w)
                    .rotationEffect(.degrees(90), anchor: .center)
                    .position(x: w / 2, y: h / 2)
                    .tabViewStyle(.page(indexDisplayMode: .never))
                }
                .ignoresSafeArea()
            }

            // Top Floating Navigation & Filter Pills
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().stroke(Color.white.opacity(0.24), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 6) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color(hexString: "#38BDF8"))
                        Text("Поток")
                            .font(.system(size: 19, weight: .heavy))
                            .foregroundStyle(.white)
                        if vm.kidsMode {
                            Text("ДЕТИ")
                                .font(.system(size: 9.5, weight: .heavy))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color(hexString: "#10B981").opacity(0.88), in: Capsule())
                        }
                    }

                    Spacer()

                    if !vm.flowItems.isEmpty {
                        Text("\(min(currentIdx + 1, vm.flowItems.count)) / \(vm.flowItems.count)")
                            .font(.system(size: 11.5, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.88))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.20), lineWidth: 0.9))
                    }
                }
                .padding(.horizontal, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(flowTypes, id: \.key) { ft in
                            let active = vm.flowType == ft.key
                            Button {
                                currentIdx = 0
                                Task { await vm.loadFlow(type: ft.key, force: true) }
                            } label: {
                                Text(ft.label)
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 6.5)
                                    .background(
                                        Capsule().fill(active ? PfColors.accent.opacity(0.90) : Color.black.opacity(0.45))
                                    )
                                    .overlay(
                                        Capsule().stroke(active ? Color.white.opacity(0.55) : Color.white.opacity(0.22), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                Spacer()
            }
            .padding(.top, 10)
        }
        .onAppear {
            if vm.flowItems.isEmpty {
                Task { await vm.loadFlow(force: true) }
            }
        }
        .onChange(of: vm.flowItems.count) { cnt in
            if currentIdx >= cnt { currentIdx = 0 }
        }
    }
}

private struct FlowReelPage: View {
    @EnvironmentObject var vm: MainViewModel
    let reel: FlowReelItem
    let isActive: Bool
    @Binding var isMuted: Bool
    let onPlay: () -> Void
    let onOpenDetail: () -> Void

    @State private var trailerPlayer: AVPlayer? = nil
    @State private var trailerReady: Bool = false
    @State private var trailerTask: Task<Void, Never>? = nil
    @State private var loopObserver: NSObjectProtocol? = nil

    private var catalogItem: CatalogItem { reel.toCatalogItem() }

    private var shareUrl: URL? {
        let encUid = reel.stableUid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? reel.stableUid
        return URL(string: "https://kino.gamepander.ru/watch/\(encUid)")
    }

    var body: some View {
        let cat = catalogItem
        let isFav = vm.isFavorited(cat)
        let isPlanned = vm.badgeFor(cat)?.status == "planned"

        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                // Full-bleed Backdrop / Poster
                FallbackAsyncImage(
                    primaryUrl: vm.api.resolveImageUrl(reel.backdrop ?? reel.poster, item: cat, width: 1440),
                    fallbackUrl: vm.api.resolveImageUrl(reel.poster, item: cat, width: 900)
                )
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()

                // Optional Muted Trailer Video Layer (AVPlayer, NO MetalEnhancerView)
                if let tp = trailerPlayer, trailerReady {
                    FlowTrailerVideoLayer(player: tp)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .transition(.opacity)
                }

                // Cinematic Top + Bottom Readability Scrims
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [Color.black.opacity(0.72), Color.black.opacity(0.22), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 155)
                    Spacer()
                    LinearGradient(
                        colors: [Color.clear, Color.black.opacity(0.55), Color.black.opacity(0.92)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: geo.size.height * 0.56)
                }
                .allowsHitTesting(false)

                // Content Overlay: Left Info + Right Floating Glass Action Rail
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 9) {
                        if let rawHook = reel.badge_hook, !pfStripEmojis(rawHook).isEmpty {
                            let hook = pfStripEmojis(rawHook)
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 10, weight: .bold))
                                    .frame(width: 20, height: 20)
                                    .background(Color.white.opacity(0.18), in: Circle())
                                Text(hook)
                                    .font(.system(size: 11.5, weight: .heavy))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.white)
                            .padding(.leading, 4)
                            .padding(.trailing, 11)
                            .padding(.vertical, 4)
                            .background(
                                LinearGradient(
                                    colors: [Color(hexString: "#A855F7").opacity(0.88), Color(hexString: "#0EA5E9").opacity(0.85)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                in: Capsule()
                            )
                            .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 0.9))
                        }

                        Text(reel.displayTitle)
                            .font(.system(size: 23, weight: .heavy))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .shadow(color: .black.opacity(0.7), radius: 6, y: 2)

                        HStack(spacing: 6) {
                            BadgeText(text: reel.typeDisplay, color: Color.white.opacity(0.55))
                            if !reel.yearText.isEmpty {
                                BadgeText(text: reel.yearText, color: Color.white.opacity(0.55))
                            }
                            if reel.numericRating > 0 {
                                BadgeText(text: "★ \(reel.ratingText)", color: Color(hexString: "#FBBF24"))
                            }
                        }

                        if let reasons = reel.reasons, !reasons.isEmpty {
                            VStack(alignment: .leading, spacing: 5) {
                                ForEach(Array(reasons.prefix(3).enumerated()), id: \.offset) { _, rsn in
                                    let cleanRsn = pfStripEmojis(rsn)
                                    if !cleanRsn.isEmpty {
                                        HStack(spacing: 6) {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 8.5, weight: .heavy))
                                                .foregroundStyle(Color(hexString: "#38BDF8"))
                                                .frame(width: 16, height: 16)
                                                .background(Color(hexString: "#38BDF8").opacity(0.20), in: Circle())
                                            Text(cleanRsn)
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(.white.opacity(0.95))
                                                .lineLimit(1)
                                        }
                                        .padding(.leading, 5)
                                        .padding(.trailing, 10)
                                        .padding(.vertical, 4)
                                        .background(.ultraThinMaterial, in: Capsule())
                                        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.8))
                                    }
                                }
                            }
                        }

                        if let ov = reel.overview?.trimmingCharacters(in: .whitespacesAndNewlines), !ov.isEmpty {
                            Text(ov)
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.84))
                                .lineLimit(3)
                                .lineSpacing(2)
                        }

                        if let genres = reel.genres, !genres.isEmpty {
                            Text(genres.prefix(4).joined(separator: " · "))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Color(hexString: "#7DD3FC"))
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // Right Floating Glass Action Rail
                    VStack(spacing: 13) {
                        if trailerReady {
                            railActionButton(
                                icon: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                                label: isMuted ? "Звук" : "Тише",
                                tint: Color.white.opacity(0.18)
                            ) {
                                isMuted.toggle()
                                trailerPlayer?.isMuted = isMuted
                            }
                        }

                        railActionButton(
                            icon: "play.fill",
                            label: "Смотреть",
                            tint: PfColors.accent,
                            glowing: true,
                            action: onPlay
                        )

                        railActionButton(
                            icon: isPlanned ? "bookmark.fill" : "bookmark",
                            label: isPlanned ? "В планах" : "В планы",
                            tint: isPlanned ? Color(hexString: "#A855F7") : Color.white.opacity(0.16)
                        ) {
                            vm.updateItemListEntry(cat, status: "planned")
                        }

                        railActionButton(
                            icon: isFav ? "heart.fill" : "heart",
                            label: "Избранное",
                            tint: isFav ? Color(hexString: "#FB7185") : Color.white.opacity(0.16)
                        ) {
                            vm.toggleFavorite(cat)
                        }

                        railActionButton(
                            icon: "info.circle.fill",
                            label: "Подробнее",
                            tint: Color.white.opacity(0.16),
                            action: onOpenDetail
                        )

                        if let sUrl = shareUrl {
                            ShareLink(item: sUrl) {
                                VStack(spacing: 4) {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.system(size: 17, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 46, height: 46)
                                        .background(.ultraThinMaterial, in: Circle())
                                        .overlay(Circle().stroke(Color.white.opacity(0.24), lineWidth: 1))
                                    Text("Поделиться")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white.opacity(0.92))
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(width: 64)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, max(32, geo.safeAreaInsets.bottom + 24))
            }
        }
        .onAppear {
            if isActive { startTrailerIfNeeded() }
        }
        .onChange(of: isActive) { active in
            if active {
                startTrailerIfNeeded()
            } else {
                teardownTrailer()
            }
        }
        .onChange(of: isMuted) { muted in
            trailerPlayer?.isMuted = muted
        }
        .onDisappear {
            teardownTrailer()
        }
    }

    @ViewBuilder
    private func railActionButton(
        icon: String,
        label: String,
        tint: Color,
        glowing: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: glowing ? 19 : 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: glowing ? 50 : 46, height: glowing ? 50 : 46)
                    .background(
                        ZStack {
                            Circle().fill(.ultraThinMaterial)
                            Circle().fill(tint.opacity(glowing ? 0.90 : 0.45))
                        }
                    )
                    .overlay(Circle().stroke(Color.white.opacity(glowing ? 0.55 : 0.25), lineWidth: 1))
                    .shadow(color: glowing ? tint.opacity(0.55) : .clear, radius: 12, y: 3)
                Text(label)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .buttonStyle(.plain)
    }

    private func startTrailerIfNeeded() {
        trailerTask?.cancel()
        if let existing = trailerPlayer {
            existing.isMuted = isMuted
            existing.play()
            return
        }
        let cat = catalogItem
        trailerTask = Task {
            try? await Task.sleep(nanoseconds: 380_000_000)
            guard !Task.isCancelled, isActive else { return }
            guard let res = try? await vm.api.resolveTrailerSources(cat) else { return }
            guard !Task.isCancelled, isActive else { return }
            let rawStr = (res.direct_hls?.isEmpty == false ? res.direct_hls : res.direct_url) ?? ""
            guard !rawStr.isEmpty else { return }
            let resolved = vm.api.resolveUrl(rawStr)
            guard let url = URL(string: resolved) else { return }

            let headers = vm.api.authHeaders()
            let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
            let item = AVPlayerItem(asset: asset)
            let p = AVPlayer(playerItem: item)
            p.isMuted = isMuted
            p.actionAtItemEnd = .none

            let obs = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime,
                object: item,
                queue: .main
            ) { _ in
                p.seek(to: .zero)
                p.play()
            }

            await MainActor.run {
                guard isActive else {
                    NotificationCenter.default.removeObserver(obs)
                    return
                }
                loopObserver = obs
                trailerPlayer = p
                withAnimation(.easeInOut(duration: 0.35)) {
                    trailerReady = true
                }
                p.play()
            }
        }
    }

    private func teardownTrailer() {
        trailerTask?.cancel()
        trailerTask = nil
        if let obs = loopObserver {
            NotificationCenter.default.removeObserver(obs)
            loopObserver = nil
        }
        trailerPlayer?.pause()
        trailerPlayer?.replaceCurrentItem(with: nil)
        trailerPlayer = nil
        trailerReady = false
    }
}

// MARK: - 2. Kids Mode Parent PIN Sheet (4-Digit Guard)

enum KidsPinSheetMode {
    case unlock
    case setup
}

struct KidsPinSheet: View {
    @Environment(\.dismiss) private var dismiss
    let mode: KidsPinSheetMode
    let currentPin: String
    let onUnlocked: () -> Void
    let onSavePin: (String) -> Void

    @State private var entered: String = ""
    @State private var firstDraft: String = ""
    @State private var confirmStep: Bool = false
    @State private var errorMsg: String? = nil

    private var titleText: String {
        switch mode {
        case .unlock: return "Выход из режима «Дети»"
        case .setup: return confirmStep ? "Повторите PIN-код" : "Родительский PIN"
        }
    }

    private var subtitleText: String {
        switch mode {
        case .unlock: return "Введите 4-значный родительский PIN"
        case .setup: return confirmStep ? "Введите 4 цифры ещё раз для подтверждения" : "Задайте 4 цифры для защиты выхода из режима «Дети»"
        }
    }

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                VStack(spacing: 22) {
                    Spacer(minLength: 8)

                    VStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(Color(hexString: "#10B981").opacity(0.22))
                                .frame(width: 58, height: 58)
                                .overlay(Circle().stroke(Color(hexString: "#34D399").opacity(0.60), lineWidth: 1.2))
                            Image(systemName: mode == .unlock ? "lock.fill" : "lock.shield.fill")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(Color(hexString: "#34D399"))
                        }
                        Text(titleText)
                            .font(.system(size: 19, weight: .heavy))
                            .foregroundStyle(.white)
                        Text(subtitleText)
                            .font(.system(size: 13))
                            .foregroundStyle(PfColors.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }

                    // 4 PIN Dots
                    HStack(spacing: 16) {
                        ForEach(0..<4, id: \.self) { idx in
                            let filled = idx < entered.count
                            Circle()
                                .fill(filled ? Color(hexString: "#34D399") : Color.white.opacity(0.14))
                                .frame(width: 16, height: 16)
                                .overlay(Circle().stroke(filled ? Color.white.opacity(0.7) : Color.white.opacity(0.28), lineWidth: 1.2))
                        }
                    }
                    .padding(.vertical, 6)

                    if let err = errorMsg {
                        Text(err)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color(hexString: "#FB7185"))
                    }

                    // 3x4 Glass Keypad
                    let padRows: [[String]] = [
                        ["1", "2", "3"],
                        ["4", "5", "6"],
                        ["7", "8", "9"],
                        ["", "0", "DEL"],
                    ]
                    VStack(spacing: 12) {
                        ForEach(padRows, id: \.self) { row in
                            HStack(spacing: 18) {
                                ForEach(row, id: \.self) { key in
                                    if key.isEmpty {
                                        Color.clear.frame(width: 68, height: 54)
                                    } else {
                                        Button {
                                            handleKey(key)
                                        } label: {
                                            Group {
                                                if key == "DEL" {
                                                    Image(systemName: "delete.left.fill")
                                                        .font(.system(size: 18, weight: .semibold))
                                                } else {
                                                    Text(key)
                                                        .font(.system(size: 22, weight: .bold))
                                                        .monospacedDigit()
                                                }
                                            }
                                            .foregroundStyle(.white)
                                            .frame(width: 68, height: 54)
                                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                    .stroke(PfColors.glassBorder, lineWidth: 1)
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }

                    if mode == .setup && !currentPin.isEmpty {
                        Button {
                            onSavePin("")
                            dismiss()
                        } label: {
                            Text("Отключить родительский PIN")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(Color(hexString: "#FB7185"))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }

                    Spacer()
                }
                .padding(.horizontal, 20)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Отмена") { dismiss() }
                    }
                }
            }
        }
    }

    private func handleKey(_ key: String) {
        errorMsg = nil
        if key == "DEL" {
            if !entered.isEmpty { entered.removeLast() }
            return
        }
        guard entered.count < 4 else { return }
        entered.append(key)
        guard entered.count == 4 else { return }

        switch mode {
        case .unlock:
            if entered == currentPin {
                onUnlocked()
                dismiss()
            } else {
                errorMsg = "Неверный PIN-код"
                entered = ""
            }
        case .setup:
            if !confirmStep {
                firstDraft = entered
                entered = ""
                confirmStep = true
            } else if entered == firstDraft {
                onSavePin(entered)
                dismiss()
            } else {
                errorMsg = "PIN-коды не совпадают — попробуйте ещё раз"
                firstDraft = ""
                entered = ""
                confirmStep = false
            }
        }
    }
}

// MARK: - 3. Detail 2.0 Editorial Insights Card ("3 причины посмотреть" + In-App Киножурнал)

struct DetailInsightsCard: View {
    let insights: TitleInsightsResponse
    let onOpenArticle: (TitleInsightArticle) -> Void
    let onOpenCollection: ((TitleInsightCollection) -> Void)?
    @Environment(\.openURL) private var openURL

    var body: some View {
        let reasons = (insights.reasons ?? []).map(pfStripEmojis).filter { !$0.isEmpty }
        let badges = (insights.badges ?? []).filter { !$0.label.isEmpty }
        let articles = insights.articles ?? []
        let collections = insights.collections ?? []
        let awards = (insights.awards ?? []).map(pfStripEmojis).filter { !$0.isEmpty }
        let soundtrack = (insights.soundtrack ?? []).filter { !(($0.url ?? "").isEmpty) || !(($0.title ?? "").isEmpty) }

        if !reasons.isEmpty || !badges.isEmpty || !articles.isEmpty || !collections.isEmpty || !awards.isEmpty || !soundtrack.isEmpty {
            LiquidGlassCard(cornerRadius: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    if !awards.isEmpty {
                        let gold = Color(hexString: "#FBBF24")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(awards.prefix(6), id: \.self) { aw in
                                    HStack(spacing: 6) {
                                        Image(systemName: "trophy.fill")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(gold)
                                            .frame(width: 20, height: 20)
                                            .background(gold.opacity(0.22), in: Circle())
                                        Text(aw)
                                            .font(.system(size: 11.5, weight: .bold))
                                            .foregroundStyle(.white)
                                    }
                                    .padding(.leading, 4)
                                    .padding(.trailing, 10)
                                    .padding(.vertical, 4)
                                    .background(gold.opacity(0.14), in: Capsule())
                                    .overlay(Capsule().stroke(gold.opacity(0.55), lineWidth: 0.9))
                                }
                            }
                        }
                    }

                    if !badges.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(badges) { b in
                                    let tint = pfToneColor(for: b.tone)
                                    let sfIcon = pfSfSymbol(for: b.icon, fallback: "sparkles")
                                    HStack(spacing: 6) {
                                        Image(systemName: sfIcon)
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(tint)
                                            .frame(width: 20, height: 20)
                                            .background(tint.opacity(0.22), in: Circle())
                                        Text(b.label)
                                            .font(.system(size: 11.5, weight: .bold))
                                            .foregroundStyle(.white)
                                    }
                                    .padding(.leading, 4)
                                    .padding(.trailing, 10)
                                    .padding(.vertical, 4)
                                    .background(.ultraThinMaterial, in: Capsule())
                                    .overlay(Capsule().stroke(tint.opacity(0.50), lineWidth: 0.9))
                                }
                            }
                        }
                    }

                    if !reasons.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 7) {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(Color(hexString: "#34D399"))
                                    .frame(width: 26, height: 26)
                                    .background(Color(hexString: "#10B981").opacity(0.20), in: Circle())
                                    .overlay(Circle().stroke(Color(hexString: "#34D399").opacity(0.45), lineWidth: 0.9))
                                Text("3 причины посмотреть")
                                    .font(.system(size: 15.5, weight: .heavy))
                                    .foregroundStyle(.white)
                            }
                            ForEach(Array(reasons.prefix(4).enumerated()), id: \.offset) { idx, r in
                                HStack(alignment: .top, spacing: 9) {
                                    Text("\(idx + 1)")
                                        .font(.system(size: 11, weight: .heavy))
                                        .monospacedDigit()
                                        .foregroundStyle(Color(hexString: "#34D399"))
                                        .frame(width: 22, height: 22)
                                        .background(Color(hexString: "#10B981").opacity(0.18), in: Circle())
                                        .overlay(Circle().stroke(Color(hexString: "#34D399").opacity(0.45), lineWidth: 0.9))
                                    Text(r)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.90))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }

                    if !articles.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 7) {
                                Image(systemName: "book.closed.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color(hexString: "#C084FC"))
                                    .frame(width: 26, height: 26)
                                    .background(Color(hexString: "#A855F7").opacity(0.20), in: Circle())
                                    .overlay(Circle().stroke(Color(hexString: "#C084FC").opacity(0.45), lineWidth: 0.9))
                                Text("Читать в Киножурнале")
                                    .font(.system(size: 14.5, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            ForEach(articles.prefix(3)) { art in
                                let cleanTag = pfStripEmojis(art.tag ?? "")
                                let cleanTitle = pfStripEmojis(art.title ?? "Статья в Киножурнале")
                                Button {
                                    onOpenArticle(art)
                                } label: {
                                    HStack(spacing: 10) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            if !cleanTag.isEmpty {
                                                Text(cleanTag.uppercased())
                                                    .font(.system(size: 9.5, weight: .heavy))
                                                    .kerning(0.5)
                                                    .foregroundStyle(Color(hexString: "#C084FC"))
                                            }
                                            Text(cleanTitle.isEmpty ? "Статья в Киножурнале" : cleanTitle)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .multilineTextAlignment(.leading)
                                                .lineLimit(2)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12.5, weight: .bold))
                                            .foregroundStyle(PfColors.accent)
                                            .frame(width: 26, height: 26)
                                            .background(PfColors.accent.opacity(0.16), in: Circle())
                                    }
                                    .padding(10)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(Color(hexString: "#A855F7").opacity(0.32), lineWidth: 0.9)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if !soundtrack.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 7) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color(hexString: "#22D3EE"))
                                    .frame(width: 26, height: 26)
                                    .background(Color(hexString: "#06B6D4").opacity(0.20), in: Circle())
                                    .overlay(Circle().stroke(Color(hexString: "#22D3EE").opacity(0.45), lineWidth: 0.9))
                                Text("Саундтрек и OST")
                                    .font(.system(size: 14.5, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(soundtrack.prefix(6)) { tr in
                                        let trTitle = pfStripEmojis(tr.title ?? tr.query ?? "Саундтрек")
                                        Button {
                                            if let rawUrl = tr.url?.trimmingCharacters(in: .whitespacesAndNewlines),
                                               !rawUrl.isEmpty,
                                               let dest = URL(string: rawUrl) {
                                                openURL(dest)
                                            }
                                        } label: {
                                            HStack(spacing: 6) {
                                                Image(systemName: "headphones")
                                                    .font(.system(size: 11, weight: .bold))
                                                    .foregroundStyle(Color(hexString: "#22D3EE"))
                                                Text(trTitle.isEmpty ? "OST" : trTitle)
                                                    .font(.system(size: 12, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)
                                                Image(systemName: "arrow.up.right")
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .foregroundStyle(PfColors.textSecondary)
                                            }
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 7)
                                            .background(Color(hexString: "#06B6D4").opacity(0.15), in: Capsule())
                                            .overlay(Capsule().stroke(Color(hexString: "#22D3EE").opacity(0.45), lineWidth: 0.9))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }

                    if !collections.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(collections.prefix(6)) { col in
                                    Button {
                                        onOpenCollection?(col)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "square.grid.2x2.fill")
                                                .font(.system(size: 10))
                                                .foregroundStyle(PfColors.accent)
                                            Text(pfStripEmojis(col.title ?? col.id))
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(.white)
                                            if let c = col.count, c > 0 {
                                                Text("(\(c))")
                                                    .font(.system(size: 10.5))
                                                    .monospacedDigit()
                                                    .foregroundStyle(PfColors.textSecondary)
                                            }
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Color.white.opacity(0.08), in: Capsule())
                                        .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 0.9))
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

// MARK: - 3b. In-App Liquid Glass Киножурнал Article Reader Sheet

struct JournalArticleSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss
    let articleRef: TitleInsightArticle
    let onSelectTitle: (CatalogItem) -> Void

    @State private var loading: Bool = true
    @State private var article: JournalArticleDetail? = nil
    @State private var errorText: String? = nil

    private var resolvedSlug: String {
        if let s = articleRef.slug?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
            return s
        }
        if let u = articleRef.url?.trimmingCharacters(in: .whitespacesAndNewlines), !u.isEmpty {
            return u.split(separator: "/").last.map(String.init) ?? ""
        }
        return ""
    }

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                Group {
                    if loading {
                        VStack(spacing: 12) {
                            ProgressView()
                                .tint(PfColors.accent)
                                .scaleEffect(1.25)
                            Text("Загружаем статью Киножурнала…")
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(PfColors.textSecondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let art = article {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                // Hero Cover Stage
                                if let cov = art.cover_url, !cov.isEmpty,
                                   let covUrl = vm.api.resolveImageUrl(cov, width: 1400) {
                                    ZStack(alignment: .bottomLeading) {
                                        AsyncImage(url: covUrl) { phase in
                                            switch phase {
                                            case .success(let img):
                                                img.resizable().scaledToFill()
                                            default:
                                                LinearGradient(
                                                    colors: [Color(hexString: "#1E1B4B"), Color(hexString: "#0F172A")],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            }
                                        }
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 210)
                                        .clipped()

                                        LinearGradient(
                                            colors: [Color.clear, Color.black.opacity(0.45), PfColors.bgTop.opacity(0.96)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                        .frame(height: 210)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                                            .stroke(PfColors.glassBorder, lineWidth: 1)
                                    )
                                }

                                // Editorial Meta Pills
                                HStack(spacing: 8) {
                                    let cleanTag = pfStripEmojis(art.tag ?? art.category ?? "Киножурнал")
                                    if !cleanTag.isEmpty {
                                        HStack(spacing: 5) {
                                            Image(systemName: "book.closed.fill")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(Color(hexString: "#C084FC"))
                                            Text(cleanTag)
                                                .font(.system(size: 11, weight: .heavy))
                                                .foregroundStyle(.white)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color(hexString: "#A855F7").opacity(0.24), in: Capsule())
                                        .overlay(Capsule().stroke(Color(hexString: "#C084FC").opacity(0.55), lineWidth: 0.9))
                                    }

                                    if let mins = art.read_min, mins > 0 {
                                        HStack(spacing: 4) {
                                            Image(systemName: "clock")
                                                .font(.system(size: 10.5, weight: .semibold))
                                            Text("\(mins) мин чтения")
                                                .font(.system(size: 11, weight: .semibold))
                                                .monospacedDigit()
                                        }
                                        .foregroundStyle(PfColors.textSecondary)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(Color.white.opacity(0.08), in: Capsule())
                                    }

                                    if let dt = art.date, !dt.isEmpty {
                                        Text(dt)
                                            .font(.system(size: 11, weight: .medium))
                                            .monospacedDigit()
                                            .foregroundStyle(PfColors.textSecondary)
                                    }
                                }

                                Text(pfStripEmojis(art.title ?? articleRef.title ?? "Киножурнал"))
                                    .font(.system(size: 22, weight: .heavy))
                                    .foregroundStyle(.white)
                                    .fixedSize(horizontal: false, vertical: true)

                                if let lead = art.lead, !pfStripEmojis(lead).isEmpty {
                                    Text(pfStripEmojis(lead))
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.90))
                                        .lineSpacing(4)
                                        .fixedSize(horizontal: false, vertical: true)
                                }

                                // Editorial Sections
                                if let secs = art.sections, !secs.isEmpty {
                                    ForEach(secs) { sec in
                                        LiquidGlassCard(cornerRadius: 18) {
                                            VStack(alignment: .leading, spacing: 8) {
                                                if let h = sec.heading, !pfStripEmojis(h).isEmpty {
                                                    Text(pfStripEmojis(h))
                                                        .font(.system(size: 16.5, weight: .bold))
                                                        .foregroundStyle(.white)
                                                        .fixedSize(horizontal: false, vertical: true)
                                                }
                                                if let b = sec.body, !pfStripEmojis(b).isEmpty {
                                                    Text(pfStripEmojis(b))
                                                        .font(.system(size: 14.5))
                                                        .foregroundStyle(.white.opacity(0.86))
                                                        .lineSpacing(4)
                                                        .fixedSize(horizontal: false, vertical: true)
                                                }
                                            }
                                            .padding(14)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                    }
                                }

                                // Mentioned Titles inside Article
                                if let mentioned = art.items, !mentioned.isEmpty {
                                    VStack(alignment: .leading, spacing: 10) {
                                        HStack(spacing: 7) {
                                            Image(systemName: "film.stack.fill")
                                                .font(.system(size: 13, weight: .bold))
                                                .foregroundStyle(PfColors.accent)
                                                .frame(width: 26, height: 26)
                                                .background(PfColors.accent.opacity(0.20), in: Circle())
                                            Text("Упомянуто в статье (\(mentioned.count))")
                                                .font(.system(size: 16, weight: .bold))
                                                .foregroundStyle(.white)
                                        }

                                        ScrollView(.horizontal, showsIndicators: false) {
                                            HStack(alignment: .top, spacing: 12) {
                                                ForEach(mentioned, id: \.stableUid) { mItem in
                                                    Button {
                                                        dismiss()
                                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                                            onSelectTitle(mItem)
                                                        }
                                                    } label: {
                                                        PosterCardView(
                                                            item: mItem,
                                                            api: vm.api,
                                                            width: 118,
                                                            listBadge: vm.badgeFor(mItem)
                                                        )
                                                    }
                                                    .buttonStyle(.plain)
                                                }
                                            }
                                        }
                                    }
                                    .padding(.top, 4)
                                }
                            }
                            .padding(16)
                            .padding(.bottom, 24)
                        }
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "book.closed")
                                .font(.system(size: 36))
                                .foregroundStyle(PfColors.textSecondary)
                            Text(errorText ?? "Не удалось загрузить статью")
                                .font(.system(size: 14))
                                .foregroundStyle(PfColors.textSecondary)
                                .multilineTextAlignment(.center)
                            GlassPillButton(title: "Повторить", icon: "arrow.clockwise", primary: true) {
                                Task { await loadArticle() }
                            }
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .navigationTitle("Киножурнал")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Готово") { dismiss() }
                            .fontWeight(.bold)
                    }
                }
            }
        }
        .task {
            await loadArticle()
        }
    }

    private func loadArticle() async {
        let slug = resolvedSlug
        guard !slug.isEmpty else {
            loading = false
            errorText = "Ссылка на статью не найдена"
            return
        }
        loading = true
        errorText = nil
        do {
            let res = try await vm.api.fetchJournalArticle(slug: slug)
            article = res.article
            if res.article == nil {
                errorText = "Статья не найдена"
            }
        } catch {
            errorText = error.localizedDescription
        }
        loading = false
    }
}

// MARK: - 4. Spoiler-Safe Recap Sheet ("Что было ранее")

struct RecapSheetView: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss
    let item: CatalogItem
    @State var season: Int
    @State var episode: Int

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // Episode / Season Controls
                        LiquidGlassCard(cornerRadius: 18) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Я остановился на:")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(PfColors.textSecondary)
                                HStack(spacing: 12) {
                                    HStack(spacing: 8) {
                                        Text("Сезон")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(.white)
                                        Button {
                                            if season > 1 {
                                                season -= 1
                                                vm.loadDetailRecap(for: item, season: season, episode: episode)
                                            }
                                        } label: {
                                            Image(systemName: "minus.circle.fill").foregroundStyle(PfColors.accent)
                                        }
                                        .buttonStyle(.plain)
                                        Text("\(season)")
                                            .font(.system(size: 14, weight: .heavy))
                                            .monospacedDigit()
                                            .foregroundStyle(.white)
                                            .frame(minWidth: 20)
                                        Button {
                                            season += 1
                                            vm.loadDetailRecap(for: item, season: season, episode: episode)
                                        } label: {
                                            Image(systemName: "plus.circle.fill").foregroundStyle(PfColors.accent)
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    Spacer()

                                    HStack(spacing: 8) {
                                        Text("Серия")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(.white)
                                        Button {
                                            if episode > 1 {
                                                episode -= 1
                                                vm.loadDetailRecap(for: item, season: season, episode: episode)
                                            }
                                        } label: {
                                            Image(systemName: "minus.circle.fill").foregroundStyle(PfColors.accent)
                                        }
                                        .buttonStyle(.plain)
                                        Text("\(episode)")
                                            .font(.system(size: 14, weight: .heavy))
                                            .monospacedDigit()
                                            .foregroundStyle(.white)
                                            .frame(minWidth: 24)
                                        Button {
                                            episode += 1
                                            vm.loadDetailRecap(for: item, season: season, episode: episode)
                                        } label: {
                                            Image(systemName: "plus.circle.fill").foregroundStyle(PfColors.accent)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .padding(13)
                        }

                        if vm.detailRecapLoading {
                            HStack {
                                Spacer()
                                VStack(spacing: 10) {
                                    ProgressView().tint(PfColors.accent).scaleEffect(1.2)
                                    Text("Собираем краткий пересказ без спойлеров…")
                                        .font(.system(size: 13))
                                        .foregroundStyle(PfColors.textSecondary)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 40)
                        } else if let rec = vm.detailRecap {
                            if let safeUpto = rec.spoiler_safe_upto, safeUpto > 0 {
                                HStack(spacing: 6) {
                                    Image(systemName: "checkmark.shield.fill")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(Color(hexString: "#34D399"))
                                    Text("Без спойлеров — события до серии \(safeUpto)")
                                        .font(.system(size: 12.5, weight: .bold))
                                        .foregroundStyle(Color(hexString: "#34D399"))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Color(hexString: "#10B981").opacity(0.16), in: Capsule())
                                .overlay(Capsule().stroke(Color(hexString: "#34D399").opacity(0.45), lineWidth: 1))
                            }

                            if let intro = rec.intro, !intro.isEmpty {
                                LiquidGlassCard(cornerRadius: 16) {
                                    Text(intro)
                                        .font(.system(size: 13.5))
                                        .foregroundStyle(.white.opacity(0.90))
                                        .lineSpacing(3)
                                        .padding(13)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }

                            if let bullets = rec.bullets, !bullets.isEmpty {
                                ForEach(bullets) { b in
                                    LiquidGlassCard(cornerRadius: 16) {
                                        VStack(alignment: .leading, spacing: 5) {
                                            HStack(spacing: 7) {
                                                if let epN = b.ep, epN > 0 {
                                                    Text("Эп. \(epN)")
                                                        .font(.system(size: 11, weight: .heavy))
                                                        .monospacedDigit()
                                                        .foregroundStyle(.white)
                                                        .padding(.horizontal, 8)
                                                        .padding(.vertical, 3)
                                                        .background(PfColors.accent.opacity(0.85), in: Capsule())
                                                }
                                                if let nm = b.name, !nm.isEmpty {
                                                    Text(nm)
                                                        .font(.system(size: 14, weight: .bold))
                                                        .foregroundStyle(.white)
                                                }
                                            }
                                            if let sum = b.summary, !sum.isEmpty {
                                                Text(sum)
                                                    .font(.system(size: 13))
                                                    .foregroundStyle(.white.opacity(0.84))
                                                    .lineSpacing(2)
                                            }
                                        }
                                        .padding(13)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }

                            if let note = rec.note, !note.isEmpty {
                                Text(note)
                                    .font(.system(size: 12))
                                    .foregroundStyle(PfColors.textSecondary)
                                    .padding(.horizontal, 4)
                            }
                        } else {
                            Text("Пересказ для выбранной серии пока недоступен.")
                                .font(.system(size: 13.5))
                                .foregroundStyle(PfColors.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 32)
                        }
                    }
                    .padding(16)
                }
                .navigationTitle("Что было ранее")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Готово") { dismiss() }
                            .fontWeight(.bold)
                    }
                }
            }
        }
        .onAppear {
            vm.loadDetailRecap(for: item, season: season, episode: episode)
        }
    }
}

// MARK: - 5. Handoff 2.0 Device Picker Sheet

struct HandoffDevicePickerSheet: View {
    @EnvironmentObject var vm: MainViewModel
    let launch: PlayerLaunch
    let posSec: Double
    let onSendToDevice: (String?) -> Void
    var onCastConnectDevice: ((PanderConnectDevice) -> Void)? = nil
    let onDismiss: () -> Void

    private var activeVoiceLabel: String {
        if !launch.embedStudio.isEmpty { return launch.embedStudio }
        if let aniName = launch.aniliberty?.name, !aniName.isEmpty { return aniName }
        if let tr = launch.audioTracks.first(where: { $0.resolvedIndex == launch.audioIndex }) {
            return (tr.title?.isEmpty == false) ? tr.title! : tr.displayLabel
        }
        return ""
    }

    private var isPv4kActive: Bool {
        launch.isOnlineGpu || launch.transcodeQuality.lowercased() == "4k"
    }

    private func formatAge(_ ageSec: Int?) -> String {
        guard let a = ageSec, a >= 0 else { return "недавно" }
        if a < 45 { return "сейчас" }
        if a < 3600 { return "\(max(1, a / 60)) мин назад" }
        return "\(max(1, a / 3600)) ч назад"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Transfer Summary Card
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Image(systemName: "tv.and.hifispeaker.fill")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(PfColors.accent)
                                .frame(width: 38, height: 38)
                                .background(PfColors.accent.opacity(0.20), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(launch.title)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text("Таймкод: \(formatSecondsClock(posSec))" + (launch.episodeNum.map { " · Серия \($0)" } ?? ""))
                                    .font(.system(size: 12, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                            Spacer()
                        }

                        HStack(spacing: 6) {
                            if !activeVoiceLabel.isEmpty {
                                BadgeText(text: "Озвучка: \(activeVoiceLabel)", color: PfColors.accent)
                            }
                            if isPv4kActive {
                                BadgeText(text: "PanderVision 4K", color: Color(hexString: "#34D399"))
                            }
                        }
                    }
                    .padding(14)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))

                    // PanderConnect Online Devices (v3.1.0)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            HStack(spacing: 6) {
                                Image(systemName: "dot.radiowaves.left.and.right")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(PfColors.accent)
                                Text("PanderConnect · Устройства онлайн")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                            Spacer()
                            if vm.connectDevicesLoading {
                                ProgressView().tint(PfColors.accent).scaleEffect(0.8)
                            }
                        }
                        .padding(.horizontal, 4)

                        if !vm.connectDevicesLoading && vm.connectDevices.isEmpty {
                            Text("Другие устройства с открытым PanderFlix появятся здесь автоматически.")
                                .font(.system(size: 12.5))
                                .foregroundStyle(PfColors.textSecondary)
                                .padding(13)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 0.8))
                        } else if !vm.connectDevices.isEmpty {
                            VStack(spacing: 0) {
                                ForEach(vm.connectDevices) { dev in
                                    Button {
                                        if let cb = onCastConnectDevice {
                                            cb(dev)
                                        } else {
                                            vm.castToConnectDevice(dev, launch: launch, posSec: posSec)
                                            onDismiss()
                                        }
                                    } label: {
                                        HStack(spacing: 12) {
                                            ZStack(alignment: .topTrailing) {
                                                Image(systemName: dev.platformSymbol)
                                                    .font(.system(size: 16, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .frame(width: 36, height: 36)
                                                    .background(PfColors.accent.opacity(0.24), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                                Circle()
                                                    .fill(Color(hexString: "#34D399"))
                                                    .frame(width: 9, height: 9)
                                                    .offset(x: 2, y: -2)
                                            }
                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 6) {
                                                    Text(dev.displayName)
                                                        .font(.system(size: 14.5, weight: .bold))
                                                        .foregroundStyle(.white)
                                                    Text("ONLINE")
                                                        .font(.system(size: 9, weight: .heavy))
                                                        .foregroundStyle(Color(hexString: "#34D399"))
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(Color(hexString: "#10B981").opacity(0.20), in: Capsule())
                                                }
                                                let subParts: [String] = [
                                                    (dev.active_title?.isEmpty == false ? dev.active_title : nil),
                                                    (dev.platform?.isEmpty == false ? dev.platform?.uppercased() : nil),
                                                    formatAge(dev.age_sec),
                                                ].compactMap { $0 }
                                                Text(subParts.joined(separator: " · "))
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(PfColors.textSecondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            Image(systemName: "paperplane.fill")
                                                .font(.system(size: 13, weight: .bold))
                                                .foregroundStyle(PfColors.accent)
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 12)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
                        }
                    }

                    // Active Devices List
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Активные устройства")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(PfColors.textSecondary)
                            Spacer()
                            if vm.remoteSessionsLoading {
                                ProgressView().tint(PfColors.accent).scaleEffect(0.8)
                            }
                        }
                        .padding(.horizontal, 4)

                        if !vm.remoteSessionsLoading && vm.remoteSessions.isEmpty {
                            Text("Нет активных устройств в сети — можно отправить общий Handoff для ТВ и браузера.")
                                .font(.system(size: 13))
                                .foregroundStyle(PfColors.textSecondary)
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        } else {
                            VStack(spacing: 0) {
                                ForEach(vm.remoteSessions) { sess in
                                    let devName = (sess.device?.isEmpty == false) ? sess.device! : "Устройство"
                                    let isLive = sess.live == true
                                    Button {
                                        onSendToDevice(devName)
                                    } label: {
                                        HStack(spacing: 12) {
                                            ZStack(alignment: .topTrailing) {
                                                Image(systemName: devName.lowercased().contains("tv") || devName.lowercased().contains("тв") ? "tv.fill" : "display")
                                                    .font(.system(size: 16, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .frame(width: 36, height: 36)
                                                    .background(PfColors.accent.opacity(0.22), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                                if isLive {
                                                    Circle()
                                                        .fill(Color(hexString: "#34D399"))
                                                        .frame(width: 9, height: 9)
                                                        .offset(x: 2, y: -2)
                                                }
                                            }
                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 6) {
                                                    Text(devName)
                                                        .font(.system(size: 14.5, weight: .bold))
                                                        .foregroundStyle(.white)
                                                    if isLive {
                                                        Text("ONLINE")
                                                            .font(.system(size: 9, weight: .heavy))
                                                            .foregroundStyle(Color(hexString: "#34D399"))
                                                            .padding(.horizontal, 6)
                                                            .padding(.vertical, 2)
                                                            .background(Color(hexString: "#10B981").opacity(0.20), in: Capsule())
                                                    }
                                                }
                                                let sub = (sess.title?.isEmpty == false ? "\(sess.title!) · " : "") + formatAge(sess.age_sec)
                                                Text(sub)
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(PfColors.textSecondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            Image(systemName: "paperplane.fill")
                                                .font(.system(size: 13, weight: .bold))
                                                .foregroundStyle(PfColors.accent)
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 12)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
                        }
                    }

                    // Broadcast Fallback Button
                    Button {
                        onSendToDevice(nil)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .font(.system(size: 14, weight: .bold))
                            Text("Отправить на любое устройство (ТВ / Браузер)")
                                .font(.system(size: 13.5, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(PfColors.accent.opacity(0.88), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.42), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .navigationTitle("Передать на устройство")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Обновить") {
                        Task {
                            await vm.loadConnectDevices()
                            await vm.loadRemoteSessions()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Закрыть") { onDismiss() }
                        .fontWeight(.bold)
                }
            }
        }
        .onAppear {
            Task {
                await vm.loadConnectDevices()
                await vm.loadRemoteSessions()
            }
        }
    }
}
