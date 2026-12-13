import Foundation
import Observation

/// Zustand der Dawarich-Seite: nur anzeigen (Spur, Statistik), kein Tracking.
@MainActor
@Observable
public final class DawarichModel {
    public private(set) var hasKey: Bool
    public private(set) var points: [DawarichAPI.Point] = []
    public private(set) var truncated = false
    public private(set) var stats: DawarichAPI.Stats?
    public private(set) var isLoading = false
    public private(set) var loadedOnce = false
    public private(set) var errorText: String?
    public private(set) var unauthorized = false
    public var range: DawarichAPI.Range = .today

    let toolURL: URL
    let store: any DawarichKeyStore

    public init(toolURL: URL, store: any DawarichKeyStore) {
        self.toolURL = toolURL
        self.store = store
        self.hasKey = store.load() != nil
    }

    public var distanceKm: Double { DawarichAPI.distanceKm(points) }
    public var lastPoint: DawarichAPI.Point? { points.last }

    public func saveKey(_ key: String) async {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try store.save(trimmed)
            hasKey = true
            unauthorized = false
            await reload()
        } catch {
            errorText = "API-Key konnte nicht gespeichert werden."
        }
    }

    public func removeKey() {
        store.delete()
        hasKey = false
        points = []
        stats = nil
        loadedOnce = false
        errorText = nil
    }

    public func reload() async {
        guard let key = store.load() else {
            hasKey = false
            return
        }
        isLoading = true
        defer { isLoading = false; loadedOnce = true }
        let client = DawarichClient(toolURL: toolURL, apiKey: key)
        let interval = range.interval()
        do {
            async let track = client.points(in: interval)
            async let summary = client.stats()
            let result = try await track
            points = result.points
            truncated = result.truncated
            stats = try? await summary
            errorText = nil
            unauthorized = false
        } catch let failure as DawarichClient.Failure {
            unauthorized = failure == .unauthorized
            errorText = failure.errorDescription
        } catch {
            errorText = error.localizedDescription
        }
    }
}
