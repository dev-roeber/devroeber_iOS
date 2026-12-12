import SwiftUI
import ToolKit

struct ToolSearchView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""

    var body: some View {
        NavigationStack {
            ToolList(tools: results)
                .navigationTitle("Suche")
                .overlay {
                    if !query.isEmpty && results.isEmpty {
                        ContentUnavailableView.search(text: query)
                    }
                }
        }
        .searchable(text: $query, prompt: "Tools durchsuchen")
    }

    private var results: [ToolDescriptor] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return model.tools }
        return model.tools.filter {
            $0.title.lowercased().contains(needle)
                || $0.displayAddress.lowercased().contains(needle)
                || ($0.vendor?.lowercased().contains(needle) ?? false)
        }
    }
}
