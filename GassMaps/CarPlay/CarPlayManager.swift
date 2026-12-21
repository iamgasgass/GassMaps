import UIKit
import SwiftUI
import CarPlay
import MapKit
import MapLibre
import Combine
import StoreKit

/// CarPlay di GassMaps = la schermata principale dell'app in orizzontale, sincronizzata col telefono (CarLandscapeScreen).
/// Apple non consegna i tocchi alle viste disegnate dall'app sullo schermo dell'auto
/// ("CarPlay doesn't deliver tap or drag events to the view controller you associate with a CPWindow object"):
/// i pulsanti toccabili sono quelli che disegna CarPlay, in Liquid Glass, come nelle app musicali.
/// Per questo in auto ogni pulsante dell'app è un pulsante Liquid Glass di CarPlay, con lo stesso nome,
/// la stessa icona e la stessa funzione, sempre visibile e toccabile:
/// - in alto, i pulsanti principali della schermata visibile (come la barra e i pulsanti del telefono);
/// - a destra, sulla mappa, i pulsanti rotondi dell'app (in basso o nella colonna di guida) e Sposta;
/// - iOS 27+: il pannello della schermata (scheda del luogo, indicazioni, guida, risultati, posizioni salvate,
///   la tua posizione, misura) è un pannello Liquid Glass di CarPlay con righe e pulsanti toccabili (CarPlayPanels.swift);
/// - "•••" apre tutti gli altri pulsanti, menu, fogli e pagine di quella schermata (CarPlayCommands.swift).
/// L'app non disegna in auto i pulsanti che non potrebbero ricevere tocchi: ogni pulsante visibile risponde.
@MainActor
final class CarPlayManager: NSObject {
    static let shared = CarPlayManager()

    let state = AppState.shared
    var interface: CPInterfaceController?
    private(set) var mapTemplate: CPMapTemplate?
    private(set) var carScreen: CarScreenContext?
    private var cancellables = Set<AnyCancellable>()
    private var panning = false
    /// elenchi di comandi aperti (si aggiornano quando cambia lo stato dell'app)
    private var lists: [CarCommandList] = []
    private var listRefreshScheduled = false
    /// destinazione scelta dalla Dashboard prima che lo schermo principale fosse collegato
    private var pendingPlace: Place?
    // gesti sullo schermo touch dell'auto
    private var dragStart: CGPoint?
    private var zoomStart: Double?

    // mappe secondarie (Dashboard, quadro strumenti)
    private var dashboardVC: CarPlayMapViewController?
    private var dashboardController: CPDashboardController?
    private var clusterVC: CarPlayMapViewController?
    private var clusterController: CPInstrumentClusterController?
    private var secondaryRouteID: UUID?
    private var secondaryCumulative: [Double] = []

    // ricerca (stesso motore della schermata Cerca del telefono)
    let search = SearchService()
    var searchHandler: (([CPListItem]) -> Void)?
    let voice = VoiceSearch()
    var voiceTemplate: CPVoiceControlTemplate?
    /// campo di testo per le note (CarPlay non ha altri campi di testo oltre alla tastiera della ricerca)
    var textInput: CarTextInput?
    /// in attesa dei percorsi alternativi chiesti dall'auto
    var wantsAlternativesList = false
    /// ricerca avviata dall'auto: quando arrivano i risultati si apre il loro elenco di CarPlay
    /// (il pannello Risultati dell'app in auto non si può scorrere né toccare)
    var pendingCarResults = false
    /// suggerimento in apertura (evita di aprirlo due volte: tocco sulla riga + delegato della ricerca)
    var openingCompletion: MKLocalSearchCompletion?
    var alongRouteSink: AnyCancellable?
    // pannello Liquid Glass di CarPlay (iOS 27+, CarPlayPanels.swift); AnyObject perché CPMapPanel esiste solo da iOS 27
    var mapPanelBox: AnyObject?
    var mapPanelDelegateBox: AnyObject?
    var mapPanelKey: String?
    var panelRefreshScheduled = false
    var lastPanelEstimatesUpdate = Date.distantPast
    /// CarPlay ha rifiutato un pannello: da qui in poi si usano il pannello dell'app e "•••"
    var mapPanelsFailed = false

    private override init() {
        super.init()
    }

    private var anyScreenConnected: Bool { interface != nil || dashboardVC != nil || clusterVC != nil }

