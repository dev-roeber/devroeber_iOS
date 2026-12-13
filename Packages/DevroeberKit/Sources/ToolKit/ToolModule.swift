import Foundation
import Core
#if canImport(SwiftUI)
import SwiftUI
#endif

public enum ToolPresentation: Sendable, Hashable {
    /// Normale Navigation innerhalb der Übersicht.
    case push
    /// Vollbild (z. B. noVNC-Hülle für Windows-VM und Firefox).
    case fullScreen
}

/// Was ein Tool-Modul zur Laufzeit von der App bekommt.
public struct ToolContext: Sendable {
    public var api: APIClient
    public var environment: ServerEnvironment
    /// Lokal gemessener 24-h-Verlauf je Tool (Telemetrie-Karte der Tool-Seiten).
    public var telemetry: TelemetryStore

    public init(api: APIClient, telemetry: TelemetryStore) {
        self.api = api
        self.environment = api.environment
        self.telemetry = telemetry
    }
}

/// Ein Tool in der App. Jede native Umsetzung (z. B. Filesharing) implementiert dieses Protokoll
/// in einem eigenen Target; alles ohne native Umsetzung läuft über das generische Web-Modul.
public protocol ToolModule {
    var descriptor: ToolDescriptor { get }
    var presentation: ToolPresentation { get }

    #if canImport(SwiftUI)
    @MainActor func makeRootView(context: ToolContext) -> AnyView
    #endif
}

public extension ToolModule {
    var presentation: ToolPresentation { .push }
}

/// Erzeugt Module für die Tools, die sie übernehmen will.
public protocol ToolModuleFactory: Sendable {
    /// Kurzname für Diagnose, z. B. „web“ oder „filesharing“.
    var name: String { get }
    func canHandle(_ descriptor: ToolDescriptor) -> Bool
    func makeModule(for descriptor: ToolDescriptor) -> any ToolModule
}

/// Wählt je Tool die erste passende Factory, sonst den Fallback (Web-Modul).
/// Reihenfolge der Factories = Vorrang. Ein neues natives Modul = eine Zeile in der Liste.
public struct ToolRegistry: Sendable {
    public let factories: [any ToolModuleFactory]
    public let fallback: any ToolModuleFactory

    public init(factories: [any ToolModuleFactory], fallback: any ToolModuleFactory) {
        self.factories = factories
        self.fallback = fallback
    }

    public func factory(for descriptor: ToolDescriptor) -> any ToolModuleFactory {
        factories.first { $0.canHandle(descriptor) } ?? fallback
    }

    public func module(for descriptor: ToolDescriptor) -> any ToolModule {
        factory(for: descriptor).makeModule(for: descriptor)
    }
}
