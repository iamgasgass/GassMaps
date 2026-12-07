import UIKit
import CarPlay
import MapKit
import MapLibre
import StoreKit
import UserNotifications

/// Schermata Cerca e Impostazioni del telefono, su CarPlay: stesse sezioni, stesse righe, stesse funzioni.
extension CarPlayManager {

    // MARK: - Cerca (SearchScreen)

    /// Apre la ricerca come la barra del telefono (destinazione) o i pulsanti Partenza / "+" delle indicazioni
    func openSearch(purpose: SearchPurpose) {
        state.searchPurpose = purpose
        // zona di ricerca: l'area visibile sulla mappa dell'auto, altrimenti la posizione (come il telefono)
        search.userLocation = state.location.location
        let target = state.targetMap(fromCar: true)
        if let r = target.visibleRegion, r.span.latitudeDelta < 3 {
            search.region = MKCoordinateRegion(center: r.center,
                                               span: MKCoordinateSpan(latitudeDelta: max(r.span.latitudeDelta, 0.05),
                                                                      longitudeDelta: max(r.span.longitudeDelta, 0.05)))
        } else if let c = state.location.location?.coordinate ?? target.centerCoordinate {
            search.region = MKCoordinateRegion(center: c, latitudinalMeters: 40_000, longitudinalMeters: 40_000)
        }
        let title: String
        switch purpose {
        case .origin: title = "Scegli il punto di partenza"
        case .stop: title = "Aggiungi una tappa"
        case .destination: title = "Cerca"
        }
        pushCommands(title: title) { [weak self] in self?.searchSections() ?? [] }
    }

    private func searchSections() -> [CarCommandSection] {
        let purpose = state.searchPurpose
        var field: [CarCommand] = [
            .submenu(purpose == .origin ? "Partenza" : (purpose == .stop ? "Aggiungi tappa" : "Cerca"), "magnifyingglass",
                     detail: "Scrivi un luogo o un indirizzo") { $0.openKeyboard() },
            .submenu("Ricerca vocale", "mic.fill", detail: "Parla, GassMaps cerca") { $0.startVoice() }
        ]
        if purpose == .origin, state.location.location != nil {
            field.append(.action("La tua posizione", "location.fill", detail: "Posizione in tempo reale") { m in
                m.state.searchPurpose = .destination
                m.state.origin = nil
                m.state.requestDirections()
            })
        }
        func shortcut(_ title: String, _ icon: String, _ place: Place?) -> CarCommand {
            guard let p = place else { return .info(title, icon, detail: "Da impostare") }
            return .action(title, icon, detail: p.address) { m in
                if m.state.searchPurpose == .destination { m.state.go(to: p) } else { m.state.choose(p) }
            }
        }
        var sections = [CarCommandSection(nil, field),
                        CarCommandSection(nil, [shortcut("Casa", "house.fill", state.home),
                                                shortcut("Lavoro", "briefcase.fill", state.work)])]
        if !state.history.isEmpty {
            var history: [CarCommand] = state.history.map { place -> CarCommand in
                .action(place.name.isEmpty ? "Posizione" : place.name, "app:result", detail: place.address) { m in
                    m.state.addToHistory(place)
                    m.state.choose(place)
                }
            }
            history.append(CarCommand(title: "Cancella", detail: "Cancella la cronologia", kind: .setting) { $0.state.history = [] })
            sections.append(CarCommandSection("Cronologia", history))
        }
        if purpose == .destination {
            sections.append(CarCommandSection("Trova nelle vicinanze", SearchService.nearbyCategories.map { category -> CarCommand in
                .action(category, "magnifyingglass") { m in m.searchFromCar { $0.state.searchCategory(category, fromCar: true) } }
            }))
        }
        return sections
    }

    /// Tastiera di CarPlay con i suggerimenti (stesso motore della ricerca del telefono)
    private func openKeyboard() {
        let t = CPSearchTemplate()
        t.delegate = self
        interface?.pushTemplate(t, animated: true, completion: nil)
    }