    // MARK: - Schermo principale

    func connect(_ interfaceController: CPInterfaceController, window: CPWindow) {
        interface = interfaceController
        state.location.setCarPlay(true)

        // mappa dell'auto: riceve le stesse azioni della mappa del telefono
        let ctx = CarScreenContext(state: state)
        carScreen = ctx
        state.map.mirror = ctx.map
        ctx.map.onAttach = { [weak self] in self?.replayState() }
        window.rootViewController = CarLandscapeHost.make(state: state, context: ctx)

        interfaceController.prefersDarkUserInterfaceStyle = true
        let t = CPMapTemplate()
        t.mapDelegate = self
        // pulsanti Liquid Glass di CarPlay (= pulsanti dell'app) sempre visibili e toccabili, come nelle app musicali
        t.automaticallyHidesNavigationBar = false
        t.hidesButtonsWithNavigationBar = false
        mapTemplate = t
        refreshButtons()
        interfaceController.setRootTemplate(t, animated: false, completion: nil)

        observe()
        // app avviata dall'auto senza passare dal telefono: si chiude l'intestazione d'avvio come farebbe lo splash
        if state.showHeader {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
                withAnimation(.easeInOut(duration: 0.45)) { self?.state.showHeader = false }
            }
        }
        checkLocationPermission()
        if let p = pendingPlace {
            pendingPlace = nil
            state.go(to: p)
        }
    }

    func disconnect() {
        if state.map.mirror === carScreen?.map { state.map.mirror = nil }
        carScreen = nil
        searchHandler = nil
        voice.stop(deliver: false)
        voiceTemplate = nil
        textInput = nil
        alongRouteSink = nil
        wantsAlternativesList = false
        lists = []
        dragStart = nil
        zoomStart = nil
        mapPanelBox = nil
        mapPanelDelegateBox = nil
        mapPanelKey = nil
        mapPanelsFailed = false
        mapTemplate = nil
        interface = nil
        afterScreenChange()
    }

    /// La mappa dell'auto appena collegata mostra subito quello che mostra il telefono
    private func replayState() {
        guard let car = carScreen?.map else { return }
        let phone = state.map
        if !state.searchResults.isEmpty && state.panel == .results { car.showResults(state.searchResults) }
        if let p = state.pinnedPlace, state.panel != .none { car.showPin(p) }
        if phone.routeCoordinates.count > 1 {
            car.showRoute(phone.routeCoordinates, alternatives: phone.alternativeCoordinates,
                          overview: state.panel == .directions)
        }
        if state.panel == .navigating {
            car.startNavigation()
        } else if state.panel == .pinned || state.panel == .results || state.panel == .saved || state.panel == .myLocation {
            car.setBottomInset(330)
        }
        if state.measuring { car.drawMeasure(state.measurePoints) }
    }

    /// Manovra o avviso toccati in una notifica di CarPlay: si torna alla mappa
    func showGuidance() {
        backToMap()
    }

    private func checkLocationPermission() {
        switch state.location.authorization {
        case .denied, .restricted:
            alert("Consenti a GassMaps di usare la posizione: Impostazioni › Privacy › Localizzazione sull'iPhone.")
        case .notDetermined:
            alert("Apri GassMaps sull'iPhone una volta per consentire l'uso della posizione.")
        default:
            break
        }
    }

    // MARK: - Osservazione dello stato

    private func observe() {
        guard cancellables.isEmpty else { return }
        // receive(on:) → si legge lo stato dopo che è stato aggiornato (@Published avvisa prima)
        let main = DispatchQueue.main
        state.$panel.receive(on: main).sink { [weak self] _ in self?.panelChanged() }.store(in: &cancellables)
        state.$measuring.receive(on: main).sink { [weak self] _ in
            self?.refreshButtons()
            self?.schedulePanelRefresh()
        }.store(in: &cancellables)
        state.$voiceMuted.receive(on: main).sink { [weak self] _ in self?.refreshButtons() }.store(in: &cancellables)
        state.$tracking.receive(on: main).sink { [weak self] _ in self?.refreshButtons() }.store(in: &cancellables)
        state.$showSearchArea.receive(on: main).sink { [weak self] _ in self?.refreshButtons() }.store(in: &cancellables)
        state.location.$authorization.receive(on: main).sink { [weak self] _ in self?.refreshButtons() }.store(in: &cancellables)
        state.$navAlternatives.receive(on: main).sink { [weak self] _ in self?.alternativesChanged() }.store(in: &cancellables)
        state.$routes.receive(on: main).sink { [weak self] _ in self?.syncSecondaryMaps() }.store(in: &cancellables)
        state.$progress.receive(on: main).sink { [weak self] _ in
            self?.updateSecondaryProgress()
            self?.updatePanelEstimates()
        }.store(in: &cancellables)
        state.$themeIndex.receive(on: main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                for vc in [self.dashboardVC, self.clusterVC].compactMap({ $0 }) { vc.applyTheme() }
            }.store(in: &cancellables)
        state.$home.combineLatest(state.$work, state.$parking).receive(on: main)
            .sink { [weak self] _ in self?.refreshDashboardButtons() }.store(in: &cancellables)
        // avvisi dell'app ("Indicazioni"): sul telefono sono un alert, in auto un avviso di CarPlay
        state.$routeError.receive(on: main)
            .sink { [weak self] err in
                guard let self = self, let err = err, self.interface != nil else { return }
                self.pendingCarResults = false
                self.alert(err) { $0.state.routeError = nil }
            }.store(in: &cancellables)
        // elenchi aperti sempre allineati a quello che mostra l'app
        let refresh: () -> Void = { [weak self] in self?.scheduleListRefresh() }
        state.$routes.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$selectedRoute.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$modeETAs.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$isLoadingRoute.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$placeDetails.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$pinnedPlace.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$saved.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$searchResults.receive(on: main).sink { [weak self] _ in
            refresh()
            self?.resultsArrived()
        }.store(in: &cancellables)
        state.$showSearchArea.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$travelMode.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$stop.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$origin.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$departure.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$isLoadingAlternatives.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        state.$measureDistance.receive(on: main).sink { _ in refresh() }.store(in: &cancellables)
        search.$completions.receive(on: main).sink { [weak self] _ in self?.deliverCompletions() }.store(in: &cancellables)
        voice.$error.receive(on: main)
            .sink { [weak self] err in
                guard let self = self, let err = err, self.voiceTemplate != nil else { return }
                self.closeVoice()
                self.alert(err)
            }.store(in: &cancellables)
    }

    private func panelChanged() {
        refreshButtons()
        schedulePanelRefresh()
        syncSecondaryMaps()
        refreshDashboardButtons()
        scheduleListRefresh()
        // la guida è partita (dal telefono o dall'auto): via gli elenchi aperti, si vede la guida
        if state.panel == .navigating { backToMap() }
    }

    // MARK: - Risultati navigabili

    /// Esegue una ricerca chiesta dall'auto: all'arrivo dei risultati si apre il loro elenco di CarPlay
    func searchFromCar(_ run: (CarPlayManager) -> Void) {
        pendingCarResults = true
        run(self)
    }

    private func resultsArrived() {
        guard pendingCarResults, state.panel == .results, !state.searchResults.isEmpty else { return }
        pendingCarResults = false
        // iOS 27+: i risultati si toccano nel pannello Liquid Glass di CarPlay
        if !usesMapPanels { showResultsList() }
    }

    // MARK: - Elenchi di comandi

    /// Apre un elenco di comandi che si ricostruisce dallo stato dell'app
    func pushCommands(title: String, _ build: @escaping () -> [CarCommandSection]) {
        guard let ic = interface else { return }
        let list = CarCommandList(title: title, manager: self, build: build)
        lists.removeAll { l in !ic.templates.contains { $0 === l.template } }
        lists.append(list)
        ic.pushTemplate(list.template, animated: true, completion: nil)
    }

    private func scheduleListRefresh() {
        // il pannello di CarPlay mostra gli stessi dati degli elenchi: si aggiorna con loro
        schedulePanelRefresh()
        guard !lists.isEmpty, !listRefreshScheduled else { return }
        listRefreshScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self = self else { return }
            self.listRefreshScheduled = false
            guard let ic = self.interface else { return }
            self.lists.removeAll { l in !ic.templates.contains { $0 === l.template } }
            // si aggiorna l'elenco in primo piano (gli altri si aggiornano quando si torna indietro)
            if let top = self.lists.last, ic.topTemplate === top.template { top.refresh() }
        }
    }

    /// dopo un comando si torna alla schermata di GassMaps, come dopo aver toccato il pulsante sul telefono
    func backToMap() {
        guard let ic = interface else { return }
        if ic.presentedTemplate != nil { ic.dismissTemplate(animated: false, completion: nil) }
        ic.popToRootTemplate(animated: true, completion: nil)
        lists = []
        // uscendo dalla ricerca senza scegliere (come la X della ricerca del telefono) si torna a cercare destinazioni
        if !state.showSearch && state.searchPurpose != .destination { state.searchPurpose = .destination }
    }

    // MARK: - Pulsanti di CarPlay sulla mappa (gli stessi della schermata visibile del telefono)

    private func bar(_ title: String, _ action: @escaping (CarPlayManager) -> Void) -> CPBarButton {
        CPBarButton(title: title) { [weak self] _ in if let self = self { action(self) } }
    }

    /// pulsante della barra con la stessa icona del pulsante dell'app (CarPlay lo disegna in vetro)
    private func bar(icon: String, _ action: @escaping (CarPlayManager) -> Void) -> CPBarButton {
        CPBarButton(image: CarIcons.button(icon)) { [weak self] _ in if let self = self { action(self) } }
    }

    /// pulsante sulla mappa con la stessa icona (e lo stesso colore) del pulsante dell'app
    private func mapButton(_ icon: String, color: UIColor? = nil,
                           _ action: @escaping (CarPlayManager) -> Void) -> CPMapButton {
        let b = CPMapButton { [weak self] _ in if let self = self { action(self) } }
        b.image = CarIcons.button(icon, color: color)
        return b
    }

    /// "•••": tutti gli altri pulsanti, menu e fogli della schermata visibile
    private var moreButton: CPBarButton { bar(icon: "ellipsis") { $0.showScreenCommands() } }

    /// Pulsanti di CarPlay = pulsanti dell'app della schermata visibile, con le stesse icone e funzioni,
    /// disegnati da CarPlay in Liquid Glass, sempre visibili e toccabili. Sullo schermo dell'auto l'app non disegna
    /// questi pulsanti (MainMapScreen, NavigationPanel, MeasureBar): un solo pulsante per funzione, e risponde al tocco.
    func refreshButtons() {
        guard let t = mapTemplate else { return }
        var leading: [CPBarButton] = []
        var trailing: [CPBarButton] = []
        let pan = mapButton(panning ? "xmark" : "arrow.up.and.down.and.arrow.left.and.right") { $0.togglePanning() }
        var mapButtons: [CPMapButton] = [pan]

        // iOS 27+: Indicazioni e Avvia della scheda del luogo e delle indicazioni stanno nel pannello Liquid Glass
        // di CarPlay (CarPlayPanels.swift); qui in alto restano gli altri (un solo pulsante per funzione)
        let inPanel = carScreen?.nativePanel == true

        if state.measuring {
            // barra "Misura distanza": chiudi (xmark), Annulla, Aggiungi punto
            leading = [bar(icon: "xmark") { $0.state.stopMeasuring() },
                       bar("Annulla") { $0.state.undoMeasurePoint() }]
            trailing = [bar("Aggiungi punto") { $0.state.addMeasurePoint(fromCar: true) }]
        } else {
            switch state.panel {
            case .navigating:
                // pannello di guida: cerca lungo il percorso, condividi l'orario di arrivo, passaggi, Termina percorso
                leading = [bar(icon: "magnifyingglass") { $0.showAlongRoute() },
                           bar(icon: "square.and.arrow.up") { $0.shareOnPhone([$0.state.shareETAText]) }]
                trailing = [bar(icon: "list.bullet") { $0.showSteps() },
                            bar("Termina") { $0.state.endNavigation() }]
                // colonna dei pulsanti di guida: voce, vista dall'alto, percorsi alternativi, bussola/riposiziona
                mapButtons = [
                    mapButton(state.voiceMuted ? "speaker.slash.fill" : "speaker.wave.2.fill") { $0.state.voiceMuted.toggle() },
                    mapButton("map.fill") { $0.state.showRouteOverview() },
                    mapButton("arrow.triangle.branch") { $0.requestAlternatives() },
                    mapButton(locationIcon) { $0.state.cycleTracking() }
                ]
            case .directions:
                leading = [bar(icon: "xmark") { $0.state.dismissPanel() }, moreButton]
                if !inPanel { trailing = [bar("Avvia") { $0.state.startNavigation() }] }
            case .pinned:
                leading = [bar(icon: "xmark") { $0.state.dismissPanel() }, moreButton]
                if !inPanel {
                    trailing = [bar("Indicazioni") { $0.state.requestDirections() },
                                bar("Avvia") { $0.state.startDirectly() }]
                }
            case .results:
                // a sinistra chiudi e cerca, a destra impostazioni e •••
                leading = [bar(icon: "xmark") { $0.state.closeResults() },
                           bar(icon: "magnifyingglass") { $0.openSearch(purpose: .destination) }]
                // "Cerca in questa zona" compare come sul telefono quando sposti la mappa
                trailing = [state.showSearchArea
                                ? bar("Cerca in questa zona") { $0.searchFromCar { $0.state.searchThisArea(fromCar: true) } }
                                : bar(icon: "gearshape.fill") { $0.showSettings() },
                            moreButton]
            case .saved, .myLocation:
                leading = [bar(icon: "xmark") { $0.state.dismissPanel() },
                           bar(icon: "magnifyingglass") { $0.openSearch(purpose: .destination) }]
                trailing = [bar(icon: "gearshape.fill") { $0.showSettings() }, moreButton]
            case .none:
                // a sinistra globo (selezione mappa) e cerca; a destra impostazioni e ••• (tutti gli altri pulsanti).
                // CarPlay mostra al massimo 2 pulsanti per lato.
                leading = [bar(icon: "globe.europe.africa.fill") { $0.showThemes() },
                           bar(icon: "magnifyingglass") { $0.openSearch(purpose: .destination) }]
                trailing = [bar(icon: "gearshape.fill") { $0.showSettings() }, moreButton]
                // i tre pulsanti in basso dell'app: posizioni salvate, segnaposto blu, posizione
                let following = state.tracking != .none && !locationDenied
                mapButtons = [
                    // Posizioni salvate: il pannello sulla mappa + il suo elenco di CarPlay da scorrere e toccare
                    mapButton("bookmark.fill") { m in
                        m.state.panel = .saved
                        // iOS 27+: il pannello Posizioni salvate è quello Liquid Glass di CarPlay
                        if !m.usesMapPanels { m.showScreenCommands() }
                    },
                    mapButton("app:bluepin") { $0.state.pinCurrentPosition(fromCar: true) },
                    mapButton(locationIcon, color: following ? UIColor(hex: 0x2F8CFF) : nil) { $0.state.cycleTracking() },
                    pan
                ]
            }
        }
        t.leadingNavigationBarButtons = leading
        t.trailingNavigationBarButtons = trailing
        t.mapButtons = mapButtons
    }

    private var locationDenied: Bool {
        state.location.authorization == .denied || state.location.authorization == .restricted
    }

    /// stessa icona del pulsante posizione dell'app (in basso, o nella colonna di guida)
    var locationIcon: String {
        if locationDenied { return "location.slash" }
        if state.panel == .navigating { return state.tracking == .heading ? "safari.fill" : "location.north.line.fill" }
        switch state.tracking {
        case .none: return "location"
        case .follow: return "location.fill"
        case .heading: return "location.north.line.fill"
        }
    }

    func symbol(_ name: String, size: CGFloat = 22) -> UIImage {
        let cfg = UIImage.SymbolConfiguration(pointSize: size, weight: .semibold)
        return UIImage(systemName: name, withConfiguration: cfg) ?? UIImage()
    }

    private func togglePanning() {
        guard let t = mapTemplate else { return }
        if panning { t.dismissPanningInterface(animated: true) } else { t.showPanningInterface(animated: true) }
    }

    // MARK: - Avvisi e azioni che richiedono l'iPhone

    func alert(_ text: String, actions: [(String, CPAlertAction.Style, (CarPlayManager) -> Void)] = [],
               onOK: ((CarPlayManager) -> Void)? = nil) {
        guard let ic = interface else { return }
        var list: [CPAlertAction] = actions.map { item in
            CPAlertAction(title: item.0, style: item.1) { [weak self] _ in
                guard let self = self else { return }
                self.interface?.dismissTemplate(animated: true, completion: nil)
                item.2(self)
            }
        }
        list.append(CPAlertAction(title: actions.isEmpty ? "OK" : "Annulla", style: .cancel) { [weak self] _ in
            guard let self = self else { return }
            self.interface?.dismissTemplate(animated: true, completion: nil)
            onOK?(self)
        })
        let a = CPAlertTemplate(titleVariants: [text], actions: list)
        if ic.presentedTemplate != nil {
            ic.dismissTemplate(animated: false) { _, _ in ic.presentTemplate(a, animated: true, completion: nil) }
        } else {
            ic.presentTemplate(a, animated: true, completion: nil)
        }
    }

    /// scena del telefono in primo piano (per condividere, valutare l'app…)
    private var phoneScene: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
    }

    /// Condivisione: sul telefono come il pulsante dell'app (il foglio di condivisione esiste solo sull'iPhone)
    func shareOnPhone(_ items: [Any]) {
        guard let root = phoneScene?.keyWindow?.rootViewController else {
            alert("Sblocca l'iPhone e apri GassMaps: la condivisione si apre sul telefono.")
            return
        }
        var top = root
        while let p = top.presentedViewController { top = p }
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let pop = vc.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        }
        top.present(vc, animated: true)
        alert("Condivisione aperta sull'iPhone")
    }

    func requestReviewOnPhone() {
        guard let scene = phoneScene else {
            alert("Sblocca l'iPhone e apri GassMaps per valutare l'app.")
            return
        }
        AppStore.requestReview(in: scene)
    }

    func open(_ url: URL) {
        UIApplication.shared.open(url)
    }

    // MARK: - Mappa dell'auto

    var carMapView: MLNMapView? { carScreen?.map.mapView }

    private func zoomCar(by delta: Double) {
        guard let m = carMapView else { return }
        m.setZoomLevel(min(max(m.zoomLevel + delta, 3), 19.5), animated: true)
    }

    /// la mappa smette di seguire la posizione: compare "Riposiziona", come spostandola col dito sul telefono
    private func stopFollowing(_ m: MLNMapView) {
        if m.userTrackingMode != .none { m.setUserTrackingMode(.none, animated: false, completionHandler: nil) }
    }

    // MARK: - Dashboard e quadro strumenti

    func connectDashboard(_ controller: CPDashboardController, window: UIWindow) {
        dashboardController = controller
        state.location.setCarPlay(true)
        let vc = CarPlayMapViewController(state: state, role: .dashboard)
        window.rootViewController = vc
        dashboardVC = vc
        observe()
        refreshDashboardButtons()
        secondaryRouteID = nil
        syncSecondaryMaps()
    }

    func disconnectDashboard() {
        dashboardVC = nil
        dashboardController = nil
        afterScreenChange()
    }

    func connectCluster(_ controller: CPInstrumentClusterController) {
        clusterController = controller
        controller.inactiveDescriptionVariants = ["GassMaps · imposta una destinazione", "GassMaps"]
        state.location.setCarPlay(true)
        observe()
    }

    func clusterWindowConnected(_ window: UIWindow) {
        let vc = CarPlayMapViewController(state: state, role: .cluster)
        window.rootViewController = vc
        clusterVC = vc
        secondaryRouteID = nil
        syncSecondaryMaps()
    }

    func clusterWindowDisconnected() {
        clusterVC = nil
        afterScreenChange()
    }

    func disconnectCluster() {
        clusterVC = nil
        clusterController = nil
        afterScreenChange()
    }

    func zoomCluster(by delta: Double) { clusterVC?.zoom(by: delta) }

    private func afterScreenChange() {
        if !anyScreenConnected {
            cancellables.removeAll()
            state.location.setCarPlay(false)
        }
    }

    private func refreshDashboardButtons() {
        guard let dc = dashboardController else { return }
        var buttons: [CPDashboardButton] = []
        func add(_ place: Place?, title: String, icon: String) {
            guard let p = place else { return }
            var subtitle: [String] = []
            if let here = state.location.location {
                subtitle = [state.units.short(here.distance(from: CLLocation(latitude: p.latitude, longitude: p.longitude)))]
            }
            buttons.append(CPDashboardButton(titleVariants: [title], subtitleVariants: subtitle,
                                             image: symbol(icon, size: 24)) { [weak self] _ in
                self?.startFromShortcut(p)
            })
        }
        add(state.home, title: "Casa", icon: "house.fill")
        add(state.work, title: "Lavoro", icon: "briefcase.fill")
        if buttons.count < 2 { add(state.parking, title: "Auto parcheggiata", icon: "car.fill") }
        if buttons.count < 2, let last = state.history.first {
            add(last, title: last.name.isEmpty ? "Recente" : last.name, icon: "clock.arrow.circlepath")
        }
        dc.shortcutButtons = Array(buttons.prefix(2))
    }

    /// Scorciatoia della Dashboard: come "Casa"/"Lavoro" in Posizioni salvate (indicazioni)
    private func startFromShortcut(_ place: Place) {
        guard state.panel != .navigating else { return }
        if interface != nil { state.go(to: place) } else { pendingPlace = place }
    }

    private func syncSecondaryMaps() {
        let maps = [dashboardVC, clusterVC].compactMap { $0 }
        guard !maps.isEmpty else { return }
        if state.panel == .navigating, let r = state.route {
            if secondaryRouteID != r.id {
                secondaryRouteID = r.id
                secondaryCumulative = RouteMath.cumulative(r.coordinates)
            }
            for vc in maps {
                if vc.navigating { vc.setRoute(r.coordinates) } else { vc.beginNavigation(route: r.coordinates) }
            }
        } else {
            secondaryRouteID = nil
            for vc in maps where vc.navigating { vc.endNavigation() }
        }
    }

    private func updateSecondaryProgress() {
        guard state.panel == .navigating, let r = state.route else { return }
        if secondaryRouteID != r.id { syncSecondaryMaps() }
        for vc in [dashboardVC, clusterVC].compactMap({ $0 }) {
            vc.trimRoute(traveled: state.progress.traveled, cumulative: secondaryCumulative)
            vc.adjustZoom(speedKmh: state.speedKmh)
        }
    }
}

