import UIKit
import CarPlay
import MapKit
import MapLibre
import Combine

/// Tutti i pulsanti della schermata orizzontale di GassMaps, riportati su CarPlay con lo stesso nome, la stessa icona
/// e la stessa funzione (le funzioni chiamate sono esattamente quelle dei pulsanti del telefono).
/// Ogni schermata del telefono ha qui la sua sezione: mappa principale, scheda del luogo, indicazioni, guida,
/// risultati, posizioni salvate, la tua posizione, misura distanza; più i menu e i fogli che aprono.
extension CarPlayManager {

    // MARK: - "•••": la schermata visibile

    func showScreenCommands() {
        if state.measuring {
            pushCommands(title: "Misura distanza") { [weak self] in self?.measureSections() ?? [] }
            return
        }
        switch state.panel {
        case .none:
            pushCommands(title: "GassMaps") { [weak self] in self?.mainSections() ?? [] }
        case .pinned:
            let title = state.pinnedPlace.map { $0.name.isEmpty ? "Posizione fissata" : $0.name } ?? "Luogo"
            pushCommands(title: title) { [weak self] in self?.pinnedSections() ?? [] }
        case .directions:
            pushCommands(title: "Indicazioni") { [weak self] in self?.directionsSections() ?? [] }
        case .navigating:
            pushCommands(title: "Navigazione") { [weak self] in self?.navigationSections() ?? [] }
        case .results:
            pushCommands(title: state.resultsTitle.isEmpty ? "Risultati" : state.resultsTitle) { [weak self] in
                self?.resultsSections() ?? []
            }
        case .saved:
            pushCommands(title: "Posizioni salvate") { [weak self] in self?.savedSections() ?? [] }
        case .myLocation:
            pushCommands(title: "La tua posizione") { [weak self] in self?.myLocationSections() ?? [] }
        }
    }

    // MARK: - Parti comuni della schermata principale

    /// Barra in alto (globo, ricerca, impostazioni): visibile quando non sei in guida né nelle indicazioni
    private func topBarSection() -> CarCommandSection {
        CarCommandSection("Barra in alto", [
            .submenu("Selezione mappa", "globe.europe.africa.fill", detail: state.theme.name) { $0.showThemes() },
            .submenu("Cerca", "magnifyingglass", detail: state.location.placeName) { $0.openSearch(purpose: .destination) },
            .submenu("Impostazioni", "gearshape.fill") { $0.showSettings() }
        ])
    }

    /// Chip delle categorie sotto la barra (con auto elettrica "Benzina" diventa "Ricarica elettrica")
    private func chipsSection() -> CarCommandSection? {
        guard (state.panel == .none || state.panel == .results) && !state.measuring else { return nil }
        let electric = Prefs.isElectric
        let chips: [(String, String)] = [
            ("Ristoranti", "fork.knife"),
            electric ? ("Ricarica elettrica", "bolt.car.fill") : ("Benzina", "fuelpump.fill"),
            ("Caffè", "cup.and.saucer.fill"), ("Supermercati", "cart.fill"), ("Hotel", "bed.double.fill"),
            ("Farmacie", "pills.fill"), ("Parcheggi", "parkingsign"), ("Bancomat", "creditcard.fill"),
            ("Ospedali", "cross.case.fill")
        ]
        let items = chips.map { chip -> CarCommand in
            let active = state.resultsTitle == chip.0 && state.panel == .results
            return .action(chip.0, chip.1, detail: active ? "Selezionato" : nil) { m in m.searchFromCar { $0.state.searchCategory(chip.0, fromCar: true) } }
        }
        return CarCommandSection("Categorie", items)
    }

    /// Pulsanti sul lato destro: Livelli e bussola
    private func sideSection() -> CarCommandSection? {
        var items: [CarCommand] = []
        if (state.panel == .none || state.panel == .results) && !state.measuring {
            items.append(.submenu("Livelli", "square.3.layers.3d") { $0.showLayers() })
        }
        if Prefs.bool(Prefs.showCompass, default: true) {
            items.append(.action("Bussola", "location.north.circle", detail: "Torna col nord in alto · \(compassLetter)") {
                $0.state.map.resetNorth()
            })
        }
        return items.isEmpty ? nil : CarCommandSection("Lato destro", items)
    }

    private var compassLetter: String {
        let names = ["N", "E", "S", "O"]
        var h = state.mapHeading.truncatingRemainder(dividingBy: 360)
        if h < 0 { h += 360 }
        return names[Int((h + 45) / 90) % 4]
    }

