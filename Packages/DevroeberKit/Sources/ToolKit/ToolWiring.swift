import Foundation

/// Netzzone eines Signalweg-Abschnitts (Designsystem „Schaltwerk“: Zonenband).
public enum ToolZone: String, Sendable, Hashable, CaseIterable {
    /// Das iPhone selbst.
    case device
    /// Öffentlich über devroeber.de (Caddy :443).
    case `public`
    /// Nur über Tailscale.
    case tailnet
    /// Intern auf dem Server (localhost-Ports).
    case `internal`
}

/// Gruppe in der Einschübe-Liste (Reihenfolge laut Design, Abschnitt 2.2).
public enum ToolGroup: String, Sendable, Hashable, CaseIterable {
    case media = "Medien"
    case aiAutomation = "KI & Automatisierung"
    case location = "Ort"
    case remote = "Fernzugriff"
    case operations = "Betrieb"
    case other = "Weitere"
}

/// Ein Abschnitt des echten Signalwegs, z. B. `caddy :8090` oder `forward_auth`.
public struct SignalHop: Sendable, Hashable {
    public var label: String
    public var zone: ToolZone
    /// Abschnitt prüft die Anmeldung (forward_auth, require_admin, eigene Anmeldung).
    public var isAuth: Bool

    public init(_ label: String, _ zone: ToolZone, auth: Bool = false) {
        self.label = label
        self.zone = zone
        self.isAuth = auth
    }
}

/// Verdrahtung je Tool, abgeleitet aus Caddyfile und Diensten (Stand Design-Freigabe 2026-12-12).
/// Ändert sich die Verdrahtung auf dem Server, muss diese Tabelle nachgezogen werden.
public struct ToolWiring: Sendable, Hashable {
    /// Bauteil-Kennung auf der Platine, z. B. `J2`, `U7`.
    public var part: String
    public var group: ToolGroup
    /// Ziel-Port des Dienstes, z. B. `:8099`.
    public var port: String
    public var path: [SignalHop]
    public var adminOnly: Bool

    public init(part: String, group: ToolGroup, port: String, path: [SignalHop], adminOnly: Bool = false) {
        self.part = part
        self.group = group
        self.port = port
        self.path = path
        self.adminOnly = adminOnly
    }

    public static let byToolID: [String: ToolWiring] = {
        let phone = SignalHop("iPhone", .device)
        let j1 = SignalHop("J1 :443", .public)
        let caddy = SignalHop("caddy :8090", .internal)
        let auth = SignalHop("U3 forward_auth", .internal, auth: true)
        let ts0 = SignalHop("TS0 devroeber", .tailnet)
        return [
            "ytdl": ToolWiring(part: "J2", group: .media, port: ":8099",
                               path: [phone, j1, caddy, auth, SignalHop(".41:8099", .tailnet)]),
            "diktat": ToolWiring(part: "U6", group: .media, port: ":8520",
                                 path: [phone, j1, caddy, auth, SignalHop(":8520 WS", .internal)]),
            "upscaler": ToolWiring(part: "U7", group: .media, port: ":8500",
                                   path: [phone, j1, caddy, auth, SignalHop(":8500", .internal), SignalHop(".58:8600 GPU", .tailnet)]),
            "filesharing": ToolWiring(part: "U8", group: .media, port: ":8540",
                                      path: [phone, j1, caddy, SignalHop(":8540 PIN", .internal, auth: true)]),
            "dawarich": ToolWiring(part: "U5", group: .location, port: ":3001",
                                   path: [phone, j1, SignalHop("U1 caddy-pub", .public), SignalHop(":3001 eigene Anmeldung", .internal)]),
            "ki-chat": ToolWiring(part: "U4", group: .aiAutomation, port: ":3080",
                                  path: [phone, j1, SignalHop("U1 chat.", .public), auth, SignalHop(":3080", .internal)]),
            "n8n": ToolWiring(part: "U12", group: .aiAutomation, port: ":5678",
                              path: [phone, ts0, SignalHop(":5678 n8n-Login", .tailnet, auth: true)], adminOnly: true),
            "windows-vm": ToolWiring(part: "U9", group: .remote, port: ":8006",
                                     path: [phone, ts0, SignalHop(":8006 noVNC", .tailnet)], adminOnly: true),
            "firefox": ToolWiring(part: "U10", group: .remote, port: ":18443",
                                  path: [phone, ts0, SignalHop(":8098 require_admin", .internal, auth: true), SignalHop(":18443 noVNC", .internal)], adminOnly: true),
            "server-monitor": ToolWiring(part: "U11", group: .operations, port: ":8530",
                                         path: [phone, SignalHop("Serve :8452", .tailnet), SignalHop(":8530 tailnet_admin", .internal, auth: true), SignalHop(":19999 Netdata", .internal)], adminOnly: true),
            "shadowbroker": ToolWiring(part: "U13", group: .operations, port: ":3014",
                                       path: [phone, SignalHop("Serve :8453", .tailnet), SignalHop("caddy :8453", .internal), auth, SignalHop(":3014", .internal)], adminOnly: true),
            "browser-runner": ToolWiring(part: "U14", group: .operations, port: ":8550",
                                         path: [phone, SignalHop("Serve :8454", .tailnet), SignalHop(":8551 admin", .internal, auth: true), SignalHop(":8550", .internal)], adminOnly: true),
            "phonebox": ToolWiring(part: "U15", group: .operations, port: ":8775",
                                   path: [phone, SignalHop("Serve :8457", .tailnet), SignalHop("caddy :8553", .internal), auth, SignalHop(":8775", .internal)]),
        ]
    }()
}
