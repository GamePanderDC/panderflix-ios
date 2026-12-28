import SwiftUI

struct PhotoLightboxRequest: Identifiable {
    let id = UUID()
    let urls: [String]
    let initialIndex: Int
}

struct FullscreenPhotoLightbox: View {
    let urls: [String]
    let initialIndex: Int
    let api: PanderFlixAPI

    @Environment(\.dismiss) private var dismiss
    @State private var currentIndex: Int

    init(urls: [String], initialIndex: Int, api: PanderFlixAPI) {
        self.urls = urls
        let clamped = urls.isEmpty ? 0 : min(max(0, initialIndex), urls.count - 1)
        self.initialIndex = clamped
        self.api = api
        _currentIndex = State(initialValue: clamped)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

            if !urls.isEmpty {
                TabView(selection: $currentIndex) {
                    ForEach(Array(urls.enumerated()), id: \.offset) { idx, rawUrl in
                        ZoomablePhotoSlide(
                            url: api.resolveImageUrl(rawUrl, width: 1600) ?? URL(string: rawUrl)
                        )
                        .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .ignoresSafeArea()
            }

            // Frosted Liquid Glass Top Bar
            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(PfColors.accent)
                    Text("\(min(currentIndex + 1, max(1, urls.count))) / \(max(1, urls.count))")
                        .font(.system(size: 13.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 1))

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
        }
    }
}

private struct ZoomablePhotoSlide: View {
    let url: URL?

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let url {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFit()
                                .frame(width: geo.size.width, height: geo.size.height)
                                .scaleEffect(scale)
                                .offset(offset)
                                .gesture(pinchGesture)
                                .simultaneousGesture(panGesture(in: geo.size), including: scale > 1.02 ? .all : .none)
                                .onTapGesture(count: 2) {
                                    withAnimation(Animation.spring(response: 0.28, dampingFraction: 0.82)) {
                                        if scale > 1.05 {
                                            scale = 1.0
                                            lastScale = 1.0
                                            offset = .zero
                                            lastOffset = .zero
                                        } else {
                                            scale = 2.0
                                            lastScale = 2.0
                                        }
                                    }
                                }
                        case .failure:
                            VStack(spacing: 10) {
                                Image(systemName: "photo")
                                    .font(.system(size: 32))
                                    .foregroundStyle(.white.opacity(0.4))
                                Text("Не удалось загрузить изображение")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                        case .empty:
                            ProgressView()
                                .tint(PfColors.accent)
                                .scaleEffect(1.15)
                        @unknown default:
                            EmptyView()
                        }
                    }
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 32))
                        .foregroundStyle(.white.opacity(0.35))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var pinchGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                let next = min(max(lastScale * value, 1.0), 4.0)
                scale = next
                if next <= 1.01 {
                    offset = .zero
                    lastOffset = .zero
                }
            }
            .onEnded { _ in
                if scale < 1.05 {
                    withAnimation(Animation.spring(response: 0.25, dampingFraction: 0.85)) {
                        scale = 1.0
                        lastScale = 1.0
                        offset = .zero
                        lastOffset = .zero
                    }
                } else {
                    lastScale = scale
                }
            }
    }

    private func panGesture(in size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                let maxX = max(0, (size.width * (scale - 1.0)) * 0.5)
                let maxY = max(0, (size.height * (scale - 1.0)) * 0.5)
                let nextW = min(max(lastOffset.width + value.translation.width, -maxX), maxX)
                let nextH = min(max(lastOffset.height + value.translation.height, -maxY), maxY)
                offset = CGSize(width: nextW, height: nextH)
            }
            .onEnded { _ in
                lastOffset = offset
            }
    }
}
