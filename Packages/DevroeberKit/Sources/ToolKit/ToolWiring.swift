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
    /// Kopfzeile der Tool-Seite laut Design (Abschnitt 5), z. B. `/upscaler → :8500`.
    public var route: String

    public init(part: String, group: ToolGroup, port: String, path: [SignalHop], adminOnly: Bool = false,
                route: String? = nil) {
        self.part = part
        self.group = group
        self.port = port
        self.path = path
        self.adminOnly = adminOnly
        self.route = route ?? port
    }

    public static let byToolID: [String: ToolWiring] = {
        let phone = SignalHop("iPhone", .device)
        let j1 = SignalHop("J1 :443", .public)
        let caddy = SignalHop("caddy :8090", .internal)
        let auth = SignalHop("U3 forward_auth", .internal, auth: true)
        let ts0 = SignalHop("TS0 devroeber", .tailnet)
        return [
            "ytdl": ToolWiring(part: "J2", group: .media, port: ":8099",
                               path: [phone, j1, caddy, auth, SignalHop(".41:8099", .tailnet)],
                               route: "/ytdl · TS0:8099"),
            "diktat": ToolWiring(part: "U6", group: .media, port: ":8520",
                                 path: [phone, j1, caddy, auth, SignalHop(":8520 WS", .internal)],
                               route: "/diktat → :8520 · WS /ws/live"),
            "upscaler": ToolWiring(part: "U7", group: .media, port: ":8500",
                                   path: [phone, j1, caddy, auth, SignalHop(":8500", .internal), SignalHop(".58:8600 GPU", .tailnet)],
                               route: "/upscaler → :8500"),
            "filesharing": ToolWiring(part: "U8", group: .media, port: ":8540",
                                      path: [phone, j1, caddy, SignalHop(":8540 PIN", .internal, auth: true)],
                               route: "/filesharing → :8540 · eigene Auth"),
            "dawarich": ToolWiring(part: "U5", group: .location, port: ":3001",
                                   path: [phone, j1, SignalHop("U1 caddy-pub", .public), SignalHop(":3001 eigene Anmeldung", .internal)],
                               route: "dawarich.devroeber.de · :3001"),
            "ki-chat": ToolWiring(part: "U4", group: .aiAutomation, port: ":3080",
                                  path: [phone, j1, SignalHop("U1 chat.", .public), auth, SignalHop(":3080", .internal)],
                               route: "chat.devroeber.de → :3080"),
            "n8n": ToolWiring(part: "U12", group: .aiAutomation, port: ":5678",
                              path: [phone, ts0, SignalHop(":5678 n8n-Login", .tailnet, auth: true)], adminOnly: true,
                               route: "TS0:5678 · eigenes Login"),
            "windows-vm": ToolWiring(part: "U9", group: .remote, port: ":8006",
                                     path: [phone, ts0, SignalHop(":8006 noVNC", .tailnet)], adminOnly: true,
                               route: "TS0:8006 · noVNC 1.7"),
            "firefox": ToolWiring(part: "U10", group: .remote, port: ":18443",
                                  path: [phone, ts0, SignalHop(":8098 require_admin", .internal, auth: true), SignalHop(":18443 noVNC", .internal)], adminOnly: true,
                               route: "dashboard /firefox · :18443"),
            "server-monitor": ToolWiring(part: "U11", group: .operations, port: ":8530",
                                         path: [phone, SignalHop("Serve :8452", .tailnet), SignalHop(":8530 tailnet_admin", .internal, auth: true), SignalHop(":19999 Netdata", .internal)], adminOnly: true,
                               route: "Tailnet :8452 → :8530"),
            "shadowbroker": ToolWiring(part: "U13", group: .operations, port: ":3014",
                                       path: [phone, SignalHop("Serve :8453", .tailnet), SignalHop("caddy :8453", .internal), auth, SignalHop(":3014", .internal)], adminOnly: true,
                               route: "Tailnet :8453 → :3014"),
            "browser-runner": ToolWiring(part: "U14", group: .operations, port: ":8550",
                                         path: [phone, SignalHop("Serve :8454", .tailnet), SignalHop(":8551 admin", .internal, auth: true), SignalHop(":8550", .internal)], adminOnly: true,
                               route: "Tailnet :8454 → :8551 → :8550"),
            "phonebox": ToolWiring(part: "U15", group: .operations, port: ":8775",
                                   path: [phone, SignalHop("Serve :8457", .tailnet), SignalHop("caddy :8553", .internal), auth, SignalHop(":8775", .internal)],
                               route: "Serve :8457 → :8553 → :8775"),
        ]
    }()
}
