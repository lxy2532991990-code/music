import AVFAudio
import Combine
import SwiftUI
import UIKit

struct InstrumentRootView: View {
    @ObservedObject var viewModel: InstrumentViewModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        InstrumentSurfaceRepresentable(
            state: viewModel.surfaceState,
            onEvent: { event in
                viewModel.handle(event)
            }
        )
        .background(Color(red: 0.043, green: 0.067, blue: 0.094))
        .task {
            await viewModel.start()
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active {
                viewModel.stopAllForLifecycle()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .touchInstrumentShouldStopAll)) { _ in
            viewModel.stopAllForLifecycle()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
            viewModel.handleAudioInterruption(notification)
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { _ in
            viewModel.stopAllForLifecycle()
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            viewModel.stopAllForLifecycle()
        }
    }
}
