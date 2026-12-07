import SwiftUI
import UIKit

/// Icone per le pagine e i pulsanti di CarPlay, uguali a quelle dell'app.
///
/// CarPlay non ricolora le immagini degli elenchi: un simbolo SF normale resta nero e su fondo scuro non si vede.
/// Qui ogni icona viene disegnata come nell'app:
/// - simboli dei pulsanti → simbolo bianco in un cerchio scuro (come i cerchi Liquid Glass dell'app),
///   visibile sia col tema scuro sia con quello chiaro di CarPlay;
/// - "app:bluepin" → il segnaposto blu del pulsante centrale in basso;
/// - "app:result" → la goccia blu delle righe dei risultati e della cronologia;
/// - "app:destination" → il segnaposto di destinazione del tema attivo (posizioni salvate, destinazione).
@MainActor
enum CarIcons {
    /// dimensione delle immagini delle righe di CarPlay (CPListItem.maximumImageSize è 44×44 pt)
    static let listSize: CGFloat = 40

    private static var cache: [String: UIImage] = [:]

    /// Immagine per una riga di un elenco di CarPlay
    static func list(_ name: String) -> UIImage {
        let key = "list:\(name):\(AppState.shared.theme.id)"
        if let img = cache[key] { return img }
        let img: UIImage
        switch name {
        case "app:bluepin":
            img = render(BluePinIcon(size: 24).frame(width: listSize, height: listSize))
        case "app:result":
            img = render(ResultDropIcon().frame(width: listSize, height: listSize))
        case "app:destination":
            img = render(DestinationIcon(theme: AppState.shared.theme, size: 30).frame(width: listSize, height: listSize))
        default:
            img = render(GlassSymbol(name: name, size: listSize))
        }
        cache[key] = img
        return img
    }

    /// Simbolo per i pulsanti di CarPlay sulla mappa e nella barra (CarPlay li disegna già in vetro):
    /// bianco, o del colore dato quando nell'app il simbolo è colorato (es. posizione seguita in blu)
    static func button(_ name: String, color: UIColor? = nil, size: CGFloat = 22) -> UIImage {
        if name == "app:bluepin" {
            let key = "button:bluepin"
            if let img = cache[key] { return img }
            let img = render(BluePinIcon(size: size + 4).frame(width: size + 14, height: size + 14))
            cache[key] = img
            return img
        }
        let cfg = UIImage.SymbolConfiguration(pointSize: size, weight: .semibold)
        guard let base = UIImage(systemName: name, withConfiguration: cfg) else { return UIImage() }
        if let color = color { return base.withTintColor(color, renderingMode: .alwaysOriginal) }
        return base.withRenderingMode(.alwaysTemplate)
    }

    private static func render<V: View>(_ view: V) -> UIImage {
        let r = ImageRenderer(content: view.environment(\.colorScheme, .dark))
        r.scale = 3
        r.isOpaque = false
        return r.uiImage ?? UIImage()
    }
}

/// Simbolo bianco in un cerchio scuro, come i pulsanti rotondi in vetro dell'app (GlassCircle)
private struct GlassSymbol: View {
    let name: String
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Color(white: 0.17))
            Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            Image(systemName: name)
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

/// La goccia blu delle righe di ricerca dell'app (ResultRow)
private struct ResultDropIcon: View {
    var body: some View {
        ZStack {
            Image(systemName: "drop.fill")
                .font(.system(size: 24))
                .rotationEffect(.degrees(180))
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0x4FA3FF), Color(hex: 0x1D6BFF)],
                                                startPoint: .top, endPoint: .bottom))
            Circle().fill(Color(hex: 0x0A1E3D)).frame(width: 8, height: 8).offset(y: -2)
        }
    }
}
