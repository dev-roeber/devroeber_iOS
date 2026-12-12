import SwiftUI
import ToolKit
import DesignSystem

/// Tab 2.4 „Suche“: Name, Adresse, Bauteil, Port und Anbieter.
struct ToolSearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens
    @State private var query = ""

    var body: some View {
        SchaltwerkPage(title: "Suche") {
            if !query.isEmpty && results.isEmpty {
                SurfaceCard {
                    VStack(alignment: .leading, spacing: tokens.spacing.s) {
                        Kicker("Kein Treffer")
                        Text("Nichts passt zu „\(query)“.")
                            .font(tokens.typography.body)
                            .foregroundStyle(tokens.palette.textSecondary)
                    }
                }
            } else {
                ToolGroupList(tools: results)
            }
        }
        .searchable(text: $query, prompt: "Tool, Bauteil oder Port")
    }

    private var results: [ToolDescriptor] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return model.tools }
        return model.tools.filter { tool in
            [tool.title, tool.displayAddress, tool.part, tool.wiring?.port ?? "", tool.vendor ?? "", tool.group.rawValue]
                .contains { $0.lowercased().contains(needle) }
        }
    }
}
