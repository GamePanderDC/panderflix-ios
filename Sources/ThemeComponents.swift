import SwiftUI

enum PfColors {
    static let bgTop = Color(red: 0.04, green: 0.06, blue: 0.11)
    static let bgBottom = Color(red: 0.02, green: 0.03, blue: 0.06)
    static let accent = Color(red: 0.22, green: 0.64, blue: 1.0)
    static let glassBg = Color.white.opacity(0.08)
    static let glassBorder = Color.white.opacity(0.20)
    static let textSecondary = Color.white.opacity(0.68)
}

struct LiquidGlassBackdrop<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        ZStack {
            LinearGradient(colors: [PfColors.bgTop, PfColors.bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            content
        }
    }
}

struct LiquidGlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 20
    let content: Content
    init(cornerRadius: CGFloat = 20, @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    var body: some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(PfColors.glassBorder, lineWidth: 1)
            )
    }
}

struct GlassPillButton: View {
    let title: String
    var icon: String? = nil
    var primary: Bool = false
    var activeTint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 13, weight: .semibold)) }
                Text(title)
                    .font(.system(size: 13.5, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(
                    activeTint?.opacity(0.32) ?? (primary ? PfColors.accent.opacity(0.85) : Color.white.opacity(0.11))
                )
            )
            .overlay(
                Capsule().stroke(
                    activeTint?.opacity(0.75) ?? (primary ? Color.white.opacity(0.45) : PfColors.glassBorder),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
    }
}

/// AsyncImage with automatic fallback from primary (e.g. backdrop) to secondary (poster).
struct FallbackAsyncImage: View {
    let primaryUrl: URL?
    let fallbackUrl: URL?

    var body: some View {
        if let pUrl = primaryUrl {
            AsyncImage(url: pUrl) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure:
                    if let fUrl = fallbackUrl, fUrl != pUrl {
                        AsyncImage(url: fUrl) { fbPhase in
                            switch fbPhase {
                            case .success(let fbImg):
                                fbImg.resizable().scaledToFill()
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
                    image.resizable().scaledToFill()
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
                colors: [Color.white.opacity(0.10), Color.white.opacity(0.04)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "film")
                .font(.system(size: 24))
                .foregroundStyle(.white.opacity(0.28))
        }
    }
}

struct PosterCardView: View {
    let item: CatalogItem
    let api: PanderFlixAPI
    var width: CGFloat = 128
    var listBadge: ListBadgeInfo? = nil
    var wideAspect: Bool = false
    var onQuickPlay: (() -> Void)? = nil

    private var leftBadge: (text: String, icon: String, color: Color)? {
        if let stLbl = listBadge?.shortLabel, !stLbl.isEmpty {
            let icon: String
            let col: Color
            switch listBadge?.status ?? "" {
            case "watching":
                icon = "play.circle.fill"
                col = Color(red: 0.04, green: 0.52, blue: 1.0)
            case "rewatching":
                icon = "arrow.triangle.2.circlepath"
                col = Color(red: 0.04, green: 0.52, blue: 1.0)
            case "completed":
                icon = "checkmark.circle.fill"
                col = Color(red: 0.06, green: 0.72, blue: 0.51)
            case "planned":
                icon = "bookmark.fill"
                col = Color(red: 0.55, green: 0.36, blue: 0.96)
            case "on_hold":
                icon = "pause.circle.fill"
                col = Color(red: 0.22, green: 0.74, blue: 0.97)
            case "dropped":
                icon = "xmark.circle.fill"
                col = Color(red: 0.94, green: 0.27, blue: 0.27)
            default:
                icon = "play.circle.fill"
                col = Color(red: 0.04, green: 0.52, blue: 1.0)
            }
            return (stLbl, icon, col)
        }
        if let lid = item.local_id, !lid.isEmpty {
            return ("Локально", "externaldrive.fill", Color(red: 0.06, green: 0.72, blue: 0.51))
        }
        if item.badge == "AniLiberty HLS" {
            return ("AniLiberty", "bolt.fill", Color(red: 0.04, green: 0.52, blue: 1.0))
        }
        if let rel = item.relation, !rel.isEmpty {
            return (rel, "link", Color(red: 0.39, green: 0.40, blue: 0.95))
        }
        return nil
    }

    private var subtitleLine: String {
        var parts: [String] = []
        if !item.yearText.isEmpty { parts.append(item.yearText) }
        if !item.publishedEpText.isEmpty {
            parts.append("\(item.publishedEpText) эп.")
        } else if !item.episodesTotalText.isEmpty && item.episodesTotalText != "0" {
            parts.append("\(item.episodesTotalText) эп.")
        } else {
            parts.append(item.typeDisplay)
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        let cardH = wideAspect ? width * 0.5625 : width * 1.48
        let primaryImg = wideAspect ? (item.nonEmptyBackdrop ?? item.nonEmptyPoster) : item.nonEmptyPoster
        let imgWidth = wideAspect ? 560 : 400
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                FallbackAsyncImage(
                    primaryUrl: api.resolveImageUrl(primaryImg, item: item, width: imgWidth),
                    fallbackUrl: api.resolveImageUrl(nil, item: item, width: imgWidth)
                )
                .frame(width: width, height: cardH)
                .clipped()

                if wideAspect {
                    VStack {
                        Spacer()
                        LinearGradient(colors: [.clear, Color.black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 44)
                    }
                }

                VStack {
                    HStack(alignment: .top, spacing: 4) {
                        HStack(spacing: 3) {
                            if let b = leftBadge {
                                HStack(spacing: 3) {
                                    Image(systemName: b.icon)
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(.white)
                                    Text(b.text)
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.78)
                                }
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 3)
                                .background {
                                    ZStack {
                                        Capsule().fill(.ultraThinMaterial)
                                        Capsule().fill(Color.black.opacity(0.42))
                                        Capsule().fill(b.color.opacity(0.36))
                                    }
                                }
                                .overlay(Capsule().stroke(b.color.opacity(0.75), lineWidth: 0.85))
                                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                            }
                            if item.on_tv == true {
                                HStack(spacing: 2.5) {
                                    Image(systemName: "tv.fill")
                                        .font(.system(size: 7.5, weight: .bold))
                                    Text("ТВ")
                                        .font(.system(size: 9, weight: .bold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background {
                                    ZStack {
                                        Capsule().fill(.ultraThinMaterial)
                                        Capsule().fill(Color.black.opacity(0.40))
                                        Capsule().fill(Color.purple.opacity(0.42))
                                    }
                                }
                                .overlay(Capsule().stroke(Color.purple.opacity(0.78), lineWidth: 0.85))
                            }
                        }
                        .layoutPriority(0)

                        Spacer(minLength: 4)

                        let userScore = listBadge?.score ?? 0
                        if userScore > 0 {
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill").font(.system(size: 8.5)).foregroundStyle(.white)
                                Text("\(userScore)")
                                    .font(.system(size: 10, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background {
                                ZStack {
                                    Capsule().fill(.ultraThinMaterial)
                                    Capsule().fill(Color(red: 0.04, green: 0.52, blue: 1.0).opacity(0.78))
                                }
                            }
                            .overlay(Capsule().stroke(Color.white.opacity(0.6), lineWidth: 0.75))
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(1)
                        } else if item.numericRating > 0.0 {
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill").font(.system(size: 8.5)).foregroundStyle(.yellow)
                                Text(item.ratingText)
                                    .font(.system(size: 10, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background {
                                ZStack {
                                    Capsule().fill(.ultraThinMaterial)
                                    Capsule().fill(Color.black.opacity(0.58))
                                }
                            }
                            .overlay(Capsule().stroke(Color.yellow.opacity(0.52), lineWidth: 0.75))
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(1)
                        }
                    }
                    .padding(6)
                    Spacer()
                }

                if let onQuickPlay {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Button {
                                onQuickPlay()
                            } label: {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 28, height: 28)
                                    .background(Color(red: 0.04, green: 0.52, blue: 1.0).opacity(0.9), in: Circle())
                                    .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                            .padding(6)
                        }
                    }
                }
            }
            .frame(width: width, height: cardH)
            .clipShape(RoundedRectangle(cornerRadius: wideAspect ? 13 : 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: wideAspect ? 13 : 16, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 1))

            Text(item.displayTitle)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(width: width, alignment: .leading)
            Text(subtitleLine)
                .font(.system(size: 11))
                .foregroundStyle(PfColors.textSecondary)
                .lineLimit(1)
                .frame(width: width, alignment: .leading)
            if let rsn = item.reason, !rsn.isEmpty {
                Text(rsn)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(PfColors.accent.opacity(0.95))
                    .lineLimit(1)
                    .frame(width: width, alignment: .leading)
            }
        }
    }
}

struct Top10PosterCardView: View {
    let rank: Int
    let item: CatalogItem
    let api: PanderFlixAPI
    var width: CGFloat = 122
    var listBadge: ListBadgeInfo? = nil

    var body: some View {
        let isTwoDigit = rank >= 10
        HStack(alignment: .bottom, spacing: isTwoDigit ? -10 : -12) {
            Text("\(rank)")
                .font(.system(size: isTwoDigit ? 48 : 58, weight: .black))
                .kerning(isTwoDigit ? -2.5 : -1.0)
                .foregroundStyle(.white.opacity(0.72))
                .padding(.bottom, 36)
                .shadow(color: .black.opacity(0.65), radius: 6, x: 0, y: 2)
                .zIndex(0)
            PosterCardView(item: item, api: api, width: width, listBadge: listBadge)
                .zIndex(1)
        }
        .padding(.leading, 2)
    }
}