    func deliverCompletions() {
        guard let handler = searchHandler else { return }
        searchHandler = nil
        let items: [CPListItem] = search.completions.prefix(CarCommandList.limit).map { c in
            // righe come quelle della ricerca dell'app (goccia blu)
            let it = CPListItem(text: c.title, detailText: c.subtitle, image: CarIcons.list("app:result"))
            it.userInfo = c
            // tocco sulla riga: apre il luogo (come toccare il suggerimento nella ricerca dell'app)
            it.handler = { [weak self] _, done in
                guard let self = self else { done(); return }
                self.openCompletion(c, done: done)
            }
            return it
        }
        handler(items)
    }

    /// Invio: un risultato → scheda del luogo, più risultati → elenco sulla mappa (come il telefono)
    private func submitSearch() {
        let q = search.query
        guard !q.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        search.searchAll { [weak self] items in
            guard let self = self else { return }
            if self.state.searchPurpose != .destination, let item = items.first {
                self.state.select(mapItem: item)
            } else if items.count == 1, let item = items.first {
                self.state.select(mapItem: item)
            } else if !items.isEmpty {
                self.pendingCarResults = true       // elenco dei risultati da scorrere e toccare
                self.state.showResults(items, title: q)
            } else {
                self.alert("Nessun risultato per \"\(q)\"")
                return
            }
            self.backToMap()
        }
    }

    // MARK: Ricerca vocale (il microfono della barra di ricerca)

    func startVoice() {
        guard let ic = interface else { return }
        let listening = CPVoiceControlState(identifier: "listening", titleVariants: ["Ti ascolto…"],
                                            image: CarIcons.button("mic.fill", color: UIColor(hex: 0x2F8CFF), size: 60), repeats: true)
        let t = CPVoiceControlTemplate(voiceControlStates: [listening])
        voiceTemplate = t
        ic.presentTemplate(t, animated: true) { [weak self] _, _ in
            self?.voice.start { text in
                guard let self = self else { return }
                self.closeVoice()
                let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !q.isEmpty else { return }
                self.search.query = q
                self.submitSearch()
            }
        }
    }

    func closeVoice() {
        guard voiceTemplate != nil else { return }
        voiceTemplate = nil
        voice.stop(deliver: false)
        interface?.dismissTemplate(animated: true, completion: nil)
    }

    // MARK: - Impostazioni (SettingsScreen)

    func showSettings() {
        pushCommands(title: "Impostazioni") {
            [CarCommandSection(nil, [
                .submenu("App e display", "map", detail: "Tema, controlli della mappa, accessibilità") { $0.showDisplaySettings() },
                .submenu("Navigazione", "location.north", detail: "In auto, a piedi, con i mezzi di trasporto") { $0.showNavigationSettings() },
                .submenu("I tuoi veicoli", "car", detail: "Tipo di motore, veicoli connessi") { $0.showVehicleSettings() },
                .submenu("Posizione e privacy", "mappin.and.ellipse", detail: "Spostamenti, Cronologia di GassMaps, profilo") { $0.showPrivacySettings() },
                .submenu("Mappe offline", "icloud.slash", detail: "Opzioni di download, aggiornamenti") { $0.showOfflineSettings() },
                .submenu("Notifiche", "bell", detail: "Promemoria, consigli") { $0.showNotificationSettings() },
                .submenu("Informazioni e termini", "checkmark.shield") { $0.showAboutSettings() }
            ])]
        }
    }

    private func pref(_ key: String, _ def: Bool) -> Bool { Prefs.bool(key, default: def) }

    private func setPref(_ key: String, _ value: Any) -> (CarPlayManager) -> Void {
        { _ in UserDefaults.standard.set(value, forKey: key) }
    }

