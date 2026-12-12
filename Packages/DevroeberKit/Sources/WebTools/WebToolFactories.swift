import SwiftUI
import Core
import ToolKit

/// Fallback für jedes Tool ohne natives Modul: Web-Ansicht in der App.
public struct WebToolFactory: ToolModuleFactory {
    public let name = "web"

    public init() {}

    public func canHandle(_ descriptor: ToolDescriptor) -> Bool { true }

    public func makeModule(for descriptor: ToolDescriptor) -> any ToolModule {
        WebToolModule(descriptor: descriptor, presentation: .push)
    }
}

/// Vollbild-Hülle für Web-Oberflächen, die den ganzen Bildschirm brauchen (noVNC: Windows-VM, Firefox).
public struct ImmersiveWebToolFactory: ToolModuleFactory {
    public let name = "immersive-web"
    public let toolIDs: Set<String>

    public init(toolIDs: Set<String>) {
        self.toolIDs = toolIDs
    }

    public func canHandle(_ descriptor: ToolDescriptor) -> Bool { toolIDs.contains(descriptor.id) }

    public func makeModule(for descriptor: ToolDescriptor) -> any ToolModule {
        WebToolModule(descriptor: descriptor, presentation: .fullScreen)
    }
}

public struct WebToolModule: ToolModule {
    public let descriptor: ToolDescriptor
    public let presentation: ToolPresentation

    public init(descriptor: ToolDescriptor, presentation: ToolPresentation) {
        self.descriptor = descriptor
        self.presentation = presentation
    }

    @MainActor
    public func makeRootView(context: ToolContext) -> AnyView {
        AnyView(WebToolScreen(descriptor: descriptor, context: context, immersive: presentation == .fullScreen))
    }
}
