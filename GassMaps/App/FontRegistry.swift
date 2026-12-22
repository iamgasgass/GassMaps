import UIKit
import CoreText
import SwiftUI

/// Registra a runtime i font presenti nel bundle (cartella GassMaps/Fonts).
/// Il titolo della splash usa il font di Vice Noir (GassMaps Noir); senza di esso, "pricedown.ttf" /
/// "pricedown bl.otf" in GassMaps/Fonts viene trovato e usato automaticamente.
enum FontRegistry {
    /// Nome PostScript del font Pricedown, se presente nel bundle.
    static let pricedown: String? = {
        let exts = ["ttf", "otf", "TTF", "OTF"]
        var urls: [URL] = []
        for ext in exts {
            urls += Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? []
            urls += Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: "Fonts") ?? []
        }
        var found: String?
        for url in urls {
            guard let provider = CGDataProvider(url: url as CFURL),
                  let cgFont = CGFont(provider),
                  let psName = cgFont.postScriptName as String? else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            if url.lastPathComponent.lowercased().contains("pricedown") || psName.lowercased().contains("pricedown") {
                found = psName
            }
        }
        return found
    }()

    /// Font delle scritte di Vice Noir (GassMaps Noir, incluso nell'app).
    static let viceNoirName = "GassMapsNoir-Regular"

    /// Nome del font "stile GTA": quello di Vice Noir, poi Pricedown se presente nel bundle.
    static let gtaName: String? = {
        let registered = pricedown          // registra tutti i font inclusi nell'app
        if UIFont(name: viceNoirName, size: 12) != nil { return viceNoirName }
        return registered
    }()

    /// Font "stile GTA" (titolo della splash): quello di Vice Noir, altrimenti un sostituto pesante e condensato.
    static func gta(size: CGFloat) -> Font {
        if let name = gtaName { return .custom(name, size: size) }
        return .system(size: size, weight: .black, design: .default).width(.condensed)
    }

    static func gtaUIFont(size: CGFloat) -> UIFont {
        if let name = gtaName, let f = UIFont(name: name, size: size) { return f }
        return UIFont(name: "Futura-CondensedExtraBold", size: size) ?? .systemFont(ofSize: size, weight: .black)
    }
}
