import SwiftUI
import UIKit

/// Tastiera nascondibile con uno swipe verso il basso in tutta l'app.
///
/// Un riconoscitore di trascinamento sulla finestra (non solo sugli elenchi) chiude la tastiera quando trascini
/// il dito verso il basso, ovunque: ricerca, fogli, campi di testo, anche sopra zone senza scorrimento.
/// Non blocca né ritarda gli altri gesti (mappa, elenchi, pulsanti) e agisce solo se la tastiera è aperta.
struct KeyboardSwipeDismiss: UIViewRepresentable {
    func makeUIView(context: Context) -> InstallerView { InstallerView() }
    func updateUIView(_ uiView: InstallerView, context: Context) {}

    final class InstallerView: UIView, UIGestureRecognizerDelegate {
        private weak var installedWindow: UIWindow?
        private var keyboardVisible = false
        private var pan: UIPanGestureRecognizer?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(keyboardShown),
                               name: UIResponder.keyboardWillShowNotification, object: nil)
            center.addObserver(self, selector: #selector(keyboardHidden),
                               name: UIResponder.keyboardWillHideNotification, object: nil)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) non supportato") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window = window, window !== installedWindow else { return }
            if let old = pan { installedWindow?.removeGestureRecognizer(old) }
            let p = UIPanGestureRecognizer(target: self, action: #selector(handle(_:)))
            p.cancelsTouchesInView = false
            p.delaysTouchesBegan = false
            p.delaysTouchesEnded = false
            p.delegate = self
            window.addGestureRecognizer(p)
            pan = p
            installedWindow = window
        }

        @objc private func keyboardShown() { keyboardVisible = true }
        @objc private func keyboardHidden() { keyboardVisible = false }

        @objc private func handle(_ g: UIPanGestureRecognizer) {
            guard keyboardVisible, g.state == .changed || g.state == .ended, let view = g.view else { return }
            let t = g.translation(in: view)
            let v = g.velocity(in: view)
            // swipe verso il basso: abbastanza lungo, oppure breve ma veloce, e più verticale che orizzontale
            let downward = t.y > 0 && abs(t.x) < t.y
            if downward && (t.y > 60 || (t.y > 20 && v.y > 600)) {
                view.endEditing(true)
                keyboardVisible = false
            }
        }

        // convive con tutti gli altri gesti (scorrimento, mappa, pulsanti) senza bloccarli
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool { keyboardVisible }
    }
}
