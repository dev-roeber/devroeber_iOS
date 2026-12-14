import SwiftUI

/// Native Liquid Glass controls. Fall back to a checked menu when labels do not fit.
public struct GlassSelection<Value: Hashable>: View {
    private let title: String
    @Binding private var selection: Value
    private let values: [Value]
    private let label: (Value) -> String
    @Environment(\.designTokens) private var tokens

    public init(_ title: String, selection: Binding<Value>, values: [Value],
                label: @escaping (Value) -> String) {
        self.title = title
        self._selection = selection
        self.values = values
        self.label = label
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            GlassEffectContainer(spacing: 4) {
                HStack(spacing: 6) {
                    ForEach(values, id: \.self) { value in
                        if value == selection {
                            choice(value).buttonStyle(.glassProminent)
                                .tint(tokens.palette.cyan)
                                .accessibilityAddTraits(.isSelected)
                        } else {
                            choice(value).buttonStyle(.glass)
                        }
                    }
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            Menu {
                Picker(title, selection: $selection) {
                    ForEach(values, id: \.self) { value in Text(label(value)).tag(value) }
                }
            } label: {
                Label(title + " · " + label(selection), systemImage: "chevron.up.chevron.down")
            }
            .buttonStyle(.glass)
        }
        .frame(maxWidth: .infinity)
    }

    private func choice(_ value: Value) -> some View {
        Button { selection = value } label: {
            Text(label(value)).font(.subheadline.weight(.medium)).padding(.vertical, 4)
        }
        .accessibilityHint(title)
    }
}
