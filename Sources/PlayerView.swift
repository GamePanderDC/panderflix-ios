import SwiftUI
import AVFoundation
import AVKit
import MediaPlayer
import UIKit
import os

private let pfPlayerLog = Logger(subsystem: "com.panderflix.app", category: "player")

// MARK: - PiP & Player Surface

final class PlayerHostUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    private var metalView: MetalEnhancerView? = nil

    override func layoutSubviews() {
        super.layoutSubviews()
        metalView?.frame = bounds
    }

    deinit {
        metalView?.attach(to: nil)
        metalView?.isPaused = true
    }

    func configureEnhancer(
        player: AVPlayer,
        videoGravity: AVLayerVideoGravity,
        aiMode: String,
        pipActive: Bool,
        isPlaying: Bool
    ) {
        let presW = player.currentItem?.presentationSize.width ?? 0
        let isHighRes = presW >= 2560
        let useMetal = (aiMode != "off") && !isHighRes && !pipActive && !player.isExternalPlaybackActive
        if useMetal {
            if metalView == nil {
                metalView = MetalEnhancerView.create(frame: bounds)
            }
            guard let mv = metalView else { return }
            if mv.superview !== self {
                mv.frame = bounds
                addSubview(mv)
            }
            mv.videoGravity = videoGravity
            mv.aiMode = aiMode
            mv.attach(to: player.currentItem)
            mv.isHidden = false
            mv.isPaused = !isPlaying
        } else if let mv = metalView {
            mv.attach(to: nil)
            mv.isHidden = true
            mv.isPaused = true
        }
    }
}

final class PipControllerHolder: NSObject, ObservableObject, AVPictureInPictureControllerDelegate {
    @Published var isSupported: Bool = AVPictureInPictureController.isPictureInPictureSupported()
    @Published var isActive: Bool = false
    @Published var isPossible: Bool = false
    private var isTransitioningToPiP: Bool = false
    private var possibleObs: NSKeyValueObservation? = nil
    fileprivate var pipController: AVPictureInPictureController?
    var onDidStartPiP: (() -> Void)? = nil
    var onDidStopPiP: (() -> Void)? = nil

    deinit {
        possibleObs?.invalidate()
    }

    func attach(to layer: AVPlayerLayer) {
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            isSupported = false
            return
        }
        if pipController?.playerLayer !== layer {
            possibleObs?.invalidate()
            let ctrl = AVPictureInPictureController(playerLayer: layer)
            ctrl?.delegate = self
            ctrl?.canStartPictureInPictureAutomaticallyFromInline = true
            ctrl?.requiresLinearPlayback = false
            pipController = ctrl
            possibleObs = ctrl?.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] controller, _ in
                let possible = controller.isPictureInPicturePossible
                DispatchQueue.main.async {
                    self?.isPossible = possible
                }
            }
        } else {
            pipController?.canStartPictureInPictureAutomaticallyFromInline = true
        }
        isSupported = true
    }

    var isPipActiveNow: Bool {
        pipController?.isPictureInPictureActive == true || isActive || isTransitioningToPiP
    }

    func toggle() {
        guard let ctrl = pipController else { return }
        if ctrl.isPictureInPictureActive {
            ctrl.stopPictureInPicture()
        } else if ctrl.isPictureInPicturePossible {
            ctrl.startPictureInPicture()
        }
    }

    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async {
            self.isTransitioningToPiP = true
            self.isActive = true
        }
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async {
            self.isTransitioningToPiP = false
            self.isActive = true
            self.onDidStartPiP?()
        }
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        DispatchQueue.main.async {
            self.isTransitioningToPiP = false
            self.isActive = false
        }
        TelemetryService.report(
            kind: "pip_error",
            message: error.localizedDescription,
            route: "player/pip"
        )
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async {
            self.isTransitioningToPiP = false
            self.isActive = false
            self.onDidStopPiP?()
        }
    }

    func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
    ) {
        DispatchQueue.main.async {
            completionHandler(true)
        }
    }
}

@MainActor
final class NowPlayingController: ObservableObject {
    private var playTarget: Any?
    private var pauseTarget: Any?
    private var toggleTarget: Any?
    private var seekTarget: Any?
    private var fwdTarget: Any?
    private var bwdTarget: Any?
    private var nextTarget: Any?
    private var prevTarget: Any?
    private var cachedArtUrl: String = ""
    private var cachedArtwork: MPMediaItemArtwork?
    private var artworkTask: Task<Void, Never>? = nil

    func attach(
        onPlay: @escaping @MainActor () -> Void,
        onPause: @escaping @MainActor () -> Void,
        onToggle: @escaping @MainActor () -> Void,
        onSeek: @escaping @MainActor (Double) -> Void,
        onSkip: @escaping @MainActor (Double) -> Void,
        onNext: @escaping @MainActor () -> Void,
        onPrev: @escaping @MainActor () -> Void
    ) {
        teardownCommandsOnly()
        let rc = MPRemoteCommandCenter.shared()
        rc.playCommand.isEnabled = true
        playTarget = rc.playCommand.addTarget { _ in Task { @MainActor in onPlay() }; return .success }
        rc.pauseCommand.isEnabled = true
        pauseTarget = rc.pauseCommand.addTarget { _ in Task { @MainActor in onPause() }; return .success }
        rc.togglePlayPauseCommand.isEnabled = true
        toggleTarget = rc.togglePlayPauseCommand.addTarget { _ in Task { @MainActor in onToggle() }; return .success }
        rc.changePlaybackPositionCommand.isEnabled = true
        seekTarget = rc.changePlaybackPositionCommand.addTarget { ev in
            if let pev = ev as? MPChangePlaybackPositionCommandEvent {
                Task { @MainActor in onSeek(pev.positionTime) }
                return .success
            }
            return .commandFailed
        }
        rc.skipForwardCommand.isEnabled = true
        rc.skipForwardCommand.preferredIntervals = [15]
        fwdTarget = rc.skipForwardCommand.addTarget { _ in Task { @MainActor in onSkip(15.0) }; return .success }
        rc.skipBackwardCommand.isEnabled = true
        rc.skipBackwardCommand.preferredIntervals = [15]
        bwdTarget = rc.skipBackwardCommand.addTarget { _ in Task { @MainActor in onSkip(-15.0) }; return .success }
        rc.nextTrackCommand.isEnabled = true
        nextTarget = rc.nextTrackCommand.addTarget { _ in Task { @MainActor in onNext() }; return .success }
        rc.previousTrackCommand.isEnabled = true
        prevTarget = rc.previousTrackCommand.addTarget { _ in Task { @MainActor in onPrev() }; return .success }
    }

    func update(title: String, subtitle: String, duration: Double, elapsed: Double, rate: Float, posterUrl: URL?, headers: [String: String]) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: subtitle.isEmpty ? "PanderFlix" : subtitle,
            MPMediaItemPropertyPlaybackDuration: max(1.0, duration),
            MPNowPlayingInfoPropertyElapsedPlaybackTime: max(0.0, elapsed),
            MPNowPlayingInfoPropertyPlaybackRate: rate,
        ]
        if let art = cachedArtwork {
            info[MPMediaItemPropertyArtwork] = art
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        if let pu = posterUrl, pu.absoluteString != cachedArtUrl {
            cachedArtUrl = pu.absoluteString
            artworkTask?.cancel()
            let targetUrl = pu.absoluteString
            artworkTask = Task { [weak self] in
                var req = URLRequest(url: pu)
                for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
                guard let (data, _) = try? await URLSession.shared.data(for: req),
                      !Task.isCancelled,
                      let self,
                      self.cachedArtUrl == targetUrl,
                      let img = UIImage(data: data) else { return }
                let art = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
                self.cachedArtwork = art
                if var cur = MPNowPlayingInfoCenter.default().nowPlayingInfo {
                    cur[MPMediaItemPropertyArtwork] = art
                    MPNowPlayingInfoCenter.default().nowPlayingInfo = cur
                }
            }
        }
    }

    private func teardownCommandsOnly() {
        let rc = MPRemoteCommandCenter.shared()
        if let t = playTarget { rc.playCommand.removeTarget(t); playTarget = nil }
        if let t = pauseTarget { rc.pauseCommand.removeTarget(t); pauseTarget = nil }
        if let t = toggleTarget { rc.togglePlayPauseCommand.removeTarget(t); toggleTarget = nil }
        if let t = seekTarget { rc.changePlaybackPositionCommand.removeTarget(t); seekTarget = nil }
        if let t = fwdTarget { rc.skipForwardCommand.removeTarget(t); fwdTarget = nil }
        if let t = bwdTarget { rc.skipBackwardCommand.removeTarget(t); bwdTarget = nil }
        if let t = nextTarget { rc.nextTrackCommand.removeTarget(t); nextTarget = nil }
        if let t = prevTarget { rc.previousTrackCommand.removeTarget(t); prevTarget = nil }
    }

    func teardown() {
        artworkTask?.cancel()
        artworkTask = nil
        teardownCommandsOnly()
        cachedArtwork = nil
        cachedArtUrl = ""
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}

private struct PlayerSurfaceRepresentable: UIViewRepresentable {
    let player: AVPlayer
    let videoGravity: AVLayerVideoGravity
    let pipHolder: PipControllerHolder
    let aiMode: String
    let isPlaying: Bool
    let videoWidth: CGFloat

    func makeUIView(context: Context) -> PlayerHostUIView {
        let view = PlayerHostUIView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = videoGravity
        pipHolder.attach(to: view.playerLayer)
        view.configureEnhancer(
            player: player,
            videoGravity: videoGravity,
            aiMode: aiMode,
            pipActive: pipHolder.isActive,
            isPlaying: isPlaying
        )
        return view
    }

    func updateUIView(_ uiView: PlayerHostUIView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        if uiView.playerLayer.videoGravity != videoGravity {
            uiView.playerLayer.videoGravity = videoGravity
        }
        pipHolder.attach(to: uiView.playerLayer)
        uiView.configureEnhancer(
            player: player,
            videoGravity: videoGravity,
            aiMode: aiMode,
            pipActive: pipHolder.isActive,
            isPlaying: isPlaying
        )
    }
}

private struct AirPlayPickerRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.prioritizesVideoDevices = true
        picker.tintColor = .white
        picker.activeTintColor = UIColor(PfColors.accent)
        picker.accessibilityLabel = "AirPlay"
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

struct AirPlayRoutePickerButton: View {
    var body: some View {
        AirPlayPickerRepresentable()
            .frame(width: 34, height: 34)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 1))
    }
}

// MARK: - Authed Seek Thumbnail

private struct AuthedThumbView: View {
    let api: PanderFlixAPI
    let url: URL?
    let sec: Int

    @State private var image: UIImage? = nil

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(0.85))
            if let img = image {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                ProgressView()
                    .tint(PfColors.accent)
            }
        }
        .frame(width: 168, height: 96)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
        .task(id: sec) {
            try? await Task.sleep(nanoseconds: 140_000_000)
            guard !Task.isCancelled, let u = url else { return }
            var req = URLRequest(url: u)
            for (k, v) in api.authHeaders() { req.setValue(v, forHTTPHeaderField: k) }
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, http.statusCode < 400,
               let uiImg = UIImage(data: data) {
                image = uiImg
            }
        }
    }
}

// MARK: - Isolated High-Frequency Playback Clock

@MainActor
final class PlayerPlaybackClock: ObservableObject {
    @Published var localPosSec: Double = 0.0
    @Published var itemDurationSec: Double = 0.0
    @Published var bufferedEndSec: Double = 0.0
    @Published var sleepRemainingSec: Int = 0
}

/// Non-publishing owner so `PlayerView` holds `PlayerPlaybackClock` across redraws
/// without subscribing `PlayerView.body` (and top HUD menus/sheets) to 2.5 Hz updates.
@MainActor
final class PlayerPlaybackClockHost: ObservableObject {
    let clock = PlayerPlaybackClock()
}

// MARK: - Player View

struct PlayerView: View {
    @EnvironmentObject var vm: MainViewModel
    let launch: PlayerLaunch

    @State private var player = AVPlayer()
    @StateObject private var pipHolder = PipControllerHolder()
    @StateObject private var nowPlaying = NowPlayingController()
    @StateObject private var clockHost = PlayerPlaybackClockHost()
    @State private var nextEpPrewarmed: Bool = false
    @State private var smartNextWifiTriggered: Bool = false
    @State private var perfTelemetryReported: Bool = false
    @State private var perfPlayStartAt: Date? = nil
    @State private var perfBaselineDropped: Int = 0
    @State private var perfAutoEcoTriggered: Bool = false
    @State private var playerLoadStartAt: Date = Date()
    @State private var ttffAnalyticsReportedForId: UUID? = nil
    @State private var failoverTriedSources: Set<String> = []
    @State private var timeObserverToken: Any? = nil
    @State private var endObserver: NSObjectProtocol? = nil

    @State private var showHud: Bool = true
    @State private var hideHudTask: Task<Void, Never>? = nil
    @State private var isPlaying: Bool = true
    @State private var isBuffering: Bool = true
    @State private var playerErrorText: String? = nil
    @State private var isScrubbing: Bool = false
    @State private var videoGravity: AVLayerVideoGravity = .resizeAspect
    @State private var aspectFrameMode: String = "original" // "original" | "fill" | "imax"
    @State private var whatDidTheySayTask: Task<Void, Never>? = nil
    @State private var showSaveMomentSheet: Bool = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var videoAspect: CGFloat = 16.0 / 9.0
    @State private var videoWidth: CGFloat = 0.0
    @State private var userPaused: Bool = false
    @State private var hasDisappeared: Bool = false
    @State private var initialBrightness: CGFloat? = nil
    @State private var brightnessChangedByGesture: Bool = false

    // Gesture & Feedback state
    @State private var rate2xActive: Bool = false
    @State private var seekBadgeText: String? = nil
    @State private var seekBadgeTask: Task<Void, Never>? = nil
    @State private var dragFeedbackText: String? = nil
    @State private var dragStartBrightness: Double = 0.5
    @State private var dragStartVolume: Float = 1.0

    // Subtitles state (primary + secondary Dual Subtitles + Tap-to-Translate)
    @State private var activeSubIndex: Int = -1
    @State private var parsedCues: [SubCue] = []
    @State private var cuesUseGlobalTime: Bool = false
    @State private var subPollTask: Task<Void, Never>? = nil
    @State private var secondarySubtitleIndex: Int = -1
    @State private var secondaryParsedCues: [SubCue] = []
    @State private var secondaryCuesUseGlobalTime: Bool = false
    @State private var secondarySubPollTask: Task<Void, Never>? = nil
    @State private var translatedSourceWord: String? = nil
    @State private var translatedResultText: String? = nil
    @State private var isTranslatingWord: Bool = false
    @State private var translateWordTask: Task<Void, Never>? = nil
    @State private var wasPlayingBeforeTranslate: Bool = false
    @State private var subDelaySec: Double = 0.0
    @State private var selectedExtSubUrl: String? = nil
    @State private var extSubResults: [ExternalSubtitleItem] = []
    @State private var extSubSearching: Bool = false
    @State private var showExtSubSheet: Bool = false

    // Speed, Buffering & Remote Telemetry
    @State private var playbackSpeed: Float = 1.0
    @State private var stallDates: [Date] = []
    @State private var stallStartAt: Date? = nil
    @State private var bufferingBannerDismissed: Bool = false
    @State private var showBufferingBanner: Bool = false
    @State private var remoteTask: Task<Void, Never>? = nil

    // Auto-skip & Sleep Timer
    @State private var autoSkippedSegments: Set<String> = []
    @State private var sleepTimerActive: Bool = false
    @State private var sleepSelectedPresetMinutes: Int = 0
    @State private var sleepEndOfEpisode: Bool = false
    @State private var sleepTask: Task<Void, Never>? = nil

    // Watch Party sync
    @State private var partyTask: Task<Void, Never>? = nil
    @State private var showPartyChatSheet: Bool = false
    @State private var partyChatDraft: String = ""
    @State private var failObserver: NSObjectProtocol? = nil
    @State private var stallObserver: NSObjectProtocol? = nil
    @State private var itemStatusObs: NSKeyValueObservation? = nil
    @State private var timeControlObs: NSKeyValueObservation? = nil
    @State private var audioInterruptionObserver: NSObjectProtocol? = nil
    @State private var audioRouteObserver: NSObjectProtocol? = nil
    @State private var appBgObserver: NSObjectProtocol? = nil
    @State private var wasPlayingBeforeInterruption: Bool = false
    @State private var stallRecoveryCount: Int = 0
    @State private var lastStallNudgeAt: Date = .distantPast
    @State private var streamRetryCount: Int = 0
    @State private var lastStreamIdentity: String = ""
    @State private var stallNudgeTask: Task<Void, Never>? = nil
    @State private var pendingRemoteSeekTarget: Double? = nil
    @State private var pendingRemoteSeekTask: Task<Void, Never>? = nil

    // Progress Save throttle
    @State private var lastSavedAt: Date = .distantPast
    @State private var activeLaunchSnapshot: PlayerLaunch? = nil

    // InSight AI 2.0 (Frame capture + Cast/Anime + OP/ED & Shazam Music)
    @State private var insightVideoOutput: AVPlayerItemVideoOutput? = nil
    @State private var insightMeta: InSightMetaResponse? = nil
    @State private var insightMetaKey: String = ""
    @State private var insightInFrame: [InSightCastPerson] = []
    @State private var insightAnalyzingFrame: Bool = false
    @State private var insightTrack: InSightTrack? = nil
    @State private var insightRecognizingMusic: Bool = false
    @State private var insightMetaTask: Task<Void, Never>? = nil
    @State private var insightFrameTask: Task<Void, Never>? = nil
    @State private var insightMusicTask: Task<Void, Never>? = nil
    @State private var insightLastAnalyzedBucket: Int = -1
    @State private var selectedInSightPerson: InSightCastPerson? = nil

    // Sheets & Resume & Up Next Countdown
    @State private var showMoreSettingsSheet: Bool = false
    @State private var showVoiceoverSheet: Bool = false
    @State private var showHandoffSheet: Bool = false
    @State private var showEpisodesSheet: Bool = false
    @State private var showTvZapSheet: Bool = false
    @State private var showPlayerTvEpgSheet: Bool = false
    @State private var playerTvEpgResp: LiveTvEpgResponse? = nil
    @State private var playerTvEpgLoading: Bool = false
    @State private var playerTvEpgTask: Task<Void, Never>? = nil
    @State private var tvZapQuery: String = ""
    @State private var tvZapFavOnly: Bool = false
    @State private var pendingResumeSeekSec: Double = 0.0
    @State private var upNextSeconds: Int? = nil
    @State private var upNextDismissed: Bool = false
    @State private var upNextAwaitingManualTap: Bool = false
    @State private var unattendedAutoPlayCount: Int = 0
    @State private var upNextTask: Task<Void, Never>? = nil
    @State private var skipSegmentsRetriedForLaunch: UUID? = nil

    // Live Timecode Comments Overlay (Danmaku, v3.2.0)
    @AppStorage("pf_live_danmaku") private var liveDanmakuEnabled: Bool = false
    @State private var danmakuComments: [EpisodeCommentItem] = []
    @State private var danmakuFetchedKey: String = ""
    @State private var danmakuFetchTask: Task<Void, Never>? = nil

    private var isAnySheetPresented: Bool {
        showMoreSettingsSheet || showVoiceoverSheet || showHandoffSheet || showSaveMomentSheet || showEpisodesSheet || showTvZapSheet || showPlayerTvEpgSheet || showExtSubSheet || showPartyChatSheet || (selectedInSightPerson != nil) || (translatedSourceWord != nil)
    }

    private var launchSyncKey: String {
        let cur = vm.playerLaunch ?? launch
        return "\(cur.id.uuidString)|\(cur.isOnlineGpuWarming)|\(cur.streamUrl)"
    }

    private var globalPosSec: Double {
        launch.seekOffsetSec + clockHost.clock.localPosSec
    }

    private func effectiveDuration(for current: PlayerLaunch) -> Double {
        let itemDurRaw = clockHost.clock.itemDurationSec
        if current.durationSec > 30.0 {
            if current.seekOffsetSec <= 1.0 && itemDurRaw.isFinite && itemDurRaw > 30.0 {
                return max(current.durationSec, itemDurRaw)
            }
            return current.durationSec
        }
        let itemDur = (itemDurRaw.isFinite && itemDurRaw > 0.0) ? itemDurRaw : 0.0
        return max(current.seekOffsetSec + itemDur, 1.0)
    }

    private var totalDurationSec: Double {
        effectiveDuration(for: launch)
    }

