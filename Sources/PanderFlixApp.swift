import AVFoundation
import CoreSpotlight
import SwiftUI

@main
struct PanderFlixApp: App {
    @StateObject private var vm = MainViewModel()

    init() {
        TelemetryService.shared.installCrashHandler()
        PanderNotificationService.shared.configure()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])
        try? session.setActive(true)
    }

    var body: some Scene {
        WindowGroup {
            RootContentView()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    vm.handleIncomingUrl(url)
                }
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    vm.handleSpotlightActivity(activity)
                }
        }
    }
}