// MARK: - CPMapTemplateDelegate (frecce "Sposta" e gesti sullo schermo touch dell'auto)

extension CarPlayManager: CPMapTemplateDelegate {
    func mapTemplate(_ mapTemplate: CPMapTemplate, panWith direction: CPMapTemplate.PanDirection) {
        guard let m = carMapView else { return }
        var dx: CGFloat = 0, dy: CGFloat = 0
        if direction.contains(.left) { dx = -1 }
        if direction.contains(.right) { dx = 1 }
        if direction.contains(.up) { dy = -1 }
        if direction.contains(.down) { dy = 1 }
        stopFollowing(m)
        let step = min(m.bounds.width, m.bounds.height) * 0.3
        let p = CGPoint(x: m.bounds.midX + dx * step, y: m.bounds.midY + dy * step)
        m.setCenter(m.convert(p, toCoordinateFrom: m), animated: true)
    }

    func mapTemplateDidShowPanningInterface(_ mapTemplate: CPMapTemplate) {
        panning = true
        refreshButtons()
    }

    func mapTemplateDidDismissPanningInterface(_ mapTemplate: CPMapTemplate) {
        panning = false
        refreshButtons()
    }

    // trascinamento (come trascinare la mappa col dito sul telefono)
    func mapTemplateDidBeginPanGesture(_ mapTemplate: CPMapTemplate) {
        guard let m = carMapView else { return }
        stopFollowing(m)
        dragStart = m.convert(m.centerCoordinate, toPointTo: m)
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, didUpdatePanGestureWithTranslation translation: CGPoint, velocity: CGPoint) {
        guard let m = carMapView, let start = dragStart else { return }
        let p = CGPoint(x: start.x - translation.x, y: start.y - translation.y)
        m.setCenter(m.convert(p, toCoordinateFrom: m), animated: false)
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, didEndPanGestureWithVelocity velocity: CGPoint) {
        dragStart = nil
    }

    // pizzico (iOS 26)
    func mapTemplateDidBeginZoomGesture(_ mapTemplate: CPMapTemplate) {
        guard let m = carMapView else { return }
        stopFollowing(m)
        zoomStart = m.zoomLevel
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, didUpdateZoomGestureWithCenter center: CGPoint, scale: CGFloat, velocity: CGFloat) {
        guard let m = carMapView, let z0 = zoomStart, scale > 0 else { return }
        m.setZoomLevel(min(max(z0 + log2(Double(scale)), 3), 19.5), animated: false)
    }

    func mapTemplate(_ mapTemplate: CPMapTemplate, didEndZoomGestureWithVelocity velocity: CGFloat) {
        zoomStart = nil
    }
}
