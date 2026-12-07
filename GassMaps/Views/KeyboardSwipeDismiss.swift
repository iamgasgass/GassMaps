import SwiftUI
import UIKit

/// Tastiera nascondibile in tutta l'app:
/// - con uno **swipe verso il basso** ovunque sullo schermo (anche dove non c'è nulla da scorrere);
/// - con un **tocco fuori dal campo di testo** (il tocco arriva comunque a pulsanti e righe toccati).
///
/// Due riconoscitori sulla finestra dell'app, che non bloccano né ritardano gli altri gesti (mappa, elenchi,
/// pulsanti). Non si basano sulle notifiche della tastiera: controllano direttamente se c'è un campo di testo
/// attivo nella finestra, così funzionano sempre.
struct KeyboardSwipeDismiss: UIViewRepresentable {
    func makeUIView(context: Context) -> InstallerView { InstallerView() }
    func updateUIView(_ uiView: InstallerView, context: Context) {}

    final class InstallerView: UIView, UIGestureRecognizerDelegate {
        private weak var installedWindow: UIWindow?
        private var pan: UIPanGestureRecognizer?
        private var tap: UITapGestureRecognizer?
        /// il tocco in corso è sul campo di testo stesso (lì non si chiude la tastiera)
        private var tapOnTextInput = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) non supportato") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window = window, window !== installedWindow else { return }
            if let p = pan { installedWindow?.removeGestureRecognizer(p) }
            if let t = tap { installedWindow?.removeGestureRecognizer(t) }

            let p = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            let t = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
            for g in [p, t] as [UIGestureRecognizer] {
                g.cancelsTouchesInView = false
                g.delaysTouchesBegan = false
                g.delaysTouchesEnded = false
                g.delegate = self
                window.addGestureRecognizer(g)
            }
            pan = p
            tap = t
            installedWindow = window
        }

        /// c'è un campo di testo attivo (tastiera aperta)?
        private func activeTextInput(in view: UIView?) -> UIView? {
            guard let view = view else { return nil }
            if view.isFirstResponder, view is UITextInput { return view }
            for sub in view.subviews {
                if let found = activeTextInput(in: sub) { return found }
            }
            return nil
        }

        private func dismissKeyboard() {
            guard let window = installedWindow, activeTextInput(in: window) != nil else { return }
            window.endEditing(true)
        }

        @objc private func handlePan(_ g: UIPanGestureRecognizer) {
            guard g.state == .changed || g.state == .ended, let view = g.view else { return }
            let t = g.translation(in: view)
            let v = g.velocity(in: view)
            // swipe verso il basso: abbastanza lungo, oppure breve ma veloce, e più verticale che orizzontale
            let downward = t.y > 0 && abs(t.x) < t.y
            if downward && (t.y > 50 || (t.y > 16 && v.y > 500)) {
                dismissKeyboard()
            }
        }

        @objc private func handleTap(_ g: UITapGestureRecognizer) {
            guard g.state == .ended, !tapOnTextInput else { return }
            dismissKeyboard()
        }

        // MARK: UIGestureRecognizerDelegate

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            if gestureRecognizer === tap {
                // tocco dentro un campo di testo: la tastiera resta aperta
                var v = touch.view
                tapOnTextInput = false
                while let current = v {
                    if current is UITextField || current is UITextView { tapOnTextInput = true; break }
                    v = current.superview
                }
            }
            return true
        }

        // convive con tutti gli altri gesti (scorrimento, mappa, pulsanti) senza bloccarli
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    }
}

extension View {
    /// Nella schermata: swipe verso il basso o tocco fuori dal campo di testo → la tastiera si chiude
    /// (i tocchi arrivano comunque a pulsanti e righe)
    func dismissesKeyboard(_ focused: FocusState<Bool>.Binding) -> some View {
        self
            .simultaneousGesture(TapGesture().onEnded { focused.wrappedValue = false })
            .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { v in
                if v.translation.height > 40 && abs(v.translation.width) < v.translation.height {
                    focused.wrappedValue = false
                }
            })
    }
}
