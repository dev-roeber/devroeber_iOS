import SwiftUI
import ToolKit
import DesignSystem

/// Tab 2.4 „Suche“: Treffer in Netzen (Signalweg-Abschnitte), Tools, Ereignissen und Aktionen.
struct ToolSearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(ProfileRouter.self) private var profile
    @Environment(\.designTokens) private var tokens
    @State private var query = ""
    @State private var scope: SearchScope = .all

    var body: some View {
        SchaltwerkPage(title: "Suche") {
            let results = SearchResults(query: query, tools: model.tools, events: model.events)
            if !results.needle.isEmpty {
                VStack(alignment: .leading, spacing: tokens.spacing.xs) {
                    Kicker("Ergebnisse · „\(query)“")
                    Text("\(results.count) Treffer in \(results.areas) Bereichen")
                        .font(tokens.typography.meta)
                        .foregroundStyle(tokens.palette.textSecondary)
                }
                Picker("Bereich", selection: $scope) {
                    ForEach(SearchScope.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            if results.needle.isEmpty {
                ToolGroupList(tools: model.tools)
            } else if results.count == 0 {
                SurfaceCard {
                    VStack(alignment: .leading, spacing: tokens.spacing.s) {
                        Kicker("Kein Treffer")
                        Text("Nichts passt zu „\(query)“.")
                            .font(tokens.typography.body)
                            .foregroundStyle(tokens.palette.textSecondary)
                    }
                }
            } else {
                if scope.includes(.nets), !results.nets.isEmpty {
                    section("Netze") {
                        ForEach(results.nets, id: \.self) { hit in
                            ToolLink(tool: hit.tool) {
                                row(part: hit.tool.part, title: hit.hop, detail: "Signalweg \(hit.tool.title)")
                            }
                        }
                    }
                }
                if scope.includes(.tools), !results.tools.isEmpty {
                    Kicker("Tools")
                    ToolGroupList(tools: results.tools)
                }
                if scope.includes(.events), !results.events.isEmpty {
                    section("Ereignisse") {
                        ForEach(results.events) { event in
                            NavigationLink { EventsView() } label: {
                                row(part: event.part, title: event.toolTitle,
                                    detail: "\(event.from) → \(event.to) · \(event.date.formatted(date: .omitted, time: .shortened))")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if scope.includes(.actions), !results.actions.isEmpty {
                    section("Aktionen") {
                        ForEach(results.actions) { action in
                            Button { perform(action) } label: {
                                row(part: "›", title: action.title, detail: action.detail)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .searchable(text: $query, prompt: "Tool, Bauteil, Port oder Netz")
    }

    private func perform(_ action: SearchAction) {
        switch action {
        case .profile, .passkeys, .logout: profile.isPresented = true
        case .refresh: Task { await model.refresh() }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: tokens.spacing.s) {
            Kicker(title)
            SurfaceCard(padding: 0) {
                VStack(spacing: 0) { content() }
            }
        }
    }

    private func row(part: String, title: String, detail: String) -> some View {
        HStack(spacing: tokens.spacing.m) {
            PartTag(part)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(tokens.typography.rowTitle).foregroundStyle(tokens.palette.text).lineLimit(1)
                Text(detail).font(tokens.typography.meta).foregroundStyle(tokens.palette.textSecondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(tokens.palette.textMuted)
        }
        .padding(.horizontal, tokens.spacing.l)
        .padding(.vertical, tokens.spacing.m)
        .contentShape(Rectangle())
    }
}

enum SearchScope: String, CaseIterable, Identifiable {
    case all = "Alle", nets = "Netze", tools = "Tools", events = "Ereignisse", actions = "Aktionen"
    var id: String { rawValue }
    func includes(_ other: SearchScope) -> Bool { self == .all || self == other }
}

enum SearchAction: String, CaseIterable, Identifiable {
    case profile, passkeys, logout, refresh
    var id: String { rawValue }

    var title: String {
        switch self {
        case .profile: "Profil und Einstellungen"
        case .passkeys: "Passkeys und Sitzung"
        case .logout: "Abmelden"
        case .refresh: "Status neu laden"
        }
    }

    var detail: String {
        switch self {
        case .profile: "Profil · Einstellungen"
        case .passkeys: "Profil · Sicherheit · auth"
        case .logout: "Profil · Sitzung"
        case .refresh: "Tools und /api/tools/health abfragen"
        }
    }
}

/// Reine Suchlogik (ohne Ansicht).
struct SearchResults {
    struct NetHit: Hashable {
        let hop: String
        let tool: ToolDescriptor
    }

    let needle: String
    let nets: [NetHit]
    let tools: [ToolDescriptor]
    let events: [ToolEvent]
    let actions: [SearchAction]

    init(query: String, tools allTools: [ToolDescriptor], events allEvents: [ToolEvent]) {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        self.needle = needle
        guard !needle.isEmpty else {
            nets = []; tools = []; events = []; actions = []
            return
        }
        func matches(_ values: [String]) -> Bool { values.contains { $0.lowercased().contains(needle) } }
        nets = allTools.flatMap { tool in
            (tool.wiring?.path ?? []).filter { $0.zone != .device && matches([$0.label]) }.map { NetHit(hop: $0.label, tool: tool) }
        }
        tools = allTools.filter { tool in
            matches([tool.title, tool.displayAddress, tool.part, tool.wiring?.port ?? "", tool.wiring?.route ?? "",
                     tool.vendor ?? "", tool.group.rawValue])
        }
        events = allEvents.filter { matches([$0.toolTitle, $0.part, $0.from, $0.to, $0.httpStatus.map(String.init) ?? ""]) }
        actions = SearchAction.allCases.filter { matches([$0.title, $0.detail]) }
    }

    var count: Int { nets.count + tools.count + events.count + actions.count }
    var areas: Int { [nets.isEmpty, tools.isEmpty, events.isEmpty, actions.isEmpty].filter { !$0 }.count }
}