    /// I tre pulsanti in basso: Posizioni salvate, segnaposto al centro, posizione
    private func bottomSection() -> CarCommandSection? {
        guard state.panel == .none && !state.measuring else { return nil }
        let locTitle: String
        switch state.tracking {
        case .none: locTitle = "Segui la tua posizione"
        case .follow: locTitle = "Modalità bussola"
        case .heading: locTitle = "Nord in alto"
        }
        return CarCommandSection("In basso", [
            .action("Posizioni salvate", "bookmark.fill") { $0.state.panel = .saved },
            .action("Fissa la posizione al centro", "app:bluepin", detail: "Segnaposto blu") {
                $0.state.pinCurrentPosition(fromCar: true)
            },
            .action(locTitle, locationIcon) { $0.state.cycleTracking() }
        ])
    }

    /// Ciò che sul telefono si fa toccando la mappa
    private func mapTouchSection() -> CarCommandSection? {
        var items: [CarCommand] = []
        if state.panel == .none || state.panel == .saved || state.panel == .myLocation {
            items.append(.action("La tua posizione", "location.fill", detail: "Come toccare la freccia") { $0.state.openMyLocation() })
        }
        if state.panel != .navigating && state.panel != .directions && !state.measuring {
            items.append(.submenu("Luoghi al centro della mappa", "mappin.circle", detail: "Come toccare un'icona") {
                $0.showPOIsAtCenter()
            })
            if state.panel != .none {
                items.append(.action("Fissa un punto al centro", "app:bluepin", detail: "Come tenere premuto sulla mappa") {
                    $0.state.pinCurrentPosition(fromCar: true)
                })
            }
        }
        return items.isEmpty ? nil : CarCommandSection("Sulla mappa", items)
    }

    private func mainSections() -> [CarCommandSection] {
        [topBarSection(), chipsSection(), sideSection(), bottomSection(), mapTouchSection()].compactMap { $0 }
    }

    // MARK: - Scheda del luogo

    private func pinnedSections() -> [CarCommandSection] {
        guard let place = state.pinnedPlace else { return mainSections() }
        let d = state.placeDetails
        var info: [CarCommand] = []
        let name = place.name.isEmpty ? "Posizione fissata" : place.name
        info.append(.info(name, "app:destination",
                          detail: [d.category, place.address].filter { !$0.isEmpty }.joined(separator: " · ")))
        var times: [String] = []
        if let t = d.carETA { times.append("In auto \(RouteInfo.duration(t))") }
        if let t = d.walkETA { times.append("A piedi \(RouteInfo.duration(t))") }
        if let loc = state.location.location {
            times.append(state.units.short(loc.distance(from: CLLocation(latitude: place.latitude, longitude: place.longitude))))
        }
        if !times.isEmpty { info.append(.info(times.joined(separator: " · "), "car.fill")) }
        info.append(.info(PlusCode.encode(latitude: place.latitude, longitude: place.longitude), "plus.viewfinder"))
        if let entry = state.savedEntry(place) {
            if let list = entry.list, let l = SavedList(rawValue: list) { info.append(.info(l.rawValue, l.icon)) }
            if let note = entry.note { info.append(.info(note, "note.text")) }
        }

        var actions: [CarCommand] = []
        if state.isLoadingRoute {
            actions.append(.info("Calcolo del percorso…", "hourglass"))
        } else {
            actions.append(.action("Indicazioni", "arrow.triangle.turn.up.right.diamond.fill") { $0.state.requestDirections() })
            actions.append(.action("Avvia", "location.north.fill") { $0.state.startDirectly() })
            if let phone = d.phone, let url = URL(string: "tel:" + phone.filter { "+0123456789".contains($0) }) {
                actions.append(.action("Chiama", "phone.fill", detail: phone) { $0.open(url) })
            }
            let saved = state.isSaved(place)
            actions.append(CarCommand(title: saved ? "Salvato" : "Salva", icon: saved ? "bookmark.fill" : "bookmark",
                                      kind: .setting) { $0.state.toggleSave(place) })
            actions.append(.action("Condividi", "square.and.arrow.up") { $0.shareOnPhone([ShareLinks.url(for: place)]) })
            if let web = d.website {
                actions.append(.action("Sito web", "globe", detail: web.host) { $0.open(web) })
            }
        }

        // menu "•••" della scheda
        let hasNote = state.savedEntry(place)?.note != nil
        let menu: [CarCommand] = [
            .action("Imposta come Casa", "house.fill") { $0.state.setHome(place) },
            .action("Imposta come Lavoro", "briefcase.fill") { $0.state.setWork(place) },
            .action("Imposta come parcheggio auto", "car.fill") { $0.state.setParking(place) },
            .submenu("Salva in un elenco", "list.bullet") { $0.showSaveInList(place) },
            .submenu(hasNote ? "Modifica nota" : "Aggiungi nota", "note.text") { $0.editNote(place) },
            .action("Misura distanza", "ruler") { $0.state.startMeasuring(from: place, fromCar: true) },
            CarCommand(title: "Copia Plus Code", icon: "plus.viewfinder", kind: .setting) { _ in
                UIPasteboard.general.string = PlusCode.encode(latitude: place.latitude, longitude: place.longitude)
            },
            CarCommand(title: "Copia coordinate", icon: "doc.on.doc", kind: .setting) { _ in
                UIPasteboard.general.string = String(format: "%.6f, %.6f", place.latitude, place.longitude)
            },
            CarCommand(title: "Copia indirizzo", icon: "doc.on.clipboard", kind: .setting) { _ in
                UIPasteboard.general.string = place.address
            }
        ]

        let explored = state.explored.contains(place.exploreKey)
        let card: CarCommand = explored
            ? .info("Hai esplorato questo posto", "checkmark.seal.fill", detail: "Sei stato il primo ad arrivare qui.")
            : .info("Nessuno ha ancora esplorato questo posto", "scope", detail: "Vai lì e sii il primo.")

        return [CarCommandSection(name, info),
                CarCommandSection("Azioni", actions),
                CarCommandSection("•••", menu),
                CarCommandSection(nil, [card, .action("Chiudi", "xmark") { $0.state.dismissPanel() }]),
                topBarSection()] + [sideSection(), mapTouchSection()].compactMap { $0 }
    }