    private func showDisplaySettings() {
        pushCommands(title: "App e display") { [weak self] in
            guard let self = self else { return [] }
            let compass = self.pref(Prefs.showCompass, true), scale = self.pref(Prefs.showScale, false)
            let tilt = self.pref(Prefs.tilt3D, true), haptics = self.pref(Prefs.haptics, true)
            return [
                CarCommandSection("Tema", [
                    .submenu("Tema della mappa", "globe.europe.africa", detail: self.state.theme.name) { $0.showThemes() },
                    .submenu("Icona app", "app.badge") { $0.showAppIcons() }
                ]),
                CarCommandSection("Controlli della mappa", [
                    .submenu("Unità di distanza", "ruler", detail: self.state.units.title) { $0.showUnits() },
                    .toggle("Mostra bussola", "location.north.circle", isOn: compass, detail: "Compare quando ruoti la mappa",
                            self.setPref(Prefs.showCompass, !compass)),
                    .toggle("Mostra scala", "ruler.fill", isOn: scale, detail: "Barra della scala durante lo zoom",
                            self.setPref(Prefs.showScale, !scale)),
                    .toggle("Vista inclinata 3D", "view.3d", isOn: tilt, detail: "Inclinazione propria di ogni tema",
                            self.setPref(Prefs.tilt3D, !tilt))
                ]),
                CarCommandSection("Accessibilità", [
                    .toggle("Feedback aptico", "hand.tap", isOn: haptics, detail: "Vibrazione leggera ai tocchi sulla mappa",
                            self.setPref(Prefs.haptics, !haptics)),
                    CarCommand(title: "Impostazioni di accessibilità", detail: "Si aprono sull'iPhone", icon: "accessibility",
                               kind: .setting) { m in
                        if let url = URL(string: UIApplication.openSettingsURLString) { m.open(url) }
                    }
                ])
            ]
        }
    }

    private func showUnits() {
        pushCommands(title: "Unità di distanza") { [weak self] in
            guard let self = self else { return [] }
            return [CarCommandSection(nil, DistanceUnit.allCases.map { u -> CarCommand in
                .option(u.title, selected: self.state.units == u) { $0.state.units = u }
            })]
        }
    }

    private func showAppIcons() {
        pushCommands(title: "Icona app") {
            let current = UIApplication.shared.alternateIconName
            let options: [(String?, String)] = [(nil, "Classica"), ("AppIconLight", "Chiara"), ("AppIconNeon", "Neon")]
            return [CarCommandSection(nil, options.map { opt -> CarCommand in
                .option(opt.1, selected: current == opt.0, icon: "app.badge") { _ in
                    UIApplication.shared.setAlternateIconName(opt.0) { _ in }
                }
            })]
        }
    }

