import Foundation
import Core
#if canImport(ActivityKit) && os(iOS)
import ActivityKit

/// Spiegelt ein laufendes Live-Diktat als Live-Aktivität (Sperrbildschirm, Dynamic Island).
/// Lokal aus der App aktualisiert (kein Push): höchstens einmal pro Sekunde und nur bei Änderung.
@MainActor
final class DiktatLiveActivity {
    private var last: DiktatActivityAttributes.ContentState?
    private var language = "de"

    func start(language: String, startedAt: Date) {
        self.language = language
        let state = DiktatActivityAttributes.ContentState(phase: .recording, startedAt: startedAt, level: 0, snippet: nil)
        last = state
        let attributes = DiktatActivityAttributes(language: language)
        Task.detached {
            // Eine liegengebliebene Aktivität (z. B. nach Absturz) zuerst beenden.
            for old in Activity<DiktatActivityAttributes>.activities {
                await old.end(nil, dismissalPolicy: .immediate)
            }
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            _ = try? Activity.request(attributes: attributes, content: ActivityContent(state: state, staleDate: nil))
        }
    }

    func update(level: Float, text: String) {
        guard var state = last, state.phase == .recording else { return }
        state.level = DiktatActivityText.quantized(level)
        state.snippet = DiktatActivityText.snippet(text)
        push(state)
    }

    func finishing(duration: TimeInterval) {
        guard var state = last else { return }
        state.phase = .finishing
        state.duration = duration
        state.level = 0
        push(state)
    }

    func end(_ phase: DiktatActivityAttributes.ContentState.Phase, duration: TimeInterval, text: String) {
        guard var state = last else { return }
        last = nil
        state.phase = phase
        state.duration = duration
        state.level = 0
        state.snippet = DiktatActivityText.snippet(text) ?? state.snippet
        let content = ActivityContent(state: state, staleDate: nil)
        let policy: ActivityUIDismissalPolicy = phase == .finished ? .after(.now + 5 * 60) : .after(.now + 60)
        Task.detached {
            for activity in Activity<DiktatActivityAttributes>.activities {
                await activity.end(content, dismissalPolicy: policy)
            }
        }
    }

    /// Abbruch ohne Ergebnis: Aktivität sofort entfernen.
    func dismiss() {
        last = nil
        Task.detached {
            for activity in Activity<DiktatActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private func push(_ state: DiktatActivityAttributes.ContentState) {
        guard state != last else { return }
        last = state
        let content = ActivityContent(state: state, staleDate: nil)
        Task.detached {
            for activity in Activity<DiktatActivityAttributes>.activities {
                await activity.update(content)
            }
        }
    }
}
#endif
