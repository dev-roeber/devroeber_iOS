#if canImport(SwiftUI)
import SwiftUI
import ToolKit

/// Natives Filesharing statt Web-Oberfläche.
public struct FilesharingToolFactory: ToolModuleFactory {
    public let name = "filesharing"
    public init() {}
    public func canHandle(_ descriptor: ToolDescriptor) -> Bool { descriptor.id == "filesharing" }
    public func makeModule(for descriptor: ToolDescriptor) -> any ToolModule { FilesharingModule(descriptor: descriptor) }
}

struct FilesharingModule: ToolModule {
    let descriptor: ToolDescriptor

    @MainActor func makeRootView(context: ToolContext) -> AnyView {
        AnyView(FilesharingView(descriptor: descriptor, context: context))
    }
}
#endif
