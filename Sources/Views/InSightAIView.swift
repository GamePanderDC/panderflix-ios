import SwiftUI
import AVFoundation
import CoreImage
import CoreVideo
import QuartzCore
import UIKit

// MARK: - Frame Capture Helper (Zero Main-Thread Stalls, DRM-Safe)

private final class SendablePixelBufferBox: @unchecked Sendable {
    let buffer: CVPixelBuffer
    init(_ buffer: CVPixelBuffer) {
        self.buffer = buffer
    }
}

enum InSightFrameCapturer {
    private static let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])

    static func makeVideoOutput() -> AVPlayerItemVideoOutput {
        AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
        ])
    }

    static func captureCurrentFrameJpegBase64(
        player: AVPlayer,
        videoOutput: AVPlayerItemVideoOutput?
    ) async -> String? {
        guard let output = videoOutput else { return nil }

        let copiedBox: SendablePixelBufferBox? = await MainActor.run {
            let curTime = player.currentTime()
            if curTime.isValid && !curTime.isIndefinite && curTime.seconds.isFinite {
                if output.hasNewPixelBuffer(forItemTime: curTime),
                   let pb = output.copyPixelBuffer(forItemTime: curTime, itemTimeForDisplay: nil) {
                    return SendablePixelBufferBox(pb)
                }
                if let pb = output.copyPixelBuffer(forItemTime: curTime, itemTimeForDisplay: nil) {
                    return SendablePixelBufferBox(pb)
                }
            }
            let hostItemTime = output.itemTime(forHostTime: CACurrentMediaTime())
            if hostItemTime.isValid && !hostItemTime.isIndefinite,
               let pb = output.copyPixelBuffer(forItemTime: hostItemTime, itemTimeForDisplay: nil) {
                return SendablePixelBufferBox(pb)
            }
            return nil
        }

        guard let box = copiedBox else { return nil }

        return await Task.detached(priority: .userInitiated) { () -> String? in
            let ciImg = CIImage(cvPixelBuffer: box.buffer)
            let extent = ciImg.extent
            guard extent.width >= 16, extent.height >= 16 else { return nil }

            let finalImg: CIImage
            if extent.width > 640.0 {
                let scale = 640.0 / extent.width
                finalImg = ciImg.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            } else {
                finalImg = ciImg
            }

            guard let cgImg = sharedCIContext.createCGImage(finalImg, from: finalImg.extent) else {
                return nil
            }
            let uiImg = UIImage(cgImage: cgImg)
            guard let jpegData = uiImg.jpegData(compressionQuality: 0.75), !jpegData.isEmpty else {
                return nil
            }
            return "data:image/jpeg;base64," + jpegData.base64EncodedString()
        }.value
    }
}

// MARK: - InSight AI 2.0 Pause Strip

struct InSightPauseStripView: View {
    let ratingText: String
    let numericRating: Double
    let inFramePeople: [InSightCastPerson]
    let castPeople: [InSightCastPerson]
    let analyzingFrame: Bool
    let recognizedTrack: InSightTrack?
    let recognizingMusic: Bool
    let api: PanderFlixAPI
    let onSelectPerson: (InSightCastPerson) -> Void
    let onRecognizeMusic: () -> Void
    let onOpenTrackUrl: (URL) -> Void

