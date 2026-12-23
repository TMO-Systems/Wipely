//
//  AutostartManager.swift
//  Wipely › Core › Settings
//
//  Dünner Wrapper um Apple's moderne `SMAppService`-API (macOS 13+),
//  mit der eine App sich als Login-Item registrieren kann. Ersetzt
//  das alte `SMLoginItemSetEnabled` + Launch Agent Plist-Geschäft.
//
//  USER-PFAD
//  Beim ersten register()-Aufruf zeigt macOS dem User eine Bestätigungs-
//  Benachrichtigung und trägt Wipely in Systemeinstellungen → Allgemein
//  → Anmeldeobjekte ein. Der User kann dort jederzeit manuell die
//  Registrierung deaktivieren — dann entkoppelt sich unser UserDefault-
//  Flag von der Realität. Für V1.0 akzeptabel: wir lesen beim Toggle
//  sync den echten Status neu via isRegistered, falls der User
//  zwischenzeitlich in Systemeinstellungen rumgespielt hat.
//

import Foundation
import ServiceManagement


enum AutostartManager {

    /// Aktueller echter Registrierungs-Status (kann von UserDefault-Wert
    /// abweichen, wenn User in Systemeinstellungen manuell umgestellt hat).
    static var isRegistered: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Registriert oder deregistriert die App als Login-Item.
    /// Wirft den nativen Fehler von SMAppService weiter — typisch ist
    /// z.B. `SMAppServiceError.notFound`, wenn die Installation nicht
    /// korrekt signiert ist.
    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
