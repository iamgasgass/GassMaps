import SwiftUI
import UIKit

/// Ciò che serve allo schermo di CarPlay per avere una mappa propria dentro l'interfaccia del telefono:
/// il controller della mappa dell'auto (che riceve le stesse azioni di quello del telefono)
/// e la sua sorgente di posizione filtrata.
final class CarScreenContext: ObservableObject {
    /// altezza della barra dei pulsanti di CarPlay (sempre visibile) in cima allo schermo dell'auto:
    /// l'interfaccia di GassMaps parte sotto, così non si sovrappone ai pulsanti
    static let barHeight: CGFloat = 62

    /// true quando il pannello della schermata visibile è mostrato da CarPlay (CPMapPanel, iOS 27+):
    /// Liquid Glass di sistema e toccabile; allora l'app non disegna il suo pannello (che in auto non riceve tocchi)
    @Published var nativePanel = false

    let map: MapController
    let feed: MapLocationFeed

    init(state: AppState) {
        map = MapController()
        map.state = state
        feed = state.location.makeMapFeed()
    }
}

private struct CarScreenKey: EnvironmentKey {
    static let defaultValue: CarScreenContext? = nil
}

private struct CarNativePanelKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// non nil quando la vista è disegnata sullo schermo di CarPlay
    var carScreen: CarScreenContext? {
        get { self[CarScreenKey.self] }
        set { self[CarScreenKey.self] = newValue }
    }

    /// true sullo schermo di CarPlay quando il pannello è quello Liquid Glass di CarPlay (toccabile)
    var carNativePanel: Bool {
        get { self[CarNativePanelKey.self] }
        set { self[CarNativePanelKey.self] = newValue }
    }
}

/// Lo schermo di CarPlay mostra la schermata principale di GassMaps in orizzontale, sincronizzata col telefono:
/// mappa del tema, banner di guida, tachimetro, bussola, scheda del luogo, indicazioni, pannello di guida.
/// CarPlay non passa i tocchi alle viste dell'app, quindi i pulsanti sono quelli Liquid Glass di CarPlay, sempre
/// visibili e toccabili: barra in alto, pulsanti sulla mappa, pannelli (iOS 27+) ed elenchi (CarPlayManager);
/// l'app non disegna i suoi pulsanti in auto, così ogni pulsante visibile risponde al tocco.
struct CarLandscapeScreen: View {
    @ObservedObject var state: AppState
    @ObservedObject var context: CarScreenContext

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            MainMapScreen()
        }
        .environmentObject(state)
        .environmentObject(state.location)
        .environment(\.carScreen, context)
        .environment(\.carNativePanel, context.nativePanel)
        .environment(\.isLandscapeLayout, true)
        .preferredColorScheme(.dark)
    }
}

/// Contenitore UIKit per la CPWindow
enum CarLandscapeHost {
    @MainActor
    static func make(state: AppState, context: CarScreenContext) -> UIViewController {
        let host = UIHostingController(rootView: CarLandscapeScreen(state: state, context: context))
        host.overrideUserInterfaceStyle = .dark
        host.view.backgroundColor = .black
        return host
    }
}