    private func showNavigationSettings() {
        pushCommands(title: "Navigazione") { [weak self] in
            guard let self = self else { return [] }
            let st = self.state
            let volume = Prefs.double(Prefs.voiceVolume, default: 0.8)
            let rate = Prefs.double(Prefs.voiceRate, default: 1.0)
            let speed = self.pref(Prefs.showSpeed, true), awake = self.pref(Prefs.keepAwake, true)
            let modeRaw = UserDefaults.standard.string(forKey: Prefs.defaultMode) ?? TravelMode.car.rawValue
            let volumes: [(Double, String)] = [(0.45, "Più basso"), (0.8, "Normale"), (1.0, "Più alto")]
            let rates: [(Double, String)] = [(0.85, "Lenta"), (1.0, "Normale"), (1.15, "Veloce")]
            return [
                CarCommandSection("Guida vocale", [
                    .toggle("Indicazioni vocali", "speaker.wave.2", isOn: !st.voiceMuted) { $0.state.voiceMuted.toggle() },
                    .submenu("Volume della guida", "speaker.wave.3",
                             detail: volumes.first { $0.0 == volume }?.1) { $0.showChoice("Volume della guida", volumes, current: volume, key: Prefs.voiceVolume) },
                    .submenu("Velocità della voce", "metronome",
                             detail: rates.first { $0.0 == rate }?.1) { $0.showChoice("Velocità della voce", rates, current: rate, key: Prefs.voiceRate) },
                    CarCommand(title: "Prova la voce", icon: "play.circle", kind: .setting) { _ in
                        VoiceGuide.shared.speak("Tra 200 metri, svolta a destra.")
                    }
                ]),
                CarCommandSection("In auto", [
                    .toggle("Evita autostrade", "road.lanes", isOn: st.routeOptions.avoidHighways) { $0.state.routeOptions.avoidHighways.toggle() },
                    .toggle("Evita pedaggi", "eurosign.circle", isOn: st.routeOptions.avoidTolls) { $0.state.routeOptions.avoidTolls.toggle() },
                    .toggle("Tachimetro", "gauge.with.needle", isOn: speed, detail: "Mostra la velocità durante la navigazione",
                            self.setPref(Prefs.showSpeed, !speed)),
                    .toggle("Mantieni lo schermo acceso", "sun.max", isOn: awake, detail: "Durante la navigazione",
                            self.setPref(Prefs.keepAwake, !awake))
                ]),
                CarCommandSection("A piedi e con i mezzi di trasporto", [
                    .submenu("Modalità predefinita", "figure.walk",
                             detail: TravelMode(rawValue: modeRaw)?.title) { m in
                        m.pushCommands(title: "Modalità predefinita") {
                            let now = UserDefaults.standard.string(forKey: Prefs.defaultMode) ?? TravelMode.car.rawValue
                            return [CarCommandSection(nil, TravelMode.allCases.map { mode -> CarCommand in
                                .option(mode.title, selected: now == mode.rawValue, icon: mode.icon) { _ in
                                    UserDefaults.standard.set(mode.rawValue, forKey: Prefs.defaultMode)
                                }
                            })]
                        }
                    }
                ])
            ]
        }
    }

    /// Menu di scelta delle impostazioni numeriche (volume, velocità della voce, ore del promemoria)
    private func showChoice<T: Equatable>(_ title: String, _ options: [(T, String)], current: T, key: String) {
        pushCommands(title: title) {
            let now = (UserDefaults.standard.object(forKey: key) as? T) ?? current
            return [CarCommandSection(nil, options.map { opt -> CarCommand in
                .option(opt.1, selected: opt.0 == now) { _ in UserDefaults.standard.set(opt.0, forKey: key) }
            })]
        }
    }

    private func showVehicleSettings() {
        pushCommands(title: "I tuoi veicoli") {
            let engine = UserDefaults.standard.string(forKey: Prefs.engine) ?? "gas"
            let avatar = UserDefaults.standard.integer(forKey: Prefs.avatar)
            let engines: [(String, String, String)] = [
                ("gas", "Benzina", "fuelpump"), ("diesel", "Diesel", "fuelpump.fill"), ("electric", "Elettrico", "bolt.car"),
                ("hybrid", "Ibrido", "leaf"), ("plugin", "Ibrido plug-in", "powerplug")
            ]
            return [
                CarCommandSection("Tipo di motore", engines.map { e -> CarCommand in
                    .option(e.1, selected: engine == e.0, icon: e.2) { _ in UserDefaults.standard.set(e.0, forKey: Prefs.engine) }
                }),
                CarCommandSection("Avatar di guida", [
                    .option("Default", selected: avatar == 0, icon: "location.north.fill") { _ in
                        UserDefaults.standard.set(0, forKey: Prefs.avatar)
                    },
                    .option("Alternative", selected: avatar == 1, icon: "location.circle.fill") { _ in
                        UserDefaults.standard.set(1, forKey: Prefs.avatar)
                    }
                ]),
                CarCommandSection("Veicoli connessi", [.info("CarPlay", "carplay", detail: "Disponibile")])
            ]
        }
    }