    var body: some View {
        GeometryReader { geo in
            let safeW = max(1, geo.size.width)
            let safeH = max(1, geo.size.height)
            let fullScreenW = safeW + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing
            let fullScreenH = safeH + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
            let isLandscape = safeW > safeH
            let isFillZoom = (videoGravity == .resizeAspectFill)
            let useVividFrame = (vm.ambientLightMode == "vivid" && !isFillZoom)
            let haloUrl = vm.api.resolveImageUrl(launch.item.nonEmptyBackdrop ?? launch.item.nonEmptyPoster, item: launch.item, width: 480)
            let stageSize: CGSize = {
                if isFillZoom {
                    return CGSize(width: fullScreenW, height: fullScreenH)
                }
                let availW: CGFloat = max(200, safeW - (useVividFrame ? (isLandscape ? 20 : 12) : 0))
                let availH: CGFloat = max(140, safeH - (useVividFrame ? (isLandscape ? 14 : 24) : 0))
                let va = max(0.5, min(2.8, videoAspect))
                if availW / availH > va {
                    return CGSize(width: availH * va, height: availH)
                } else {
                    return CGSize(width: availW, height: availW / va)
                }
            }()
            ZStack {
                // Aspect-Fitted Video Layer + Metal AI Shader + PiP (zero black pillarbox/letterbox inside rounded frame)
                PlayerSurfaceRepresentable(
                    player: player,
                    videoGravity: videoGravity,
                    pipHolder: pipHolder,
                    aiMode: vm.resolvedAiMode(for: launch),
                    isPlaying: isPlaying,
                    videoWidth: videoWidth
                )
                .scaleEffect(aspectFrameMode == "imax" ? 1.08 : 1.0)
                .frame(width: stageSize.width, height: stageSize.height)
                .clipShape(RoundedRectangle(cornerRadius: useVividFrame ? 16 : 0, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: useVividFrame ? 16 : 0, style: .continuous)
                        .stroke(Color.white.opacity(useVividFrame ? 0.20 : 0.0), lineWidth: 1)
                )
                .shadow(color: .black.opacity(useVividFrame ? 0.60 : 0.0), radius: useVividFrame ? 24 : 0, x: 0, y: 10)
                .ignoresSafeArea(edges: isFillZoom ? .all : [])

                // Watch Party Floating Mini-Chat Overlay
                if !showPartyChatSheet && !vm.partyMiniChatMessages.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(vm.partyMiniChatMessages) { m in
                            Text("\(m.is_host == true ? "[Хост] " : "")\(m.name ?? "Чат"): \(m.text ?? "")")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color(red: 0.06, green: 0.09, blue: 0.16).opacity(0.82), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.cyan.opacity(0.32), lineWidth: 1))
                                .task(id: m.id) {
                                    try? await Task.sleep(nanoseconds: 5_500_000_000)
                                    vm.dismissMiniChatMessage(m.id)
                                }
                        }
                    }
                    .frame(maxWidth: 320, alignment: .leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, 18)
                    .padding(.bottom, showHud ? 108 : 26)
                    .allowsHitTesting(false)
                }

                // Touch Gesture Surface (Single tap HUD toggle, Double-tap -/+15s, Long press 2x, Vertical brightness/volume drag)
                GestureSurface(
                    size: geo.size,
                    onSingleTap: {
                        guard !launch.isOnlineGpuWarming else { return }
                        registerUserInteraction()
                        withAnimation(.easeInOut(duration: 0.2)) { showHud.toggle() }
                        if showHud { scheduleAutoHideHud() }
                    },
                    onDoubleTapLeft: {
                        guard !launch.isOnlineGpuWarming else { return }
                        registerUserInteraction()
                        seekRelative(by: -15.0)
                        flashSeekBadge("-15 с")
                    },
                    onDoubleTapRight: {
                        guard !launch.isOnlineGpuWarming else { return }
                        registerUserInteraction()
                        seekRelative(by: 15.0)
                        flashSeekBadge("+15 с")
                    },
                    onLongPressChanged: { active in
                        guard !launch.isOnlineGpuWarming else { return }
                        if active { registerUserInteraction() }
                        rate2xActive = active
                        if active {
                            player.rate = 2.0
                        } else if isPlaying {
                            player.rate = playbackSpeed
                        } else {
                            player.rate = 0.0
                        }
                    },
                    onLeftVerticalDragStart: {
                        dragStartBrightness = Double(UIScreen.main.brightness)
                    },
                    onLeftVerticalDrag: { deltaY in
                        let newB = min(1.0, max(0.05, dragStartBrightness - Double(deltaY / max(220.0, geo.size.height * 0.6))))
                        UIScreen.main.brightness = CGFloat(newB)
                        brightnessChangedByGesture = true
                        dragFeedbackText = "Яркость \(Int(newB * 100))%"
                    },
                    onRightVerticalDragStart: {
                        dragStartVolume = player.volume
                    },
                    onRightVerticalDrag: { deltaY in
                        let newV = min(1.0, max(0.0, dragStartVolume - Float(deltaY / max(220.0, geo.size.height * 0.6))))
                        player.volume = newV
                        dragFeedbackText = "Громкость \(Int(newV * 100))%"
                    },
                    onDragEnd: {
                        dragFeedbackText = nil
                    }
                )

                // Dual Subtitles Layer (above GestureSurface so individual words are tappable without blocking empty space)
                if (!parsedCues.isEmpty && (activeSubIndex >= 0 || selectedExtSubUrl != nil)) || (!secondaryParsedCues.isEmpty && secondarySubtitleIndex >= 0) {
                    PlayerSubtitleClockLayer(
                        clock: clockHost.clock,
                        launch: launch,
                        activeSubIndex: activeSubIndex,
                        selectedExtSubUrl: selectedExtSubUrl,
                        parsedCues: parsedCues,
                        cuesUseGlobalTime: cuesUseGlobalTime,
                        secondarySubtitleIndex: secondarySubtitleIndex,
                        secondaryParsedCues: secondaryParsedCues,
                        secondaryCuesUseGlobalTime: secondaryCuesUseGlobalTime,
                        subDelaySec: subDelaySec,
                        size: geo.size,
                        fontSize: vm.subFontSize,
                        bgAlpha: vm.subBgAlpha,
                        defaultColorHex: vm.subColorHex,
                        bottomInset: showHud ? (isLandscape ? 92 : 124) : 44,
                        onTapWord: { word in
                            handleSubtitleWordTap(word)
                        }
                    )
                    .zIndex(18)
                }

                // Live Timecode Comments Overlay (Danmaku, v3.2.0)
                if liveDanmakuEnabled && launch.tvChannel == nil && !danmakuComments.isEmpty {
                    PlayerDanmakuClockLayer(
                        clock: clockHost.clock,
                        launch: launch,
                        comments: danmakuComments,
                        topInset: showHud ? (isLandscape ? 64 : 108) : 22,
                        maxWidth: min(440, safeW - 32)
                    )
                    .allowsHitTesting(false)
                    .zIndex(19)
                }

                // Center Indicators (2x, Seek Badge, Drag Feedback, Buffering, Interactive Error Card)
                VStack(spacing: 10) {
                    if rate2xActive {
                        GlassStatusPill(icon: "forward.fill", text: "2.0x")
                            .allowsHitTesting(false)
                    }
                    if let badge = seekBadgeText {
                        GlassStatusPill(icon: badge.hasPrefix("+") ? "goforward" : "gobackward", text: badge)
                            .allowsHitTesting(false)
                    }
                    if let df = dragFeedbackText {
                        GlassStatusPill(icon: df.hasPrefix("Громк") ? "speaker.wave.2.fill" : "sun.max.fill", text: df)
                            .allowsHitTesting(false)
                    }
                    if launch.isOnlineGpuWarming {
                        VStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(PfColors.accent.opacity(0.18))
                                    .frame(width: 56, height: 56)
                                ProgressView()
                                    .tint(PfColors.accent)
                                    .scaleEffect(1.35)
                            }
                            VStack(spacing: 5) {
                                Text("PanderVision 4K нейро-генерация...")
                                    .font(.system(size: 15.5, weight: .bold))
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.center)
                                Text("Готовим первый 4K кадр...")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(PfColors.textSecondary)
                                    .multilineTextAlignment(.center)
                            }
                            GlassPillButton(title: "Смотреть без 4K", icon: "play.fill") {
                                vm.cancelOnlineGpuWarmupAndPlayRaw(for: launch)
                            }
                            .padding(.top, 2)
                        }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 20)
                        .frame(maxWidth: 330)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(PfColors.accent.opacity(0.45), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.45), radius: 24, x: 0, y: 10)
                    } else if let errTxt = playerErrorText {
                        VStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(PfColors.accent)
                            Text("Не удалось открыть видео")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                            Text(errTxt)
                                .font(.system(size: 12.5))
                                .foregroundStyle(PfColors.textSecondary)
                                .multilineTextAlignment(.center)
                                .lineLimit(3)
                            Button("Закрыть плеер") {
                                vm.closePlayer()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(PfColors.accent)
                        }
                        .padding(18)
                        .frame(maxWidth: 320)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
                    } else if isBuffering {
                        ProgressView()
                            .tint(PfColors.accent)
                            .scaleEffect(1.3)
                            .padding(14)
                            .background(.ultraThinMaterial, in: Circle())
                            .allowsHitTesting(false)
                    }
                }
                .zIndex(28)

                if showBufferingBanner {
                    VStack {
                        HStack(spacing: 10) {
                            Text("Частые фризы? Снизить качество")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.white)
                            GlassPillButton(title: "720p", icon: "sparkles.tv", primary: true) {
                                showBufferingBanner = false
                                stallDates.removeAll()
                                if launch.isOnlineGpu {
                                    vm.toggleOnlineGpu(for: launch, curPosSec: globalPosSec)
                                } else if launch.mode == "torrent" {
                                    switchTorrentQuality("720p")
                                } else if launch.mode == "aniliberty", let ani = launch.aniliberty {
                                    vm.playAniLiberty(launch.item, src: ani, index: launch.aniIndex, quality: "720p", resumeSec: globalPosSec, bypassGpuPreload: true)
                                }
                            }
                            GlassPillButton(title: "Скрыть") {
                                showBufferingBanner = false
                                bufferingBannerDismissed = true
                                stallDates.removeAll()
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PfColors.accent.opacity(0.55), lineWidth: 1))
                        .padding(.top, 70)
                        Spacer()
                    }
                }

                // Controls HUD (100% bounded within safe area — zero bottom/edge clipping)
                if showHud || launch.isOnlineGpuWarming {
                    let hudSidePad: CGFloat = isLandscape ? 14 : 12
                    let hudAvailW = max(240, safeW - hudSidePad * 2)
                    VStack(spacing: 0) {
                        topControlBar(availWidth: hudAvailW, isLandscape: isLandscape)
                        Spacer(minLength: 8)
                        if !isPlaying && !isBuffering && !launch.isOnlineGpuWarming && launch.tvChannel == nil {
                            pauseInSightStrip
                                .padding(.bottom, 8)
                        }
                        if !launch.isOnlineGpuWarming {
                            bottomControlBar(isLandscape: isLandscape)
                        }
                    }
                    .padding(.horizontal, hudSidePad)
                    .padding(.top, isLandscape ? 6 : 8)
                    .padding(.bottom, isLandscape ? 6 : 8)
                    .frame(width: safeW, height: safeH)
                    .background(
                        LinearGradient(
                            colors: [.black.opacity(0.68), .clear, .clear, .black.opacity(0.74)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                    )
                    .transition(.opacity)
                }

                // Skip Opening / Ending Button (isolated clock observer, always ABOVE Controls HUD)
                PlayerSkipClockOverlay(
                    clock: clockHost.clock,
                    launch: launch,
                    skipSegments: vm.playerSkipSegments,
                    upNextSeconds: upNextSeconds,
                    showHud: showHud,
                    isLandscape: isLandscape
                ) { key, label, target, isOutro in
                    performSkip(key: key, label: label, target: target, isOutro: isOutro)
                }

                // Apple TV+ Up Next Countdown Overlay (always ABOVE Controls HUD)
                if let cdSec = upNextSeconds, !upNextDismissed, hasNextEpisode {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            VStack(alignment: .leading, spacing: 8) {
                                Text(upNextAwaitingManualTap ? "Вы ещё смотрите? Следующая серия" : "Следующая серия через \(cdSec)…")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                HStack(spacing: 8) {
                                    GlassPillButton(title: "Смотреть", icon: "forward.end.fill", primary: true) {
                                        registerUserInteraction()
                                        cancelUpNextCountdown(dismissed: true)
                                        playNextEpisode()
                                    }
                                    GlassPillButton(title: "Отмена", icon: "xmark") {
                                        registerUserInteraction()
                                        cancelUpNextCountdown(dismissed: true)
                                    }
                                }
                            }
                            .padding(14)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.28), lineWidth: 1))
                            .padding(.trailing, 18)
                            .padding(.bottom, showHud ? (isLandscape ? 108 : 142) : 28)
                        }
                    }
                    .zIndex(31)
                }

                // Tap-to-Translate Frosted Liquid Glass Pill
                if let srcWord = translatedSourceWord {
                    VStack {
                        Spacer()
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                Image(systemName: "character.book.closed.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(PfColors.accent)
                                    .frame(width: 30, height: 30)
                                    .background(PfColors.accent.opacity(0.18), in: Circle())
                                    .overlay(Circle().stroke(PfColors.accent.opacity(0.45), lineWidth: 0.9))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(srcWord)
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(2)
                                    if isTranslatingWord {
                                        HStack(spacing: 6) {
                                            ProgressView()
                                                .tint(PfColors.accent)
                                                .scaleEffect(0.8)
                                            Text("Перевод…")
                                                .font(.system(size: 12.5, weight: .medium))
                                                .foregroundStyle(PfColors.textSecondary)
                                        }
                                    } else {
                                        Text(translatedResultText ?? "Перевод не найден")
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .foregroundStyle(Color(hexString: "#BAE6FD"))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                Spacer(minLength: 4)
                                Button {
                                    dismissTranslationPill(resume: false)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(.white.opacity(0.8))
                                        .frame(width: 28, height: 28)
                                        .background(Color.white.opacity(0.10), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }

                            HStack {
                                Spacer()
                                GlassPillButton(title: "Продолжить", icon: "play.fill", primary: true) {
                                    dismissTranslationPill(resume: true)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .frame(maxWidth: min(360, safeW - 32))
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .stroke(PfColors.accent.opacity(0.45), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.5), radius: 22, x: 0, y: 8)
                        .padding(.bottom, showHud ? (isLandscape ? 104 : 138) : 34)
                    }
                    .zIndex(34)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .frame(width: safeW, height: safeH)
            .background(
                ZStack {
                    Color.black
                    if vm.ambientLightMode != "off", let haloUrl {
                        AsyncImage(url: haloUrl) { phase in
                            if case .success(let img) = phase {
                                img.resizable().scaledToFill()
                            }
                        }
                        .frame(width: fullScreenW, height: fullScreenH)
                        .scaleEffect(1.14)
                        .saturation(1.85)
                        .blur(radius: 44)
                        .opacity(vm.ambientLightMode == "vivid" ? 0.62 : 0.28)
                    }
                }
                .frame(width: fullScreenW, height: fullScreenH)
                .clipped()
                .ignoresSafeArea()
                .allowsHitTesting(false)
            )
        }
        .statusBarHidden(!showHud)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            hasDisappeared = false
            initialBrightness = UIScreen.main.brightness
            brightnessChangedByGesture = false
            UIApplication.shared.isIdleTimerDisabled = true
            pipHolder.onDidStartPiP = {
                vm.isPipActive = true
            }
            pipHolder.onDidStopPiP = {
                vm.isPipActive = false
                if hasDisappeared {
                    saveCurrentProgress()
                    nowPlaying.teardown()
                    cleanupPlayer()
                    if vm.playerLaunch == nil || vm.playerLaunch?.id == launch.id {
                        vm.stopActiveTranscodeIfNeeded(useBackgroundTask: true, sessionId: launch.sessionId)
                    }
                }
            }
            configureAudioSession()
            installSystemObservers()
            syncLaunchIfNeeded()
            if launch.tvChannel != nil && vm.liveTvChannels.isEmpty {
                Task { await vm.loadLiveTv() }
            }
        }
        .task(id: launchSyncKey) {
            syncLaunchIfNeeded()
        }
        .onChange(of: launchSyncKey) { _ in
            syncLaunchIfNeeded()
        }
        .onChange(of: isAnySheetPresented) { presented in
            if presented {
                hideHudTask?.cancel()
                hideHudTask = nil
            } else if showHud {
                scheduleAutoHideHud()
            }
        }
        .onChange(of: vm.audioBoostEnabled) { _ in
            configureAudioSession()
        }
        .onChange(of: liveDanmakuEnabled) { enabled in
            if enabled {
                loadDanmakuCommentsIfNeeded(for: vm.playerLaunch ?? launch)
            } else {
                danmakuFetchTask?.cancel()
                danmakuFetchTask = nil
            }
        }
        .onDisappear {
            hasDisappeared = true
            danmakuFetchTask?.cancel()
            danmakuFetchTask = nil
            rate2xActive = false
            UIApplication.shared.isIdleTimerDisabled = false
            if brightnessChangedByGesture, let orig = initialBrightness {
                UIScreen.main.brightness = orig
                brightnessChangedByGesture = false
            }
            saveCurrentProgress()
            if !pipHolder.isPipActiveNow {
                nowPlaying.teardown()
                cleanupPlayer()
                if vm.playerLaunch == nil || vm.playerLaunch?.id == launch.id {
                    vm.stopActiveTranscodeIfNeeded(sessionId: launch.sessionId)
                }
            }
        }
        .onChange(of: vm.dialogueBoostLevel) { _ in
            configureAudioSession()
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active {
                upNextTask?.cancel()
                upNextTask = nil
                if !upNextAwaitingManualTap {
                    upNextSeconds = nil
                }
            }
        }
        .onChange(of: isPlaying) { playingNow in
            if playingNow {
                insightFrameTask?.cancel()
                insightFrameTask = nil
                insightAnalyzingFrame = false
                if !insightRecognizingMusic {
                    insightMusicTask?.cancel()
                    insightMusicTask = nil
                }
            } else {
                triggerInSightOnPause()
            }
        }
        .sheet(item: $selectedInSightPerson) { person in
            InSightPersonCreditsSheet(
                person: person,
                onOpenTitle: { targetItem in
                    selectedInSightPerson = nil
                    saveCurrentProgress()
                    vm.closePlayer()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        vm.openDetail(targetItem)
                    }
                },
                onSearchCatalog: { query in
                    selectedInSightPerson = nil
                    saveCurrentProgress()
                    vm.closePlayer()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        vm.selectTab(.search)
                        Task { await vm.runSearch(query: query) }
                    }
                },
                onDismiss: {
                    selectedInSightPerson = nil
                }
            )
            .environmentObject(vm)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .modifier(LiquidGlassSheetBackgroundModifier())
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showMoreSettingsSheet) {
            PlayerMoreSettingsSheet(
                launch: launch,
                clock: clockHost.clock,
                gpuOnline: vm.gpuOnline,
                rx9070AutoEnabled: vm.rx9070AutoEnabled,
                rx9070Fps60: vm.rx9070Fps60,
                aiUpscaleMode: vm.resolvedAiMode(for: launch),
                isHighResStream: vm.isHighResHardwareStream(launch),
                onlineGpuUpgrading: vm.onlineGpuUpgrading,
                playbackSpeed: playbackSpeed,
                ambientLightMode: vm.ambientLightMode,
                aspectFrameMode: aspectFrameMode,
                autoSkipEnabled: vm.autoSkipEnabled,
                sleepEndOfEpisode: sleepEndOfEpisode,
                sleepSelectedPresetMinutes: sleepSelectedPresetMinutes,
                resolvedShikiId: resolvedShikiIdForLaunch,
                isPartyActive: vm.activeParty != nil,
                onToggle4kGpu: {
                    if launch.mode == "hls" || launch.mode == "aniliberty" {
                        showMoreSettingsSheet = false
                        vm.toggleOnlineGpu(for: launch, curPosSec: globalPosSec)
                    } else if launch.mode == "torrent" {
                        showMoreSettingsSheet = false
                        let nextQ = launch.transcodeQuality.lowercased() == "4k" ? "auto" : "4k"
                        switchTorrentQuality(nextQ)
                    } else {
                        vm.setRx9070Auto(!vm.rx9070AutoEnabled)
                    }
                },
                onToggle60Fps: {
                    let nextF = !vm.rx9070Fps60
                    vm.setRx9070Fps60(nextF)
                    if launch.isOnlineGpu {
                        showMoreSettingsSheet = false
                        vm.triggerOnlineGpuUpgrade(for: launch, targetQuality: launch.gpuQuality, resumeOverride: globalPosSec, silentIfOffline: false)
                    } else if launch.mode == "torrent" && (launch.transcodeQuality.lowercased() == "4k" || launch.transcodeQuality.lowercased().contains("1440p")) {
                        showMoreSettingsSheet = false
                        switchTorrentQuality(launch.transcodeQuality)
                    } else {
                        vm.showToast("PanderVision 60 FPS: \(nextF ? "Вкл" : "Выкл")")
                    }
                },
                onToggleAnime4k: {
                    if vm.isHighResHardwareStream(launch) {
                        vm.showToast("На 4K-потоке Metal AI отключён для плавности")
                        return
                    }
                    let cur = vm.resolvedAiMode(for: launch)
                    let next = (cur == "anime4k") ? "off" : "anime4k"
                    vm.aiUpscaleMode = next
                    vm.store.aiUpscaleMode = next
                    vm.showToast("Улучшение картинки: \(pfHumanizeAiMode(next))")
                },
                onSelectSpeed: { sp in
                    playbackSpeed = sp
                    if isPlaying && !rate2xActive { player.rate = sp }
                },
                onSelectAmbient: { modeKey in
                    vm.setAmbientLightMode(modeKey)
                },
                onSelectAspectMode: { modeKey in
                    applyAspectFrameMode(modeKey)
                },
                onToggleAutoSkip: {
                    vm.toggleAutoSkip()
                },
                onToggleNightMode: {
                    showMoreSettingsSheet = false
                    let file = launch.torrentFiles.first(where: { $0.id == launch.torrentFileId })
                        ?? TorrentFileEntry(id: launch.torrentFileId ?? 1, name: launch.title, path: nil, size: 0, season: nil, episode: launch.episodeNum)
                    Task {
                        await vm.startTorrentPlayback(
                            item: launch.item,
                            hash: launch.torrentHash,
                            files: launch.torrentFiles,
                            file: file,
                            audioIdx: launch.audioIndex,
                            seekSec: globalPosSec,
                            quality: launch.transcodeQuality,
                            nightMode: !launch.nightMode
                        )
                    }
                },
                onSelectSleepTimer: { mins, endOfEp in
                    setSleepTimer(minutes: mins, endOfEp: endOfEp)
                },
                onMarkShiki: { epNum in
                    vm.manualMarkShikiEpisode(item: launch.item, episodeNum: epNum)
                },
                onSendHandoff: {
                    showMoreSettingsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        showHandoffSheet = true
                    }
                },
                onWatchParty: {
                    showMoreSettingsSheet = false
                    vm.createOrShareParty(launch, posSec: globalPosSec, paused: !isPlaying)
                },
                onDismiss: {
                    showMoreSettingsSheet = false
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .modifier(LiquidGlassSheetBackgroundModifier())
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showVoiceoverSheet) {
            PlayerVoiceoverSheet(
                launch: launch,
                animeVoices: (launch.mode == "aniliberty" && vm.activeDetailItem?.stableUid == launch.item.stableUid) ? vm.detailAnimeVoices : [],
                audioBoostEnabled: vm.audioBoostEnabled,
                onSelectLocalAudio: { idx in
                    showVoiceoverSheet = false
                    switchLocalAudioTrack(idx)
                },
                onSelectOnlineAudio: { idx in
                    showVoiceoverSheet = false
                    selectOnlineAudio(idx)
                },
                onSelectTorrentAudio: { idx in
                    showVoiceoverSheet = false
                    switchAudioTrack(idx)
                },
                onSelectEmbedStudio: { stName in
                    showVoiceoverSheet = false
                    vm.saveTitleSourceSelection(launch.item, mode: "embed", studio: stName)
                    let targetEps = launch.embedPackSnapshot?.studio_episodes?[stName]
                        ?? launch.embedPackSnapshot?.episodes
                        ?? launch.embedEpisodes
                    let epIdx = launch.episodeNum.flatMap { n in targetEps.firstIndex(where: { $0.ordinal == n }) }
                        ?? min(max(0, launch.embedIndex), max(0, targetEps.count - 1))
                    vm.playEmbedEpisode(launch.item, studio: stName, index: epIdx, episodesOverride: targetEps, resumeSec: globalPosSec)
                },
                onSelectAnimeVoice: { src in
                    showVoiceoverSheet = false
                    let targetIdx = launch.episodeNum.flatMap { n in src.episodes.firstIndex(where: { $0.ordinal == n }) }
                        ?? min(max(0, launch.aniIndex), max(0, src.episodes.count - 1))
                    vm.playAniLiberty(launch.item, src: src, index: targetIdx, quality: launch.aniQuality, resumeSec: globalPosSec)
                },
                onToggleAudioBoost: {
                    vm.toggleAudioBoost()
                    configureAudioSession()
                },
                onDismiss: {
                    showVoiceoverSheet = false
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .modifier(LiquidGlassSheetBackgroundModifier())
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showHandoffSheet) {
            HandoffDevicePickerSheet(
                launch: launch,
                posSec: globalPosSec,
                onSendToDevice: { targetDev in
                    showHandoffSheet = false
                    vm.sendHandoff(launch, posSec: globalPosSec, targetDevice: targetDev)
                },
                onCastConnectDevice: { dev in
                    showHandoffSheet = false
                    vm.castToConnectDevice(dev, launch: launch, posSec: globalPosSec)
                },
                onDismiss: {
                    showHandoffSheet = false
                }
            )
            .environmentObject(vm)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .modifier(LiquidGlassSheetBackgroundModifier())
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showSaveMomentSheet) {
            SaveMomentSheet(
                launch: launch,
                posSec: globalPosSec,
                onSave: { note, quote in
                    showSaveMomentSheet = false
                    vm.addSavedMoment(launch: launch, posSec: globalPosSec, note: note, quote: quote)
                },
                onDismiss: {
                    showSaveMomentSheet = false
                }
            )
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
            .modifier(LiquidGlassSheetBackgroundModifier())
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showEpisodesSheet) {
            EpisodeSwitcherSheet(launch: launch, onSelectAni: { idx in
                showEpisodesSheet = false
                if let ani = launch.aniliberty {
                    vm.playAniLiberty(launch.item, src: ani, index: idx, quality: launch.aniQuality)
                }
            }, onSelectTorrentFile: { file in
                showEpisodesSheet = false
                Task {
                    await vm.startTorrentPlayback(item: launch.item, hash: launch.torrentHash, files: launch.torrentFiles, file: file, audioIdx: launch.audioIndex, seekSec: 0.0, quality: launch.transcodeQuality)
                }
            }, onSelectOffline: { idx in
                showEpisodesSheet = false
                if idx >= 0 && idx < launch.offlineGroup.count {
                    vm.playOffline(launch.offlineGroup[idx], group: launch.offlineGroup)
                }
            }, onSelectLocalEp: { idx in
                showEpisodesSheet = false
                if idx >= 0 && idx < launch.localEpisodes.count {
                    let ep = launch.localEpisodes[idx]
                    let eNum = ep.IndexNumber ?? (idx + 1)
                    let lbl = (ep.ParentIndexNumber != nil ? "S\(ep.ParentIndexNumber!)E\(eNum)" : "Серия \(eNum)") + ((ep.Name?.isEmpty == false) ? " · \(ep.Name!)" : "")
                    vm.playLocalItem(launch.item, playId: ep.id, subtitle: lbl, episodeNum: eNum, allEpisodes: launch.localEpisodes, epIndex: idx)
                }
            }, onSelectEmbedEp: { idx in
                showEpisodesSheet = false
                vm.playEmbedEpisode(launch.item, studio: launch.embedStudio, index: idx, episodesOverride: launch.embedEpisodes)
            })
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showTvZapSheet) {
            LiquidGlassBackdrop {
                NavigationStack {
                    VStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").foregroundStyle(PfColors.textSecondary)
                            TextField("Поиск канала или передачи…", text: $tvZapQuery)
                                .textInputAutocapitalization(.never)
                                .foregroundStyle(.white)
                            if !tvZapQuery.isEmpty {
                                Button { tvZapQuery = "" } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(PfColors.textSecondary)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                        .padding(.horizontal, 16)

                        HStack(spacing: 8) {
                            Button { tvZapFavOnly = false } label: {
                                Text("Все")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(tvZapFavOnly ? Color.white.opacity(0.1) : PfColors.accent.opacity(0.35), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            Button { tvZapFavOnly = true } label: {
                                Label("Избранные", systemImage: "star.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(tvZapFavOnly ? PfColors.accent.opacity(0.35) : Color.white.opacity(0.1), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            Spacer()
                        }
                        .padding(.horizontal, 16)

                        let zq = tvZapQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        let curId = launch.tvChannel?.id ?? ""
                        let zapList = vm.liveTvChannels.filter { ch in
                            (!tvZapFavOnly || (ch.is_favorite == true)) &&
                            (zq.isEmpty ||
                            ch.name.lowercased().contains(zq) ||
                            (ch.number ?? "").contains(zq) ||
                            (ch.program_now?.title ?? "").lowercased().contains(zq))
                        }
                        ScrollView {
                            LazyVStack(spacing: 8) {
                                ForEach(zapList.prefix(120)) { ch in
                                    Button {
                                        showTvZapSheet = false
                                        vm.playLiveTvChannel(ch)
                                    } label: {
                                        HStack(spacing: 10) {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text("\((ch.number ?? "").isEmpty ? "" : "\(ch.number!). ")\(ch.name)")
                                                    .font(.system(size: 14.5, weight: .bold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)
                                                if let p = ch.program_now?.title, !p.isEmpty {
                                                    Text(p)
                                                        .font(.system(size: 12))
                                                        .foregroundStyle(PfColors.textSecondary)
                                                        .lineLimit(1)
                                                }
                                            }
                                            Spacer()
                                            if ch.id == curId {
                                                Image(systemName: "checkmark.circle.fill").foregroundStyle(PfColors.accent)
                                            }
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 10)
                                        .background(ch.id == curId ? PfColors.accent.opacity(0.22) : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 20)
                        }
                    }
                    .padding(.top, 12)
                    .navigationTitle("Переключение канала")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Закрыть") { showTvZapSheet = false }
                        }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showPlayerTvEpgSheet) {
            if let epg = playerTvEpgResp {
                LiveTvEpgSheetView(
                    resp: epg,
                    isLoadingOverride: playerTvEpgLoading,
                    onDismiss: { showPlayerTvEpgSheet = false },
                    onPlayChannel: { ch, prog in
                        showPlayerTvEpgSheet = false
                        vm.playLiveTvChannel(ch, program: prog)
                    }
                )
                .environmentObject(vm)
                .preferredColorScheme(.dark)
            } else {
                LiquidGlassBackdrop {
                    ProgressView().tint(PfColors.accent)
                }
                .preferredColorScheme(.dark)
            }
        }
        .sheet(isPresented: $showExtSubSheet) {
            ExternalSubtitlesSheet(
                results: extSubResults,
                searching: extSubSearching,
                selectedUrl: selectedExtSubUrl,
                onSearch: {
                    searchOpenSubtitles()
                },
                onSelect: { ext in
                    showExtSubSheet = false
                    loadExternalSubtitle(ext)
                }
            )
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showPartyChatSheet) {
            PartyChatSheet(
                party: vm.activeParty,
                draft: $partyChatDraft,
                onSend: { txt in
                    vm.sendPartyChat(txt)
                    partyChatDraft = ""
                },
                onTransferHost: { uid in
                    vm.transferPartyHost(uid)
                },
                onAddCurrentQueue: {
                    vm.addCurrentToPartyQueue(launch)
                },
                onRemoveQueue: { qid in
                    vm.removeFromPartyQueue(qid)
                },
                onPlayNextQueue: {
                    showPartyChatSheet = false
                    vm.playNextFromPartyQueue()
                }
            )
            .preferredColorScheme(.dark)
        }
    }

    // MARK: - Top Control Bar

    private var resolvedShikiIdForLaunch: String {
        launch.item.shikiIdText.isEmpty ? vm.detailResolvedShikiId : launch.item.shikiIdText
    }

    @ViewBuilder
    private func topCloseAndTitleBlock(maxTitleWidth: CGFloat?) -> some View {
        Button {
            if pipHolder.pipController?.isPictureInPictureActive == true {
                pipHolder.pipController?.stopPictureInPicture()
            }
            saveCurrentProgress()
            vm.closePlayer()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(PfColors.glassBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .fixedSize()
        .layoutPriority(2)

        VStack(alignment: .leading, spacing: 2) {
            Text(launch.title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
            if !launch.subtitle.isEmpty {
                Text(launch.subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(PfColors.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .frame(minWidth: 0, maxWidth: maxTitleWidth ?? .infinity, alignment: .leading)
        .layoutPriority(0)
    }

    @ViewBuilder
    private var topSystemButtons: some View {
        if pipHolder.isSupported {
            HudIconPill(icon: "pip.enter", active: pipHolder.isActive) {
                pipHolder.toggle()
            }
        }
        AirPlayRoutePickerButton()
    }

    @ViewBuilder
    private func topControlBar(availWidth: CGFloat, isLandscape: Bool) -> some View {
        if isLandscape {
            let maxTitleW = max(110, min(220, availWidth * 0.27))
            HStack(spacing: 8) {
                topCloseAndTitleBlock(maxTitleWidth: maxTitleW)
                ScrollView(.horizontal, showsIndicators: false) {
                    topToolbarPills(includeSystemButtons: false)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .frame(minWidth: 120, maxWidth: .infinity, maxHeight: 42, alignment: .trailing)
                .layoutPriority(1)
                HStack(spacing: 6) {
                    topSystemButtons
                }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    topCloseAndTitleBlock(maxTitleWidth: nil)
                    HStack(spacing: 6) {
                        topSystemButtons
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ScrollView(.horizontal, showsIndicators: false) {
                    topToolbarPills(includeSystemButtons: false)
                }
                .frame(maxWidth: .infinity, maxHeight: 38, alignment: .leading)
            }
        }
    }

    private func topToolbarPills(includeSystemButtons: Bool) -> some View {
        HStack(spacing: 7) {
                    // Episode Switcher or Live TV Zap
                    if hasEpisodes {
                        HudIconPill(icon: "list.bullet.rectangle", label: "Серии") {
                            showEpisodesSheet = true
                        }
                    }
                    if let tvCh = launch.tvChannel {
                        HudIconPill(icon: "chevron.left", label: "Пред.") {
                            switchLiveTvChannel(delta: -1)
                        }
                        HudIconPill(icon: "tv", label: "Каналы") {
                            if vm.liveTvChannels.isEmpty {
                                Task { await vm.loadLiveTv() }
                            }
                            showTvZapSheet = true
                        }
                        HudIconPill(icon: "chevron.right", label: "След.") {
                            switchLiveTvChannel(delta: 1)
                        }
                        HudIconPill(icon: "list.bullet.rectangle.portrait", label: "Программа") {
                            openPlayerTvEpg(tvCh)
                        }
                        if tvCh.dvr == true, let startTs = tvCh.program_now?.start_ts, startTs > 0 {
                            HudIconPill(icon: "backward.end.fill", label: "С начала", active: launch.isTvArchive) {
                                vm.playLiveTvChannel(tvCh, seekOffsetSec: 0, restartCurrentProgram: true)
                                vm.showToast("С начала передачи")
                            }
                        }
                        if launch.isTvArchive {
                            HudIconPill(icon: "dot.radiowaves.left.and.right", label: "В эфир", active: true) {
                                vm.playLiveTvChannel(tvCh)
                                vm.showToast("Прямой эфир")
                            }
                        }
                    }

                    // Audio, Voiceovers & Dialogue Boost Sheet Trigger (Popovers 2.0)
                    let hasMultiAudio = (launch.mode == "local" && launch.localAudioStreams.count > 1)
                        || (launch.mode == "hls" && (launch.audioTracks.count > 1 || (launch.embedPackSnapshot?.studios?.count ?? 0) > 1))
                        || (launch.mode == "aniliberty" && vm.activeDetailItem?.stableUid == launch.item.stableUid && vm.detailAnimeVoices.count > 1)
                        || launch.audioTracks.count > 1
                    HudIconPill(
                        icon: "waveform",
                        label: hasMultiAudio ? "Озвучка" : nil,
                        active: vm.audioBoostEnabled
                    ) {
                        hideHudTask?.cancel()
                        hideHudTask = nil
                        showVoiceoverSheet = true
                    }

                    // Subtitles Menu (embedded + delay + style + OpenSubtitles)
                    Menu {
                        Button {
                            selectedExtSubUrl = nil
                            selectSubtitle(-1)
                        } label: {
                            if activeSubIndex == -1 && selectedExtSubUrl == nil { Label("Выкл", systemImage: "checkmark") } else { Text("Выкл") }
                        }
                        if !launch.offlineSubPath.isEmpty {
                            Button {
                                selectedExtSubUrl = nil
                                selectSubtitle(0)
                            } label: {
                                if activeSubIndex == 0 && selectedExtSubUrl == nil { Label("Офлайн субтитры", systemImage: "checkmark") } else { Text("Офлайн субтитры") }
                            }
                        }
                        ForEach(launch.subtitleTracks) { tr in
                            Button {
                                selectedExtSubUrl = nil
                                selectSubtitle(tr.resolvedIndex)
                            } label: {
                                if activeSubIndex == tr.resolvedIndex && selectedExtSubUrl == nil {
                                    Label(tr.displayLabel, systemImage: "checkmark")
                                } else {
                                    Text(tr.displayLabel)
                                }
                            }
                        }
                        if launch.subtitleTracks.count >= 2 {
                            Divider()
                            Menu("Вторые субтитры (Dual)") {
                                Button {
                                    selectSecondarySubtitle(-1)
                                } label: {
                                    if secondarySubtitleIndex == -1 {
                                        Label("Выкл", systemImage: "checkmark")
                                    } else {
                                        Text("Выкл")
                                    }
                                }
                                ForEach(launch.subtitleTracks) { tr in
                                    Button {
                                        selectSecondarySubtitle(tr.resolvedIndex)
                                    } label: {
                                        if secondarySubtitleIndex == tr.resolvedIndex {
                                            Label(tr.displayLabel, systemImage: "checkmark")
                                        } else {
                                            Text(tr.displayLabel)
                                        }
                                    }
                                }
                            }
                        }
                        Section("Задержка субтитров (\(String(format: "%+.1f", subDelaySec)) с)") {
                            Button {
                                subDelaySec -= 0.5
                            } label: {
                                Label("Раньше на 0.5 с", systemImage: "backward.fill")
                            }
                            if abs(subDelaySec) > 0.01 {
                                Button {
                                    subDelaySec = 0.0
                                } label: {
                                    Label("Сбросить (0 с)", systemImage: "arrow.counterclockwise")
                                }
                            }
                            Button {
                                subDelaySec += 0.5
                            } label: {
                                Label("Позже на 0.5 с", systemImage: "forward.fill")
                            }
                        }
                        Divider()
                        Menu("Вид субтитров (\(Int(vm.subFontSize))pt)") {
                            Button("Мелкий (14pt)") { vm.updateSubStyle(fontSize: 14.0) }
                            Button("Обычный (17pt)") { vm.updateSubStyle(fontSize: 17.0) }
                            Button("Крупный (22pt)") { vm.updateSubStyle(fontSize: 22.0) }
                            Divider()
                            Button("Без фона") { vm.updateSubStyle(bgAlpha: 0.0) }
                            Button("Полупрозрачный фон") { vm.updateSubStyle(bgAlpha: 0.55) }
                            Button("Плотный фон") { vm.updateSubStyle(bgAlpha: 0.85) }
                            Divider()
                            Button("Белый текст") { vm.updateSubStyle(colorHex: "#FFFFFF") }
                            Button("Жёлтый текст") { vm.updateSubStyle(colorHex: "#FDE047") }
                            Button("Голубой текст") { vm.updateSubStyle(colorHex: "#7DD3FC") }
                        }
                        Divider()
                        Button("Найти в OpenSubtitles…") {
                            showExtSubSheet = true
                            if extSubResults.isEmpty {
                                searchOpenSubtitles()
                            }
                        }
                    } label: {
                        let subOn = activeSubIndex >= 0 || selectedExtSubUrl != nil || secondarySubtitleIndex >= 0
                        let subLbl: String? = secondarySubtitleIndex >= 0 ? "2× Субт" : (subOn ? "Субт" : nil)
                        HudIconLabel(icon: "captions.bubble", label: subLbl, active: subOn)
                    }

                    // Unified Quality, PanderVision 4K & Metal AI Menu
                    let aiModeNow = vm.resolvedAiMode(for: launch)
                    let qualityBadgeText: String = {
                        if launch.isOnlineGpuWarming || vm.onlineGpuUpgrading { return "4K…" }
                        if launch.isOnlineGpu {
                            let qLow = launch.gpuQuality.lowercased()
                            return qLow.contains("1440") ? "2K AI" : "4K AI"
                        }
                        if launch.mode == "torrent" {
                            return launch.transcodeQuality.lowercased() == "4k" ? "4K AI" : pfHumanizeQuality(launch.transcodeQuality)
                        }
                        if launch.mode == "aniliberty" { return pfHumanizeQuality(launch.aniQuality) }
                        return aiModeNow != "off" ? pfHumanizeAiMode(aiModeNow) : "Качество"
                    }()
                    Menu {
                        if launch.mode == "torrent" {
                            Section("Качество потока") {
                                ForEach(["auto", "4k", "1080p", "720p", "480p"], id: \.self) { q in
                                    Button {
                                        switchTorrentQuality(q)
                                    } label: {
                                        let lbl = q == "4k" ? "4K · PanderVision" : pfHumanizeQuality(q)
                                        if launch.transcodeQuality.lowercased() == q {
                                            Label(lbl, systemImage: "checkmark")
                                        } else {
                                            Text(lbl)
                                        }
                                    }
                                }
                            }
                            Section("Плавность") {
                                Button {
                                    let nextF = !vm.rx9070Fps60
                                    vm.setRx9070Fps60(nextF)
                                    if launch.transcodeQuality == "4k" || launch.transcodeQuality.contains("1440p") {
                                        switchTorrentQuality(launch.transcodeQuality)
                                    } else {
                                        vm.showToast("PanderVision 60 FPS: \(nextF ? "Вкл" : "Выкл")")
                                    }
                                } label: {
                                    if vm.rx9070Fps60 {
                                        Label("PanderVision 60 FPS", systemImage: "checkmark")
                                    } else {
                                        Text("PanderVision 60 FPS")
                                    }
                                }
                            }
                        } else if launch.mode == "hls" || launch.mode == "aniliberty" {
                            Section("PanderVision 4K") {
                                ForEach(["anime4k_4k", "fsrcnnx_4k", "anime4k_1440p", "fsrcnnx_1440p"], id: \.self) { gq in
                                    Button {
                                        vm.toggleOnlineGpu(for: launch, curPosSec: globalPosSec, targetQuality: gq)
                                    } label: {
                                        let lbl = pfHumanizeQuality(gq)
                                        if launch.isOnlineGpu && launch.gpuQuality == gq {
                                            Label(lbl, systemImage: "checkmark")
                                        } else {
                                            Text(lbl)
                                        }
                                    }
                                }
                                Button {
                                    let nextF = !vm.rx9070Fps60
                                    vm.setRx9070Fps60(nextF)
                                    if launch.isOnlineGpu {
                                        vm.triggerOnlineGpuUpgrade(for: launch, targetQuality: launch.gpuQuality, resumeOverride: globalPosSec, silentIfOffline: false)
                                    } else {
                                        vm.showToast("PanderVision 60 FPS: \(nextF ? "Вкл" : "Выкл")")
                                    }
                                } label: {
                                    if vm.rx9070Fps60 {
                                        Label("PanderVision 60 FPS", systemImage: "checkmark")
                                    } else {
                                        Text("PanderVision 60 FPS")
                                    }
                                }
                                if launch.isOnlineGpu {
                                    Button("Прямой поток (без PanderVision)") {
                                        vm.toggleOnlineGpu(for: launch, curPosSec: globalPosSec)
                                    }
                                }
                            }
                            if launch.mode == "aniliberty", let ani = launch.aniliberty, launch.aniIndex < ani.episodes.count {
                                Section("AniLiberty поток") {
                                    let streams = ani.episodes[launch.aniIndex].streams
                                    ForEach(["1080p", "720p", "480p"].filter { streams[$0] != nil }, id: \.self) { q in
                                        Button {
                                            vm.playAniLiberty(launch.item, src: ani, index: launch.aniIndex, quality: q, resumeSec: globalPosSec, bypassGpuPreload: true)
                                        } label: {
                                            if !launch.isOnlineGpu && launch.aniQuality == q {
                                                Label(pfHumanizeQuality(q), systemImage: "checkmark")
                                            } else {
                                                Text(pfHumanizeQuality(q))
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Section("Улучшение картинки (Metal AI)") {
                            ForEach(["anime4k", "kino", "off"], id: \.self) { mode in
                                Button {
                                    vm.aiUpscaleMode = mode
                                    vm.store.aiUpscaleMode = mode
                                    vm.showToast("Улучшение картинки: \(pfHumanizeAiMode(mode))")
                                } label: {
                                    if aiModeNow == mode {
                                        Label(pfHumanizeAiMode(mode), systemImage: "checkmark")
                                    } else {
                                        Text(pfHumanizeAiMode(mode))
                                    }
                                }
                            }
                        }
                    } label: {
                        HudIconLabel(
                            icon: launch.isOnlineGpu ? "bolt.fill" : "sparkles.tv",
                            label: qualityBadgeText,
                            active: launch.isOnlineGpu || vm.onlineGpuUpgrading || aiModeNow != "off"
                        )
                    }

                    // Watch Party Reactions + Chat (SF Symbols inside Liquid Glass capsules)
                    if vm.activeParty != nil {
                        let reactionSpecs: [(token: String, icon: String, tint: Color)] = [
                            ("love", "heart.fill", Color(hexString: "#FB7185")),
                            ("laugh", "face.smiling.fill", Color(hexString: "#FBBF24")),
                            ("wow", "sparkles", Color(hexString: "#38BDF8")),
                            ("fire", "flame.fill", Color(hexString: "#FB923C")),
                        ]
                        ForEach(reactionSpecs, id: \.token) { spec in
                            Button {
                                vm.sendPartyEmoji(spec.token)
                            } label: {
                                Image(systemName: spec.icon)
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(spec.tint)
                                    .frame(width: 32, height: 32)
                                    .background(.ultraThinMaterial, in: Circle())
                                    .overlay(Circle().stroke(spec.tint.opacity(0.45), lineWidth: 0.9))
                            }
                            .buttonStyle(.plain)
                        }
                        HudIconPill(
                            icon: "bubble.left.and.bubble.right.fill",
                            label: vm.partyChatUnreadCount > 0 ? "\(vm.partyChatUnreadCount)" : "Чат",
                            active: vm.partyChatUnreadCount > 0
                        ) {
                            showPartyChatSheet = true
                            vm.clearPartyChatUnread()
                        }
                    }

                    // Player 3.5 Quick Pills: What Did They Say (-10s), Dialogue Boost 3-level, Aspect Mode, Save Scene
                    if launch.tvChannel == nil {
                        HudIconPill(icon: "gobackward.10", label: "Что сказал?") {
                            triggerWhatDidTheySay()
                        }
                    }

                    let boostLabel = vm.dialogueBoostLevel == 2 ? "Речь Макс" : (vm.dialogueBoostLevel == 1 ? "Речь +" : "Речь")
                    HudIconPill(
                        icon: "speaker.wave.3.fill",
                        label: boostLabel,
                        active: vm.dialogueBoostLevel > 0
                    ) {
                        vm.cycleDialogueBoostLevel()
                        configureAudioSession()
                    }

                    let aspectLabel = aspectFrameMode == "imax" ? "IMAX" : (aspectFrameMode == "fill" ? "Без полос" : "Оригинал")
                    HudIconPill(
                        icon: "aspectratio",
                        label: aspectLabel,
                        active: aspectFrameMode != "original"
                    ) {
                        let nextMode = aspectFrameMode == "original" ? "fill" : (aspectFrameMode == "fill" ? "imax" : "original")
                        applyAspectFrameMode(nextMode)
                        let lbl = nextMode == "imax" ? "IMAX (1.08x)" : (nextMode == "fill" ? "Без полос" : "Оригинал")
                        vm.showToast("Формат кадра: \(lbl)")
                    }

                    // Save Moment, Share Moment (?t=sec), Live Danmaku Comments & Handoff 2.0 Device Picker
                    if launch.tvChannel == nil {
                        HudIconPill(
                            icon: "bubble.left.and.bubble.right",
                            label: "Комменты",
                            active: liveDanmakuEnabled
                        ) {
                            liveDanmakuEnabled.toggle()
                            if liveDanmakuEnabled {
                                loadDanmakuCommentsIfNeeded(for: vm.playerLaunch ?? launch)
                                vm.showToast("Живые таймкод-комментарии вкл.")
                            } else {
                                vm.showToast("Живые таймкод-комментарии выкл.")
                            }
                        }
                        HudIconPill(icon: "bookmark.fill", label: "Сцена") {
                            hideHudTask?.cancel()
                            hideHudTask = nil
                            showSaveMomentSheet = true
                        }
                        HudIconPill(icon: "link", label: "Момент") {
                            let encUid = launch.item.stableUid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? launch.item.stableUid
                            let tSec = max(0, Int(globalPosSec))
                            let shareStr = "https://kino.gamepander.ru/watch/\(encUid)?t=\(tSec)"
                            UIPasteboard.general.string = shareStr
                            vm.showToast("Ссылка на момент \(formatSecondsClock(Double(tSec))) скопирована")
                        }
                        HudIconPill(icon: "tv.and.hifispeaker.fill", label: "На ТВ") {
                            hideHudTask?.cancel()
                            hideHudTask = nil
                            showHandoffSheet = true
                        }
                    }

                    // Liquid Glass Settings & Actions Sheet Trigger (Speed, Ambilight, Fit/Fill, AutoSkip, Sleep, Shikimori, Share, TV, Party)
                    let settingsBadgeActive = abs(playbackSpeed - 1.0) > 0.05 || sleepEndOfEpisode || sleepTimerActive || launch.nightMode || vm.activeParty != nil
                    HudIconPill(icon: "slider.horizontal.3", active: settingsBadgeActive) {
                        hideHudTask?.cancel()
                        hideHudTask = nil
                        showMoreSettingsSheet = true
                    }

                    if includeSystemButtons {
                        topSystemButtons
                    }
        }
    }

    // MARK: - Bottom Control Bar

    private func bottomControlBar(isLandscape: Bool) -> some View {
        VStack(spacing: isLandscape ? 6 : 10) {
            PlayerTimeScrubberSection(
                clock: clockHost.clock,
                api: vm.api,
                launch: launch,
                skipSegments: vm.playerSkipSegments,
                spacing: isLandscape ? 6 : 10,
                showRemainingTime: vm.showRemainingTime,
                onToggleRemainingTime: {
                    vm.toggleShowRemainingTime()
                },
                onScrubbingChanged: { editing in
                    isScrubbing = editing
                    if editing {
                        hideHudTask?.cancel()
                        hideHudTask = nil
                    } else {
                        scheduleAutoHideHud()
                    }
                },
                onCommitSeek: { target in
                    performSeek(to: target)
                }
            )

            HStack(spacing: 24) {
                if launch.tvChannel != nil {
                    Button {
                        switchLiveTvChannel(delta: -1)
                    } label: {
                        Image(systemName: "chevron.backward.to.line")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().stroke(PfColors.glassBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                } else if hasPrevEpisode {
                    Button {
                        playPrevEpisode()
                    } label: {
                        Image(systemName: "backward.end.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    seekRelative(by: -15.0)
                    flashSeekBadge("-15 с")
                } label: {
                    Image(systemName: "gobackward.15")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button {
                    togglePlayPause()
                } label: {
                    Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: isLandscape ? 40 : 46))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button {
                    seekRelative(by: 15.0)
                    flashSeekBadge("+15 с")
                } label: {
                    Image(systemName: "goforward.15")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                if launch.tvChannel != nil {
                    Button {
                        switchLiveTvChannel(delta: 1)
                    } label: {
                        Image(systemName: "chevron.forward.to.line")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(PfColors.accent)
                            .frame(width: 36, height: 36)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().stroke(PfColors.accent.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                } else if hasNextEpisode {
                    Button {
                        playNextEpisode()
                    } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(PfColors.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, isLandscape ? 8 : 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 1))
    }

    // MARK: - Player 3.5 Helpers (What Did They Say, Aspect Mode, InSight on Pause)

    private func applyAspectFrameMode(_ mode: String) {
        aspectFrameMode = mode
        videoGravity = (mode == "fill") ? .resizeAspectFill : .resizeAspect
    }

    private func triggerWhatDidTheySay() {
        seekRelative(by: -10.0)
        whatDidTheySayTask?.cancel()
        whatDidTheySayTask = nil

        let subsCurrentlyOff = (activeSubIndex < 0 && selectedExtSubUrl == nil)
        if subsCurrentlyOff {
            var targetIdx: Int? = nil
            if !launch.offlineSubPath.isEmpty {
                targetIdx = 0
            } else if let ru = launch.subtitleTracks.first(where: {
                let l = $0.resolvedLang.lowercased()
                return l == "ru" || l == "rus" || ($0.title ?? "").lowercased().contains("рус")
            }) {
                targetIdx = ru.resolvedIndex
            } else if let first = launch.subtitleTracks.first {
                targetIdx = first.resolvedIndex
            }

            if let idx = targetIdx {
                selectSubtitle(idx)
                flashSeekBadge("-10с · субтитры на 15с")
                whatDidTheySayTask = Task {
                    try? await Task.sleep(nanoseconds: 15_000_000_000)
                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        if activeSubIndex == idx && selectedExtSubUrl == nil {
                            selectSubtitle(-1)
                        }
                    }
                }
                return
            }
        }
        flashSeekBadge("-10с · субтитры на 15с")
    }

    private func resolvedSeasonForLaunch(_ cur: PlayerLaunch) -> Int? {
        if cur.mode == "local", cur.localEpisodes.indices.contains(cur.localEpIndex),
           let s = cur.localEpisodes[cur.localEpIndex].ParentIndexNumber, s > 0 {
            return s
        }
        let hay = "\(cur.subtitle) \(cur.torrentFileName)"
        if let range = hay.range(of: #"(?i)\bS0*(\d{1,2})\b"#, options: .regularExpression) {
            let digits = hay[range].filter { $0.isNumber }
            if let s = Int(digits), s > 0 { return s }
        }
        let tp = (cur.item.type ?? "").lowercased()
        if (tp == "series" || tp == "anime") || (cur.episodeNum ?? 0) > 0 {
            return 1
        }
        return nil
    }

    private var insightFallbackCast: [InSightCastPerson] {
        guard vm.activeDetailItem?.stableUid == launch.item.stableUid else { return [] }
        if let chars = vm.detailExtras?.characters, !chars.isEmpty {
            return chars.prefix(12).compactMap { ch in
                let nm = ((ch.actor ?? "").isEmpty ? (ch.character ?? "") : (ch.actor ?? "")).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !nm.isEmpty else { return nil }
                let ph = ((ch.photo ?? "").isEmpty ? ch.actor_photo : ch.photo)
                return InSightCastPerson(name: nm, character: ch.character, photo: ph, is_guest: false, kind: "actor", confidence: nil)
            }
        }
        return (vm.detailExtras?.cast ?? []).prefix(10).map { nm in
            InSightCastPerson(name: nm, character: nil, photo: nil, is_guest: false, kind: "actor", confidence: nil)
        }
    }

    private func preloadInSightMeta(for current: PlayerLaunch) {
        guard current.tvChannel == nil, !current.isOnlineGpuWarming else { return }
        let season = resolvedSeasonForLaunch(current)
        let key = "\(current.item.stableUid)|\(season ?? 0)|\(current.episodeNum ?? 0)"
        if key == insightMetaKey && insightMeta != nil { return }
        insightMetaKey = key
        insightMetaTask?.cancel()
        let shikiOverride = resolvedShikiIdForLaunch
        insightMetaTask = Task {
            let res = await vm.api.fetchInSightMeta(
                item: current.item,
                season: season,
                episode: current.episodeNum,
                shikiIdOverride: shikiOverride
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if insightMetaKey == key {
                    insightMeta = res
                }
            }
        }
    }

    private func triggerInSightOnPause() {
        let current = vm.playerLaunch ?? launch
        guard current.tvChannel == nil,
              !current.isOnlineGpuWarming,
              !isBuffering,
              globalPosSec >= 0.8 else {
            return
        }
        preloadInSightMeta(for: current)

        let bucket = Int(globalPosSec / 2.0)
        if bucket == insightLastAnalyzedBucket && (!insightInFrame.isEmpty || insightTrack != nil) {
            return
        }
        insightLastAnalyzedBucket = bucket

        let season = resolvedSeasonForLaunch(current)
        let posSnapshot = globalPosSec
        let segsSnapshot = vm.playerSkipSegments.isEmpty ? current.initialSkipSegments : vm.playerSkipSegments
        let shikiOverride = resolvedShikiIdForLaunch
        let castSnapshot = (insightMeta?.cast?.isEmpty == false) ? (insightMeta?.cast ?? []) : insightFallbackCast
        let vo = insightVideoOutput

        // (a) Instant 0ms Anime OP/ED or cached Shazam track lookup
        insightMusicTask?.cancel()
        insightMusicTask = Task {
            let res = await vm.api.recognizeInSightMusic(
                launch: current,
                season: season,
                posSec: posSnapshot,
                skipSegments: segsSnapshot,
                shikiIdOverride: shikiOverride,
                forceShazam: false
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard !isPlaying else { return }
                if res?.found == true, let tr = res?.track {
                    insightTrack = tr
                } else {
                    insightTrack = nil
                }
            }
        }

        // (b) Live frame capture + actor/anime character recognition (with server-side HLS fallback when frameB64 is empty)
        insightFrameTask?.cancel()
        insightAnalyzingFrame = true
        insightFrameTask = Task {
            let frameB64 = await InSightFrameCapturer.captureCurrentFrameJpegBase64(
                player: player,
                videoOutput: vo
            )
            guard !Task.isCancelled else {
                await MainActor.run { insightAnalyzingFrame = false }
                return
            }
            let res = await vm.api.analyzeInSightFrame(
                frameBase64: frameB64 ?? "",
                launch: current,
                season: season,
                posSec: posSnapshot,
                cast: castSnapshot,
                shikiIdOverride: shikiOverride
            )
            guard !Task.isCancelled else {
                await MainActor.run { insightAnalyzingFrame = false }
                return
            }
            await MainActor.run {
                insightAnalyzingFrame = false
                guard !isPlaying else { return }
                if let matches = res?.in_frame {
                    insightInFrame = matches
                }
                if let fallbackCast = res?.cast, !fallbackCast.isEmpty, (insightMeta?.cast ?? []).isEmpty {
                    insightMeta = InSightMetaResponse(
                        ok: true,
                        vision_online: insightMeta?.vision_online ?? true,
                        cast: fallbackCast,
                        themes: insightMeta?.themes
                    )
                }
            }
        }
    }

    private func triggerInSightShazam() {
        let current = vm.playerLaunch ?? launch
        guard !insightRecognizingMusic else { return }
        let season = resolvedSeasonForLaunch(current)
        let posSnapshot = globalPosSec
        let segsSnapshot = vm.playerSkipSegments.isEmpty ? current.initialSkipSegments : vm.playerSkipSegments
        let shikiOverride = resolvedShikiIdForLaunch

        insightMusicTask?.cancel()
        insightRecognizingMusic = true
        insightMusicTask = Task {
            let res = await vm.api.recognizeInSightMusic(
                launch: current,
                season: season,
                posSec: posSnapshot,
                skipSegments: segsSnapshot,
                shikiIdOverride: shikiOverride,
                forceShazam: true
            )
            guard !Task.isCancelled else {
                await MainActor.run { insightRecognizingMusic = false }
                return
            }
            await MainActor.run {
                insightRecognizingMusic = false
                if res?.found == true, let tr = res?.track {
                    insightTrack = tr
                } else {
                    vm.showToast("Трек на этом фрагменте не распознан")
                }
            }
        }
    }

    @ViewBuilder
    private var pauseInSightStrip: some View {
        let castList = (insightMeta?.cast?.isEmpty == false) ? (insightMeta?.cast ?? []) : insightFallbackCast
        let isAnimeTitle = launch.isAnimeContent || (launch.item.type ?? "").lowercased() == "anime"
        InSightPauseStripView(
            isAnime: isAnimeTitle,
            inFramePeople: insightInFrame,
            castPeople: castList,
            analyzingFrame: insightAnalyzingFrame,
            recognizedTrack: insightTrack,
            recognizingMusic: insightRecognizingMusic,
            api: vm.api,
            onSelectPerson: { person in
                registerUserInteraction()
                selectedInSightPerson = person
            },
            onRecognizeMusic: {
                registerUserInteraction()
                triggerInSightShazam()
            },
            onOpenTrackUrl: { url in
                registerUserInteraction()
                openURL(url)
            }
        )
    }

    // MARK: - Player Lifecycle & Seeking

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        let lvl = vm.dialogueBoostLevel
        let mode: AVAudioSession.Mode = (lvl >= 1) ? .spokenAudio : .moviePlayback
        try? session.setCategory(.playback, mode: mode, options: [])
        try? session.setActive(true)
        if lvl >= 1 && player.volume < 1.0 {
            player.volume = 1.0
        }
        if let curItem = player.currentItem {
            curItem.audioTimePitchAlgorithm = (lvl >= 2) ? .spectral : .timeDomain
        }
    }

    private func syncLaunchIfNeeded() {
        let current = vm.playerLaunch ?? launch
        if let snap = activeLaunchSnapshot,
           snap.id == current.id,
           snap.isOnlineGpuWarming == current.isOnlineGpuWarming,
           snap.streamUrl == current.streamUrl {
            return
        }
        if let prev = activeLaunchSnapshot, !prev.isOnlineGpuWarming, prev.id != current.id {
            let prevPos = prev.seekOffsetSec + clockHost.clock.localPosSec
            let prevDur = effectiveDuration(for: prev)
            if prev.tvChannel == nil && prevPos >= 2.0 {
                vm.saveProgress(prev, pos: prevPos, dur: prevDur)
            }
        }
        rate2xActive = false
        cancelUpNextCountdown(dismissed: false)
        nextEpPrewarmed = false
        smartNextWifiTriggered = false
        perfTelemetryReported = false
        perfPlayStartAt = nil
        perfBaselineDropped = 0
        perfAutoEcoTriggered = false
        pfPlayerLog.notice("syncLaunch id=\(current.id.uuidString, privacy: .public) warming=\(current.isOnlineGpuWarming, privacy: .public) gpu=\(current.isOnlineGpu, privacy: .public) url=\(current.streamUrl, privacy: .public)")
        setupPlayer(for: current)
        startBackgroundTasks()
        attachNowPlaying()
        if liveDanmakuEnabled {
            loadDanmakuCommentsIfNeeded(for: current)
        }
    }

    private func loadDanmakuCommentsIfNeeded(for current: PlayerLaunch) {
        guard liveDanmakuEnabled, current.tvChannel == nil else { return }
        let itemKey = current.item.stableUid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !itemKey.isEmpty, danmakuFetchedKey != itemKey else { return }
        danmakuFetchTask?.cancel()
        danmakuFetchedKey = itemKey
        danmakuComments = []
        danmakuFetchTask = Task {
            let fetched = await vm.api.fetchEpisodeComments(itemKey: itemKey, season: 0, episode: 0, limit: 100)
            guard !Task.isCancelled else { return }
            let filtered = fetched.filter { c in
                c.spoiler != true
                    && c.timecode_sec != nil
                    && !(c.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            await MainActor.run {
                guard danmakuFetchedKey == itemKey else { return }
                danmakuComments = filtered
            }
        }
    }

    private func attachNowPlaying() {
        nowPlaying.attach(
            onPlay: {
                userPaused = false
                player.play()
                if playbackSpeed != 1.0 { player.rate = playbackSpeed }
                isPlaying = true
            },
            onPause: {
                userPaused = true
                player.pause()
                isPlaying = false
            },
            onToggle: { togglePlayPause() },
            onSeek: { sec in performSeek(to: sec) },
            onSkip: { delta in seekRelative(by: delta) },
            onNext: {
                if launch.tvChannel != nil {
                    switchLiveTvChannel(delta: 1)
                } else if hasNextEpisode {
                    playNextEpisode()
                }
            },
            onPrev: {
                if launch.tvChannel != nil {
                    switchLiveTvChannel(delta: -1)
                } else if hasPrevEpisode {
                    playPrevEpisode()
                }
            }
        )
    }

    private func installSystemObservers() {
        removeSystemObservers()
        audioInterruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { notif in
            guard let info = notif.userInfo,
                  let typeVal = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeVal) else { return }
            let optsVal = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let opts = AVAudioSession.InterruptionOptions(rawValue: optsVal)
            Task { @MainActor in
                switch type {
                case .began:
                    wasPlayingBeforeInterruption = isPlaying || (player.rate > 0.01)
                    player.pause()
                    isPlaying = false
                case .ended:
                    if opts.contains(.shouldResume) && wasPlayingBeforeInterruption && !userPaused {
                        configureAudioSession()
                        player.play()
                        if playbackSpeed != 1.0 { player.rate = playbackSpeed }
                        isPlaying = true
                    }
                    wasPlayingBeforeInterruption = false
                @unknown default:
                    break
                }
            }
        }

        audioRouteObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { notif in
            guard let info = notif.userInfo,
                  let reasonVal = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: reasonVal) else { return }
            if reason == .oldDeviceUnavailable {
                Task { @MainActor in
                    userPaused = true
                    player.pause()
                    isPlaying = false
                }
            }
        }

        appBgObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                saveCurrentProgress()
                if pipHolder.isPipActiveNow {
                    vm.isPipActive = true
                    return
                }
                if !isPlaying || !pipHolder.isSupported {
                    player.pause()
                    isPlaying = false
                    vm.stopActiveTranscodeIfNeeded(useBackgroundTask: true)
                    return
                }
                // Give automatic inline PiP a brief grace window to activate before stopping server transcode
                var bgId: UIBackgroundTaskIdentifier = .invalid
                bgId = UIApplication.shared.beginBackgroundTask(withName: "PanderFlixBgCheck") {
                    if bgId != .invalid {
                        UIApplication.shared.endBackgroundTask(bgId)
                        bgId = .invalid
                    }
                }
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                if !pipHolder.isPipActiveNow {
                    player.pause()
                    isPlaying = false
                    vm.stopActiveTranscodeIfNeeded(useBackgroundTask: true)
                } else {
                    vm.isPipActive = true
                }
                if bgId != .invalid {
                    UIApplication.shared.endBackgroundTask(bgId)
                    bgId = .invalid
                }
            }
        }
    }

    private func removeSystemObservers() {
        if let obs = audioInterruptionObserver {
            NotificationCenter.default.removeObserver(obs)
            audioInterruptionObserver = nil
        }
        if let obs = audioRouteObserver {
            NotificationCenter.default.removeObserver(obs)
            audioRouteObserver = nil
        }
        if let obs = appBgObserver {
            NotificationCenter.default.removeObserver(obs)
            appBgObserver = nil
        }
    }

    private func performSkip(key: String, label: String, target: Double, isOutro: Bool, autoToast: String? = nil) {
        autoSkippedSegments.insert(key)
        let effDur = totalDurationSec
        if isOutro && hasNextEpisode && effDur > 60.0 && target >= (effDur - 15.0) {
            cancelUpNextCountdown(dismissed: true)
            playNextEpisode()
            return
        }
        performSeek(to: target, toastIfGpuRestart: autoToast == nil ? (label + "…") : nil)
        if let t = autoToast { vm.showToast(t) }
    }

    private func attemptStallRecovery(for current: PlayerLaunch) {
        guard activeLaunchSnapshot?.id == current.id, !userPaused else { return }
        let now = Date()
        guard now.timeIntervalSince(lastStallNudgeAt) >= 3.5 else { return }
        lastStallNudgeAt = now
        guard let item = player.currentItem else { return }
        if stallRecoveryCount < 3 {
            stallRecoveryCount += 1
            if item.status == .readyToPlay {
                if item.isPlaybackLikelyToKeepUp {
                    player.playImmediately(atRate: playbackSpeed)
                } else {
                    let curSec = item.currentTime().seconds
                    if curSec.isFinite && curSec > 0.3 && stallRecoveryCount >= 2 {
                        let nudge = CMTime(seconds: max(0.0, curSec - 0.15), preferredTimescale: 600)
                        player.seek(to: nudge, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                            Task { @MainActor in
                                if !userPaused {
                                    player.play()
                                    if playbackSpeed != 1.0 { player.rate = playbackSpeed }
                                }
                            }
                        }
                    } else {
                        player.play()
                        if playbackSpeed != 1.0 { player.rate = playbackSpeed }
                    }
                }
            } else {
                player.play()
            }
        } else {
            stallRecoveryCount = 0
            attemptStreamReconnectOrFallback(for: current, errorMessage: "Поток остановился — переподключение…")
        }
    }

    private func attemptStreamReconnectOrFallback(for current: PlayerLaunch, errorMessage: String?) {
        guard activeLaunchSnapshot?.id == current.id else { return }
        if current.isOnlineGpu {
            if streamRetryCount < 2 {
                streamRetryCount += 1
                isBuffering = true
                vm.showToast("Переподключение 4K (\(streamRetryCount)/2)…")
                vm.triggerOnlineGpuUpgrade(
                    for: current,
                    targetQuality: current.gpuQuality,
                    resumeOverride: globalPosSec,
                    silentIfOffline: false
                )
            } else {
                streamRetryCount = 0
                isBuffering = false
                vm.fallbackFromOnlineGpu(for: current, curPosSec: globalPosSec)
            }
            return
        }
        if current.mode == "torrent" {
            if streamRetryCount < 2 {
                streamRetryCount += 1
                isBuffering = true
                vm.showToast("Переподключение потока (\(streamRetryCount)/2)…")
                let file = current.torrentFiles.first(where: { $0.id == current.torrentFileId })
                    ?? TorrentFileEntry(id: current.torrentFileId ?? 1, name: current.title, size: 0, season: nil, episode: current.episodeNum)
                Task {
                    await vm.startTorrentPlayback(
                        item: current.item,
                        hash: current.torrentHash,
                        files: current.torrentFiles,
                        file: file,
                        audioIdx: current.audioIndex,
                        seekSec: globalPosSec,
                        quality: current.transcodeQuality,
                        nightMode: current.nightMode
                    )
                }
            } else {
                streamRetryCount = 0
                isBuffering = false
                let msg = errorMessage ?? "Не удалось загрузить видеопоток"
                playerErrorText = msg
                vm.showToast("Ошибка потока: \(msg)")
                TelemetryService.report(
                    kind: "player_fatal",
                    message: msg,
                    route: "player/\(current.mode)",
                    extra: ["title": current.title, "mode": current.mode, "gpu": current.isOnlineGpu]
                )
            }
            return
        }
        if current.mode == "hls" || current.mode == "embed" || current.mode == "aniliberty" {
            if vm.attemptSmartBalancerFailover(for: current, curPosSec: globalPosSec, triedSources: &failoverTriedSources) {
                isBuffering = true
                return
            }
        }
        isBuffering = false
        let msg = errorMessage ?? "Не удалось загрузить видеопоток"
        playerErrorText = msg
        vm.showToast("Ошибка потока: \(msg)")
        TelemetryService.report(
            kind: "player_fatal",
            message: msg,
            route: "player/\(current.mode)",
            extra: ["title": current.title, "mode": current.mode, "gpu": current.isOnlineGpu]
        )
    }

    private func setupPlayer(for current: PlayerLaunch) {
        let prevLaunch = activeLaunchSnapshot
        let sameEpisode = (prevLaunch?.item.stableUid == current.item.stableUid)
            && (prevLaunch?.episodeNum == current.episodeNum)
        let streamIdentity = "\(current.item.stableUid)|\(current.episodeNum ?? -1)|\(current.mode)|\(current.isOnlineGpu)"
        if streamIdentity != lastStreamIdentity {
            streamRetryCount = 0
            lastStreamIdentity = streamIdentity
        }
        cleanupObserversOnly()
        activeLaunchSnapshot = current
        TelemetryService.shared.setRoute("player/\(current.mode)")
        rate2xActive = false
        userPaused = false
        isBuffering = true
        playerErrorText = nil
        if !sameEpisode {
            autoSkippedSegments.removeAll()
            failoverTriedSources.removeAll()
            insightInFrame = []
            insightTrack = nil
            insightLastAnalyzedBucket = -1
            vm.playerSkipSegments = []
            skipSegmentsRetriedForLaunch = nil
            upNextAwaitingManualTap = false
        }
        preloadInSightMeta(for: current)
        clockHost.clock.localPosSec = 0.0
        clockHost.clock.bufferedEndSec = 0.0
        clockHost.clock.itemDurationSec = (current.mode == "torrent" || current.isOnlineGpu) ? 0.0 : current.durationSec
        activeSubIndex = current.subIndex
        selectedExtSubUrl = nil
        subDelaySec = 0.0
        cuesUseGlobalTime = false
        secondarySubtitleIndex = -1
        secondaryParsedCues = []
        secondaryCuesUseGlobalTime = false
        translatedSourceWord = nil
        translatedResultText = nil
        isTranslatingWord = false
        showBufferingBanner = false
        stallDates.removeAll()
        stallRecoveryCount = 0
        lastStallNudgeAt = .distantPast
        parsedCues = []
        videoAspect = 16.0 / 9.0
        videoWidth = 0.0
        if !sameEpisode || vm.playerSkipSegments.isEmpty {
            Task { await vm.loadSkipSegments(for: current) }
        }
        if current.isOnlineGpuWarming {
            pfPlayerLog.notice("warming id=\(current.id.uuidString, privacy: .public) mode=\(current.mode, privacy: .public)")
            player.pause()
            player.replaceCurrentItem(with: nil)
            isPlaying = false
            isBuffering = false
            showHud = true
            hideHudTask?.cancel()
            hideHudTask = nil
            return
        }
        if vm.activeParty?.is_host == true, let code = vm.activeParty?.code {
            Task {
                let pb = vm.buildPartyPlayback(current)
                let effMode = current.mode == "hls" ? "embed" : current.mode
                _ = try? await vm.api.syncParty(code: code, posSec: current.resumePosSec, paused: false, mode: effMode, episodeNum: current.episodeNum, playback: pb)
            }
        }

        let url: URL
        if current.mode == "offline" {
            url = URL(fileURLWithPath: current.streamUrl)
        } else if let remote = URL(string: current.streamUrl) {
            url = remote
        } else {
            pfPlayerLog.error("invalid streamUrl='\(current.streamUrl, privacy: .public)'")
            TelemetryService.report(
                kind: "player_error",
                message: "Invalid streamUrl",
                route: "player/\(current.mode)",
                extra: ["title": current.title, "mode": current.mode]
            )
            return
        }
        pfPlayerLog.notice("setup id=\(current.id.uuidString, privacy: .public) mode=\(current.mode, privacy: .public) gpu=\(current.isOnlineGpu, privacy: .public) sid=\(current.sessionId, privacy: .public) url=\(url.absoluteString, privacy: .public)")

        let needsAuth = (current.mode == "torrent" || current.mode == "local" || current.streamUrl.contains("/pf-cinema/"))
        let headers = needsAuth ? vm.api.authHeaders() : [:]
        let asset = headers.isEmpty
            ? AVURLAsset(url: url)
            : AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let playerItem = AVPlayerItem(asset: asset)
        playerItem.preferredForwardBufferDuration = 35.0
        playerItem.canUseNetworkResourcesForLiveStreamingWhilePaused = true
        playerItem.preferredPeakBitRate = 0
        let vo = InSightFrameCapturer.makeVideoOutput()
        playerItem.add(vo)
        insightVideoOutput = vo
        player.allowsExternalPlayback = true
        player.automaticallyWaitsToMinimizeStalling = true
        player.replaceCurrentItem(with: playerItem)

        let relSeekSec = current.resumePosSec - current.seekOffsetSec
        pendingResumeSeekSec = (relSeekSec > 1.5 && current.mode != "torrent") ? relSeekSec : 0.0
        playerLoadStartAt = Date()
        player.play()
        isPlaying = true
        scheduleAutoHideHud()

        if current.mode == "hls" && !current.isOnlineGpu && current.audioIndex > 0 {
            let targetAud = current.audioIndex
            Task {
                try? await Task.sleep(nanoseconds: 650_000_000)
                await applyLocalHlsAudioOption(index: targetAud)
            }
        }

        // Periodic Time Observer (0.4s) — updates isolated PlayerPlaybackClock without redrawing PlayerView.body
        let interval = CMTime(seconds: 0.4, preferredTimescale: 600)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { time in
            let sec = time.seconds
            Task { @MainActor in
                guard activeLaunchSnapshot?.id == current.id else { return }
                let clock = clockHost.clock
                if sec.isFinite && sec >= 0 {
                    if abs(clock.localPosSec - sec) > 0.05 {
                        clock.localPosSec = sec
                    }
                    vm.activePlaybackPosSec = current.seekOffsetSec + sec
                }
                if let dur = player.currentItem?.duration.seconds, dur.isFinite && dur > 0 {
                    if abs(clock.itemDurationSec - dur) > 0.5 {
                        clock.itemDurationSec = dur
                    }
                    if current.initialSkipSegments.isEmpty && skipSegmentsRetriedForLaunch != current.id && dur > 60.0 && (current.durationSec <= 30.0 || abs(dur - current.durationSec) > 5.0) {
                        skipSegmentsRetriedForLaunch = current.id
                        Task { await vm.loadSkipSegments(for: current, durationOverride: dur, forceRefresh: true) }
                    }
                }
                if let range = player.currentItem?.loadedTimeRanges.last?.timeRangeValue {
                    let s = CMTimeGetSeconds(range.start)
                    let d = CMTimeGetSeconds(range.duration)
                    if s.isFinite && d.isFinite && d >= 0 {
                        let bEnd = s + d
                        if abs(clock.bufferedEndSec - bEnd) > 0.5 {
                            clock.bufferedEndSec = bEnd
                        }
                    }
                }
                if let ps = player.currentItem?.presentationSize, ps.width > 16, ps.height > 16 {
                    let nextVa = max(0.5, min(2.8, ps.width / ps.height))
                    if abs(videoAspect - nextVa) > 0.02 {
                        videoAspect = nextVa
                    }
                    if abs(videoWidth - ps.width) > 1.0 {
                        videoWidth = ps.width
                    }
                }
                if let curItem = player.currentItem {
                    let nowBuf: Bool = {
                        if curItem.status == .unknown { return true }
                        guard curItem.status == .readyToPlay else { return false }
                        if player.timeControlStatus == .waitingToPlayAtSpecifiedRate {
                            return curItem.isPlaybackBufferEmpty || !curItem.isPlaybackLikelyToKeepUp
                        }
                        return false
                    }()
                    if nowBuf {
                        if stallStartAt == nil {
                            stallStartAt = Date()
                        } else if let sAt = stallStartAt, Date().timeIntervalSince(sAt) >= 2.5, !bufferingBannerDismissed, sec > 10.0 {
                            let now = Date()
                            stallStartAt = nil
                            stallDates = stallDates.filter { now.timeIntervalSince($0) <= 90.0 } + [now]
                            let highQuals: Set<String> = ["auto", "1080p", "1440p", "4k", "anime4k_4k", "fsrcnnx_4k", "anime4k_1440p", "fsrcnnx_1440p"]
                            let canDrop = (current.mode == "torrent" && highQuals.contains(current.transcodeQuality.lowercased())) ||
                                (current.mode == "aniliberty" && (current.aniQuality == "1080p" || (current.isOnlineGpu && highQuals.contains(current.gpuQuality.lowercased())))) ||
                                (current.mode == "hls" && current.isOnlineGpu && highQuals.contains(current.gpuQuality.lowercased()))
                            if stallDates.count >= 3 && canDrop {
                                showBufferingBanner = true
                            }
                        }
                    } else {
                        stallStartAt = nil
                    }
                    if isBuffering != nowBuf {
                        isBuffering = nowBuf
                    }
                }
                let nowIsPlaying = (player.rate > 0.01)
                if isPlaying != nowIsPlaying {
                    isPlaying = nowIsPlaying
                }
                if isPlaying && !isBuffering && sec > 0.1 {
                    reportPlayerStartAnalyticsIfNeeded(for: current)
                }
                if isPlaying && !isBuffering && sec > 25.0 && streamRetryCount > 0 {
                    streamRetryCount = 0
                }
                if isPlaying && !rate2xActive && playbackSpeed != 1.0 && abs(player.rate - playbackSpeed) > 0.05 {
                    player.rate = playbackSpeed
                }

                // Unified Auto-Skip (AniLiberty + AniSkip / MKV Chapters)
                if vm.autoSkipEnabled && isPlaying && !isScrubbing && !vm.onlineGpuUpgrading && pendingResumeSeekSec <= 1.0 {
                    let g = current.seekOffsetSec + sec
                    let resolvedSegs = pfCollectSkipSegments(launch: current, skipSegments: vm.playerSkipSegments)
                    if let seg = resolvedSegs.first(where: { g >= $0.start + 0.4 && g < $0.end - 2.0 }) {
                        if !autoSkippedSegments.contains(seg.key) {
                            performSkip(
                                key: seg.key,
                                label: seg.buttonLabel,
                                target: seg.end,
                                isOutro: seg.kind.isOutro,
                                autoToast: seg.kind.autoToastLabel
                            )
                        }
                    }
                }

                // Live Playback FPS & Dropped-Frame Telemetry (~10s sample) + Auto-Eco 4K GPU Safeguard
                if isPlaying && !isBuffering && !current.isOnlineGpuWarming && !perfTelemetryReported {
                    if perfPlayStartAt == nil {
                        perfPlayStartAt = Date()
                        let initDropped = player.currentItem?.accessLog()?.events.reduce(0) { $0 + max(0, $1.numberOfDroppedVideoFrames) } ?? 0
                        perfBaselineDropped = initDropped
                    } else if let startedAt = perfPlayStartAt, Date().timeIntervalSince(startedAt) >= 10.0 {
                        perfTelemetryReported = true
                        let elapsed = max(10.0, Date().timeIntervalSince(startedAt))
                        let events = player.currentItem?.accessLog()?.events ?? []
                        let totalDroppedNow = events.reduce(0) { $0 + max(0, $1.numberOfDroppedVideoFrames) }
                        let droppedDelta = max(0, totalDroppedNow - perfBaselineDropped)
                        let watchedSec = max(elapsed, events.last?.durationWatched ?? elapsed)
                        let rawTrackFps = Double(
                            player.currentItem?.tracks
                                .first(where: { $0.assetTrack?.mediaType == .video })?
                                .currentVideoFrameRate ?? 0
                        )
                        let fallbackFps: Double = (current.isOnlineGpu && vm.rx9070Fps60) ? 60.0 : 30.0
                        let nominalFps = (rawTrackFps >= 12.0 && rawTrackFps <= 120.0) ? rawTrackFps : fallbackFps
                        let expectedFrames = max(1.0, nominalFps * watchedSec)
                        let dropPct = min(100.0, max(0.0, (Double(droppedDelta) / expectedFrames) * 100.0))
                        let avgFps = max(0.0, nominalFps * (1.0 - (dropPct / 100.0)))
                        let pbMode = current.isOnlineGpu ? "\(current.mode)+gpu_\(current.gpuQuality)" : current.mode
                        let shouldAutoEco = current.isOnlineGpu
                            && !perfAutoEcoTriggered
                            && dropPct > 30.0
                            && TelemetryService.shared.isLowTierDevice
                        if shouldAutoEco {
                            perfAutoEcoTriggered = true
                            vm.autoEcoDisableOnlineGpu(for: current, curPosSec: current.seekOffsetSec + sec, dropPct: dropPct)
                        }
                        TelemetryService.reportDevicePerf(
                            avgFps: avgFps,
                            dropPct: dropPct,
                            playbackMode: pbMode,
                            title: current.title,
                            autoDowngraded: shouldAutoEco
                        )
                    }
                }

                // Smart Downloads (Wi-Fi Auto-Next Offline Episode at 50% playback)
                let effDur = effectiveDuration(for: current)
                if !smartNextWifiTriggered && effDur > 60.0 && hasNextEpisode && ((current.seekOffsetSec + sec) / effDur) >= 0.50 {
                    if UserDefaults.standard.bool(forKey: "pf_smart_downloads_wifi") && vm.offline.isWifiConnected {
                        smartNextWifiTriggered = true
                        _ = vm.enqueueSmartNextEpisodeIfNeeded(for: current, requireWifi: true, count: 1, silent: false)
                    }
                }

                // Throttled Continue Watching & Now Playing save every 10s
                if Date().timeIntervalSince(lastSavedAt) >= 10.0 && (current.seekOffsetSec + sec) >= 3.0 {
                    lastSavedAt = Date()
                    if current.tvChannel == nil {
                        vm.saveProgress(current, pos: current.seekOffsetSec + sec, dur: effDur)
                    }
                    let pUrl = current.item.nonEmptyPoster.flatMap { vm.api.resolveImageUrl($0, item: current.item) }
                    nowPlaying.update(
                        title: current.title,
                        subtitle: current.subtitle,
                        duration: effDur,
                        elapsed: current.seekOffsetSec + sec,
                        rate: player.rate,
                        posterUrl: pUrl,
                        headers: vm.api.authHeaders()
                    )
                }

                // Zero-Wait Next Episode 60s prewarm + Apple TV+ Up Next countdown
                let rem = effDur - (current.seekOffsetSec + sec)
                if effDur > 60.0 && rem >= 2.0 && rem <= 60.0 && hasNextEpisode && !nextEpPrewarmed {
                    nextEpPrewarmed = true
                    vm.prewarmNextEpisode(for: current)
                }
                if effDur >= 300.0 && rem >= 2.0 && rem <= 16.0 && hasNextEpisode && !sleepEndOfEpisode && !upNextDismissed && upNextSeconds == nil && scenePhase == .active && UIApplication.shared.applicationState == .active {
                    startUpNextCountdown(seconds: 15)
                }
            }
        }

        itemStatusObs = playerItem.observe(\.status, options: [.initial, .new]) { item, _ in
            let st = item.status
            let errMsg = item.error?.localizedDescription ?? "Не удалось загрузить видеопоток"
            Task { @MainActor in
                guard activeLaunchSnapshot?.id == current.id else { return }
                if st == .failed {
                    TelemetryService.report(
                        kind: "player_error",
                        message: errMsg,
                        route: "player/\(current.mode)",
                        extra: [
                            "title": current.title,
                            "mode": current.mode,
                            "gpu": current.isOnlineGpu,
                            "retry": streamRetryCount,
                        ]
                    )
                    attemptStreamReconnectOrFallback(for: current, errorMessage: errMsg)
                } else if st == .readyToPlay {
                    playerErrorText = nil
                    if pendingResumeSeekSec > 1.5 {
                        let target = pendingResumeSeekSec
                        pendingResumeSeekSec = 0.0
                        let cm = CMTime(seconds: target, preferredTimescale: 600)
                        player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
                    }
                }
            }
        }

        timeControlObs = player.observe(\.timeControlStatus, options: [.new]) { pl, _ in
            let status = pl.timeControlStatus
            let reason = pl.reasonForWaitingToPlay
            Task { @MainActor in
                guard activeLaunchSnapshot?.id == current.id else { return }
                if status == .playing {
                    stallNudgeTask?.cancel()
                    stallNudgeTask = nil
                    stallRecoveryCount = 0
                    reportPlayerStartAnalyticsIfNeeded(for: current)
                } else if status == .waitingToPlayAtSpecifiedRate,
                          (reason == .toMinimizeStalls || reason == .evaluatingBufferingRate),
                          !userPaused {
                    stallNudgeTask?.cancel()
                    stallNudgeTask = Task {
                        try? await Task.sleep(nanoseconds: 4_000_000_000)
                        guard !Task.isCancelled,
                              activeLaunchSnapshot?.id == current.id,
                              !userPaused,
                              player.timeControlStatus == .waitingToPlayAtSpecifiedRate else { return }
                        attemptStallRecovery(for: current)
                    }
                }
            }
        }

        stallObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemPlaybackStalled, object: playerItem, queue: .main) { _ in
            Task { @MainActor in
                guard activeLaunchSnapshot?.id == current.id else { return }
                attemptStallRecovery(for: current)
            }
        }

        failObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: playerItem, queue: .main) { notif in
            let errDetail = (notif.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? NSError)?.localizedDescription ?? "Поток прерван"
            Task { @MainActor in
                guard activeLaunchSnapshot?.id == current.id else { return }
                TelemetryService.report(
                    kind: "player_error",
                    message: errDetail,
                    route: "player/\(current.mode)",
                    extra: ["title": current.title, "mode": current.mode, "gpu": current.isOnlineGpu]
                )
                attemptStreamReconnectOrFallback(for: current, errorMessage: "Поток прерван")
            }
        }

        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: playerItem, queue: .main) { _ in
            Task { @MainActor in
                guard activeLaunchSnapshot?.id == current.id else { return }
                if current.isOnlineGpu && totalDurationSec > 60.0 && globalPosSec < (totalDurationSec - 25.0) {
                    attemptStreamReconnectOrFallback(for: current, errorMessage: nil)
                    return
                }
                let effDur = effectiveDuration(for: current)
                if current.tvChannel == nil && effDur > 10.0 {
                    vm.saveProgress(current, pos: effDur, dur: effDur)
                }
                vm.onPlaybackEnded(current)
                if sleepEndOfEpisode {
                    sleepEndOfEpisode = false
                    vm.closePlayer()
                    return
                }
                guard scenePhase == .active && UIApplication.shared.applicationState == .active else {
                    player.pause()
                    isPlaying = false
                    return
                }
                if upNextAwaitingManualTap {
                    player.pause()
                    isPlaying = false
                    return
                }
                if hasNextEpisode && !upNextDismissed && upNextSeconds == nil {
                    if unattendedAutoPlayCount >= 2 {
                        player.pause()
                        isPlaying = false
                        upNextAwaitingManualTap = true
                        upNextSeconds = 0
                    } else {
                        startUpNextCountdown(seconds: 5)
                    }
                } else if !hasNextEpisode && vm.activeParty?.is_host == true && !(vm.activeParty?.queue ?? []).isEmpty {
                    vm.playNextFromPartyQueue()
                }
            }
        }

        if activeSubIndex >= 0 {
            loadSubtitles(index: activeSubIndex, for: current)
        }
        scheduleAutoHideHud()
    }

    private func analyticsSourceName(for current: PlayerLaunch) -> String {
        if current.isOnlineGpu { return "\(current.mode)_gpu" }
        if current.mode == "embed" || current.mode == "hls" {
            return !current.embedStudio.isEmpty ? current.embedStudio : current.mode
        }
        if current.mode == "aniliberty" {
            return (current.aniliberty?.name?.isEmpty == false ? current.aniliberty!.name! : nil) ?? "aniliberty"
        }
        return current.mode
    }

    private func reportPlayerStartAnalyticsIfNeeded(for current: PlayerLaunch) {
        guard !current.isOnlineGpuWarming, ttffAnalyticsReportedForId != current.id else { return }
        ttffAnalyticsReportedForId = current.id
        let ttffMs = max(50, min(60000, Int((Date().timeIntervalSince(playerLoadStartAt) * 1000.0).rounded())))
        let srcName = analyticsSourceName(for: current)
        Task {
            await vm.api.sendAnalyticsEvent(
                event: "player_start",
                ttffMs: ttffMs,
                source: srcName,
                uid: current.item.stableUid,
                title: current.title
            )
        }
    }

    private func cleanupObserversOnly() {
        if let tok = timeObserverToken {
            player.removeTimeObserver(tok)
            timeObserverToken = nil
        }
        if let end = endObserver {
            NotificationCenter.default.removeObserver(end)
            endObserver = nil
        }
        if let failObs = failObserver {
            NotificationCenter.default.removeObserver(failObs)
            failObserver = nil
        }
        if let stObs = stallObserver {
            NotificationCenter.default.removeObserver(stObs)
            stallObserver = nil
        }
        itemStatusObs?.invalidate()
        itemStatusObs = nil
        timeControlObs?.invalidate()
        timeControlObs = nil
        stallNudgeTask?.cancel()
        stallNudgeTask = nil
        pendingRemoteSeekTask?.cancel()
        pendingRemoteSeekTask = nil
        pendingRemoteSeekTarget = nil
        subPollTask?.cancel()
        subPollTask = nil
        secondarySubPollTask?.cancel()
        secondarySubPollTask = nil
        translateWordTask?.cancel()
        translateWordTask = nil
        playerTvEpgTask?.cancel()
        playerTvEpgTask = nil
        insightFrameTask?.cancel()
        insightFrameTask = nil
        insightMusicTask?.cancel()
        insightMusicTask = nil
        insightAnalyzingFrame = false
        insightRecognizingMusic = false
        if let vo = insightVideoOutput {
            player.currentItem?.remove(vo)
            insightVideoOutput = nil
        }
    }

    private func cleanupPlayer() {
        insightMetaTask?.cancel()
        insightMetaTask = nil
        cancelUpNextCountdown(dismissed: false)
        cleanupObserversOnly()
        removeSystemObservers()
        hideHudTask?.cancel()
        sleepTask?.cancel()
        partyTask?.cancel()
        remoteTask?.cancel()
        UIApplication.shared.isIdleTimerDisabled = false
        player.pause()
        player.replaceCurrentItem(with: nil)
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private func registerUserInteraction() {
        unattendedAutoPlayCount = 0
        upNextAwaitingManualTap = false
    }

    private func startUpNextCountdown(seconds: Int) {
        guard scenePhase == .active && UIApplication.shared.applicationState == .active else {
            cancelUpNextCountdown(dismissed: false)
            return
        }
        if unattendedAutoPlayCount >= 2 {
            upNextTask?.cancel()
            upNextTask = nil
            upNextAwaitingManualTap = true
            upNextSeconds = 0
            return
        }
        upNextTask?.cancel()
        upNextAwaitingManualTap = false
        upNextSeconds = seconds
        upNextTask = Task {
            var cur = seconds
            while cur > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled || upNextDismissed { return }
                let stillActive = await MainActor.run {
                    scenePhase == .active && UIApplication.shared.applicationState == .active
                }
                if !stillActive {
                    await MainActor.run { cancelUpNextCountdown(dismissed: false) }
                    return
                }
                cur -= 1
                await MainActor.run { upNextSeconds = cur }
            }
            if !Task.isCancelled && !upNextDismissed {
                await MainActor.run {
                    guard scenePhase == .active && UIApplication.shared.applicationState == .active else {
                        cancelUpNextCountdown(dismissed: false)
                        return
                    }
                    upNextSeconds = nil
                    upNextDismissed = true
                    unattendedAutoPlayCount += 1
                    playNextEpisode()
                }
            }
        }
    }

    private func cancelUpNextCountdown(dismissed: Bool) {
        upNextTask?.cancel()
        upNextTask = nil
        upNextSeconds = nil
        upNextAwaitingManualTap = false
        upNextDismissed = dismissed
    }

    private func togglePlayPause() {
        registerUserInteraction()
        rate2xActive = false
        let current = vm.playerLaunch ?? launch
        if !isPlaying && player.currentItem == nil && !current.isOnlineGpuWarming && !current.streamUrl.isEmpty {
            setupPlayer(for: current)
            return
        }
        if isPlaying {
            userPaused = true
            player.pause()
            isPlaying = false
        } else {
            userPaused = false
            player.play()
            if playbackSpeed != 1.0 { player.rate = playbackSpeed }
            isPlaying = true
        }
        scheduleAutoHideHud()
    }

    private func playableLocalEndSec() -> Double {
        let seekableEnd = (player.currentItem?.seekableTimeRanges.last?.timeRangeValue).map {
            let s = CMTimeGetSeconds($0.start)
            let d = CMTimeGetSeconds($0.duration)
            return (s.isFinite && d.isFinite && d > 0) ? (s + d) : 0.0
        } ?? 0.0
        let bufferedEnd = (player.currentItem?.loadedTimeRanges.last?.timeRangeValue).map {
            let s = CMTimeGetSeconds($0.start)
            let d = CMTimeGetSeconds($0.duration)
            return (s.isFinite && d.isFinite && d > 0) ? (s + d) : 0.0
        } ?? 0.0
        let itemDur = (clockHost.clock.itemDurationSec.isFinite && clockHost.clock.itemDurationSec > 0)
            ? clockHost.clock.itemDurationSec
            : 0.0
        return max(seekableEnd, max(bufferedEnd, itemDur))
    }

    private func seekRelative(by delta: Double) {
        registerUserInteraction()
        let base = pendingRemoteSeekTarget ?? globalPosSec
        let target = min(max(0.0, totalDurationSec - 0.5), max(0.0, base + delta))
        if launch.mode == "torrent" || launch.isOnlineGpu {
            let localTarget = target - launch.seekOffsetSec
            let playableEnd = playableLocalEndSec()
            let canSeekLocally = localTarget >= 0.0 && (playableEnd > 0.5 ? localTarget <= playableEnd + 2.0 : localTarget <= 2.0)
            if canSeekLocally && pendingRemoteSeekTarget == nil {
                performSeek(to: target)
                return
            }
            pendingRemoteSeekTarget = target
            pendingRemoteSeekTask?.cancel()
            pendingRemoteSeekTask = Task {
                try? await Task.sleep(nanoseconds: 260_000_000)
                guard !Task.isCancelled else { return }
                let finalTarget = pendingRemoteSeekTarget ?? target
                pendingRemoteSeekTarget = nil
                pendingRemoteSeekTask = nil
                performSeek(to: finalTarget)
            }
            scheduleAutoHideHud()
            return
        }
        performSeek(to: target)
    }

    private func performSeek(to targetGlobalSec: Double, toastIfGpuRestart: String? = nil) {
        pendingRemoteSeekTask?.cancel()
        pendingRemoteSeekTask = nil
        pendingRemoteSeekTarget = nil
        let clamped = min(max(0.0, targetGlobalSec), max(1.0, totalDurationSec))
        let fastTol = CMTime(seconds: 0.35, preferredTimescale: 600)
        if launch.mode == "torrent" || launch.isOnlineGpu {
            let localTarget = clamped - launch.seekOffsetSec
            let playableEnd = playableLocalEndSec()
            let canSeekLocally = localTarget >= 0.0 && (playableEnd > 0.5 ? localTarget <= playableEnd + 2.0 : localTarget <= 2.0)
            if canSeekLocally {
                player.seek(to: CMTime(seconds: localTarget, preferredTimescale: 600), toleranceBefore: fastTol, toleranceAfter: fastTol)
                clockHost.clock.localPosSec = localTarget
            } else if launch.isOnlineGpu {
                isBuffering = true
                if let msg = toastIfGpuRestart, !msg.isEmpty {
                    vm.showToast(msg)
                } else {
                    vm.showToast("Перемотка 4K…")
                }
                vm.triggerOnlineGpuUpgrade(for: launch, targetQuality: launch.gpuQuality, resumeOverride: clamped, silentIfOffline: false)
            } else {
                isBuffering = true
                let file = launch.torrentFiles.first(where: { $0.id == launch.torrentFileId })
                    ?? TorrentFileEntry(id: launch.torrentFileId ?? 1, name: launch.title, size: 0, season: nil, episode: launch.episodeNum)
                Task {
                    await vm.startTorrentPlayback(item: launch.item, hash: launch.torrentHash, files: launch.torrentFiles, file: file, audioIdx: launch.audioIndex, seekSec: clamped, quality: launch.transcodeQuality, nightMode: launch.nightMode)
                }
            }
        } else if let tvCh = launch.tvChannel {
            let maxTv = (!launch.isTvArchive && (tvCh.program_now?.start_ts ?? 0) > 0)
                ? max(0.0, Double(Int64(Date().timeIntervalSince1970) - (tvCh.program_now?.start_ts ?? 0)))
                : totalDurationSec
            let tvClamped = min(clamped, max(1.0, maxTv))
            let localTarget = tvClamped - launch.seekOffsetSec
            let playableEnd = playableLocalEndSec()
            if localTarget >= 0.0 && localTarget <= playableEnd + 2.0 {
                player.seek(to: CMTime(seconds: localTarget, preferredTimescale: 600), toleranceBefore: fastTol, toleranceAfter: fastTol)
            } else if tvCh.dvr ?? false {
                vm.playLiveTvChannel(tvCh, program: launch.tvArchiveProg, seekOffsetSec: tvClamped)
            } else {
                vm.showToast("Перемотка недоступна на этом канале")
            }
        } else {
            player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: fastTol, toleranceAfter: fastTol)
        }
        scheduleAutoHideHud()
    }

    private func applyLocalHlsAudioOption(index: Int) async {
        guard let item = player.currentItem else { return }
        if let group = try? await item.asset.loadMediaSelectionGroup(for: .audible),
           index >= 0, index < group.options.count {
            item.select(group.options[index], in: group)
        }
    }

    private func selectOnlineAudio(_ idx: Int) {
        if !launch.isOnlineGpu {
            Task { await applyLocalHlsAudioOption(index: idx) }
        }
        vm.switchOnlineAudioTrack(for: launch, audioIdx: idx, curPosSec: globalPosSec)
    }

    private func switchAudioTrack(_ idx: Int) {
        vm.store.setTitleAudioPref(launch.item.stableUid, idx)
        let file = launch.torrentFiles.first(where: { $0.id == launch.torrentFileId })
            ?? TorrentFileEntry(id: launch.torrentFileId ?? 1, name: launch.title, path: nil, size: 0, season: nil, episode: launch.episodeNum)
        Task {
            await vm.startTorrentPlayback(item: launch.item, hash: launch.torrentHash, files: launch.torrentFiles, file: file, audioIdx: idx, seekSec: globalPosSec, quality: launch.transcodeQuality)
        }
    }

    private func switchLocalAudioTrack(_ idx: Int) {
        vm.store.setTitleAudioPref(launch.item.stableUid, idx)
        vm.playLocalItem(
            launch.item,
            playId: launch.localPlayId,
            subtitle: launch.subtitle,
            episodeNum: launch.episodeNum,
            allEpisodes: launch.localEpisodes,
            epIndex: launch.localEpIndex,
            audioIdx: idx,
            resumeSec: globalPosSec
        )
    }

    private func switchTorrentQuality(_ q: String) {
        let file = launch.torrentFiles.first(where: { $0.id == launch.torrentFileId })
            ?? TorrentFileEntry(id: launch.torrentFileId ?? 1, name: launch.title, path: nil, size: 0, season: nil, episode: launch.episodeNum)
        Task {
            await vm.startTorrentPlayback(item: launch.item, hash: launch.torrentHash, files: launch.torrentFiles, file: file, audioIdx: launch.audioIndex, seekSec: globalPosSec, quality: q)
        }
    }

    // MARK: - Subtitles Loading

    private func selectSubtitle(_ idx: Int) {
        activeSubIndex = idx
        if idx >= 0 && secondarySubtitleIndex == idx {
            selectSecondarySubtitle(-1)
        }
        vm.store.setTitleSubPref(launch.item.stableUid, idx)
        subPollTask?.cancel()
        subPollTask = nil
        if idx < 0 {
            parsedCues = []
            return
        }
        loadSubtitles(index: idx, for: launch)
    }

    private func selectSecondarySubtitle(_ idx: Int) {
        secondarySubtitleIndex = idx
        secondarySubPollTask?.cancel()
        secondarySubPollTask = nil
        if idx < 0 {
            secondaryParsedCues = []
            return
        }
        loadSecondarySubtitles(index: idx, for: launch)
    }

    private func loadSecondarySubtitles(index: Int, for current: PlayerLaunch) {
        secondarySubPollTask?.cancel()
        if let tr = current.subtitleTracks.first(where: { $0.resolvedIndex == index }),
           let extU = tr.url, !extU.isEmpty {
            secondaryCuesUseGlobalTime = true
            secondarySubPollTask = Task {
                if let raw = try? await vm.api.fetchText(extU) {
                    guard !Task.isCancelled, activeLaunchSnapshot?.id == current.id else { return }
                    secondaryParsedCues = (tr.isAssCodec || raw.contains("[Script Info]"))
                        ? SubtitleParser.parseAss(raw)
                        : SubtitleParser.parseVtt(raw)
                }
            }
            return
        }
        guard current.mode == "torrent",
              let tr = current.subtitleTracks.first(where: { $0.resolvedIndex == index }) else {
            return
        }
        secondaryCuesUseGlobalTime = false
        let isAss = tr.isAssCodec
        secondarySubPollTask = Task {
            let url = vm.api.buildSubtitleUrl(
                hash: current.torrentHash,
                fileId: current.torrentFileId ?? 1,
                subIndex: index,
                seekOffset: current.seekOffsetSec,
                sessionId: current.sessionId,
                format: isAss ? "ass" : "vtt"
            )
            if isAss {
                if let raw = try? await vm.api.fetchText(url) {
                    guard !Task.isCancelled, activeLaunchSnapshot?.id == current.id else { return }
                    secondaryParsedCues = SubtitleParser.parseAss(raw)
                }
            } else {
                for attempt in 0..<45 {
                    if Task.isCancelled { break }
                    if let raw = try? await vm.api.fetchText(url) {
                        guard !Task.isCancelled, activeLaunchSnapshot?.id == current.id else { break }
                        let parsed = SubtitleParser.parseVtt(raw)
                        if !parsed.isEmpty { secondaryParsedCues = parsed }
                    }
                    try? await Task.sleep(nanoseconds: attempt < 4 ? 2_500_000_000 : 6_000_000_000)
                }
            }
        }
    }

    private func handleSubtitleWordTap(_ rawWord: String) {
        let trimSet = CharacterSet.whitespacesAndNewlines
            .union(.punctuationCharacters)
            .union(CharacterSet(charactersIn: "«»\"'()[]{}—–-…"))
        let cleaned = rawWord.trimmingCharacters(in: trimSet)
        guard !cleaned.isEmpty else { return }
        registerUserInteraction()
        if translatedSourceWord == nil {
            wasPlayingBeforeTranslate = isPlaying || (player.rate > 0.01)
        }
        userPaused = true
        player.pause()
        isPlaying = false
        hideHudTask?.cancel()
        hideHudTask = nil
        translatedSourceWord = cleaned
        translatedResultText = nil
        isTranslatingWord = true
        translateWordTask?.cancel()
        translateWordTask = Task {
            let translated = await vm.api.translateWord(text: cleaned, src: "auto", dst: "ru")
            guard !Task.isCancelled else { return }
            await MainActor.run {
                isTranslatingWord = false
                translatedResultText = translated ?? "Перевод не найден"
            }
        }
    }

    private func dismissTranslationPill(resume: Bool) {
        translateWordTask?.cancel()
        translateWordTask = nil
        translatedSourceWord = nil
        translatedResultText = nil
        isTranslatingWord = false
        if resume || wasPlayingBeforeTranslate {
            wasPlayingBeforeTranslate = false
            if resume {
                userPaused = false
                player.play()
                if playbackSpeed != 1.0 { player.rate = playbackSpeed }
                isPlaying = true
                scheduleAutoHideHud()
            }
        }
    }

    // MARK: - Live TV Cable-Style Helpers

    private func switchLiveTvChannel(delta: Int) {
        registerUserInteraction()
        let list = vm.liveTvChannels
        guard !list.isEmpty else {
            Task { await vm.loadLiveTv() }
            vm.showToast("Загружаем список каналов…")
            return
        }
        let curId = launch.tvChannel?.id ?? ""
        let curIdx = list.firstIndex(where: { $0.id == curId }) ?? 0
        let nextIdx = (curIdx + delta + list.count) % list.count
        let target = list[nextIdx]
        vm.playLiveTvChannel(target)
        let numPref = (target.number?.isEmpty == false) ? "\(target.number!) · " : ""
        vm.showToast("\(numPref)\(target.name)")
    }

    private func openPlayerTvEpg(_ ch: LiveTvChannel) {
        registerUserInteraction()
        hideHudTask?.cancel()
        hideHudTask = nil
        let rawCid = (ch.cid ?? "").isEmpty
            ? String(ch.id.hasPrefix("smo:") ? ch.id.dropFirst(4) : Substring(ch.id))
            : (ch.cid ?? ch.id)
        playerTvEpgLoading = true
        playerTvEpgResp = LiveTvEpgResponse(
            ok: true,
            error: nil,
            channel: ch,
            program_now: ch.program_now,
            program_next: ch.program_next,
            days: [],
            server_ts: nil
        )
        showPlayerTvEpgSheet = true
        playerTvEpgTask?.cancel()
        playerTvEpgTask = Task {
            do {
                let res = try await vm.api.fetchLiveTvEpg(cid: rawCid)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    playerTvEpgResp = res
                    playerTvEpgLoading = false
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    playerTvEpgLoading = false
                    vm.showToast("Не удалось загрузить программу передач")
                }
            }
        }
    }

    private func loadSubtitles(index: Int, for current: PlayerLaunch) {
        subPollTask?.cancel()
        if current.mode == "offline", !current.offlineSubPath.isEmpty {
            cuesUseGlobalTime = true
            if let txt = try? String(contentsOfFile: current.offlineSubPath, encoding: .utf8) {
                parsedCues = current.offlineSubPath.lowercased().hasSuffix(".ass") || txt.contains("[Script Info]")
                    ? SubtitleParser.parseAss(txt)
                    : SubtitleParser.parseVtt(txt)
            }
            return
        }
        if let tr = current.subtitleTracks.first(where: { $0.resolvedIndex == index }),
           let extU = tr.url, !extU.isEmpty {
            cuesUseGlobalTime = true
            subPollTask = Task {
                if let raw = try? await vm.api.fetchText(extU) {
                    guard !Task.isCancelled, activeLaunchSnapshot?.id == current.id else { return }
                    parsedCues = SubtitleParser.parseVtt(raw)
                }
            }
            return
        }
        guard current.mode == "torrent",
              let tr = current.subtitleTracks.first(where: { $0.resolvedIndex == index }) else {
            return
        }
        cuesUseGlobalTime = false
        let isAss = tr.isAssCodec
        subPollTask = Task {
            let url = vm.api.buildSubtitleUrl(
                hash: current.torrentHash,
                fileId: current.torrentFileId ?? 1,
                subIndex: index,
                seekOffset: current.seekOffsetSec,
                sessionId: current.sessionId,
                format: isAss ? "ass" : "vtt"
            )
            if isAss {
                if let raw = try? await vm.api.fetchText(url) {
                    guard !Task.isCancelled, activeLaunchSnapshot?.id == current.id else { return }
                    parsedCues = SubtitleParser.parseAss(raw)
                }
            } else {
                for attempt in 0..<45 {
                    if Task.isCancelled { break }
                    if let raw = try? await vm.api.fetchText(url) {
                        guard !Task.isCancelled, activeLaunchSnapshot?.id == current.id else { break }
                        let parsed = SubtitleParser.parseVtt(raw)
                        if !parsed.isEmpty { parsedCues = parsed }
                    }
                    try? await Task.sleep(nanoseconds: attempt < 4 ? 2_500_000_000 : 6_000_000_000)
                }
            }
        }
    }

    // MARK: - Episodes Helpers

    private var hasEpisodes: Bool {
        if launch.mode == "hls" || launch.mode == "embed" { return launch.embedEpisodes.count > 1 }
        if launch.mode == "aniliberty", let a = launch.aniliberty { return a.episodes.count > 1 }
        if launch.mode == "torrent" { return launch.torrentFiles.count > 1 }
        if launch.mode == "local" { return launch.localEpisodes.count > 1 }
        if launch.mode == "offline" { return launch.offlineGroup.count > 1 }
        return false
    }

    private var hasPrevEpisode: Bool {
        if launch.mode == "hls" || launch.mode == "embed" { return launch.embedIndex > 0 }
        if launch.mode == "aniliberty" { return launch.aniIndex > 0 }
        if launch.mode == "torrent", let fid = launch.torrentFileId,
           let curIdx = launch.torrentFiles.firstIndex(where: { $0.id == fid }) { return curIdx > 0 }
        if launch.mode == "local" { return launch.localEpIndex > 0 }
        if launch.mode == "offline" { return launch.offlineIndex > 0 }
        return false
    }

    private var hasNextEpisode: Bool {
        if launch.mode == "hls" || launch.mode == "embed" {
            return (launch.embedIndex + 1) < launch.embedEpisodes.count
        }
        if launch.mode == "aniliberty", let a = launch.aniliberty {
            return (launch.aniIndex + 1) < a.episodes.count
        }
        if launch.mode == "torrent", let fid = launch.torrentFileId,
           let curIdx = launch.torrentFiles.firstIndex(where: { $0.id == fid }) {
            return (curIdx + 1) < launch.torrentFiles.count
        }
        if launch.mode == "local" {
            return (launch.localEpIndex + 1) < launch.localEpisodes.count
        }
        if launch.mode == "offline" {
            return (launch.offlineIndex + 1) < launch.offlineGroup.count
        }
        return false
    }

    private func playNextEpisode() {
        if (launch.mode == "hls" || launch.mode == "embed"), (launch.embedIndex + 1) < launch.embedEpisodes.count {
            vm.playEmbedEpisode(launch.item, studio: launch.embedStudio, index: launch.embedIndex + 1, episodesOverride: launch.embedEpisodes)
        } else if launch.mode == "aniliberty", let a = launch.aniliberty, (launch.aniIndex + 1) < a.episodes.count {
            vm.playAniLiberty(launch.item, src: a, index: launch.aniIndex + 1, quality: launch.aniQuality)
        } else if launch.mode == "torrent", let fid = launch.torrentFileId,
                  let curIdx = launch.torrentFiles.firstIndex(where: { $0.id == fid }),
                  (curIdx + 1) < launch.torrentFiles.count {
            let nextFile = launch.torrentFiles[curIdx + 1]
            Task {
                await vm.startTorrentPlayback(item: launch.item, hash: launch.torrentHash, files: launch.torrentFiles, file: nextFile, audioIdx: launch.audioIndex, seekSec: 0.0, quality: launch.transcodeQuality, nightMode: launch.nightMode)
            }
        } else if launch.mode == "local", (launch.localEpIndex + 1) < launch.localEpisodes.count {
            let nextIdx = launch.localEpIndex + 1
            let ep = launch.localEpisodes[nextIdx]
            let eNum = ep.IndexNumber ?? (nextIdx + 1)
            let lbl = (ep.ParentIndexNumber != nil ? "S\(ep.ParentIndexNumber!)E\(eNum)" : "Серия \(eNum)") + ((ep.Name?.isEmpty == false) ? " · \(ep.Name!)" : "")
            vm.playLocalItem(launch.item, playId: ep.id, subtitle: lbl, episodeNum: eNum, allEpisodes: launch.localEpisodes, epIndex: nextIdx)
        } else if launch.mode == "offline", (launch.offlineIndex + 1) < launch.offlineGroup.count {
            vm.playOffline(launch.offlineGroup[launch.offlineIndex + 1], group: launch.offlineGroup)
        }
    }

    // MARK: - Timers & Progress

    private func startBackgroundTasks() {
        partyTask?.cancel()
        remoteTask?.cancel()
        guard !launch.isOnlineGpuWarming else { return }
        partyTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                if Task.isCancelled { break }
                guard let party = vm.activeParty, let code = party.code else { continue }
                if party.is_host == true {
                    if let updated = try? await vm.api.syncParty(code: code, posSec: globalPosSec, paused: !isPlaying) {
                        for rx in updated.reactions ?? [] {
                            if !vm.seenReactionIds.contains(rx.id) {
                                vm.seenReactionIds.insert(rx.id)
                                vm.showToast("\(rx.emoji ?? "") \(rx.name ?? "")")
                            }
                        }
                        vm.processIncomingPartyMessages(updated)
                        if showPartyChatSheet { vm.clearPartyChatUnread() }
                        vm.activeParty = updated
                    }
                } else {
                    if let remote = try? await vm.api.syncParty(code: code) {
                        for rx in remote.reactions ?? [] {
                            if !vm.seenReactionIds.contains(rx.id) {
                                vm.seenReactionIds.insert(rx.id)
                                vm.showToast("\(rx.emoji ?? "") \(rx.name ?? "")")
                            }
                        }
                        vm.processIncomingPartyMessages(remote)
                        if showPartyChatSheet { vm.clearPartyChatUnread() }
                        vm.activeParty = remote
                        let rStudio = remote.playback?.embed_studio ?? ""
                        let rEp = remote.episode_num
                        if (rEp != nil && rEp != launch.episodeNum) || (!rStudio.isEmpty && rStudio != launch.embedStudio) {
                            let it = remote.item ?? launch.item
                            if remote.mode == "aniliberty", let ani = launch.aniliberty {
                                vm.playAniLiberty(it, src: ani, index: min(max(0, remote.playback?.ani_index ?? 0), ani.episodes.count - 1), quality: remote.playback?.ani_quality, resumeSec: remote.position_sec ?? 0.0)
                                continue
                            } else if remote.mode == "embed" || remote.mode == "hls" {
                                let studio = !rStudio.isEmpty ? rStudio : launch.embedStudio
                                let eps = launch.embedPackSnapshot?.studio_episodes?[studio] ?? launch.embedEpisodes
                                if !eps.isEmpty {
                                    let idx = remote.playback?.embed_index ?? eps.firstIndex(where: { $0.ordinal == rEp }) ?? 0
                                    vm.playEmbedEpisode(it, studio: studio, index: min(max(0, idx), eps.count - 1), episodesOverride: eps, resumeSec: remote.position_sec ?? 0.0)
                                    continue
                                }
                            } else if remote.mode == "torrent", let h = remote.playback?.hash, !h.isEmpty {
                                let fid = remote.playback?.file_id ?? 1
                                let f = launch.torrentFiles.first(where: { $0.id == fid }) ?? TorrentFileEntry(id: fid, name: remote.playback?.title ?? it.displayTitle, path: nil, size: 0, season: nil, episode: rEp)
                                await vm.startTorrentPlayback(item: it, hash: h, files: launch.torrentFiles.isEmpty ? [f] : launch.torrentFiles, file: f, seekSec: remote.position_sec ?? 0.0)
                                continue
                            }
                        }
                        if let rPaused = remote.paused {
                            if rPaused && isPlaying { player.pause(); isPlaying = false }
                            else if !rPaused && !isPlaying { player.play(); isPlaying = true }
                        }
                        if let rPos = remote.position_sec, abs(rPos - globalPosSec) > 3.0 {
                            performSeek(to: rPos)
                        }
                    }
                }
            }
        }
        remoteTask?.cancel()
        remoteTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                if Task.isCancelled { break }
                let cmds = await vm.api.reportRemoteState(
                    title: launch.title,
                    subtitle: launch.subtitle,
                    mode: launch.mode,
                    paused: !isPlaying,
                    posSec: globalPosSec,
                    durSec: totalDurationSec,
                    vol: Double(player.volume)
                )
                for cmd in cmds {
                    switch cmd.action {
                    case "toggle_pause": togglePlayPause()
                    case "play": player.play(); isPlaying = true
                    case "pause": player.pause(); isPlaying = false
                    case "seek": if let v = cmd.value { performSeek(to: v) }
                    case "seek_rel": if let v = cmd.value { seekRelative(by: v) }
                    case "next_ep": if hasNextEpisode { playNextEpisode() }
                    case "prev_ep": playPrevEpisode()
                    case "volume_rel":
                        if let v = cmd.value {
                            player.volume = Float(min(max(Double(player.volume) + v, 0.0), 1.0))
                        }
                    case "volume":
                        if let v = cmd.value {
                            if v < 0 {
                                player.volume = Float(min(max(Double(player.volume) + v, 0.0), 1.0))
                            } else {
                                player.volume = Float(min(max(v, 0.0), 1.0))
                            }
                        }
                    case "stop": vm.closePlayer()
                    default: break
                    }
                }
            }
        }
    }

    private func playPrevEpisode() {
        if (launch.mode == "hls" || launch.mode == "embed"), launch.embedIndex > 0 {
            vm.playEmbedEpisode(launch.item, studio: launch.embedStudio, index: launch.embedIndex - 1, episodesOverride: launch.embedEpisodes)
        } else if launch.mode == "aniliberty", let a = launch.aniliberty, launch.aniIndex > 0 {
            vm.playAniLiberty(launch.item, src: a, index: launch.aniIndex - 1, quality: launch.aniQuality)
        } else if launch.mode == "torrent", let fid = launch.torrentFileId,
                  let curIdx = launch.torrentFiles.firstIndex(where: { $0.id == fid }), curIdx > 0 {
            let prevFile = launch.torrentFiles[curIdx - 1]
            Task {
                await vm.startTorrentPlayback(item: launch.item, hash: launch.torrentHash, files: launch.torrentFiles, file: prevFile, audioIdx: launch.audioIndex, seekSec: 0.0, quality: launch.transcodeQuality, nightMode: launch.nightMode)
            }
        } else if launch.mode == "local", launch.localEpIndex > 0 {
            let idx = launch.localEpIndex - 1
            let ep = launch.localEpisodes[idx]
            let eNum = ep.IndexNumber ?? (idx + 1)
            let lbl = (ep.ParentIndexNumber != nil ? "S\(ep.ParentIndexNumber!)E\(eNum)" : "Серия \(eNum)") + ((ep.Name?.isEmpty == false) ? " · \(ep.Name!)" : "")
            vm.playLocalItem(launch.item, playId: ep.id, subtitle: lbl, episodeNum: eNum, allEpisodes: launch.localEpisodes, epIndex: idx)
        } else if launch.mode == "offline", launch.offlineIndex > 0 {
            vm.playOffline(launch.offlineGroup[launch.offlineIndex - 1], group: launch.offlineGroup)
        }
    }

    private func searchOpenSubtitles() {
        guard !extSubSearching else { return }
        extSubSearching = true
        Task {
            defer { extSubSearching = false }
            let t = launch.item.type ?? "movie"
            let imdb = launch.item.imdb_id ?? ""
            let season = launch.torrentFiles.first(where: { $0.id == launch.torrentFileId })?.season ?? 1
            let ep = launch.episodeNum ?? 1
            extSubResults = await vm.api.searchExternalSubtitles(type: t, imdbId: imdb, season: season, episode: ep)
        }
    }

    private func loadExternalSubtitle(_ ext: ExternalSubtitleItem) {
        guard let url = ext.url, !url.isEmpty else { return }
        selectedExtSubUrl = url
        activeSubIndex = -1
        cuesUseGlobalTime = true
        subPollTask?.cancel()
        let curId = activeLaunchSnapshot?.id
        subPollTask = Task {
            if let raw = try? await vm.api.fetchText(url) {
                guard !Task.isCancelled, activeLaunchSnapshot?.id == curId else { return }
                parsedCues = SubtitleParser.parseVtt(raw)
            }
        }
    }

    private func setSleepTimer(minutes: Int, endOfEp: Bool) {
        sleepTask?.cancel()
        sleepTask = nil
        sleepEndOfEpisode = endOfEp
        sleepSelectedPresetMinutes = endOfEp ? 0 : minutes
        if endOfEp {
            clockHost.clock.sleepRemainingSec = 0
            sleepTimerActive = true
            vm.showToast("Таймер сна: до конца серии")
            return
        }
        guard minutes > 0 else {
            clockHost.clock.sleepRemainingSec = 0
            sleepTimerActive = false
            vm.showToast("Таймер сна выключен")
            return
        }
        clockHost.clock.sleepRemainingSec = minutes * 60
        sleepTimerActive = true
        vm.showToast("Таймер сна: \(minutes) мин")
        sleepTask = Task {
            while clockHost.clock.sleepRemainingSec > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                let nextSec = max(0, clockHost.clock.sleepRemainingSec - 1)
                clockHost.clock.sleepRemainingSec = nextSec
                if nextSec == 0 {
                    sleepTimerActive = false
                    sleepSelectedPresetMinutes = 0
                    player.pause()
                    isPlaying = false
                    vm.closePlayer()
                }
            }
        }
    }

    private func saveCurrentProgress() {
        let cur = activeLaunchSnapshot ?? launch
        guard !cur.isOnlineGpuWarming else { return }
        let g = cur.seekOffsetSec + clockHost.clock.localPosSec
        if g >= 2.0 {
            vm.saveProgress(cur, pos: g, dur: effectiveDuration(for: cur))
        }
    }

    private func scheduleAutoHideHud() {
        hideHudTask?.cancel()
        hideHudTask = nil
        guard !isAnySheetPresented && !launch.isOnlineGpuWarming else { return }
        hideHudTask = Task {
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            if !Task.isCancelled && isPlaying && !isScrubbing && !isAnySheetPresented && !launch.isOnlineGpuWarming {
                withAnimation(.easeInOut(duration: 0.2)) { showHud = false }
            }
        }
    }

    private func flashSeekBadge(_ text: String) {
        seekBadgeText = text
        seekBadgeTask?.cancel()
        seekBadgeTask = Task {
            try? await Task.sleep(nanoseconds: 750_000_000)
            if !Task.isCancelled && seekBadgeText == text {
                seekBadgeText = nil
            }
        }
    }
}

// MARK: - Subviews

private struct HudIconPill: View {
    let icon: String
    var label: String? = nil
    var active: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HudIconLabel(icon: icon, label: label, active: active)
        }
        .buttonStyle(.plain)
    }
}

private struct HudIconLabel: View {
    let icon: String
    var label: String? = nil
    var active: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .semibold))
            if let l = label, !l.isEmpty {
                Text(l)
                    .font(.system(size: 11.5, weight: .bold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(.white)
        .padding(.horizontal, (label?.isEmpty == false) ? 10 : 9)
        .frame(height: 34)
        .background(
            Capsule().fill(active ? PfColors.accent.opacity(0.8) : Color.white.opacity(0.14))
        )
        .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 1))
    }
}

private struct GlassStatusPill: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(text).font(.system(size: 14, weight: .bold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(PfColors.glassBorder, lineWidth: 1))
    }
}

private struct SubtitleWordFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 4
    var verticalSpacing: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var curX: CGFloat = 0
        var curY: CGFloat = 0
        var lineH: CGFloat = 0
        var totalW: CGFloat = 0

        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if curX > 0 && curX + horizontalSpacing + sz.width > maxW {
                totalW = max(totalW, curX)
                curY += lineH + verticalSpacing
                curX = sz.width
                lineH = sz.height
            } else {
                curX = curX > 0 ? (curX + horizontalSpacing + sz.width) : sz.width
                lineH = max(lineH, sz.height)
            }
        }
        totalW = max(totalW, curX)
        return CGSize(width: min(totalW, maxW), height: curY + lineH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxW = bounds.width
        var rows: [[(LayoutSubview, CGSize)]] = []
        var curRow: [(LayoutSubview, CGSize)] = []
        var curW: CGFloat = 0

        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            let nextW = curRow.isEmpty ? sz.width : (curW + horizontalSpacing + sz.width)
            if !curRow.isEmpty && nextW > maxW {
                rows.append(curRow)
                curRow = [(sub, sz)]
                curW = sz.width
            } else {
                curRow.append((sub, sz))
                curW = nextW
            }
        }
        if !curRow.isEmpty { rows.append(curRow) }

        var y = bounds.minY
        for row in rows {
            let rowW = row.reduce(CGFloat(0)) { $0 + $1.1.width } + horizontalSpacing * CGFloat(max(0, row.count - 1))
            let rowH = row.map { $0.1.height }.max() ?? 0
            var x = bounds.minX + max(0, (bounds.width - rowW) * 0.5)
            for (sub, sz) in row {
                sub.place(
                    at: CGPoint(x: x, y: y + (rowH - sz.height) * 0.5),
                    proposal: ProposedViewSize(width: sz.width, height: sz.height)
                )
                x += sz.width + horizontalSpacing
            }
            y += rowH + verticalSpacing
        }
    }
}

private struct SubtitleOverlayView: View {
    let primaryCues: [SubCue]
    let secondaryCues: [SubCue]
    let size: CGSize
    let fontSize: Double
    let bgAlpha: Double
    let defaultColorHex: String
    let bottomInset: CGFloat
    let onTapWord: (String) -> Void

    @ViewBuilder
    private func tappableCueBubble(cue: SubCue, isSecondary: Bool) -> some View {
        let baseSize = isSecondary ? max(11, fontSize * 0.84) : max(12, fontSize)
        let col: Color = isSecondary
            ? Color.white.opacity(0.86)
            : (cue.colorHex.isEmpty ? Color(hexString: defaultColorHex) : Color(hexString: cue.colorHex))
        let lines = cue.text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let bgOpacity = isSecondary ? max(0.32, bgAlpha * 0.78) : bgAlpha

        VStack(spacing: 2) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                let words = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                SubtitleWordFlowLayout(horizontalSpacing: 4, verticalSpacing: 2) {
                    ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                        Button {
                            onTapWord(word)
                        } label: {
                            Text(word)
                                .font(.system(size: baseSize, weight: isSecondary ? .medium : (cue.bold ? .bold : .semibold)))
                                .italic(cue.italic)
                                .foregroundColor(col)
                                .shadow(color: .black, radius: 3, x: 0, y: 1)
                                .padding(.horizontal, 2)
                                .padding(.vertical, 1)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, isSecondary ? 3 : 4)
        .background(Color.black.opacity(bgOpacity), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.white.opacity(isSecondary ? 0.14 : 0.0), lineWidth: 0.7)
        )
    }

    var body: some View {
        let positionedPrimary = primaryCues.filter { $0.posX != nil && $0.posY != nil }
        let topPrimary = primaryCues.filter { ($0.posX == nil || $0.posY == nil) && $0.align >= 7 }
        let midPrimary = primaryCues.filter { ($0.posX == nil || $0.posY == nil) && $0.align >= 4 && $0.align < 7 }
        let botPrimary = primaryCues.filter { ($0.posX == nil || $0.posY == nil) && $0.align < 4 }

        ZStack {
            ForEach(positionedPrimary) { cue in
                if let px = cue.posX, let py = cue.posY {
                    tappableCueBubble(cue: cue, isSecondary: false)
                        .frame(maxWidth: size.width * 0.88)
                        .position(x: size.width * px, y: size.height * py)
                }
            }

            if !topPrimary.isEmpty {
                VStack(spacing: 4) {
                    ForEach(topPrimary) { cue in
                        tappableCueBubble(cue: cue, isSecondary: false)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 54)
                .frame(maxWidth: size.width * 0.88)
            }

            if !midPrimary.isEmpty {
                VStack(spacing: 4) {
                    Spacer(minLength: 0)
                    ForEach(midPrimary) { cue in
                        tappableCueBubble(cue: cue, isSecondary: false)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: size.width * 0.88)
            }

            if !secondaryCues.isEmpty || !botPrimary.isEmpty {
                VStack(spacing: 5) {
                    Spacer(minLength: 0)
                    ForEach(secondaryCues) { cue in
                        tappableCueBubble(cue: cue, isSecondary: true)
                    }
                    ForEach(botPrimary) { cue in
                        tappableCueBubble(cue: cue, isSecondary: false)
                    }
                }
                .padding(.bottom, bottomInset)
                .frame(maxWidth: size.width * 0.88)
            }
        }
    }
}

private struct GestureSurface: View {
    let size: CGSize
    let onSingleTap: () -> Void
    let onDoubleTapLeft: () -> Void
    let onDoubleTapRight: () -> Void
    let onLongPressChanged: (Bool) -> Void
    let onLeftVerticalDragStart: () -> Void
    let onLeftVerticalDrag: (CGFloat) -> Void
    let onRightVerticalDragStart: () -> Void
    let onRightVerticalDrag: (CGFloat) -> Void
    let onDragEnd: () -> Void

    @State private var draggingSide: Int = 0 // 0 none, 1 left, 2 right
    @GestureState private var isLongPressing: Bool = false

    var body: some View {
        HStack(spacing: 0) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { onDoubleTapLeft() }
                .onTapGesture(count: 1) { onSingleTap() }

            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { onDoubleTapRight() }
                .onTapGesture(count: 1) { onSingleTap() }
        }
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45)
                .sequenced(before: DragGesture(minimumDistance: 0))
                .updating($isLongPressing) { value, state, _ in
                    switch value {
                    case .second(true, _):
                        state = true
                    default:
                        state = false
                    }
                }
        )
        .onChange(of: isLongPressing) { active in
            onLongPressChanged(active)
        }
        .onDisappear {
            onLongPressChanged(false)
        }
        .gesture(
            DragGesture(minimumDistance: 24)
                .onChanged { value in
                    if abs(value.translation.height) > abs(value.translation.width) {
                        if draggingSide == 0 {
                            draggingSide = value.startLocation.x < (size.width * 0.5) ? 1 : 2
                            if draggingSide == 1 { onLeftVerticalDragStart() } else { onRightVerticalDragStart() }
                        }
                        if draggingSide == 1 {
                            onLeftVerticalDrag(value.translation.height)
                        } else {
                            onRightVerticalDrag(value.translation.height)
                        }
                    }
                }
                .onEnded { _ in
                    if draggingSide != 0 {
                        draggingSide = 0
                        onDragEnd()
                    }
                }
        )
    }
}

private struct EpisodeSwitcherSheet: View {
    let launch: PlayerLaunch
    let onSelectAni: (Int) -> Void
    let onSelectTorrentFile: (TorrentFileEntry) -> Void
    let onSelectOffline: (Int) -> Void
    let onSelectLocalEp: (Int) -> Void
    let onSelectEmbedEp: (Int) -> Void

    @Environment(\.dismiss) private var dismiss

    private var activeScrollId: String? {
        if launch.mode == "hls" || launch.mode == "embed" {
            return "ep_\(launch.embedIndex)"
        } else if launch.mode == "aniliberty" {
            return "ani_\(launch.aniIndex)"
        } else if launch.mode == "torrent", let fid = launch.torrentFileId {
            return "tf_\(fid)"
        } else if launch.mode == "local" {
            return "loc_\(launch.localEpIndex)"
        } else if launch.mode == "offline" {
            return "off_\(launch.offlineIndex)"
        }
        return nil
    }

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                ScrollViewReader { proxy in
                    List {
                        if launch.mode == "hls" || launch.mode == "embed" {
                            ForEach(Array(launch.embedEpisodes.enumerated()), id: \.element.id) { idx, ep in
                                let ord = ep.ordinal ?? (idx + 1)
                                let lbl = ((ep.name?.isEmpty == false) && !(ep.name ?? "").lowercased().contains("серия"))
                                    ? "\(ord). \(ep.name!)"
                                    : "Серия \(ord)"
                                let isActive = (idx == launch.embedIndex)
                                Button {
                                    onSelectEmbedEp(idx)
                                } label: {
                                    HStack {
                                        Text(lbl)
                                            .fontWeight(isActive ? .bold : .regular)
                                            .foregroundStyle(.white)
                                        Spacer()
                                        if isActive {
                                            Image(systemName: "checkmark").foregroundStyle(PfColors.accent)
                                        }
                                    }
                                }
                                .id("ep_\(idx)")
                                .listRowBackground(isActive ? PfColors.accent.opacity(0.18) : Color.white.opacity(0.06))
                            }
                        } else if launch.mode == "aniliberty", let ani = launch.aniliberty {
                            ForEach(Array(ani.episodes.enumerated()), id: \.element.id) { idx, ep in
                                let isActive = (idx == launch.aniIndex)
                                Button {
                                    onSelectAni(idx)
                                } label: {
                                    HStack {
                                        Text("Серия \(ep.ordinal)" + ((ep.name ?? "").isEmpty ? "" : " · \(ep.name!)"))
                                            .fontWeight(isActive ? .bold : .regular)
                                            .foregroundStyle(.white)
                                        Spacer()
                                        if isActive {
                                            Image(systemName: "checkmark").foregroundStyle(PfColors.accent)
                                        }
                                    }
                                }
                                .id("ani_\(idx)")
                                .listRowBackground(isActive ? PfColors.accent.opacity(0.18) : Color.white.opacity(0.06))
                            }
                        } else if launch.mode == "torrent" {
                            ForEach(launch.torrentFiles) { f in
                                let isActive = (f.id == launch.torrentFileId)
                                Button {
                                    onSelectTorrentFile(f)
                                } label: {
                                    HStack {
                                        Text(f.episode != nil ? "Серия \(f.episode!) · \(f.name)" : f.name)
                                            .fontWeight(isActive ? .bold : .regular)
                                            .foregroundStyle(.white)
                                        Spacer()
                                        if isActive {
                                            Image(systemName: "checkmark").foregroundStyle(PfColors.accent)
                                        }
                                    }
                                }
                                .id("tf_\(f.id)")
                                .listRowBackground(isActive ? PfColors.accent.opacity(0.18) : Color.white.opacity(0.06))
                            }
                        } else if launch.mode == "local" {
                            ForEach(Array(launch.localEpisodes.enumerated()), id: \.element.id) { idx, ep in
                                let eNum = ep.IndexNumber ?? (idx + 1)
                                let lbl = (ep.ParentIndexNumber != nil ? "S\(ep.ParentIndexNumber!)E\(eNum)" : "Серия \(eNum)") + ((ep.Name?.isEmpty == false) ? " · \(ep.Name!)" : "")
                                let isActive = (idx == launch.localEpIndex)
                                Button {
                                    onSelectLocalEp(idx)
                                } label: {
                                    HStack {
                                        Text(lbl)
                                            .fontWeight(isActive ? .bold : .regular)
                                            .foregroundStyle(.white)
                                        Spacer()
                                        if isActive {
                                            Image(systemName: "checkmark").foregroundStyle(PfColors.accent)
                                        }
                                    }
                                }
                                .id("loc_\(idx)")
                                .listRowBackground(isActive ? PfColors.accent.opacity(0.18) : Color.white.opacity(0.06))
                            }
                        } else if launch.mode == "offline" {
                            ForEach(Array(launch.offlineGroup.enumerated()), id: \.element.id) { idx, item in
                                let isActive = (idx == launch.offlineIndex)
                                Button {
                                    onSelectOffline(idx)
                                } label: {
                                    HStack {
                                        Text(item.subtitle.isEmpty ? item.title : item.subtitle)
                                            .fontWeight(isActive ? .bold : .regular)
                                            .foregroundStyle(.white)
                                        Spacer()
                                        if isActive {
                                            Image(systemName: "checkmark").foregroundStyle(PfColors.accent)
                                        }
                                    }
                                }
                                .id("off_\(idx)")
                                .listRowBackground(isActive ? PfColors.accent.opacity(0.18) : Color.white.opacity(0.06))
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .onAppear {
                        if let targetId = activeScrollId {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                                proxy.scrollTo(targetId, anchor: .center)
                            }
                        }
                    }
                }
                .navigationTitle("Выбор серии")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { dismiss() }
                    }
                }
            }
        }
    }
}

private struct ExternalSubtitlesSheet: View {
    @Environment(\.dismiss) private var dismiss
    let results: [ExternalSubtitleItem]
    let searching: Bool
    let selectedUrl: String?
    let onSearch: () -> Void
    let onSelect: (ExternalSubtitleItem) -> Void

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                List {
                    if searching {
                        HStack {
                            Spacer()
                            ProgressView().tint(PfColors.accent)
                            Spacer()
                        }
                        .listRowBackground(Color.clear)
                    } else if results.isEmpty {
                        Text("Субтитры OpenSubtitles не найдены.")
                            .foregroundStyle(PfColors.textSecondary)
                            .listRowBackground(Color.clear)
                    } else {
                        ForEach(results) { ext in
                            Button {
                                onSelect(ext)
                            } label: {
                                HStack {
                                    Text(ext.label ?? ext.lang ?? "Subtitles")
                                        .foregroundStyle(.white)
                                    Spacer()
                                    if selectedUrl == ext.url {
                                        Image(systemName: "checkmark").foregroundStyle(PfColors.accent)
                                    }
                                }
                            }
                            .listRowBackground(Color.white.opacity(0.06))
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .navigationTitle("OpenSubtitles")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Обновить") { onSearch() }
                    }
                }
            }
        }
    }
}

private struct PartyChatSheet: View {
    @Environment(\.dismiss) private var dismiss
    let party: WatchPartyState?
    @Binding var draft: String
    let onSend: (String) -> Void
    let onTransferHost: (String) -> Void
    let onAddCurrentQueue: () -> Void
    let onRemoveQueue: (String) -> Void
    let onPlayNextQueue: () -> Void

    var body: some View {
        LiquidGlassBackdrop {
            NavigationStack {
                VStack(spacing: 12) {
                    if let parts = party?.participants, !parts.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(parts) { pUser in
                                    if party?.is_host == true && pUser.is_host != true {
                                        FilterChip(title: "\(pUser.name) → Хост", icon: "crown.fill", active: false) {
                                            onTransferHost(pUser.id)
                                        }
                                    } else {
                                        FilterChip(title: pUser.name, icon: pUser.is_host == true ? "crown.fill" : nil, active: pUser.is_host == true) {}
                                    }
                                }
                            }
                            .padding(.horizontal, 14)
                        }
                    }

                    if let qList = party?.queue {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Очередь комнаты (\(qList.count))")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(PfColors.textSecondary)
                                Spacer()
                                Button("+ Текущее") { onAddCurrentQueue() }
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(PfColors.accent)
                            }
                            if !qList.isEmpty {
                                ForEach(qList.prefix(4)) { qe in
                                    HStack {
                                        Text("\(qe.item?.title ?? "Видео")\(qe.episode_num.map { " · С\($0)" } ?? "")")
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Spacer()
                                        Button {
                                            onRemoveQueue(qe.id)
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 11, weight: .bold))
                                        }
                                        .foregroundStyle(PfColors.textSecondary)
                                    }
                                }
                                if party?.is_host == true || party?.can_control == true {
                                    GlassPillButton(title: "Включить следующее", icon: "forward.end.fill", primary: true) {
                                        onPlayNextQueue()
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                    }

                    let msgs = party?.chat ?? []
                    if msgs.isEmpty {
                        Spacer()
                        Text("Сообщений пока нет — напишите первым!")
                            .font(.system(size: 14))
                            .foregroundStyle(PfColors.textSecondary)
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 8) {
                                ForEach(msgs) { msg in
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("\(msg.name ?? "Участник")\(msg.is_host == true ? " (Хост)" : "")")
                                            .font(.system(size: 11.5, weight: .bold))
                                            .foregroundStyle(PfColors.accent)
                                        Text(msg.text ?? "")
                                            .font(.system(size: 14))
                                            .foregroundStyle(.white)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.top, 8)
                        }
                    }

                    HStack(spacing: 8) {
                        TextField("Сообщение в Watch Party…", text: $draft)
                            .textFieldStyle(.plain)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        GlassPillButton(title: "Отправить", icon: "paperplane.fill", primary: true) {
                            let txt = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !txt.isEmpty { onSend(txt) }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                }
                .navigationTitle("Чат комнаты \(party?.code ?? "")")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { dismiss() }
                    }
                }
            }
        }
    }
}

// MARK: - Isolated Clock Subviews & Liquid Glass Settings Sheet

private struct PlayerDanmakuClockLayer: View {
    @ObservedObject var clock: PlayerPlaybackClock
    let launch: PlayerLaunch
    let comments: [EpisodeCommentItem]
    let topInset: CGFloat
    let maxWidth: CGFloat

    private var activeComments: [EpisodeCommentItem] {
        let nowSec = launch.seekOffsetSec + clock.localPosSec
        let matched = comments.filter { c in
            guard let tc = c.timecode_sec else { return false }
            return abs(nowSec - Double(tc)) <= 2.0
        }
        return Array(
            matched.sorted {
                let a = $0.timecode_sec ?? 0
                let b = $1.timecode_sec ?? 0
                if a != b { return a < b }
                return $0.id < $1.id
            }.prefix(3)
        )
    }

    private func formatTc(_ sec: Int) -> String {
        let s = max(0, sec)
        let h = s / 3600
        let m = (s % 3600) / 60
        let rem = s % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, rem)
        }
        return String(format: "%02d:%02d", m, rem)
    }

    var body: some View {
        let active = activeComments
        let activeIds = active.map(\.id)
        VStack(alignment: .trailing, spacing: 7) {
            ForEach(active) { c in
                let author = (c.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let bodyText = pfStripEmojis((c.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
                if !bodyText.isEmpty {
                    HStack(alignment: .center, spacing: 8) {
                        Image(systemName: "bubble.left.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(PfColors.accent)
                            .frame(width: 24, height: 24)
                            .background(PfColors.accent.opacity(0.22), in: Circle())
                            .overlay(Circle().stroke(PfColors.accent.opacity(0.45), lineWidth: 0.8))

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(author.isEmpty ? "Зритель" : author)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Color(hexString: "#BAE6FD"))
                                    .lineLimit(1)
                                if let tc = c.timecode_sec {
                                    Text(formatTc(tc))
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.76))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(Color.white.opacity(0.12), in: Capsule())
                                }
                            }
                            Text(bodyText)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: maxWidth, alignment: .leading)
                    .background {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.ultraThinMaterial)
                            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.36))
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.white.opacity(0.26), lineWidth: 0.9)
                    )
                    .shadow(color: .black.opacity(0.40), radius: 10, y: 4)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .padding(.top, topInset)
        .padding(.horizontal, 16)
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: activeIds)
    }
}