    private func showSaveInList(_ place: Place) {
        pushCommands(title: "Salva in un elenco") { [weak self] in
            guard let self = self else { return [] }
            let current = self.state.savedEntry(place)?.list
            let items = SavedList.allCases.map { list -> CarCommand in
                CarCommand.option(list.rawValue, selected: current == list.rawValue, icon: list.icon) {
                    $0.state.save(place, in: list)
                }
            }
            return [CarCommandSection(nil, items)]
        }
    }

    /// "Aggiungi nota": la tastiera di CarPlay fa da campo di testo
    private func editNote(_ place: Place) {
        let current = state.savedEntry(place)?.note
        let input = CarTextInput(current: current,
                                 hint: "La nota è visibile solo a te e salva il luogo nelle tue posizioni.") { [weak self] text in
            guard let self = self else { return }
            if let p = self.state.pinnedPlace { self.state.setNote(text, for: p) } else { self.state.setNote(text, for: place) }
            self.textInput = nil
            self.backToMap()
        }
        textInput = input
        let t = CPSearchTemplate()
        t.delegate = input
        interface?.pushTemplate(t, animated: true, completion: nil)
    }

    // MARK: - Indicazioni

    private func directionsSections() -> [CarCommandSection] {
        var ends: [CarCommand] = []
        let originName = state.origin?.name.isEmpty == false ? state.origin!.name
            : (state.origin == nil ? "La tua posizione" : "Partenza")
        ends.append(.submenu(originName, state.origin == nil ? "location.north.fill" : "circle.circle", detail: "Partenza") {
            $0.openSearch(purpose: .origin)
        })
        if let stop = state.stop {
            ends.append(.info(stop.name.isEmpty ? "Tappa" : stop.name, "smallcircle.filled.circle", detail: "Tappa"))
            ends.append(CarCommand(title: "Rimuovi tappa", icon: "xmark.circle.fill", kind: .setting) {
                $0.state.stop = nil
                $0.state.requestDirections()
            })
        }
        let dest = state.pinnedPlace.map { $0.name.isEmpty ? "Posizione fissata" : $0.name } ?? "Destinazione"
        ends.append(.info(dest, "app:destination", detail: "Destinazione"))
        ends.append(CarCommand(title: "Inverti partenza e destinazione", icon: "arrow.up.arrow.down", kind: .setting) {
            $0.state.swapEnds()
        })
        if state.stop == nil && state.travelMode != .transit {
            ends.append(.submenu("Aggiungi tappa", "plus") { $0.openSearch(purpose: .stop) })
        }

        let departure = state.departure.map { "Partenza: \(Formatters.time.string(from: $0))" } ?? "Parti ora"
        let time = CarCommandSection("Orario", [
            .submenu(departure, "clock") { $0.showDepartureTimes() }
        ])

        let modes = TravelMode.allCases.map { mode -> CarCommand in
            CarCommand.option(mode.title, selected: state.travelMode == mode, icon: mode.icon,
                              detail: state.modeETAs[mode].map { RouteInfo.duration($0) }) {
                $0.state.requestDirections(mode: mode)
            }
        }

        var routes: [CarCommand] = []
        if state.isLoadingRoute {
            routes.append(.info("Calcolo del percorso…", "hourglass"))
        } else if let r = state.route, r.etaOnly {
            routes.append(.info(r.durationText, "tram.fill",
                                detail: "Arrivo alle \(Formatters.time.string(from: r.arrival)) con i mezzi pubblici"))
            routes.append(.action("Linee e orari in Mappe", "tram.fill") { $0.state.openTransitInMaps() })
        } else {
            for (i, r) in state.routes.enumerated() {
                var parts = ["\(state.units.value(r.distance)) \(state.units.shortLabel)"]
                if !r.name.isEmpty { parts.append("via \(r.name)") }
                if r.hasTolls { parts.append("Pedaggi") }
                if r.hasHighways { parts.append("Autostrade") }
                parts.append("Arrivo \(Formatters.time.string(from: r.arrival))")
                if let a = r.advisories.first { parts.append(a) }
                let title = r.durationText + (i == 0 && state.routes.count > 1 ? " · Più veloce" : "")
                routes.append(.option(title, selected: i == state.selectedRoute, detail: parts.joined(separator: " · ")) {
                    $0.state.selectRoute(i)
                })
            }
        }

        var options: [CarCommand] = []
        if state.travelMode == .car {
            options.append(.toggle("Evita pedaggi", "eurosign.circle", isOn: state.routeOptions.avoidTolls) {
                $0.state.routeOptions.avoidTolls.toggle()
                $0.state.requestDirections()
            })
            options.append(.toggle("Evita autostrade", "road.lanes", isOn: state.routeOptions.avoidHighways) {
                $0.state.routeOptions.avoidHighways.toggle()
                $0.state.requestDirections()
            })
        }
        options.append(.submenu("Passaggi", "list.bullet") { $0.showSteps() })
        if let r = state.route, !r.etaOnly {
            options.append(.action("Avvia", "location.north.fill") { $0.state.startNavigation() })
        }
        options.append(.action("Chiudi", "xmark") { $0.state.dismissPanel() })

        return [CarCommandSection("Percorso", ends), time, CarCommandSection("Modalità", modes),
                CarCommandSection("Percorsi", routes), CarCommandSection("Opzioni", options)]
    }