    private func showPrivacySettings() {
        pushCommands(title: "Posizione e privacy") { [weak self] in
            guard let self = self else { return [] }
            let st = self.state
            let auth: String
            switch st.location.authorization {
            case .authorizedAlways: auth = "Sempre"
            case .authorizedWhenInUse: auth = "Mentre usi l'app"
            case .denied: auth = "Negata"
            case .restricted: auth = "Limitata"
            default: auth = "Non ancora richiesta"
            }
            let acc = st.location.accuracy > 0 ? " · ±\(Int(st.location.accuracy)) m" : ""
            let history = self.pref(Prefs.saveHistory, true)
            func remove(_ title: String, _ icon: String, _ place: Place?, _ clear: @escaping (CarPlayManager) -> Void) -> CarCommand {
                guard let p = place else { return .info(title, icon, detail: "Imposta dal menu ••• di un luogo") }
                return CarCommand(title: title, detail: "\(p.address) · Rimuovi", icon: icon, kind: .setting, perform: clear)
            }
            return [
                CarCommandSection("Posizione", [
                    .info("Accesso alla posizione", "location", detail: auth + acc),
                    CarCommand(title: "Impostazioni di localizzazione di iOS", detail: "Si aprono sull'iPhone", icon: "gearshape",
                               kind: .setting) { m in
                        if let url = URL(string: UIApplication.openSettingsURLString) { m.open(url) }
                    }
                ]),
                CarCommandSection("Spostamenti", [
                    st.explored.isEmpty
                        ? CarCommand.info("Luoghi esplorati", "figure.walk.motion", detail: "0 luoghi raggiunti")
                        : CarCommand(title: "Luoghi esplorati", detail: "\(st.explored.count) luoghi raggiunti · Azzera",
                                     icon: "figure.walk.motion", kind: .setting) { $0.state.explored = [] },
                    remove("Parcheggio salvato", "car", st.parking) { $0.state.parking = nil }
                ]),
                CarCommandSection("Cronologia di GassMaps", [
                    .toggle("Salva la cronologia delle ricerche", "clock.arrow.circlepath", isOn: history,
                            self.setPref(Prefs.saveHistory, !history)),
                    st.history.isEmpty
                        ? CarCommand.info("Ricerche recenti", "clock", detail: "0 elementi")
                        : CarCommand(title: "Ricerche recenti", detail: "\(st.history.count) elementi · Elimina", icon: "clock",
                                     kind: .setting) { $0.state.history = [] }
                ]),
                CarCommandSection("Profilo", [
                    remove("Casa", "house", st.home) { $0.state.home = nil },
                    remove("Lavoro", "briefcase", st.work) { $0.state.work = nil },
                    .info("Posizioni salvate", "bookmark", detail: "\(st.saved.count) luoghi")
                ]),
                CarCommandSection(nil, [
                    CarCommand(title: "Cancella i miei dati", icon: "trash.fill", kind: .setting) { m in
                        m.alert("Cancellare tutti i tuoi dati? Posizioni salvate, cronologia e luoghi esplorati verranno eliminati.",
                                actions: [("Cancella i miei dati", .destructive, { $0.state.deleteAllData() })])
                    }
                ])
            ]
        }
    }

