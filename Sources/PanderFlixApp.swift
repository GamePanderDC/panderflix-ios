import AVFoundation
import SwiftUI

@main
struct PanderFlixApp: App {
    @StateObject private var vm = MainViewModel()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [.allowAirPlay])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    var body: some Scene {
        WindowGroup {
            RootContentView()
                .environmentObject(vm)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    vm.handleIncomingUrl(url)
                }
        }
    }
}