    private func showDepartureTimes() {
        pushCommands(title: "Orario di partenza") { [weak self] in
            guard let self = self else { return [] }
            let current = self.state.departure
            var items: [CarCommand] = [.option("Parti ora", selected: current == nil) {
                $0.state.departure = nil
                $0.state.requestDirections()
            }]
            // ogni 15 minuti per le prossime 3 ore, poi ogni ora fino a 8 ore
            let base = (Date().timeIntervalSince1970 / 900).rounded(.up) * 900
            var times: [Date] = (0..<12).map { Date(timeIntervalSince1970: base + Double($0) * 900) }
            times += (3...8).map { Date(timeIntervalSince1970: base + Double($0) * 3600) }
            let day = DateFormatter()
            day.locale = Locale(identifier: "it_IT")
            day.dateFormat = "EEEE d MMMM"
            for d in times {
                let selected = current.map { abs($0.timeIntervalSince(d)) < 60 } ?? false
                let detail = Calendar.current.isDateInToday(d) ? "Oggi" : day.string(from: d).capitalized
                items.append(CarCommand(title: Formatters.time.string(from: d), detail: detail, icon: "clock",
                                        kind: .action, checked: selected) {
                    $0.state.departure = d
                    $0.state.requestDirections()
                })
            }
            return [CarCommandSection(nil, items)]
        }
    }

    /// Foglio "Passaggi" (StepsSheet)
    func showSteps() {
        pushCommands(title: "Passaggi") { [weak self] in
            guard let self = self, let r = self.state.route else { return [] }
            let navigating = self.state.panel == .navigating
            let p = self.state.progress
            var items: [CarCommand] = []
            if navigating {
                items.append(.info("La tua posizione", "location.fill",
                                   detail: "Prosegui per \(self.state.units.short(p.toManeuver))"))
            }
            for (i, step) in r.steps.enumerated() where !navigating || i >= p.nextStep {
                let detail: String?
                if navigating && !step.isDeparture {
                    detail = "tra \(self.state.units.short(max(0, step.startDistance - p.traveled)))"
                } else {
                    detail = step.distance > 0 ? self.state.units.short(step.distance) : nil
                }
                items.append(.info(step.instruction, ManeuverIcon.symbol(for: step), detail: detail))
            }
            let header = "\(r.durationText) · \(self.state.units.value(r.distance)) \(self.state.units.shortLabel)"
            return [CarCommandSection(header, items)]
        }
    }

    // MARK: - Guida