private struct PlayerSubtitleClockLayer: View {
    @ObservedObject var clock: PlayerPlaybackClock
    let launch: PlayerLaunch
    let activeSubIndex: Int
    let selectedExtSubUrl: String?
    let parsedCues: [SubCue]
    let cuesUseGlobalTime: Bool
    let secondarySubtitleIndex: Int
    let secondaryParsedCues: [SubCue]
    let secondaryCuesUseGlobalTime: Bool
    let subDelaySec: Double
    let size: CGSize
    let fontSize: Double
    let bgAlpha: Double
    let defaultColorHex: String
    let bottomInset: CGFloat
    let onTapWord: (String) -> Void

    private var currentPrimaryCues: [SubCue] {
        guard activeSubIndex >= 0 || selectedExtSubUrl != nil else { return [] }
        let baseTime = cuesUseGlobalTime ? (launch.seekOffsetSec + clock.localPosSec) : clock.localPosSec
        let t = baseTime - subDelaySec
        return parsedCues.filter { t >= $0.startSec && t <= $0.endSec }
    }

    private var currentSecondaryCues: [SubCue] {
        guard secondarySubtitleIndex >= 0 else { return [] }
        let baseTime = secondaryCuesUseGlobalTime ? (launch.seekOffsetSec + clock.localPosSec) : clock.localPosSec
        let t = baseTime - subDelaySec
        return secondaryParsedCues.filter { t >= $0.startSec && t <= $0.endSec }
    }