    private func showOfflineSettings() {
        let offline = OfflineMaps.shared
        offline.reload()
        pushCommands(title: "Mappe offline") { [weak self] in
            guard let self = self else { return [] }
            var mine: [CarCommand] = [
                CarCommand(title: "Scarica la zona visibile", detail: "Zona visibile sulla mappa dell'auto · \(self.state.theme.name)",
                           icon: "arrow.down.circle", kind: .setting) { m in
                    offline.downloadVisibleArea(state: m.state, fromCar: true)
                }
            ]
            for item in offline.items {
                mine.append(CarCommand(title: item.name, detail: "\(item.detail) · Elimina",
                                       icon: item.complete ? "checkmark.circle.fill" : "icloud.and.arrow.down",
                                       kind: .setting) { m in
                    m.alert("Eliminare \(item.name)?", actions: [("Elimina", .destructive, { _ in offline.remove(item) })])
                })
            }
            if let err = offline.error { mine.append(.info(err, "exclamationmark.triangle")) }
            return [
                CarCommandSection("Le tue mappe offline", mine),
                CarCommandSection("Aggiornamenti", [
                    CarCommand(title: "Aggiorna le mappe offline", icon: "arrow.triangle.2.circlepath", kind: .setting) { _ in
                        offline.refreshAll()
                    },
                    CarCommand(title: "Svuota la cache delle mappe", icon: "internaldrive", kind: .setting) { m in
                        MLNOfflineStorage.shared.clearAmbientCache { _ in
                            DispatchQueue.main.async { m.alert("Cache svuotata") }
                        }
                    }
                ])
            ]
        }
    }

    private func showNotificationSettings() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let denied = settings.authorizationStatus == .denied
            DispatchQueue.main.async { [weak self] in
                self?.pushCommands(title: "Notifiche") {
                    let reminder = Prefs.bool(Prefs.parkingReminder, default: false)
                    let tips = Prefs.bool(Prefs.tips, default: false)
                    let hours = UserDefaults.standard.object(forKey: Prefs.parkingHours) as? Int ?? 2
                    let hourOptions: [(Int, String)] = [(1, "1 ora"), (2, "2 ore"), (3, "3 ore"), (4, "4 ore"), (8, "8 ore")]
                    var sections: [CarCommandSection] = []
                    if denied {
                        sections.append(CarCommandSection(nil, [
                            CarCommand(title: "Notifiche disattivate", detail: "Attivale nelle Impostazioni di iOS", icon: "bell.slash",
                                       kind: .setting) { m in
                                if let url = URL(string: UIApplication.openSettingsURLString) { m.open(url) }
                            }
                        ]))
                    }
                    var promemoria: [CarCommand] = [
                        .toggle("Promemoria parcheggio", "parkingsign.circle", isOn: reminder,
                                detail: "Avviso dopo aver salvato dove hai lasciato l'auto") { _ in
                            UserDefaults.standard.set(!reminder, forKey: Prefs.parkingReminder)
                            if !reminder { Notifier.requestPermission() }
                        }
                    ]
                    if reminder {
                        promemoria.append(.submenu("Avvisami dopo", "timer", detail: hourOptions.first { $0.0 == hours }?.1) { m in
                            m.showChoice("Avvisami dopo", hourOptions, current: hours, key: Prefs.parkingHours)
                        })
                    }
                    sections.append(CarCommandSection("Promemoria", promemoria))
                    sections.append(CarCommandSection("Consigli", [
                        .toggle("Consigli per esplorare", "lightbulb", isOn: tips) { _ in
                            UserDefaults.standard.set(!tips, forKey: Prefs.tips)
                            if !tips { Notifier.requestPermission { Notifier.scheduleTips() } } else { Notifier.cancelTips() }
                        }
                    ]))
                    return sections
                }
            }
        }
    }

    private func showAboutSettings() {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        pushCommands(title: "Informazioni e termini") {
            [
                CarCommandSection(nil, [
                    .info("Versione", "info.circle", detail: "\(v) (\(b))"),
                    CarCommand(title: "Termini di servizio", detail: "Si aprono sull'iPhone", icon: "doc.text", kind: .setting) {
                        $0.open(AppConfig.termsURL)
                    },
                    CarCommand(title: "Informativa sulla privacy", detail: "Si apre sull'iPhone", icon: "checkmark.shield",
                               kind: .setting) { $0.open(AppConfig.privacyURL) },
                    .submenu("Note legali e dati della mappa", "text.book.closed") { m in
                        m.pushCommands(title: "Note legali") {
                            [CarCommandSection("Dati della mappa", [
                                .info("© OpenStreetMap contributors", nil, detail: "Dati cartografici, licenza ODbL"),
                                .info("OpenFreeMap", nil, detail: "Tile vettoriali gratuiti"),
                                .info("Esri World Imagery", nil, detail: "Immagini satellitari del tema Street Heat © Esri, Maxar, Earthstar Geographics")
                             ]),
                             CarCommandSection("Software", [
                                .info("MapLibre Native", nil, detail: "Rendering della mappa, licenza BSD-2-Clause"),
                                .info("Apple MapKit", nil, detail: "Ricerca, indirizzi e percorsi")
                             ])]
                        }
                    }
                ]),
                CarCommandSection("GassMaps", [
                    CarCommand(title: "Valuta l'app", icon: "star", kind: .setting) { $0.requestReviewOnPhone() },
                    CarCommand(title: "Condividi", icon: "square.and.arrow.up", kind: .setting) {
                        $0.shareOnPhone([AppConfig.shareText, AppConfig.shareURL])
                    },
                    CarCommand(title: "Unisciti alla community Discord", icon: "gamecontroller", kind: .setting) {
                        $0.open(AppConfig.discordURL)
                    },
                    CarCommand(title: "Contattaci", icon: "envelope", kind: .setting) { m in
                        if let url = URL(string: "mailto:\(AppConfig.contactEmail)") { m.open(url) }
                    },
                    CarCommand(title: "Ripristina acquisti", icon: "clock.arrow.circlepath", kind: .setting) { m in
                        Task { @MainActor in
                            do {
                                try await AppStore.sync()
                                m.alert("Acquisti ripristinati.")
                            } catch {
                                m.alert("Nessun acquisto da ripristinare.")
                            }
                        }
                    }
                ])
            ]
        }
    }
}