    private func navigationSections() -> [CarCommandSection] {
        var side: [CarCommand] = []
        if state.tracking == .none {
            side.append(.action("Riposiziona", "location.north.fill") { $0.state.repositionNavigation() })
        }
        side.append(.toggle("Indicazioni vocali", state.voiceMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                            isOn: !state.voiceMuted) { $0.state.voiceMuted.toggle() })
        side.append(.action("Vista dall'alto", "map.fill") { $0.state.showRouteOverview() })
        side.append(.submenu("Percorsi alternativi", "arrow.triangle.branch",
                             detail: state.isLoadingAlternatives ? "Ricerca in corso…" : nil) { $0.requestAlternatives() })
        side.append(.action(state.tracking == .heading ? "Bussola" : "Segui la direzione", locationIcon) {
            $0.state.cycleTracking()
        })

        let p = state.progress
        let eta = Formatters.time.string(from: Date().addingTimeInterval(p.remainingTime))
        let panel: [CarCommand] = [
            .info(RouteInfo.duration(p.remainingTime), "clock", detail: "\(state.units.short(p.remaining)) · arrivo \(eta)"),
            .submenu("Cerca lungo il percorso", "magnifyingglass") { $0.showAlongRoute() },
            .action("Condividi orario di arrivo", "square.and.arrow.up") { $0.shareOnPhone([$0.state.shareETAText]) },
            .submenu("Passaggi", "list.bullet") { $0.showSteps() },
            .action("Termina percorso", "xmark.octagon.fill") { $0.state.endNavigation() }
        ]
        var sections = [CarCommandSection("Pulsanti laterali", side), CarCommandSection("Pannello", panel)]
        if !state.navAlternatives.isEmpty {
            sections.append(CarCommandSection("Sulla mappa", alternativeItems()))
        }
        return sections
    }

    private func alternativeItems() -> [CarCommand] {
        let remaining = state.progress.remainingTime
        return state.navAlternatives.enumerated().map { pair -> CarCommand in
            let i = pair.offset, alt = pair.element
            let diff = (alt.travelTime - remaining) / 60
            let text: String
            if abs(diff) < 1 { text = "Durata simile" }
            else if diff > 0 { text = "\(Int(diff.rounded())) min in più" }
            else { text = "\(Int((-diff).rounded())) min in meno" }
            let detail = alt.name.isEmpty ? alt.durationText : "via \(alt.name) · \(alt.durationText)"
            return .action(text, "arrow.triangle.branch", detail: detail) { $0.state.switchToNavAlternative(i) }
        }
    }

    /// Pulsante "percorsi alternativi" della guida: li calcola (come sul telefono) e poi li elenca
    func requestAlternatives() {
        wantsAlternativesList = true
        if state.navAlternatives.isEmpty { state.showNavAlternatives() } else { alternativesChanged() }
    }

    func alternativesChanged() {
        guard wantsAlternativesList, state.panel == .navigating, !state.navAlternatives.isEmpty else { return }
        wantsAlternativesList = false
        pushCommands(title: "Percorsi alternativi") { [weak self] in
            guard let self = self, !self.state.navAlternatives.isEmpty else { return [] }
            return [CarCommandSection(nil, self.alternativeItems()
                    + [.action("Mantieni il percorso attuale", "xmark") { $0.state.repositionNavigation() }])]
        }
    }

    /// Foglio "Cerca lungo il percorso"
    func showAlongRoute() {
        let base: [(String, String)] = [
            ("Benzinai", "fuelpump.fill"), ("Ristoranti", "fork.knife"), ("Caffè", "cup.and.saucer.fill"),
            ("Supermercati", "cart.fill"), ("Parcheggi", "parkingsign"), ("Ricarica elettrica", "bolt.car.fill")
        ]
        let queries = Prefs.isElectric
            ? base.filter { $0.0 == "Ricarica elettrica" } + base.filter { $0.0 != "Ricarica elettrica" } : base
        pushCommands(title: "Cerca lungo il percorso") { [weak self] in
            guard let self = self else { return [] }
            let items = queries.map { q -> CarCommand in
                CarCommand(title: q.0, detail: self.state.alongRouteQuery == q.0 ? "Ultima ricerca" : nil,
                           icon: q.1, kind: .submenu) { $0.runAlongRoute(q.0) }
            }
            return [CarCommandSection("Scegli cosa cercare lungo il percorso", items)]
        }
    }

    private func runAlongRoute(_ query: String) {
        state.searchAlongRoute(query)
        guard state.isSearchingAlongRoute else { showAlongResults(query); return }
        alongRouteSink = state.$isSearchingAlongRoute.dropFirst().receive(on: DispatchQueue.main)
            .filter { !$0 }.first()
            .sink { [weak self] _ in self?.showAlongResults(query) }
    }

