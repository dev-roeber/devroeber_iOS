import Foundation
#if canImport(SwiftUI)
import Observation
#endif

/// Zustand der Dawarich-Seite: nur anzeigen (Spur, Statistik), kein Tracking.
@MainActor
#if canImport(SwiftUI)
@Observable
#endif
public final class DawarichModel {
    public private(set) var hasKey: Bool
    private(set) var track = DawarichTrack()
    public var points: [DawarichAPI.Point] { track.points }
    private(set) var journal: Journal?
    private(set) var fetch: FetchMetrics.Result?
    private(set) var refreshed: Date?
    private(set) var elapsed: Duration?
    var selectedDay: Date?
    private var pending: Task<Void, Never>?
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

    public var distanceKm: Double { track.distanceKm }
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
        pending?.cancel()
        pending = nil
        isLoading = false
        unauthorized = false
        reset()
    }

    private func reset() {
        track = DawarichTrack()
        journal = nil
        fetch = nil
        refreshed = nil
        elapsed = nil
        stats = nil
        loadedOnce = false
        errorText = nil
    }

    public func reload(automatic: Bool = false) async {
        if automatic && isLoading { return }
        let cached = automatic ? stats : nil
        pending?.cancel()
        if !automatic { reset() }
        guard let key = store.load() else {
            reset()
            hasKey = false
            isLoading = false
            return
        }
        isLoading = true
        let client = DawarichClient(toolURL: toolURL, apiKey: key)
        let interval = selectedDay.map { DawarichAPI.dayInterval($0) } ?? range.interval()

        let task = Task {
            let start = ContinuousClock.now
            async let summary = client.summary(cached)
            async let days = client.journal(in: interval)
            do {
                let result = try await client.track(in: interval)
                guard !Task.isCancelled else { return }
                errorText = nil
                track = result
                unauthorized = false
            } catch {
                guard !Task.isCancelled else { return }
                unauthorized = (error as? DawarichClient.Failure) == .unauthorized
                errorText = error.localizedDescription
            }
            if !unauthorized {
                let loadedDays = try? await days
                let loadedStats = try? await summary
                guard !Task.isCancelled else { return }
                journal = loadedDays
                stats = loadedStats
            }
            let measurements = await client.metrics.result
            guard !Task.isCancelled else { return }
            fetch = measurements
            refreshed = Date()
            elapsed = start.duration(to: .now)
            loadedOnce = true
            isLoading = false
        }
        pending = task
        await task.value
    }
}
