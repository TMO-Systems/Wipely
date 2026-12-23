//
//  OverlayMode.swift
//  Wipely › Features › Cleaning › Overlay
//
//  Welcher Overlay-Style während der aktuellen Reinigungs-Phase gezeigt wird.
//    - .liquidGlass: dunkel aber nicht pechschwarz — für Tastatur- und
//      Trackpad-Phase (User sieht noch seinen geblurrten Desktop-Hintergrund
//      durch, fühlt sich ruhig an)
//    - .pureBlack: absolutes Schwarz — für die Display-Reinigungs-Phase
//      (User putzt gerade den Bildschirm, soll möglichst nichts sehen außer
//      Reflexionen und Fingerabdrücken)
//

import Foundation


enum OverlayMode {
    case liquidGlass
    case pureBlack
}