    var body: some View {
        let primary = currentPrimaryCues
        let secondary = currentSecondaryCues
        if !primary.isEmpty || !secondary.isEmpty {
            SubtitleOverlayView(
                primaryCues: primary,
                secondaryCues: secondary,
                size: size,
                fontSize: fontSize,
                bgAlpha: bgAlpha,
                defaultColorHex: defaultColorHex,
                bottomInset: bottomInset,
                onTapWord: onTapWord
            )
        }
    }
}

// MARK: - Unified Skip & Chapter Segment Classification

private enum PfSkipKind {
    case opening
    case ending
    case recap

    static func classify(type: String, label: String?) -> PfSkipKind {
        let t = type.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lbl = (label ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if t == "ed" || t == "mixed-ed" || t == "outro" || t.contains("ending") || t.hasSuffix("-ed")
            || lbl.contains("эндинг") || lbl.contains("ending") || lbl.contains("outro") || lbl.contains("титр") {
            return .ending
        }
        if t == "recap" || lbl.contains("рекап") || lbl.contains("повтор") || lbl.contains("ранее") || lbl.contains("recap") {
            return .recap
        }
        return .opening
    }

    var isOutro: Bool { self == .ending }

    var skipButtonLabel: String {
        switch self {
        case .opening: return "Пропустить опенинг"
        case .ending: return "Пропустить эндинг"
        case .recap: return "Пропустить рекап"
        }
    }

    var autoToastLabel: String {
        switch self {
        case .opening: return "Автопропуск опенинга"
        case .ending: return "Автопропуск эндинга"
        case .recap: return "Автопропуск рекапа"
        }
    }

    var chapterPillTitle: String {
        switch self {
        case .opening: return "Опенинг"
        case .ending: return "Эндинг"
        case .recap: return "Рекап"
        }
    }

    /// Timeline bar highlight color: OP/Intro -> Violet #A855F7, ED/Recap -> Amber #FBBF24
    var trackColor: Color {
        switch self {
        case .opening: return Color(hexString: "#A855F7")
        case .ending, .recap: return Color(hexString: "#FBBF24")
        }
    }

    /// Active chapter pill color: OP violet, ED amber, Recap cyan
    var badgeColor: Color {
        switch self {
        case .opening: return Color(hexString: "#A855F7")
        case .ending: return Color(hexString: "#FBBF24")
        case .recap: return Color(hexString: "#22D3EE")
        }
    }
}

private struct PfResolvedSkipSegment: Identifiable {
    let id: String
    let key: String
    let kind: PfSkipKind
    let start: Double
    let end: Double
    let buttonLabel: String
}

private func pfCollectSkipSegments(launch: PlayerLaunch, skipSegments: [SkipSegment]) -> [PfResolvedSkipSegment] {
    var out: [PfResolvedSkipSegment] = []
    if launch.mode == "aniliberty",
       let ani = launch.aniliberty,
       launch.aniIndex >= 0,
       launch.aniIndex < ani.episodes.count {
        let ep = ani.episodes[launch.aniIndex]
        if let op = ep.resolvedOpening, op.stop > op.start {
            out.append(PfResolvedSkipSegment(
                id: "ani_op_\(launch.aniIndex)_\(Int(op.start))",
                key: "op:\(launch.aniIndex)",
                kind: .opening,
                start: op.start,
                end: op.stop,
                buttonLabel: PfSkipKind.opening.skipButtonLabel
            ))
        }
        if let ed = ep.resolvedEnding, ed.stop > ed.start {
            out.append(PfResolvedSkipSegment(
                id: "ani_ed_\(launch.aniIndex)_\(Int(ed.start))",
                key: "ed:\(launch.aniIndex)",
                kind: .ending,
                start: ed.start,
                end: ed.stop,
                buttonLabel: PfSkipKind.ending.skipButtonLabel
            ))
        }
    }
    let sourceSegs = skipSegments.isEmpty ? launch.initialSkipSegments : skipSegments
    for seg in sourceSegs where seg.end > seg.start {
        let kind = PfSkipKind.classify(type: seg.type, label: seg.label)
        let dup = out.contains { existing in
            existing.kind == kind && abs(existing.start - seg.start) < 4.0 && abs(existing.end - seg.end) < 6.0
        }
        if dup { continue }
        out.append(PfResolvedSkipSegment(
            id: "sk_\(seg.type)_\(Int(seg.start))_\(Int(seg.end))",
            key: "sk:\(seg.type):\(Int(seg.start))",
            kind: kind,
            start: seg.start,
            end: seg.end,
            buttonLabel: kind.skipButtonLabel
        ))
    }
    return out.sorted { $0.start < $1.start }
}

private struct PlayerSkipClockOverlay: View {
    @ObservedObject var clock: PlayerPlaybackClock
    let launch: PlayerLaunch
    let skipSegments: [SkipSegment]
    let upNextSeconds: Int?
    let showHud: Bool
    let isLandscape: Bool
    let onSkip: (_ key: String, _ label: String, _ target: Double, _ isOutro: Bool) -> Void

