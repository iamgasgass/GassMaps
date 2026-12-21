import UIKit
import CarPlay
import MapKit

/// Pannelli Liquid Glass di CarPlay (iOS 27+, `CPMapPanel`).
///
/// CarPlay non consegna i tocchi alle viste che l'app disegna sullo schermo dell'auto: i pannelli dell'app
/// (scheda del luogo, indicazioni, risultati, posizioni salvate, la tua posizione) in auto si vedrebbero ma non
/// risponderebbero. Da iOS 27 CarPlay disegna sopra la mappa pannelli di sistema in Liquid Glass, toccabili come
/// le schede delle app musicali: qui ogni pannello dell'app diventa un pannello di CarPlay con gli stessi dati,
/// gli stessi pulsanti rotondi (riga a griglia), le stesse righe e il pulsante principale (Avvia), con le stesse
/// funzioni dei pulsanti del telefono. Quando il pannello di CarPlay è sullo schermo l'app non disegna il suo
/// (CarScreenContext.nativePanel); se CarPlay non può mostrarlo (iOS 26, errore) resta quello dell'app e "•••".
/// Guida e misura non hanno un pannello di CarPlay: i loro pulsanti sono già tutti in alto e sulla mappa.
extension CarPlayManager {

    /// Contenuto del pannello della schermata visibile
    struct CarPanelSpec {
        /// schermata (+ pulsante principale): se cambia si mostra un nuovo pannello, altrimenti si aggiorna quello visibile
        var key: String
        var title: String?
        /// pulsanti rotondi dell'app (riga a griglia di CarPlay, massimo 4)
        var buttons: [CarCommand] = []
        var sections: [CarCommandSection]
        /// pulsante principale in fondo al pannello, con tempo e distanza (es. "Avvia")
        var primary: CarPanelPrimary? = nil
    }

    struct CarPanelPrimary {
        var title: String
        var confirm: Bool
        var distance: CLLocationDistance
        var time: TimeInterval
        var perform: (CarPlayManager) -> Void
    }

    /// true se i pannelli di CarPlay sono disponibili (iOS 27+) e non hanno dato errori
    var usesMapPanels: Bool {
        if #available(iOS 27.0, *) { return !mapPanelsFailed }
        return false
    }

    // MARK: - Contenuto (gli stessi dati e pulsanti dei pannelli dell'app)

    func panelSpec() -> CarPanelSpec? {
        guard !state.measuring else { return nil }
        switch state.panel {
        case .none, .navigating:
            return nil

        case .pinned:
            guard let place = state.pinnedPlace else { return nil }
            let all = pinnedSections()
            let info = all.first { $0.header == (place.name.isEmpty ? "Posizione fissata" : place.name) }
            let actions = all.first { $0.header == "Azioni" }?.items ?? []
            let menu = all.first { $0.header == "•••" }
            // come i pulsanti della scheda: Indicazioni, Avvia, Chiama, Salva, Condividi, Sito web
            let (buttons, rest) = splitButtons(actions)
            var sections: [CarCommandSection] = []
            if let info = info { sections.append(CarCommandSection(nil, info.items)) }
            if !rest.isEmpty { sections.append(CarCommandSection(nil, rest)) }
            if let menu = menu { sections.append(CarCommandSection("Altro", menu.items)) }
            return CarPanelSpec(key: "pinned|\(place.latitude),\(place.longitude)", title: place.name.isEmpty ? "Posizione fissata" : place.name,
                                buttons: buttons, sections: sections)

        case .directions:
            // Percorso (partenza, tappa, destinazione), orario, modalità, percorsi, opzioni; "Avvia" in fondo
            var sections = directionsSections().map { section -> CarCommandSection in
                var s = section
                s.items.removeAll { $0.title == "Avvia" || $0.title == "Chiudi" }
                return s
            }
            if let i = sections.firstIndex(where: { $0.header == "Percorsi" }) {
                let routes = sections.remove(at: i)
                sections.insert(routes, at: 0)
            }
            var primary: CarPanelPrimary? = nil
            if !state.isLoadingRoute, let r = state.route, !r.etaOnly {
                primary = CarPanelPrimary(title: "Avvia", confirm: true, distance: r.distance, time: r.travelTime) {
                    $0.state.startNavigation()
                }
            }
            return CarPanelSpec(key: "directions|\(primary != nil)", title: "Indicazioni", sections: sections,
                                primary: primary)

        case .results:
            let title = state.resultsTitle.isEmpty ? "Risultati" : state.resultsTitle
            let all = resultsSections()
            // righe dei risultati (si toccano come nel pannello Risultati dell'app), poi Cerca in questa zona
            var sections: [CarCommandSection] = []
            if all.count > 1 { sections.append(CarCommandSection(nil, all[1].items)) }
            if let controls = all.first {
                let items = controls.items.filter { $0.title != "Chiudi" }
                if !items.isEmpty { sections.append(CarCommandSection(nil, items)) }
            }
            return CarPanelSpec(key: "results|\(title)", title: title, sections: sections)

        case .saved:
            let all = savedSections()
            // Casa, Lavoro, parcheggio come i pulsanti rotondi in cima al pannello dell'app; poi gli elenchi
            let top = all.first?.items ?? []
            let (buttons, rest) = splitButtons(top)
            var sections: [CarCommandSection] = []
            if !rest.isEmpty { sections.append(CarCommandSection(nil, rest)) }
            if all.count > 1 { sections.append(all[1]) }
            return CarPanelSpec(key: "saved", title: "Posizioni salvate", buttons: buttons, sections: sections)

        case .myLocation:
            let all = myLocationSections()
            let first = all.first?.items ?? []
            let info = first.filter { $0.kind == .info }
            let (buttons, rest) = splitButtons(first.filter { $0.kind != .info })
            var sections: [CarCommandSection] = []
            if !info.isEmpty || !rest.isEmpty { sections.append(CarCommandSection(nil, info + rest)) }
            if all.count > 1 { sections.append(all[1]) }
            return CarPanelSpec(key: "myLocation", title: "La tua posizione", buttons: buttons, sections: sections)
        }
    }