    private func showAlongResults(_ query: String) {
        alongRouteSink = nil
        pushCommands(title: query) { [weak self] in
            guard let self = self else { return [] }
            let results = self.state.alongRouteResults
            guard !results.isEmpty else {
                return [CarCommandSection(nil, [.info("Nessun risultato lungo il percorso", "magnifyingglass")])]
            }
            let items = results.prefix(CarCommandList.limit).map { item -> CarCommand in
                CarCommand.action(item.name ?? "Luogo", "plus.circle.fill",
                                  detail: "Aggiungi · " + Place.formatFull(item.placemark)) { $0.state.addStop(item) }
            }
            return [CarCommandSection(nil, Array(items))]
        }
    }

    // MARK: - Risultati

    private func resultsSections() -> [CarCommandSection] {
        let here = state.location.location
        var rows: [CarCommand] = state.searchResults.map { item -> CarCommand in
            let cat = PlaceLookup.categoryName(item.pointOfInterestCategory)
            var dist = ""
            if let h = here, let l = item.placemark.location { dist = state.units.short(h.distance(from: l)) }
            let detail = [cat, dist, Place.formatFull(item.placemark)].filter { !$0.isEmpty }.joined(separator: " · ")
            // come le righe del pannello Risultati dell'app (senza icona)
            return .action(item.name ?? "Luogo", nil, detail: detail) {
                $0.state.pin(Place(mapItem: item), item: item)
            }
        }
        var controls: [CarCommand] = []
        if state.showSearchArea {
            controls.append(.action("Cerca in questa zona", "arrow.clockwise") { m in
                m.searchFromCar { $0.state.searchThisArea(fromCar: true) }
            })
        }
        controls.append(.action("Chiudi", "xmark") { $0.state.closeResults() })
        if rows.isEmpty { rows = [.info("Nessun risultato", "magnifyingglass")] }
        return [CarCommandSection(nil, controls), CarCommandSection(state.resultsTitle, rows),
                topBarSection()] + [chipsSection(), sideSection(), mapTouchSection()].compactMap { $0 }
    }

    /// Elenco di CarPlay dei risultati mostrati nel pannello Risultati: si scorre e si tocca
    /// (in auto il pannello dell'app non riceve tocchi)
    func showResultsList() {
        pushCommands(title: state.resultsTitle.isEmpty ? "Risultati" : state.resultsTitle) { [weak self] in
            guard let self = self else { return [] }
            let all = self.resultsSections()
            // prima i risultati, poi Cerca in questa zona / Chiudi
            return all.count > 1 ? [all[1], all[0]] : all
        }
    }

    // MARK: - Posizioni salvate

    private func savedSections() -> [CarCommandSection] {
        func shortcut(_ title: String, _ icon: String, _ place: Place?) -> CarCommand {
            guard let p = place else { return .info(title, icon, detail: "Da impostare") }
            return .action(title, icon, detail: "Indicazioni") { $0.state.go(to: p) }
        }
        var top = [shortcut("Casa", "house.fill", state.home), shortcut("Lavoro", "briefcase.fill", state.work)]
        if let p = state.parking {
            top.append(.action("Auto parcheggiata", "car.fill", detail: p.address) { $0.state.pin(p) })
            top.append(CarCommand(title: "Elimina parcheggio", icon: "trash", kind: .setting) { $0.state.parking = nil })
        } else {
            top.append(CarCommand(title: "Salva parcheggio qui", detail: "Ricorda dove hai lasciato l'auto", icon: "car.fill",
                                  kind: .setting) { $0.state.saveParking() })
        }

        var lists: [CarCommand] = []
        if state.saved.isEmpty {
            lists.append(.info("Nessuna posizione salvata", "bookmark.fill", detail: "Salva la tua posizione usando l'icona \"Pin\"!"))
        } else {
            lists.append(.submenu("Tutti", "bookmark.fill", detail: "\(state.saved.count)") { $0.showSavedList(nil) })
            for l in SavedList.allCases {
                let n = state.saved.filter { $0.list == l.rawValue }.count
                lists.append(.submenu(l.rawValue, l.icon, detail: "\(n)") { $0.showSavedList(l) })
            }
        }
        return [CarCommandSection("Posizioni salvate", top), CarCommandSection("Elenchi", lists),
                CarCommandSection(nil, [.action("Chiudi", "xmark") { $0.state.panel = .none }]),
                topBarSection()] + [sideSection(), mapTouchSection()].compactMap { $0 }
    }

