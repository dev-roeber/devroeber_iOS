import Foundation
import CloudKit
import CoreLocation
import WeatherKit

/// Vorbereitung für WeatherKit, CloudKit und Apple Karten.
/// Prüft, ob die Dienste mit der aktuellen Signierung (Entitlements + App ID) funktionieren.
/// Apple Karten (MapKit in SwiftUI) braucht weder Entitlement noch Schlüssel und wird daher nicht geprüft.
public enum AppleServices {
    public static let cloudKitContainer = "iCloud.de.roeber.devroeber"

    public struct CheckResult: Sendable, Identifiable {
        public let id: String
        public let title: String
        public let ok: Bool
        public let detail: String
    }

    /// WeatherKit-Testabruf für Nürnberg (Standort des Servers). Fehler hier heißen meist:
    /// WeatherKit fehlt unter „Capabilities“ oder „App Services“ der App ID, oder ist noch nicht aktiv (bis zu 30 min).
    public static func checkWeatherKit() async -> CheckResult {
        do {
            let location = CLLocation(latitude: 49.452, longitude: 11.077)
            let current = try await WeatherService.shared.weather(for: location, including: .current)
            let temperature = current.temperature.converted(to: .celsius).value
            return CheckResult(id: "weatherkit", title: "WeatherKit", ok: true,
                               detail: String(format: "Nürnberg %.1f °C · %@", temperature, current.condition.description))
        } catch {
            return CheckResult(id: "weatherkit", title: "WeatherKit", ok: false, detail: error.localizedDescription)
        }
    }

    /// CloudKit: Kontostatus für den App-Container.
    public static func checkCloudKit() async -> CheckResult {
        do {
            let status = try await CKContainer(identifier: cloudKitContainer).accountStatus()
            let text: String
            switch status {
            case .available: text = "iCloud verfügbar · \(cloudKitContainer)"
            case .noAccount: text = "Kein iCloud-Konto auf dem Gerät"
            case .restricted: text = "iCloud eingeschränkt"
            case .temporarilyUnavailable: text = "iCloud vorübergehend nicht verfügbar"
            case .couldNotDetermine: text = "Status unbekannt"
            @unknown default: text = "Status unbekannt"
            }
            return CheckResult(id: "cloudkit", title: "CloudKit", ok: status == .available, detail: text)
        } catch {
            return CheckResult(id: "cloudkit", title: "CloudKit", ok: false, detail: error.localizedDescription)
        }
    }

    public static func checkAll() async -> [CheckResult] {
        async let weather = checkWeatherKit()
        async let cloud = checkCloudKit()
        return await [weather, cloud]
    }
}