// MARK: - Tastiera di ricerca (CPSearchTemplate)

extension CarPlayManager: CPSearchTemplateDelegate {
    func searchTemplate(_ searchTemplate: CPSearchTemplate, updatedSearchText searchText: String,
                        completionHandler: @escaping ([CPListItem]) -> Void) {
        searchHandler?([])
        searchHandler = nil
        guard !searchText.trimmingCharacters(in: .whitespaces).isEmpty else {
            search.query = ""
            completionHandler([])
            return
        }
        searchHandler = completionHandler
        search.query = searchText
    }

    /// Suggerimento scelto: come sceglierlo nella ricerca del telefono
    /// (ricerche generiche → elenco sulla mappa, indirizzi e luoghi → scheda, oppure partenza/tappa)
    func searchTemplate(_ searchTemplate: CPSearchTemplate, selectedResult item: CPListItem,
                        completionHandler: @escaping () -> Void) {
        guard let completion = item.userInfo as? MKLocalSearchCompletion else { completionHandler(); return }
        openCompletion(completion, done: completionHandler)
    }

    /// Apre un suggerimento: ricerche generiche → elenco dei risultati (da scorrere e toccare),
    /// indirizzi e luoghi → scheda del luogo, oppure partenza/tappa (come nella ricerca dell'app)
    func openCompletion(_ completion: MKLocalSearchCompletion, done: @escaping () -> Void) {
        if openingCompletion === completion { done(); return }     // già in apertura
        openingCompletion = completion
        search.resolveAll(completion) { [weak self] items, isQuery in
            done()
            guard let self = self else { return }
            self.openingCompletion = nil
            if isQuery && items.count > 1 && self.state.searchPurpose == .destination {
                self.pendingCarResults = true       // elenco dei risultati da scorrere e toccare
                self.state.showResults(items, title: completion.title)
            } else if let item = items.first {
                self.state.select(mapItem: item)
            } else {
                self.alert("Luogo non trovato")
                return
            }
            self.backToMap()
        }
    }

    /// Tasto "Cerca" della tastiera: come l'invio sul telefono
    func searchTemplateSearchButtonPressed(_ searchTemplate: CPSearchTemplate) {
        submitSearch()
    }
}