    private func showSavedList(_ filter: SavedList?) {
        pushCommands(title: filter?.rawValue ?? "Tutti") { [weak self] in
            guard let self = self else { return [] }
            let places = filter.map { f in self.state.saved.filter { $0.list == f.rawValue } } ?? self.state.saved
            let open = places.map { place -> CarCommand in
                CarCommand.action(place.name.isEmpty ? "Posizione" : place.name, "app:destination",
                                  detail: place.note ?? place.address) { $0.state.pin(place) }
            }
            let delete = places.map { place -> CarCommand in
                CarCommand(title: place.name.isEmpty ? "Posizione" : place.name, detail: "Elimina", icon: "trash",
                           kind: .setting) { m in m.state.saved.removeAll { $0.id == place.id } }
            }
            if open.isEmpty { return [CarCommandSection(nil, [.info("Nessuna posizione in questo elenco", "bookmark")])] }
            return [CarCommandSection(nil, open), CarCommandSection("Elimina", delete)]
        }
    }

    // MARK: - La tua posizione

    private func myLocationSections() -> [CarCommandSection] {
        var head: [CarCommand] = []
        if let l = state.location.location {
            var detail = String(format: "%.5f, %.5f", l.coordinate.latitude, l.coordinate.longitude)
            if l.horizontalAccuracy > 0 { detail += " · precisione \(state.units.short(l.horizontalAccuracy))" }
            head.append(.info(state.location.placeName, "location.fill", detail: detail))
        }
        var actions: [CarCommand] = [
            CarCommand(title: state.parking != nil ? "Parcheggio salvato" : "Salva parcheggio", icon: "parkingsign",
                       kind: .setting) { $0.state.saveParking() }
        ]
        if let l = state.location.location {
            let here = Place(name: "La mia posizione", address: state.location.placeName, coordinate: l.coordinate)
            actions.append(.action("Condividi posizione", "square.and.arrow.up") {
                $0.shareOnPhone([ShareLinks.url(for: here)])
            })
            actions.append(.action("Calibra", "safari") { $0.showCalibration() })
            actions.append(CarCommand(title: "Salva", icon: "bookmark", kind: .setting) { m in
                Geocoder.reverse(l.coordinate) { address in
                    var place = here
                    place.address = address
                    place.name = address.components(separatedBy: ",").first ?? "La mia posizione"
                    m.state.toggleSave(place)
                }
            })
        } else {
            actions.append(.action("Calibra", "safari") { $0.showCalibration() })
        }
        let electric = Prefs.isElectric
        let nearby: [CarCommand] = [("Ristoranti", "fork.knife"), ("Caffè", "cup.and.saucer.fill"),
                                    (electric ? "Ricarica elettrica" : "Benzina", electric ? "bolt.car.fill" : "fuelpump.fill"),
                                    ("Supermercati", "cart.fill"), ("Farmacie", "pills.fill"), ("Bancomat", "creditcard.fill")]
            .map { item -> CarCommand in .action(item.0, item.1) { m in m.searchFromCar { $0.state.searchCategory(item.0, fromCar: true) } } }
        return [CarCommandSection("La tua posizione", head + actions),
                CarCommandSection("Nelle vicinanze", nearby),
                CarCommandSection(nil, [.action("Chiudi", "xmark") { $0.state.dismissPanel() }]),
                topBarSection()] + [sideSection()].compactMap { $0 }
    }

    /// Foglio "Calibra la bussola"
    private func showCalibration() {
        let a = state.location.compassAccuracy
        let level: String
        if a < 0 { level = "Non disponibile" } else if a <= 15 { level = "Alta" } else if a <= 35 { level = "Media" } else { level = "Bassa" }
        alert("Calibra la bussola. Inclina e muovi il telefono disegnando un 8 finché la precisione diventa alta. Precisione bussola: \(level)")
    }

    // MARK: - Misura distanza

    private func measureSections() -> [CarCommandSection] {
        [CarCommandSection("Misura distanza", [
            .info("Distanza totale", "ruler", detail: state.units.short(state.measureDistance)),
            CarCommand(title: "Annulla", icon: "arrow.uturn.backward", kind: .setting) { $0.state.undoMeasurePoint() },
            CarCommand(title: "Aggiungi punto", icon: "plus", kind: .setting) { $0.state.addMeasurePoint(fromCar: true) },
            .action("Chiudi", "xmark") { $0.state.stopMeasuring() },
            .info("Sposta la mappa per posizionare il mirino sul punto successivo.", "scope")
        ])]
    }

    // MARK: - Mappa: livelli, temi, luoghi toccati