    private var mergedPeople: [InSightCastPerson] {
        var result: [InSightCastPerson] = []
        var seen: Set<String> = []

        func keyFor(_ p: InSightCastPerson) -> String {
            p.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }

        // 1. Live in-frame matches FIRST (sorted by confidence descending)
        let sortedMatches = inFramePeople.sorted { ($0.confidence ?? 0) > ($1.confidence ?? 0) }
        for m in sortedMatches {
            let k = keyFor(m)
            guard !k.isEmpty, seen.insert(k).inserted else { continue }
            result.append(m)
        }

        // 2. Episode guest stars next
        for p in castPeople where p.is_guest == true {
            let k = keyFor(p)
            guard !k.isEmpty, seen.insert(k).inserted else { continue }
            result.append(p)
        }

        // 3. Remaining cast / characters
        for p in castPeople where p.is_guest != true {
            let k = keyFor(p)
            guard !k.isEmpty, seen.insert(k).inserted else { continue }
            result.append(p)
        }

        return Array(result.prefix(14))
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                headerPill

                if let track = recognizedTrack,
                   !(track.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    InSightMusicCard(track: track, api: api, onOpenUrl: onOpenTrackUrl)
                } else {
                    recognizeMusicPill
                }

                ForEach(mergedPeople) { person in
                    InSightPersonCard(
                        person: person,
                        api: api,
                        onTap: { onSelectPerson(person) }
                    )
                }
            }
            .padding(.vertical, 2)
        }
        .transition(.opacity)
    }

    private var headerPill: some View {
        let hasMatches = !inFramePeople.isEmpty
        let accentColor = hasMatches ? Color(hexString: "#10B981") : Color(hexString: "#38BDF8")

        return HStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.22))
                    .frame(width: 24, height: 24)
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(accentColor)
            }

            if analyzingFrame {
                Text("InSight · Анализ кадра…")
                    .font(.system(size: 11.5, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                ProgressView()
                    .tint(accentColor)
                    .scaleEffect(0.68)
                    .frame(width: 14, height: 14)
            } else if hasMatches {
                Text("В кадре · \(inFramePeople.count)")
                    .font(.system(size: 11.5, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
            } else {
                Text("InSight")
                    .font(.system(size: 11.5, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if numericRating > 0 {
                    Text("· \(ratingText)")
                        .font(.system(size: 11, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Color(hexString: "#FBBF24"))
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background {
            ZStack {
                Capsule().fill(.ultraThinMaterial)
                Capsule().fill(accentColor.opacity(hasMatches ? 0.16 : 0.08))
            }
        }
        .overlay(Capsule().stroke(accentColor.opacity(hasMatches ? 0.72 : 0.45), lineWidth: 1))
    }

    private var recognizeMusicPill: some View {
        Button(action: onRecognizeMusic) {
            HStack(spacing: 6) {
                if recognizingMusic {
                    ProgressView()
                        .tint(Color(hexString: "#22D3EE"))
                        .scaleEffect(0.68)
                        .frame(width: 14, height: 14)
                    Text("Слушаю…")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                } else {
                    Image(systemName: "headphones")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color(hexString: "#22D3EE"))
                    Text("Узнать трек")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8.5)
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    Capsule().fill(Color(hexString: "#06B6D4").opacity(recognizingMusic ? 0.28 : 0.16))
                }
            }
            .overlay(Capsule().stroke(Color(hexString: "#22D3EE").opacity(0.55), lineWidth: 0.95))
        }
        .buttonStyle(.plain)
        .disabled(recognizingMusic)
    }
}

private struct InSightMusicCard: View {
    let track: InSightTrack
    let api: PanderFlixAPI
    let onOpenUrl: (URL) -> Void

    private var sourceTag: String {
        let rawLabel = pfStripEmojis(track.label ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !rawLabel.isEmpty { return rawLabel }
        switch (track.source ?? "").lowercased() {
        case "anime_theme": return "OST"
        case "shazam": return "Shazam"
        default: return "Трек"
        }
    }

    private var targetUrl: URL? {
        if let raw = track.yandex_url?.trimmingCharacters(in: .whitespacesAndNewlines),
           !raw.isEmpty,
           let u = URL(string: raw) {
            return u
        }
        let q = [track.artist ?? "", track.title ?? ""]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !q.isEmpty, let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        return URL(string: "https://music.yandex.ru/search?text=\(enc)")
    }

    var body: some View {
        let cleanTitle = pfStripEmojis(track.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = pfStripEmojis(track.artist ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        Button {
            if let u = targetUrl { onOpenUrl(u) }
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color(hexString: "#06B6D4").opacity(0.24))
                        .frame(width: 34, height: 34)
                    if let cov = track.cover, !cov.isEmpty, let cu = api.resolveImageUrl(cov, width: 120) {
                        AsyncImage(url: cu) { phase in
                            if case .success(let img) = phase {
                                img.resizable().scaledToFill()
                            } else {
                                Image(systemName: "music.note")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Color(hexString: "#22D3EE"))
                            }
                        }
                        .frame(width: 34, height: 34)
                        .clipShape(Circle())
                    } else {
                        Image(systemName: "music.note")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color(hexString: "#22D3EE"))
                    }
                }
                .overlay(Circle().stroke(Color(hexString: "#22D3EE").opacity(0.55), lineWidth: 0.9))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(sourceTag)
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(Color(hexString: "#67E8F9"))
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Color(hexString: "#06B6D4").opacity(0.28), in: Capsule())
                        Text(cleanTitle)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    if !cleanArtist.isEmpty {
                        Text(cleanArtist)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: 190, alignment: .leading)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(hexString: "#67E8F9"))
            }
            .padding(.leading, 6)
            .padding(.trailing, 10)
            .padding(.vertical, 5)
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    Capsule().fill(Color(hexString: "#0891B2").opacity(0.22))
                }
            }
            .overlay(Capsule().stroke(Color(hexString: "#22D3EE").opacity(0.62), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct InSightPersonCard: View {
    let person: InSightCastPerson
    let api: PanderFlixAPI
    let onTap: () -> Void

    var body: some View {
        let conf = person.confidence ?? 0
        let inFrame = conf > 0
        let isGuest = person.is_guest == true
        let cleanName = pfStripEmojis(person.name).trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanChar = pfStripEmojis(person.character ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let borderColor: Color = inFrame
            ? Color(hexString: "#10B981")
            : (isGuest ? Color(hexString: "#FBBF24").opacity(0.65) : Color.white.opacity(0.22))

        Button(action: onTap) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 34, height: 34)
                    if let ph = person.photo, !ph.isEmpty, let pu = api.resolveImageUrl(ph, width: 120) {
                        AsyncImage(url: pu) { phase in
                            if case .success(let img) = phase {
                                img.resizable().scaledToFill()
                            } else {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                        }
                        .frame(width: 34, height: 34)
                        .clipShape(Circle())
                    } else {
                        Image(systemName: "person.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
                .overlay(Circle().stroke(inFrame ? Color(hexString: "#10B981") : Color.white.opacity(0.32), lineWidth: inFrame ? 1.2 : 0.8))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(cleanName)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        if inFrame {
                            Text("\(conf)%")
                                .font(.system(size: 9.5, weight: .heavy))
                                .monospacedDigit()
                                .foregroundStyle(Color(hexString: "#A7F3D0"))
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(Color(hexString: "#10B981").opacity(0.34), in: Capsule())
                                .overlay(Capsule().stroke(Color(hexString: "#34D399").opacity(0.75), lineWidth: 0.7))
                        }

                        if isGuest {
                            Text("Гость")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(Color(hexString: "#FEF3C7"))
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(Color(hexString: "#F59E0B").opacity(0.34), in: Capsule())
                                .overlay(Capsule().stroke(Color(hexString: "#FBBF24").opacity(0.75), lineWidth: 0.7))
                        }
                    }
                    if !cleanChar.isEmpty && cleanChar.caseInsensitiveCompare(cleanName) != .orderedSame {
                        Text(cleanChar)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: 185, alignment: .leading)
            }
            .padding(.leading, 6)
            .padding(.trailing, 10)
            .padding(.vertical, 5)
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    if inFrame {
                        Capsule().fill(Color(hexString: "#10B981").opacity(0.18))
                    } else if isGuest {
                        Capsule().fill(Color(hexString: "#F59E0B").opacity(0.10))
                    }
                }
            }
            .overlay(Capsule().stroke(borderColor, lineWidth: inFrame ? 1.2 : 0.85))
            .shadow(color: inFrame ? Color(hexString: "#10B981").opacity(0.28) : .clear, radius: 6, y: 1)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - In-Player Person Filmography / Search Sheet

struct InSightPersonCreditsSheet: View {
    @EnvironmentObject var vm: MainViewModel
    let person: InSightCastPerson
    let onOpenTitle: (CatalogItem) -> Void
    let onSearchCatalog: (String) -> Void
    let onDismiss: () -> Void

    @State private var loading: Bool = true
    @State private var credits: PersonCreditsResponse? = nil

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Color.white.opacity(0.10))
                                    .frame(width: 58, height: 58)
                                if let ph = person.photo ?? credits?.person?.photo,
                                   !ph.isEmpty,
                                   let pu = vm.api.resolveImageUrl(ph, width: 180) {
                                    AsyncImage(url: pu) { phase in
                                        if case .success(let img) = phase {
                                            img.resizable().scaledToFill()
                                        } else {
                                            Image(systemName: "person.fill")
                                                .font(.system(size: 22))
                                                .foregroundStyle(.white.opacity(0.6))
                                        }
                                    }
                                    .frame(width: 58, height: 58)
                                    .clipShape(Circle())
                                } else {
                                    Image(systemName: "person.fill")
                                        .font(.system(size: 22))
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                            }
                            .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))

                            VStack(alignment: .leading, spacing: 4) {
                                Text(person.name)
                                    .font(.system(size: 18, weight: .heavy))
                                    .foregroundStyle(.white)
                                if let ch = person.character, !ch.isEmpty, ch.caseInsensitiveCompare(person.name) != .orderedSame {
                                    Text("Роль: \(ch)")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(PfColors.accent)
                                }
                                if let seiyu = credits?.person?.seiyu, !seiyu.isEmpty {
                                    Text("Сэйю: \(seiyu)")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(Color(hexString: "#A78BFA"))
                                        .lineLimit(2)
                                }
                                HStack(spacing: 6) {
                                    if let conf = person.confidence, conf > 0 {
                                        Text("В кадре · \(conf)%")
                                            .font(.system(size: 10.5, weight: .bold))
                                            .monospacedDigit()
                                            .foregroundStyle(Color(hexString: "#A7F3D0"))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2.5)
                                            .background(Color(hexString: "#10B981").opacity(0.28), in: Capsule())
                                    }
                                    if person.is_guest == true {
                                        Text("Приглашённая звезда")
                                            .font(.system(size: 10.5, weight: .bold))
                                            .foregroundStyle(Color(hexString: "#FEF3C7"))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2.5)
                                            .background(Color(hexString: "#F59E0B").opacity(0.28), in: Capsule())
                                    }
                                }
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 16)

                        if let bio = credits?.person?.bio, !bio.isEmpty {
                            Text(bio)
                                .font(.system(size: 12.5))
                                .foregroundStyle(PfColors.textSecondary)
                                .padding(.horizontal, 16)
                        }

                        if loading {
                            HStack {
                                Spacer()
                                ProgressView().tint(PfColors.accent)
                                Spacer()
                            }
                            .frame(height: 140)
                        } else if let items = credits?.items, !items.isEmpty {
                            Text(person.kind == "anime" ? "Аниме с персонажем (\(items.count))" : "Фильмография (\(items.count))")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)

                            let cols = [GridItem(.adaptive(minimum: 104, maximum: 140), spacing: 12)]
                            LazyVGrid(columns: cols, spacing: 14) {
                                ForEach(items, id: \.stableUid) { pIt in
                                    Button {
                                        onOpenTitle(pIt)
                                    } label: {
                                        PosterCardView(item: pIt, api: vm.api, width: 104, listBadge: vm.badgeFor(pIt))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                        } else {
                            LiquidGlassCard(cornerRadius: 16) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Фильмография не найдена — можно найти по имени в каталоге PanderFlix.")
                                        .font(.system(size: 13))
                                        .foregroundStyle(PfColors.textSecondary)
                                    GlassPillButton(title: "Искать «\(person.name)»", icon: "magnifyingglass", primary: true) {
                                        onSearchCatalog(person.name)
                                    }
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                    .padding(.vertical, 14)
                }
                .navigationTitle("InSight · Персона")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { onDismiss() }
                    }
                }
            }
        }
        .task {
            loading = true
            let apiRole = (person.kind == "anime") ? "anime_character" : "cast"
            let res = try? await vm.api.fetchPersonCredits(
                name: person.name,
                role: apiRole,
                charId: person.char_id
            )
            credits = res
            loading = false
        }
    }
}
