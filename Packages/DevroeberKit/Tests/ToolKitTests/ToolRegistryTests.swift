import Foundation
import Testing
@testable import ToolKit
#if canImport(SwiftUI)
import SwiftUI
#endif

private struct StubModule: ToolModule {
    let descriptor: ToolDescriptor
    let presentation: ToolPresentation
    let origin: String

    #if canImport(SwiftUI)
    @MainActor func makeRootView(context: ToolContext) -> AnyView { AnyView(EmptyView()) }
    #endif
}

private struct StubFactory: ToolModuleFactory {
    let name: String
    let ids: Set<String>?
    let presentation: ToolPresentation

    func canHandle(_ descriptor: ToolDescriptor) -> Bool { ids?.contains(descriptor.id) ?? true }
    func makeModule(for descriptor: ToolDescriptor) -> any ToolModule {
        StubModule(descriptor: descriptor, presentation: presentation, origin: name)
    }
}

@Suite struct ToolRegistryTests {
    let registry = ToolRegistry(
        factories: [
            StubFactory(name: "filesharing", ids: ["filesharing"], presentation: .push),
            StubFactory(name: "immersive", ids: ["windows-vm", "firefox"], presentation: .fullScreen),
        ],
        fallback: StubFactory(name: "web", ids: nil, presentation: .push)
    )

    func descriptor(_ id: String) -> ToolDescriptor {
        ToolDescriptor(id: id, title: id, symbol: "x", url: URL(string: "https://devroeber.de/\(id)/")!,
                       scope: .public, tier: .priority, order: 0)
    }

    @Test func specificFactoryWins() {
        #expect(registry.factory(for: descriptor("filesharing")).name == "filesharing")
        #expect(registry.module(for: descriptor("windows-vm")).presentation == .fullScreen)
    }

    @Test func unknownToolsFallBackToWeb() {
        #expect(registry.factory(for: descriptor("ytdl")).name == "web")
        #expect(registry.module(for: descriptor("ytdl")).presentation == .push)
    }
}