    /// Foglio "Livelli"
    func showLayers() {
        pushCommands(title: "Livelli") {
            let sat = Prefs.bool(Prefs.layerSatellite, default: false)
            let transit = Prefs.bool(Prefs.layerTransit, default: false)
            let bike = Prefs.bool(Prefs.layerBike, default: false)
            func set(_ key: String, _ value: Bool) -> (CarPlayManager) -> Void {
                { m in
                    UserDefaults.standard.set(value, forKey: key)
                    m.state.map.applyLayers()
                }
            }
            return [
                CarCommandSection("Tipo di mappa", [
                    .option("Tema", selected: !sat, icon: "map.fill", set(Prefs.layerSatellite, false)),
                    .option("Satellite", selected: sat, icon: "globe.europe.africa.fill", set(Prefs.layerSatellite, true))
                ]),
                CarCommandSection("Dettagli della mappa", [
                    .toggle("Trasporti pubblici", "tram.fill", isOn: transit, set(Prefs.layerTransit, !transit)),
                    .toggle("Ciclabili", "bicycle", isOn: bike, set(Prefs.layerBike, !bike))
                ])
            ]
        }
    }

    /// Selezione mappa (il globo): sceglie il tema, come "Continua" sul telefono
    func showThemes() {
        pushCommands(title: "Selezione mappa") { [weak self] in
            guard let self = self else { return [] }
            let items = Themes.all.enumerated().map { pair -> CarCommand in
                CarCommand(title: pair.element.name, detail: pair.offset == self.state.themeIndex ? "Tema attuale" : nil,
                           icon: "globe.europe.africa.fill", kind: .action,
                           checked: pair.offset == self.state.themeIndex) { m in
                    m.state.themeIndex = pair.offset
                    m.state.showMapSelection = false
                }
            }
            return [CarCommandSection(nil, items)]
        }
    }

    /// Luoghi sotto il centro della mappa dell'auto (sul telefono: toccare l'icona di un luogo)
    func showPOIsAtCenter() {
        pushCommands(title: "Luoghi qui") { [weak self] in
            guard let self = self, let m = self.carMapView else { return [] }
            let c = m.convert(m.centerCoordinate, toPointTo: m)
            let feats = m.visibleFeatures(in: CGRect(x: c.x - 90, y: c.y - 90, width: 180, height: 180),
                                          styleLayerIdentifiers: ["poi"])
            var seen = Set<String>()
            var items: [CarCommand] = []
            for f in feats {
                guard let name = (f.attribute(forKey: "name:it") as? String) ?? (f.attribute(forKey: "name") as? String),
                      !seen.contains(name) else { continue }
                seen.insert(name)
                let coord = f.coordinate
                items.append(.action(name, "mappin.circle.fill") { $0.state.openPOI(name: name, coordinate: coord) })
            }
            if items.isEmpty {
                return [CarCommandSection(nil, [.info("Nessun luogo al centro della mappa", "mappin.slash",
                                                      detail: "Sposta la mappa con le frecce o col dito")])]
            }
            return [CarCommandSection("Scegli un luogo", items)]
        }
    }
}

/// Campo di testo per le note: la tastiera di CarPlay, la prima riga salva quello che hai scritto
@MainActor
final class CarTextInput: NSObject, CPSearchTemplateDelegate {
    private let current: String?
    private let hint: String
    private let onSave: (String) -> Void
    private var text = ""
    /// la nota viene salvata una volta sola (tocco sulla riga o delegato della ricerca)
    private var finished = false

    init(current: String?, hint: String, onSave: @escaping (String) -> Void) {
        self.current = current
        self.hint = hint
        self.onSave = onSave
        self.text = current ?? ""
    }

    private func rows() -> [CPListItem] {
        let save = CPListItem(text: "Salva", detailText: text.isEmpty ? hint : text, image: CarIcons.list("note.text"))
        save.userInfo = "save"
        save.handler = { [weak self] _, done in
            done()
            self?.finish(delete: false)
        }
        var out = [save]
        if current != nil {
            let delete = CPListItem(text: "Elimina nota", detailText: current, image: CarIcons.list("trash"))
            delete.userInfo = "delete"
            delete.handler = { [weak self] _, done in
                done()
                self?.finish(delete: true)
            }
            out.append(delete)
        }
        return out
    }

    func searchTemplate(_ searchTemplate: CPSearchTemplate, updatedSearchText searchText: String,
                        completionHandler: @escaping ([CPListItem]) -> Void) {
        text = searchText
        completionHandler(rows())
    }

    func searchTemplate(_ searchTemplate: CPSearchTemplate, selectedResult item: CPListItem,
                        completionHandler: @escaping () -> Void) {
        completionHandler()
        finish(delete: (item.userInfo as? String) == "delete")
    }

    func searchTemplateSearchButtonPressed(_ searchTemplate: CPSearchTemplate) {
        finish(delete: false)
    }

    private func finish(delete: Bool) {
        guard !finished else { return }
        finished = true
        onSave(delete ? "" : text)
    }
}
