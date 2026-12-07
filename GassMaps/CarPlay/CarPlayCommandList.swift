import UIKit
import CarPlay

/// Un pulsante dell'app riportato in un elenco di CarPlay: stesso nome, stessa icona, stessa funzione.
struct CarCommand {
    enum Kind {
        /// esegue l'azione e torna alla schermata di GassMaps (come toccare il pulsante sul telefono)
        case action
        /// apre un altro elenco (menu, foglio o pagina del telefono)
        case submenu
        /// interruttore o scelta: resta nell'elenco, che si aggiorna
        case setting
        /// solo informazione (riga del telefono senza azione)
        case info
    }

    var title: String
    var detail: String? = nil
    var icon: String? = nil
    var kind: Kind = .action
    /// segno di spunta (scelta attiva, interruttore acceso)
    var checked: Bool? = nil
    var perform: ((CarPlayManager) -> Void)? = nil

    static func action(_ title: String, _ icon: String?, detail: String? = nil,
                       _ perform: @escaping (CarPlayManager) -> Void) -> CarCommand {
        CarCommand(title: title, detail: detail, icon: icon, kind: .action, perform: perform)
    }

    static func submenu(_ title: String, _ icon: String?, detail: String? = nil,
                        _ perform: @escaping (CarPlayManager) -> Void) -> CarCommand {
        CarCommand(title: title, detail: detail, icon: icon, kind: .submenu, perform: perform)
    }

    /// interruttore: il dettaglio mostra Sì/No come l'interruttore del telefono
    static func toggle(_ title: String, _ icon: String?, isOn: Bool, detail: String? = nil,
                       _ perform: @escaping (CarPlayManager) -> Void) -> CarCommand {
        let state = isOn ? "Attivo" : "Disattivo"
        return CarCommand(title: title, detail: detail.map { "\(state) · \($0)" } ?? state, icon: icon,
                          kind: .setting, checked: isOn, perform: perform)
    }

    /// opzione di un menu di scelta (con la spunta su quella attiva)
    static func option(_ title: String, selected: Bool, icon: String? = nil, detail: String? = nil,
                       _ perform: @escaping (CarPlayManager) -> Void) -> CarCommand {
        CarCommand(title: title, detail: detail, icon: icon, kind: .setting, checked: selected, perform: perform)
    }

    static func info(_ title: String, _ icon: String?, detail: String? = nil) -> CarCommand {
        CarCommand(title: title, detail: detail, icon: icon, kind: .info)
    }
}

struct CarCommandSection {
    var header: String?
    var items: [CarCommand]

    init(_ header: String?, _ items: [CarCommand]) {
        self.header = header
        self.items = items
    }
}

/// Elenchi di comandi su CarPlay. Ogni elenco si ricostruisce dallo stato attuale dell'app (così riflette sempre
/// quello che mostra il telefono) e rispetta il numero massimo di righe dell'auto: se le righe sono troppe,
/// l'ultima diventa "Altro" e apre il resto.
@MainActor
final class CarCommandList {
    let title: String
    let build: () -> [CarCommandSection]
    let template: CPListTemplate
    private weak var manager: CarPlayManager?

    init(title: String, manager: CarPlayManager, build: @escaping () -> [CarCommandSection]) {
        self.title = title
        self.build = build
        self.manager = manager
        self.template = CPListTemplate(title: title, sections: [])
        refresh()
    }

    /// massimo di righe per elenco consentito dall'auto
    static var limit: Int { max(6, min(24, Int(CPListTemplate.maximumItemCount))) }
    static var sectionLimit: Int { max(1, min(12, Int(CPListTemplate.maximumSectionCount))) }

    func refresh() {
        template.updateSections(CarCommandList.sections(build(), title: title, manager: manager, owner: self))
    }

    static func sections(_ input: [CarCommandSection], title: String, manager: CarPlayManager?,
                         owner: CarCommandList?) -> [CPListSection] {
        let nonEmpty = input.filter { !$0.items.isEmpty }
        let total = nonEmpty.reduce(0) { $0 + $1.items.count }
        var remainingSlots = limit
        var out: [CPListSection] = []
        var overflow: [CarCommandSection] = []
        let needsMore = total > limit || nonEmpty.count > sectionLimit
        if needsMore { remainingSlots -= 1 }      // una riga per "Altro"

        for (si, section) in nonEmpty.enumerated() {
            if remainingSlots <= 0 || (needsMore && out.count >= sectionLimit - 1) || si >= sectionLimit {
                overflow.append(section)
                continue
            }
            let shown = Array(section.items.prefix(remainingSlots))
            let rest = Array(section.items.dropFirst(shown.count))
            remainingSlots -= shown.count
            out.append(CPListSection(items: shown.map { item($0, manager: manager, owner: owner) },
                                     header: section.header, sectionIndexTitle: nil))
            if !rest.isEmpty { overflow.append(CarCommandSection(section.header, rest)) }
        }
        if !overflow.isEmpty {
            let rest = overflow
            let more = CPListItem(text: "Altro", detailText: rest.compactMap { $0.header }.joined(separator: ", "),
                                  image: CarIcons.list("ellipsis"))
            more.accessoryType = .disclosureIndicator
            more.handler = { [weak manager] _, done in
                done()
                manager?.pushCommands(title: title) { rest }
            }
            out.append(CPListSection(items: [more]))
        }
        return out
    }

    static func item(_ cmd: CarCommand, manager: CarPlayManager?, owner: CarCommandList?) -> CPListItem {
        // stessa icona dell'app, disegnata in modo che si veda sul fondo degli elenchi di CarPlay
        var image: UIImage? = cmd.icon.map { CarIcons.list($0) }
        if cmd.kind == .setting, cmd.checked == true, cmd.icon == nil { image = CarIcons.list("checkmark") }
        let it = CPListItem(text: cmd.title, detailText: cmd.detail, image: image)
        switch cmd.kind {
        case .submenu: it.accessoryType = .disclosureIndicator
        case .setting:
            // spunta blu come nelle Impostazioni dell'app
            if cmd.checked == true && cmd.icon != nil {
                it.setAccessoryImage(CarIcons.button("checkmark", color: UIColor(hex: 0x2F8CFF), size: 18))
            }
        default: break
        }
        if cmd.kind == .info && cmd.perform == nil {
            it.handler = { _, done in done() }
            return it
        }
        let perform = cmd.perform
        let kind = cmd.kind
        it.handler = { [weak manager, weak owner] _, done in
            done()
            guard let manager = manager else { return }
            perform?(manager)
            switch kind {
            case .action: manager.backToMap()
            case .setting, .info:
                // l'elenco mostra subito il nuovo valore (dopo che lo stato si è aggiornato)
                DispatchQueue.main.async { owner?.refresh() }
            case .submenu: break
            }
        }
        return it
    }
}
