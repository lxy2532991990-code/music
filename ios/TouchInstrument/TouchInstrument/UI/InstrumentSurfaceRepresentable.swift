import SwiftUI

struct InstrumentSurfaceRepresentable: UIViewRepresentable {
    let state: InstrumentSurfaceState
    let onEvent: (InstrumentSurfaceEvent) -> Void

    func makeUIView(context: Context) -> InstrumentSurfaceView {
        let view = InstrumentSurfaceView()
        view.configure(state: state, onEvent: onEvent)
        return view
    }

    func updateUIView(_ uiView: InstrumentSurfaceView, context: Context) {
        uiView.configure(state: state, onEvent: onEvent)
    }
}