    private var currentSkip: (seg: PfResolvedSkipSegment, remaining: Double, progress: Double)? {
        guard upNextSeconds == nil && !launch.isOnlineGpuWarming else { return nil }
        let t = launch.seekOffsetSec + clock.localPosSec
        let segs = pfCollectSkipSegments(launch: launch, skipSegments: skipSegments)
        guard let seg = segs.first(where: { t >= $0.start && t < ($0.end - 1.2) }) else { return nil }
        let total = max(1.0, seg.end - seg.start)
        let rem = max(0.0, seg.end - t)
        let prog = min(1.0, max(0.0, rem / total))
        return (seg, rem, prog)
    }

    var body: some View {
        if let active = currentSkip {
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button {
                        onSkip(active.seg.key, active.seg.buttonLabel, active.seg.end, active.seg.kind.isOutro)
                    } label: {
                        HStack(spacing: 9) {
                            ZStack {
                                Circle()
                                    .stroke(Color.white.opacity(0.22), lineWidth: 2.2)
                                Circle()
                                    .trim(from: 0, to: CGFloat(active.progress))
                                    .stroke(
                                        LinearGradient(
                                            colors: [Color(hexString: "#BAE6FD"), Color(hexString: "#38BDF8")],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                                    )
                                    .rotationEffect(.degrees(-90))
                                Image(systemName: "forward.end.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            .frame(width: 26, height: 26)

                            Text(active.seg.buttonLabel)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            Text(formatSecondsClock(active.remaining))
                                .font(.system(size: 12, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(Color(hexString: "#E0F2FE"))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.black.opacity(0.32), in: Capsule())
                        }
                        .padding(.leading, 8)
                        .padding(.trailing, 10)
                        .padding(.vertical, 7)
                        .background(
                            ZStack {
                                Capsule().fill(.ultraThinMaterial)
                                Capsule().fill(
                                    LinearGradient(
                                        colors: [Color(hexString: "#0284C7").opacity(0.46), Color(hexString: "#38BDF8").opacity(0.26)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                            }
                        )
                        .overlay(
                            Capsule().stroke(
                                LinearGradient(
                                    colors: [Color(hexString: "#7DD3FC").opacity(0.95), Color(hexString: "#0EA5E9").opacity(0.65)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.25
                            )
                        )
                        .shadow(color: Color(hexString: "#38BDF8").opacity(0.42), radius: 14, x: 0, y: 4)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 18)
                    .padding(.bottom, showHud ? (isLandscape ? 112 : 148) : 28)
                }
            }
            .transition(.move(edge: .trailing).combined(with: .opacity))
            .zIndex(30)
        }
    }
}

private struct PlayerTimeScrubberSection: View {
    @ObservedObject var clock: PlayerPlaybackClock
    let api: PanderFlixAPI
    let launch: PlayerLaunch
    let skipSegments: [SkipSegment]
    let spacing: CGFloat
    let showRemainingTime: Bool
    let onToggleRemainingTime: () -> Void
    let onScrubbingChanged: (Bool) -> Void
    let onCommitSeek: (Double) -> Void

    @State private var isScrubbing: Bool = false
    @State private var scrubTargetSec: Double = 0.0

    private var globalPosSec: Double {
        launch.seekOffsetSec + clock.localPosSec
    }

    private var totalDurationSec: Double {
        let itemDurRaw = clock.itemDurationSec
        if launch.durationSec > 30.0 {
            if launch.seekOffsetSec <= 1.0 && itemDurRaw.isFinite && itemDurRaw > 30.0 {
                return max(launch.durationSec, itemDurRaw)
            }
            return launch.durationSec
        }
        let itemDur = (itemDurRaw.isFinite && itemDurRaw > 0.0) ? itemDurRaw : 0.0
        return max(launch.seekOffsetSec + itemDur, 1.0)
    }

    var body: some View {
        let dur = max(1.0, totalDurationSec)
        let curTime = min(dur, max(0.0, isScrubbing ? scrubTargetSec : globalPosSec))
        let resolvedSegs = pfCollectSkipSegments(launch: launch, skipSegments: skipSegments)
        let activeChapter = resolvedSegs.first(where: { curTime >= $0.start && curTime < $0.end })
        let thumbSec = max(0, Int(scrubTargetSec))
        let previewThumbUrl: URL? = {
            if launch.mode == "torrent" && !launch.torrentHash.isEmpty {
                return api.buildThumbUrl(hash: launch.torrentHash, fileId: launch.torrentFileId ?? 1, tSec: thumbSec)
            }
            if launch.mode == "hls" && !launch.embedDirectUrl.isEmpty {
                return api.buildStreamUrlThumbUrl(streamUrl: api.resolveUrl(launch.embedDirectUrl), tSec: thumbSec)
            }
            if launch.mode == "aniliberty" && launch.streamUrl.hasPrefix("https://") {
                return api.buildStreamUrlThumbUrl(streamUrl: launch.streamUrl, tSec: thumbSec)
            }
            if launch.mode == "local" && !launch.localPlayId.isEmpty {
                return api.buildLocalThumbUrl(itemId: launch.localPlayId, tSec: thumbSec)
            }
            return nil
        }()

        VStack(spacing: spacing) {
            if isScrubbing, let ptUrl = previewThumbUrl {
                VStack(spacing: 4) {
                    AuthedThumbView(
                        api: api,
                        url: ptUrl,
                        sec: thumbSec
                    )
                    Text(formatSecondsClock(scrubTargetSec))
                        .font(.system(size: 12, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(.ultraThinMaterial, in: Capsule())
                }
            }

            // Glowing Chapter Pill (ONLY shown while inside an OP / ED / Recap segment)
            if let ch = activeChapter {
                HStack(spacing: 6) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(ch.kind.badgeColor)
                            .frame(width: 6.5, height: 6.5)
                            .shadow(color: ch.kind.badgeColor.opacity(0.9), radius: 4)
                        Text(ch.kind.chapterPillTitle)
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(ch.kind.badgeColor.opacity(0.22), in: Capsule())
                    .overlay(
                        Capsule().stroke(ch.kind.badgeColor.opacity(0.68), lineWidth: 1)
                    )
                    .shadow(color: ch.kind.badgeColor.opacity(0.35), radius: 8)
                    Spacer()
                }
                .transition(.opacity)
            }

            HStack(spacing: 12) {
                Text(formatSecondsClock(curTime))
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(minWidth: 42, alignment: .leading)

                GeometryReader { trackGeo in
                    let w = max(1.0, trackGeo.size.width)
                    let trackH: CGFloat = isScrubbing ? 7 : 5
                    let playRatio = CGFloat(min(1.0, max(0.0, curTime / dur)))
                    let bufGlobal = launch.seekOffsetSec + clock.bufferedEndSec
                    let bufRatio = CGFloat(min(1.0, max(0.0, bufGlobal / dur)))
                    let knobSize: CGFloat = isScrubbing ? 17 : 13

                    ZStack(alignment: .leading) {
                        // Base Track
                        Capsule()
                            .fill(Color.white.opacity(0.18))
                            .frame(height: trackH)

                        // Buffered Range
                        if bufRatio > 0.01 {
                            Capsule()
                                .fill(Color.white.opacity(0.28))
                                .frame(width: w * bufRatio, height: trackH)
                        }

                        // Played Fill
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [PfColors.accent, Color(hexString: "#38BDF8")],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(trackH, w * playRatio), height: trackH)

                        // Chapter Segments Overlay (OP violet #A855F7, ED/Recap amber #FBBF24)
                        ForEach(resolvedSegs) { seg in
                            let sRatio = CGFloat(min(1.0, max(0.0, seg.start / dur)))
                            let eRatio = CGFloat(min(1.0, max(0.0, seg.end / dur)))
                            if eRatio > sRatio {
                                let segX = w * sRatio
                                let segW = max(3.5, w * (eRatio - sRatio))
                                Capsule()
                                    .fill(seg.kind.trackColor.opacity(0.92))
                                    .frame(width: segW, height: trackH)
                                    .shadow(color: seg.kind.trackColor.opacity(0.55), radius: 3)
                                    .offset(x: segX)
                            }
                        }

                        // Scrubbing Thumb
                        Circle()
                            .fill(Color.white)
                            .frame(width: knobSize, height: knobSize)
                            .shadow(color: PfColors.accent.opacity(0.75), radius: isScrubbing ? 7 : 4)
                            .offset(x: max(0, min(w - knobSize, w * playRatio - knobSize * 0.5)))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let frac = Double(min(1.0, max(0.0, value.location.x / w)))
                                scrubTargetSec = frac * dur
                                if !isScrubbing {
                                    isScrubbing = true
                                    onScrubbingChanged(true)
                                }
                            }
                            .onEnded { value in
                                let frac = Double(min(1.0, max(0.0, value.location.x / w)))
                                let finalSec = frac * dur
                                scrubTargetSec = finalSec
                                isScrubbing = false
                                onScrubbingChanged(false)
                                onCommitSeek(finalSec)
                            }
                    )
                }
                .frame(height: 28)

                Button {
                    onToggleRemainingTime()
                } label: {
                    let rightText = showRemainingTime
                        ? "-\(formatSecondsClock(max(0.0, dur - curTime)))"
                        : formatSecondsClock(dur)
                    Text(rightText)
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(PfColors.textSecondary)
                        .frame(minWidth: 46, alignment: .trailing)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct LiquidGlassSheetBackgroundModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.4, *) {
            content.presentationBackground(.ultraThinMaterial)
        } else {
            content.background(LiquidGlassBackdrop { Color.clear })
        }
    }
}

private struct PlayerSettingsAmbientPreset: Identifiable {
    let id: String
    let label: String
}

private struct PlayerSettingsSleepPreset: Identifiable {
    let id: String
    let mins: Int
    let endOfEp: Bool
}

private struct PlayerMoreSettingsSheet: View {
    let launch: PlayerLaunch
    @ObservedObject var clock: PlayerPlaybackClock
    let gpuOnline: Bool
    let rx9070AutoEnabled: Bool
    let rx9070Fps60: Bool
    let aiUpscaleMode: String
    let isHighResStream: Bool
    let onlineGpuUpgrading: Bool
    let playbackSpeed: Float
    let ambientLightMode: String
    let aspectFrameMode: String
    let autoSkipEnabled: Bool
    let sleepEndOfEpisode: Bool
    let sleepSelectedPresetMinutes: Int
    let resolvedShikiId: String
    let isPartyActive: Bool

    let onToggle4kGpu: () -> Void
    let onToggle60Fps: () -> Void
    let onToggleAnime4k: () -> Void
    let onSelectSpeed: (Float) -> Void
    let onSelectAmbient: (String) -> Void
    let onSelectAspectMode: (String) -> Void
    let onToggleAutoSkip: () -> Void
    let onToggleNightMode: () -> Void
    let onSelectSleepTimer: (_ minutes: Int, _ endOfEp: Bool) -> Void
    let onMarkShiki: (Int) -> Void
    let onSendHandoff: () -> Void
    let onWatchParty: () -> Void
    let onDismiss: () -> Void

    private let speedPresets: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
    private let ambientPresets: [PlayerSettingsAmbientPreset] = [
        PlayerSettingsAmbientPreset(id: "off", label: "Выкл"),
        PlayerSettingsAmbientPreset(id: "soft", label: "Мягкий"),
        PlayerSettingsAmbientPreset(id: "vivid", label: "Яркий"),
    ]
    private let sleepPresets: [PlayerSettingsSleepPreset] = [
        PlayerSettingsSleepPreset(id: "Выкл", mins: 0, endOfEp: false),
        PlayerSettingsSleepPreset(id: "15м", mins: 15, endOfEp: false),
        PlayerSettingsSleepPreset(id: "30м", mins: 30, endOfEp: false),
        PlayerSettingsSleepPreset(id: "45м", mins: 45, endOfEp: false),
        PlayerSettingsSleepPreset(id: "60м", mins: 60, endOfEp: false),
        PlayerSettingsSleepPreset(id: "Конец серии", mins: 0, endOfEp: true),
    ]

    private var currentGlobalPosSec: Double {
        launch.seekOffsetSec + clock.localPosSec
    }

    private var shareMomentUrl: URL? {
        let encodedUid = launch.item.stableUid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? launch.item.stableUid
        let tSec = max(0, Int(currentGlobalPosSec))
        return URL(string: "https://kino.gamepander.ru/watch/\(encodedUid)?t=\(tSec)")
    }

    private var sleepStatusLabel: String? {
        if sleepEndOfEpisode { return "До конца серии" }
        if clock.sleepRemainingSec > 0 {
            return formatSecondsClock(Double(clock.sleepRemainingSec))
        }
        return nil
    }

    private func formatSpeedLabel(_ sp: Float) -> String {
        if abs(sp - 1.0) < 0.01 { return "1x" }
        if abs(sp - 2.0) < 0.01 { return "2x" }
        if abs(sp - 0.5) < 0.01 { return "0.5x" }
        if abs(sp - 1.5) < 0.01 { return "1.5x" }
        return String(format: "%.2gx", sp)
    }

    private func isSleepChipSelected(_ preset: PlayerSettingsSleepPreset) -> Bool {
        if preset.endOfEp { return sleepEndOfEpisode }
        if preset.mins == 0 { return !sleepEndOfEpisode && clock.sleepRemainingSec <= 0 }
        return !sleepEndOfEpisode && clock.sleepRemainingSec > 0 && sleepSelectedPresetMinutes == preset.mins
    }

    @ViewBuilder
    private func chipButton(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(
                    Capsule().fill(active ? PfColors.accent.opacity(0.88) : Color.white.opacity(0.11))
                )
                .overlay(
                    Capsule().stroke(active ? Color.white.opacity(0.45) : PfColors.glassBorder, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var playbackSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Воспроизведение и экран")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(PfColors.textSecondary)
                .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("Скорость", systemImage: "speedometer")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text(formatSpeedLabel(playbackSpeed))
                            .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(PfColors.accent)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(speedPresets, id: \.self) { sp in
                                chipButton(title: formatSpeedLabel(sp), active: abs(playbackSpeed - sp) < 0.03) {
                                    onSelectSpeed(sp)
                                }
                            }
                        }
                    }
                }

                Divider().overlay(Color.white.opacity(0.10))

                VStack(alignment: .leading, spacing: 8) {
                    Label("Ambient Light", systemImage: "sparkles")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(.white)
                    HStack(spacing: 8) {
                        ForEach(ambientPresets) { preset in
                            chipButton(title: preset.label, active: ambientLightMode == preset.id) {
                                onSelectAmbient(preset.id)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }

                Divider().overlay(Color.white.opacity(0.10))

                VStack(alignment: .leading, spacing: 8) {
                    Label("Формат кадра", systemImage: "aspectratio")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(.white)
                    HStack(spacing: 8) {
                        chipButton(title: "Оригинал", active: aspectFrameMode == "original") {
                            onSelectAspectMode("original")
                        }
                        chipButton(title: "Без полос", active: aspectFrameMode == "fill") {
                            onSelectAspectMode("fill")
                        }
                        chipButton(title: "IMAX", active: aspectFrameMode == "imax") {
                            onSelectAspectMode("imax")
                        }
                        Spacer(minLength: 0)
                    }
                }

                if launch.mode != "offline" && launch.mode != "embed" {
                    Divider().overlay(Color.white.opacity(0.10))
                    Toggle(isOn: Binding(
                        get: { autoSkipEnabled },
                        set: { _ in onToggleAutoSkip() }
                    )) {
                        Label("Автопропуск заставок", systemImage: "forward.frame")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .tint(PfColors.accent)
                }

                if launch.mode == "torrent" {
                    Divider().overlay(Color.white.opacity(0.10))
                    Toggle(isOn: Binding(
                        get: { launch.nightMode },
                        set: { _ in onToggleNightMode() }
                    )) {
                        Label("Ночной режим звука", systemImage: "moon.stars.fill")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .tint(PfColors.accent)
                }

                Divider().overlay(Color.white.opacity(0.10))

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("Таймер сна", systemImage: "moon.zzz.fill")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        if let st = sleepStatusLabel {
                            Text(st)
                                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(PfColors.accent)
                        }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(sleepPresets) { preset in
                                chipButton(title: preset.id, active: isSleepChipSelected(preset)) {
                                    onSelectSleepTimer(preset.mins, preset.endOfEp)
                                }
                            }
                        }
                    }
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
        }
    }

    @ViewBuilder
    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Действия")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(PfColors.textSecondary)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                if launch.item.type == "anime", !resolvedShikiId.isEmpty, let epNum = launch.episodeNum, epNum > 0 {
                    Button {
                        onMarkShiki(epNum)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(PfColors.accent)
                                .frame(width: 24)
                            Text("Отметить \(epNum) эп. на Shikimori")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(PfColors.textSecondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(Color.white.opacity(0.10)).padding(.leading, 50)
                }

                if let sUrl = shareMomentUrl, launch.tvChannel == nil {
                    ShareLink(item: sUrl) {
                        HStack(spacing: 12) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(PfColors.accent)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Поделиться моментом")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(formatSecondsClock(currentGlobalPosSec))
                                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(PfColors.textSecondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(Color.white.opacity(0.10)).padding(.leading, 50)
                }

                Button {
                    onSendHandoff()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "tv")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(PfColors.accent)
                            .frame(width: 24)
                        Text("Продолжить на ТВ / Браузере")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().overlay(Color.white.opacity(0.10)).padding(.leading, 50)

                Button {
                    onWatchParty()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(isPartyActive ? Color.green : PfColors.accent)
                            .frame(width: 24)
                        Text(isPartyActive ? "Watch Party (активно)" : "Создать Watch Party")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
        }
    }

    private var is4kGpuActive: Bool {
        if launch.mode == "hls" || launch.mode == "aniliberty" {
            return launch.isOnlineGpu || onlineGpuUpgrading
        }
        if launch.mode == "torrent" {
            return launch.transcodeQuality.lowercased() == "4k"
        }
        return rx9070AutoEnabled
    }

    @ViewBuilder
    private func pvTogglePill(
        title: String,
        subtitle: String,
        icon: String,
        active: Bool,
        tint: Color,
        dimmed: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: icon)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(active ? tint : .white.opacity(dimmed ? 0.45 : 0.78))
                    Spacer(minLength: 2)
                    Circle()
                        .fill(active ? tint : Color.white.opacity(0.20))
                        .frame(width: 7, height: 7)
                }
                Text(title)
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(.white.opacity(dimmed ? 0.55 : 1.0))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(active ? tint.opacity(0.95) : PfColors.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(active ? tint.opacity(0.20) : Color.white.opacity(0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(active ? tint.opacity(0.75) : Color.white.opacity(0.14), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var panderVisionCard: some View {
        let emerald = Color(hexString: "#34D399")
        let cyan = Color(hexString: "#22D3EE")
        let statusLabel: String = {
            if onlineGpuUpgrading || launch.isOnlineGpuWarming { return "Подготовка…" }
            if is4kGpuActive { return "Активно" }
            return gpuOnline ? "Готов" : "Офлайн"
        }()
        let statusColor: Color = is4kGpuActive ? emerald : (gpuOnline ? cyan : PfColors.textSecondary)

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [emerald.opacity(0.28), cyan.opacity(0.24)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 36, height: 36)
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(emerald.opacity(0.55), lineWidth: 1)
                        )
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(emerald)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("PanderVision 4K")
                        .font(.system(size: 15.5, weight: .heavy))
                        .foregroundStyle(.white)
                    Text(is4kGpuActive ? "Аппаратный 4K апскейл активен" : "Мгновенное улучшение потока в 4K")
                        .font(.system(size: 11.5))
                        .foregroundStyle(PfColors.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                HStack(spacing: 4) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 6, height: 6)
                    Text(statusLabel)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(statusColor)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(statusColor.opacity(0.16), in: Capsule())
                .overlay(Capsule().stroke(statusColor.opacity(0.45), lineWidth: 0.9))
            }

            HStack(spacing: 8) {
                pvTogglePill(
                    title: "4K AI",
                    subtitle: is4kGpuActive ? "Вкл" : "Выкл",
                    icon: "sparkles.tv.fill",
                    active: is4kGpuActive,
                    tint: emerald,
                    action: onToggle4kGpu
                )
                pvTogglePill(
                    title: "60 FPS",
                    subtitle: rx9070Fps60 ? "Плавный" : "Оригинал",
                    icon: "waveform.path.ecg",
                    active: rx9070Fps60,
                    tint: cyan,
                    action: onToggle60Fps
                )
                pvTogglePill(
                    title: "Anime4K",
                    subtitle: isHighResStream ? "В 4K GPU" : (aiUpscaleMode == "anime4k" ? "Metal AI" : "Выкл"),
                    icon: "wand.and.stars",
                    active: !isHighResStream && aiUpscaleMode == "anime4k",
                    tint: Color(hexString: "#A855F7"),
                    dimmed: isHighResStream,
                    action: onToggleAnime4k
                )
            }
        }
        .padding(14)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [emerald.opacity(0.13), cyan.opacity(0.09), Color.white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [emerald.opacity(0.72), cyan.opacity(0.62)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.2
                )
        )
        .shadow(color: emerald.opacity(0.18), radius: 14, x: 0, y: 4)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    panderVisionCard
                    playbackSection
                    actionsSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .navigationTitle("Воспроизведение и экран")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { onDismiss() }
                        .fontWeight(.bold)
                }
            }
        }
    }
}

private struct PlayerVoiceoverSheet: View {
    let launch: PlayerLaunch
    let animeVoices: [AniLibertySource]
    let audioBoostEnabled: Bool
    let onSelectLocalAudio: (Int) -> Void
    let onSelectOnlineAudio: (Int) -> Void
    let onSelectTorrentAudio: (Int) -> Void
    let onSelectEmbedStudio: (String) -> Void
    let onSelectAnimeVoice: (AniLibertySource) -> Void
    let onToggleAudioBoost: () -> Void
    let onDismiss: () -> Void

    @State private var searchQuery: String = ""

    private var studiosList: [EmbedStudioInfo] {
        launch.mode == "hls" ? (launch.embedPackSnapshot?.studios ?? []) : []
    }

    private var totalOptionsCount: Int {
        if launch.mode == "local" {
            return launch.localAudioStreams.count
        }
        if launch.mode == "hls" {
            return launch.audioTracks.count + studiosList.count
        }
        if launch.mode == "aniliberty" {
            return max(launch.audioTracks.count, animeVoices.count)
        }
        return launch.audioTracks.count
    }

    private var trimmedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    var body: some View {
        let q = trimmedQuery
        let showSearch = totalOptionsCount > 5

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if showSearch {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(PfColors.textSecondary)
                            TextField("Поиск озвучки…", text: $searchQuery)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .foregroundStyle(.white)
                            if !searchQuery.isEmpty {
                                Button { searchQuery = "" } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(PfColors.textSecondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(PfColors.glassBorder, lineWidth: 1)
                        )
                    }

                    // Local Server Audio Streams
                    if launch.mode == "local" && !launch.localAudioStreams.isEmpty {
                        let filtered = launch.localAudioStreams.filter { st in
                            q.isEmpty || st.displayLabel.lowercased().contains(q)
                        }
                        voiceSection(title: "Аудиодорожки (\(filtered.count))") {
                            if filtered.isEmpty {
                                emptySearchHint
                            } else {
                                ForEach(filtered) { st in
                                    let active = st.Index == launch.localAudioStreamIndex
                                    voiceRow(title: st.displayLabel, icon: "waveform", active: active) {
                                        onSelectLocalAudio(st.Index ?? 0)
                                    }
                                }
                            }
                        }
                    }

                    // Online HLS Internal Tracks + Embed Studios
                    if launch.mode == "hls" {
                        if !launch.audioTracks.isEmpty {
                            let filteredTracks = launch.audioTracks.filter { tr in
                                let lbl = (tr.title?.isEmpty == false) ? tr.title! : tr.displayLabel
                                return q.isEmpty || lbl.lowercased().contains(q)
                            }
                            if !filteredTracks.isEmpty || q.isEmpty {
                                voiceSection(title: "Дорожки внутри плеера (\(filteredTracks.count))") {
                                    ForEach(filteredTracks) { tr in
                                        let lbl = (tr.title?.isEmpty == false) ? tr.title! : tr.displayLabel
                                        voiceRow(title: lbl, icon: "speaker.wave.2.fill", active: tr.resolvedIndex == launch.audioIndex) {
                                            onSelectOnlineAudio(tr.resolvedIndex)
                                        }
                                    }
                                }
                            }
                        }

                        if !studiosList.isEmpty {
                            let filteredStudios = studiosList.filter { st in
                                let stName = (st.team?.isEmpty == false ? st.team! : (st.player ?? "Озвучка"))
                                return q.isEmpty || stName.lowercased().contains(q)
                            }
                            voiceSection(title: "Озвучки и источники (\(filteredStudios.count))") {
                                if filteredStudios.isEmpty {
                                    emptySearchHint
                                } else {
                                    ForEach(Array(filteredStudios.enumerated()), id: \.offset) { _, st in
                                        let stName = (st.team?.isEmpty == false ? st.team! : (st.player ?? "Озвучка"))
                                        let active = launch.embedStudio.caseInsensitiveCompare(stName) == .orderedSame
                                        voiceRow(title: stName, icon: "film", active: active) {
                                            onSelectEmbedStudio(stName)
                                        }
                                    }
                                }
                            }
                        }
                    } else if launch.mode == "aniliberty" && animeVoices.count > 1 {
                        let filteredVoices = animeVoices.filter { src in
                            let nm = (src.name?.isEmpty == false ? src.name! : "Озвучка")
                            return q.isEmpty || nm.lowercased().contains(q)
                        }
                        voiceSection(title: "Озвучки (\(filteredVoices.count))") {
                            if filteredVoices.isEmpty {
                                emptySearchHint
                            } else {
                                ForEach(Array(filteredVoices.enumerated()), id: \.offset) { _, src in
                                    let nm = (src.name?.isEmpty == false ? src.name! : "Озвучка")
                                    let active = ((src.alias == launch.aniliberty?.alias && !(src.alias ?? "").isEmpty) || src.name == launch.aniliberty?.name)
                                    voiceRow(title: "\(nm) (\(src.episodes.count) сер.)", icon: "bolt.fill", active: active) {
                                        onSelectAnimeVoice(src)
                                    }
                                }
                            }
                        }
                    } else if launch.mode != "local" && launch.audioTracks.count > 1 {
                        let filtered = launch.audioTracks.filter { tr in
                            q.isEmpty || tr.displayLabel.lowercased().contains(q)
                        }
                        voiceSection(title: "Аудиодорожки (\(filtered.count))") {
                            if filtered.isEmpty {
                                emptySearchHint
                            } else {
                                ForEach(filtered) { tr in
                                    voiceRow(title: tr.displayLabel, icon: "waveform", active: tr.resolvedIndex == launch.audioIndex) {
                                        onSelectTorrentAudio(tr.resolvedIndex)
                                    }
                                }
                            }
                        }
                    }

                    // Audio Processing Section
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Обработка звука")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(PfColors.textSecondary)
                            .padding(.horizontal, 4)

                        Toggle(isOn: Binding(
                            get: { audioBoostEnabled },
                            set: { _ in onToggleAudioBoost() }
                        )) {
                            Label("Усиление диалогов", systemImage: "speaker.wave.3.fill")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .tint(PfColors.accent)
                        .padding(14)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .navigationTitle("Озвучка и звук")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { onDismiss() }
                        .fontWeight(.bold)
                }
            }
        }
    }

    private var emptySearchHint: some View {
        Text("Ничего не найдено по запросу «\(searchQuery)»")
            .font(.system(size: 13))
            .foregroundStyle(PfColors.textSecondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
    }

    @ViewBuilder
    private func voiceSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(PfColors.textSecondary)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                content()
            }
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PfColors.glassBorder, lineWidth: 1))
        }
    }

    @ViewBuilder
    private func voiceRow(title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(active ? PfColors.accent : PfColors.textSecondary)
                    .frame(width: 22)
                Text(title)
                    .font(.system(size: 14.5, weight: active ? .bold : .medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer()
                if active {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(PfColors.accent)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(active ? PfColors.accent.opacity(0.14) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
