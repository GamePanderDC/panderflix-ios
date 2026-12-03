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
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 13, weight: .semibold)) }
                Text(title).font(.system(size: 13.5, weight: .bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(primary ? PfColors.accent.opacity(0.85) : Color.white.opacity(0.11))
            )
            .overlay(Capsule().stroke(primary ? Color.white.opacity(0.45) : PfColors.glassBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct PosterCardView: View {
    let item: CatalogItem
    let api: PanderFlixAPI
    var width: CGFloat = 128

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                AsyncImage(url: api.resolveImageUrl(item.poster, width: 400)) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .failure, .empty:
                        ZStack {
                            Color.white.opacity(0.06)
                            Image(systemName: "film").foregroundStyle(.white.opacity(0.35))
                        }
                    @unknown default:
                        Color.white.opacity(0.06)
                    }
                }
                .frame(width: width, height: width * 1.48)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))

                if !item.ratingText.isEmpty {
                    HStack(spacing: 2) {
                        Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(.yellow)
                        Text(item.ratingText).font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white)
                    }
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(6)
                }
            }
            Text(item.displayTitle)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(width: width, alignment: .leading)
            Text([item.yearText, item.typeDisplay].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.system(size: 11))
                .foregroundStyle(PfColors.textSecondary)
                .lineLimit(1)
                .frame(width: width, alignment: .leading)
        }
    }
}