    /// I primi 4 pulsanti con icona e funzione diventano la riga di pulsanti rotondi; il resto resta in righe
    private func splitButtons(_ items: [CarCommand]) -> ([CarCommand], [CarCommand]) {
        var buttons: [CarCommand] = []
        var rest: [CarCommand] = []
        for item in items {
            if buttons.count < 4, item.icon != nil, item.perform != nil, item.kind != .info {
                buttons.append(item)
            } else {
                rest.append(item)
            }
        }
        return (buttons, rest)
    }

    // MARK: - Aggiornamento

    func schedulePanelRefresh() {
        guard mapTemplate != nil, !panelRefreshScheduled else { return }
        panelRefreshScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self = self else { return }
            self.panelRefreshScheduled = false
            self.refreshPanel()
        }
    }

    func refreshPanel() {
        guard #available(iOS 27.0, *) else { return }
        guard let template = mapTemplate, !mapPanelsFailed else { return }
        guard let spec = panelSpec() else {
            hideMapPanel()
            return
        }
        let sections = makePanelSections(spec)
        guard !sections.isEmpty else {
            hideMapPanel()
            return
        }

        // stessa schermata: si aggiornano solo i contenuti del pannello visibile
        if let current = mapPanelBox as? CPMapPanel, mapPanelKey == spec.key {
            current.sections = sections
            if let p = spec.primary { current.buttonConfiguration?.travelEstimates = estimates(p) }
            return
        }

        var config: CPMapPanelButtonConfiguration? = nil
        if let p = spec.primary {
            let perform = p.perform
            let button = CPTextButton(title: p.title, textStyle: p.confirm ? .confirm : .normal) { [weak self] _ in
                guard let self = self else { return }
                perform(self)
                self.schedulePanelRefresh()
            }
            config = CPMapPanelButtonConfiguration(primaryAction: button, secondaryButton: nil,
                                                   travelEstimates: estimates(p))
        }
        let panel = CPMapPanel(title: spec.title, sections: sections, buttonConfiguration: config)
        // si chiude con la X in alto, come il pannello dell'app
        panel.showsCloseButton = false
        let delegate = (mapPanelDelegateBox as? CarMapPanelDelegate) ?? CarMapPanelDelegate(manager: self)
        mapPanelDelegateBox = delegate
        panel.delegate = delegate

        let replacing = mapPanelBox != nil
        mapPanelBox = panel
        mapPanelKey = spec.key
        let show: () -> Void = { [weak self] in
            template.showPanel(panel) { success, _ in
                DispatchQueue.main.async {
                    guard let self = self, self.mapPanelBox === panel else { return }
                    if success {
                        self.setNativePanel(true)
                    } else {
                        // CarPlay non può mostrare il pannello: resta quello dell'app con "•••"
                        self.mapPanelsFailed = true
                        self.mapPanelBox = nil
                        self.mapPanelKey = nil
                        self.setNativePanel(false)
                    }
                }
            }
        }
        if replacing {
            template.hidePanel { _, _ in DispatchQueue.main.async { show() } }
        } else {
            show()
        }
    }

    /// Toglie il pannello di CarPlay (schermata senza pannello, o chiusa)
    func hideMapPanel() {
        guard #available(iOS 27.0, *) else { return }
        guard mapPanelBox != nil else {
            setNativePanel(false)
            return
        }
        mapPanelBox = nil
        mapPanelKey = nil
        setNativePanel(false)
        mapTemplate?.hidePanel { _, _ in }
    }

    /// CarPlay ha tolto il pannello da sé: si torna a quello dell'app
    func mapPanelDidHide(_ panel: AnyObject) {
        guard mapPanelBox === panel else { return }
        mapPanelBox = nil
        mapPanelKey = nil
        setNativePanel(false)
    }

    func setNativePanel(_ on: Bool) {
        guard let ctx = carScreen, ctx.nativePanel != on else { return }
        ctx.nativePanel = on
        // Indicazioni / Avvia passano dalla barra in alto al pannello e viceversa
        refreshButtons()
    }

    /// Tempo e distanza del pulsante principale aggiornati
    func updatePanelEstimates() {
        guard #available(iOS 27.0, *) else { return }
        guard Date().timeIntervalSince(lastPanelEstimatesUpdate) > 2,
              let panel = mapPanelBox as? CPMapPanel, panel.buttonConfiguration != nil,
              let p = panelSpec()?.primary else { return }
        lastPanelEstimatesUpdate = Date()
        panel.buttonConfiguration?.travelEstimates = estimates(p)
    }

    // MARK: - Costruzione

    @available(iOS 27.0, *)
    private func estimates(_ p: CarPanelPrimary) -> CPTravelEstimates {
        CPTravelEstimates(distanceRemaining: Measurement(value: max(0, p.distance), unit: UnitLength.meters),
                          timeRemaining: max(0, p.time))
    }

    @available(iOS 27.0, *)
    private func makePanelSections(_ spec: CarPanelSpec) -> [CPMapPanelSection] {
        var budget = max(4, CPMapPanel.maximumPanelItemsCount)
        var out: [CPMapPanelSection] = []
        if !spec.buttons.isEmpty {
            let grid = spec.buttons.prefix(4).map { gridButton($0) }
            out.append(CPMapPanelSection(title: nil, items: [CPMapPanelItem(gridButtons: Array(grid))]))
            budget -= 1
        }
        let nonEmpty = spec.sections.filter { !$0.items.isEmpty }
        let total = nonEmpty.reduce(0) { $0 + $1.items.count }
        let needsMore = total > budget
        if needsMore { budget -= 1 }       // una riga per "Altro"
        for section in nonEmpty where budget > 0 {
            let shown = Array(section.items.prefix(budget))
            budget -= shown.count
            out.append(CPMapPanelSection(title: section.header, items: shown.map { panelRow($0) }))
        }
        if needsMore {
            // il resto si apre nell'elenco "•••" della schermata, che ha tutti i pulsanti
            let more = CarCommand.submenu("Altro", "ellipsis") { $0.showScreenCommands() }
            out.append(CPMapPanelSection(title: nil, items: [panelRow(more)]))
        }
        return out
    }

    /// Riga del pannello: stessa riga (testo, icona, funzione) degli elenchi di CarPlay
    @available(iOS 27.0, *)
    private func panelRow(_ cmd: CarCommand) -> CPMapPanelItem {
        let row = CarCommandList.item(cmd, manager: self, owner: nil)
        if let handler = row.handler {
            row.handler = { [weak self] item, done in
                handler(item, done)
                self?.schedulePanelRefresh()
            }
        }
        let item = CPMapPanelItem(listItem: row)
        if cmd.kind == .info && cmd.perform == nil { item.isEnabled = false }
        return item
    }

    /// Pulsante rotondo del pannello (come i pulsanti rotondi in vetro dei pannelli dell'app)
    private func gridButton(_ cmd: CarCommand) -> CPGridButton {
        let perform = cmd.perform
        let kind = cmd.kind
        let button = CPGridButton(titleVariants: [cmd.title], image: CarIcons.list(cmd.icon ?? "circle")) { [weak self] _ in
            guard let self = self else { return }
            perform?(self)
            if kind == .action { self.backToMap() }
            self.schedulePanelRefresh()
        }
        button.isEnabled = perform != nil
        return button
    }
}

/// Riceve da CarPlay la chiusura del pannello
@available(iOS 27.0, *)
final class CarMapPanelDelegate: NSObject, CPMapPanel.Delegate {
    private weak var manager: CarPlayManager?

    init(manager: CarPlayManager) {
        self.manager = manager
    }

    func panelDidHide(_ panel: CPMapPanel) {
        DispatchQueue.main.async { [weak self] in
            self?.manager?.mapPanelDidHide(panel)
        }
    }
}
