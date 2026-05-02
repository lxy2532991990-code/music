import SwiftUI
import UIKit

@main
struct TouchInstrumentApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var viewModel = InstrumentViewModel(
        audioEngine: SamplerAudioEngine()
    )

    var body: some Scene {
        WindowGroup {
            InstrumentRootView(viewModel: viewModel)
                .ignoresSafeArea()
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        }
    }
}
