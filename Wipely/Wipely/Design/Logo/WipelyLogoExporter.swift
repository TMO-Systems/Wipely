//
//  WipelyLogoExporter.swift
//  Wipely › Design › Logo
//
//  Debug-Helper, der das SwiftUI-Logo als PNG rendert und an zwei Stellen
//  ablegt:
//
//    1. `~/Desktop/WipelyIcons/` — für manuelle Inspektion, Sharing, etc.
//    2. Wenn im Debug-Build erreichbar: direkt in den Source-Tree nach
//       `Wipely/Wipely/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`.
//       Dadurch muss man das Icon nicht per Drag & Drop in Xcode ziehen —
//       nächster Build pickt das File automatisch auf.
//
//  AUTO-DETECTION DES SOURCE-TREES
//  `#filePath` (Swift-Makro) liefert den Compile-Time-Pfad dieser Datei.
//  Daraus können wir den Repo-Root ableiten. Falls der User den Source-
//  Tree nach dem Build umbenannt hat, schreibt der Exporter nur auf den
//  Desktop — kein harter Fehler.
//
//  NUR IM DEBUG-BUILD VERFÜGBAR — würde sonst unnötig Bloat in Release-
//  Binaries erzeugen und niemand braucht einen Icon-Export-Knopf im
//  fertigen Produkt.
//

#if DEBUG

import SwiftUI
import AppKit
import os


enum WipelyLogoExporter {

    /// Pixel-Größen, die in `~/Desktop/WipelyIcons/` als einzelne Dateien
    /// exportiert werden — hilft beim Posten/Teilen/Marketing.
    private static let desktopSizes: [Int] = [64, 128, 256, 512, 1024]

    /// Pixel-Größen für das macOS-AppIcon-Set. macOS besteht darauf, für
    /// jede Slot-Größe eine passend-dimensionierte Datei zu haben; ein
    /// einzelnes 1024er wird zur Build-Zeit nicht automatisch runter-
    /// skaliert. Diese Liste deckt alle Unique-Pixel-Größen ab, die die
    /// Slots (16@1x/2x, 32@1x/2x, 128@1x/2x, 256@1x/2x, 512@1x/2x) fordern.
    private static let appIconSizes: [Int] = [16, 32, 64, 128, 256, 512, 1024]


    @MainActor
    static func exportAllSizes() {
        let fm = FileManager.default
        let desktop = fm.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Desktop")
        let folder = desktop.appendingPathComponent("WipelyIcons", isDirectory: true)

        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            WipelyLogger.ui.error("Icon-Export: Ordner-Erstellung fehlgeschlagen: \(String(describing: error), privacy: .public)")
            return
        }

        // Desktop-Dateien
        for pixelSize in desktopSizes {
            guard let data = renderPNG(pixelSize: pixelSize) else {
                WipelyLogger.ui.error("Icon-Export: Render fehlgeschlagen bei \(pixelSize, privacy: .public)px")
                continue
            }
            let filename = "wipely-icon-\(pixelSize).png"
            let url = folder.appendingPathComponent(filename)
            try? data.write(to: url, options: .atomic)
        }

        // Direkter Schreib-Versuch in den Asset Catalog. Jede Slot-Größe
        // bekommt ihre eigene PNG-Datei (macOS akzeptiert hier keine
        // Auto-Skalierung aus einer einzelnen 1024×1024-Vorlage).
        if let catalogFolder = assetCatalogFolderURL() {
            for pixelSize in appIconSizes {
                guard let data = renderPNG(pixelSize: pixelSize) else { continue }
                let url = catalogFolder.appendingPathComponent("AppIcon-\(pixelSize).png")
                do {
                    try data.write(to: url, options: .atomic)
                } catch {
                    WipelyLogger.ui.error(
                        "Icon \(pixelSize, privacy: .public)px ins Asset-Catalog schreiben fehlgeschlagen: \(String(describing: error), privacy: .public)"
                    )
                }
            }
            WipelyLogger.ui.info("Asset-Catalog-Icons aktualisiert: \(catalogFolder.path, privacy: .public)")
        } else {
            WipelyLogger.ui.notice(
                "Asset-Catalog-Pfad nicht auffindbar — bitte Icons manuell aus Desktop/WipelyIcons übertragen"
            )
        }

        WipelyLogger.ui.info("Icon-Export abgeschlossen: \(folder.path, privacy: .public)")
        NSWorkspace.shared.open(folder)
    }


    // MARK: - Helpers

    @MainActor
    private static func renderPNG(pixelSize: Int) -> Data? {
        let logo = WipelyLogo(size: CGFloat(pixelSize), style: .appIcon)
            .frame(width: CGFloat(pixelSize), height: CGFloat(pixelSize))

        let renderer = ImageRenderer(content: logo)
        renderer.scale = 1

        guard let nsImage = renderer.nsImage,
              let tiff = nsImage.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:])
        else {
            return nil
        }
        return png
    }

    /// Versucht den Asset-Catalog-Ordner aus dem Compile-Time-`#filePath`
    /// dieser Datei abzuleiten. Erwartete Struktur:
    ///   <repo>/Wipely/Wipely/Design/Logo/WipelyLogoExporter.swift
    ///   <repo>/Wipely/Wipely/Assets.xcassets/AppIcon.appiconset/
    private static func assetCatalogFolderURL() -> URL? {
        let thisFile = URL(fileURLWithPath: #filePath)
        let moduleRoot = thisFile
            .deletingLastPathComponent()   // Logo
            .deletingLastPathComponent()   // Design
            .deletingLastPathComponent()   // Wipely/Wipely (Module root)

        let folder = moduleRoot
            .appendingPathComponent("Assets.xcassets", isDirectory: true)
            .appendingPathComponent("AppIcon.appiconset", isDirectory: true)

        let exists = FileManager.default.fileExists(atPath: folder.path)
        return exists ? folder : nil
    }
}

#endif
