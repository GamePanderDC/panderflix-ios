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

    private var leftBadge: (text: String, color: Color)? {
        if let stLbl = listBadge?.shortLabel, !stLbl.isEmpty {
            let col: Color
            switch listBadge?.status ?? "" {
            case "watching", "rewatching": col = Color(red: 0.04, green: 0.52, blue: 1.0)
            case "completed": col = Color(red: 0.09, green: 0.64, blue: 0.29)
            case "planned": col = Color(red: 0.49, green: 0.23, blue: 0.93)
            case "on_hold": col = Color(red: 0.85, green: 0.47, blue: 0.02)
            case "dropped": col = Color(red: 0.86, green: 0.15, blue: 0.15)
            default: col = Color(red: 0.04, green: 0.52, blue: 1.0)
            }
            return (stLbl, col)
        }
        if let lid = item.local_id, !lid.isEmpty {
            return ("Локально", Color(red: 0.09, green: 0.64, blue: 0.29))
        }
        if item.badge == "AniLiberty HLS" {
            return ("AniLiberty", Color(red: 0.04, green: 0.52, blue: 1.0))
        }
        if let rel = item.relation, !rel.isEmpty {
            return (rel, Color(red: 0.39, green: 0.40, blue: 0.95))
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
                                Text(b.text)
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(b.color.opacity(0.88), in: Capsule())
                            }
                            if item.on_tv == true {
                                Text("ТВ")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(Color.purple.opacity(0.88), in: Capsule())
                            }
                        }

                        Spacer(minLength: 4)

                        let userScore = listBadge?.score ?? 0
                        if userScore > 0 {
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill").font(.system(size: 8.5)).foregroundStyle(.white)
                                Text("\(userScore)").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                            }
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(Color(red: 0.04, green: 0.52, blue: 1.0).opacity(0.92), in: Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.6), lineWidth: 0.75))
                        } else if item.numericRating > 0.0 {
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill").font(.system(size: 8.5)).foregroundStyle(.yellow)
                                Text(item.ratingText).font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                            }
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(Color.black.opacity(0.68), in: Capsule())
                            .overlay(Capsule().stroke(Color.yellow.opacity(0.45), lineWidth: 0.75))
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
