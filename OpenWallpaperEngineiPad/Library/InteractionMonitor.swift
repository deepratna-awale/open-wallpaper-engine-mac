import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Calls `onTouch` for every touch anywhere in the window, without taking part in any gesture,
/// so web wallpapers stay interactive and scrolling is untouched.
struct InteractionMonitor: UIViewRepresentable {
    let onTouch: () -> Void

    func makeUIView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.isUserInteractionEnabled = false
        view.onTouch = onTouch
        return view
    }

    func updateUIView(_ view: MonitorView, context: Context) {
        view.onTouch = onTouch
    }

    final class MonitorView: UIView, UIGestureRecognizerDelegate {
        var onTouch: (() -> Void)?
        private let recognizer = TouchRecognizer()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            guard let window else { return }
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
            recognizer.onTouch = { [weak self] in self?.onTouch?() }
            window.addGestureRecognizer(recognizer)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }

    final class TouchRecognizer: UIGestureRecognizer {
        var onTouch: (() -> Void)?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            onTouch?()
            state = .failed
        }
    }
}
