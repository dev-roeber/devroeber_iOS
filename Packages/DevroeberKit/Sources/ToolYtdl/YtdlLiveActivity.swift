import Foundation
import Core
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

/// Spiegelt den aktiven ytdl-Lauf als Live-Aktivität (Sperrbildschirm, Dynamic Island; Design 7.2).
/// Die App aktualisiert die Aktivität nur, solange sie läuft und Fortschritt empfängt (kein Push).
@MainActor
final class YtdlLiveActivity {
    private var lastStates: [String: YtdlActivityAttributes.ContentState] = [:]

    /// Inhalt für einen Lauf: Titel und Werte des ersten aktiven Auftrags.
    nonisolated static func state(for run: YtdlRun) -> YtdlActivityAttributes.ContentState {
        let job = run.jobs.first(where: \.isActive) ?? run.jobs.first
        let title = job?.title ?? URL(string: run.url)?.host() ?? run.url
        return YtdlActivityAttributes.ContentState(
            title: title,
            percent: run.isActive ? job?.percent : 100,
            speed: run.isActive ? job?.speed : nil,
            eta: run.isActive ? job?.eta : nil,
            finished: !run.isActive)
    }

    func sync(_ runs: [YtdlRun]) {
        #if canImport(ActivityKit) && os(iOS)
        var changes: [(String, YtdlActivityAttributes.ContentState)] = []
        for run in runs where run.isActive || lastStates[run.id] != nil {
            let state = Self.state(for: run)
            guard lastStates[run.id] != state else { continue }
            changes.append((run.id, state))
            lastStates[run.id] = state.finished ? nil : state
        }
        guard !changes.isEmpty else { return }
        let pending = changes
        Task.detached {
            for (runID, state) in pending {
                await Self.apply(runID: runID, state: state)
            }
        }
        #endif
    }

    #if canImport(ActivityKit) && os(iOS)
    nonisolated private static func apply(runID: String, state: YtdlActivityAttributes.ContentState) async {
        let content = ActivityContent(state: state, staleDate: nil)
        let existing = Activity<YtdlActivityAttributes>.activities.first { $0.attributes.runID == runID }
        if let existing {
            if state.finished {
                await existing.end(content, dismissalPolicy: .after(.now + 15 * 60))
            } else {
                await existing.update(content)
            }
        } else if !state.finished, ActivityAuthorizationInfo().areActivitiesEnabled {
            _ = try? Activity.request(attributes: YtdlActivityAttributes(runID: runID), content: content)
        }
    }
    #endif
}
