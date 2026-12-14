import Foundation
import Testing
@testable import ShareFeature

@Suite struct ShareContentTests {
    private func file(_ name: String) -> ShareContent.File {
        ShareContent.File(url: URL(fileURLWithPath: "/tmp/\(name)"),
                          kind: ShareContent.kind(forExtension: (name as NSString).pathExtension))
    }

    @Test func webLinkGoesToYtdl() {
        let content = ShareContent(webURL: URL(string: "https://example.com/watch?v=1"))
        #expect(content.targets == [.ytdlVideo, .ytdlAudio])
        #expect(ShareContent.isWebURL(URL(string: "https://x.y")!))
        #expect(!ShareContent.isWebURL(URL(fileURLWithPath: "/tmp/a")))
    }

    @Test func targetsByFileKind() {
        #expect(ShareContent(files: [file("a.HEIC"), file("b.mov")]).targets == [.filesharing, .upscaler])
        #expect(ShareContent(files: [file("memo.m4a")]).targets == [.filesharing, .diktat])
        #expect(ShareContent(files: [file("clip.mp4")]).targets == [.filesharing, .upscaler, .diktat])
        #expect(ShareContent(files: [file("doc.pdf"), file("a.jpg")]).targets == [.filesharing])
        #expect(ShareContent().targets.isEmpty)
    }

    @Test func filesWinOverPageURL() {
        // Safari teilt beim Bild oft auch die Seitenadresse mit: dann zählen die Dateien.
        let content = ShareContent(webURL: URL(string: "https://example.com"), files: [file("a.png")])
        #expect(content.targets == [.filesharing, .upscaler])
    }

    @Test func clipboard() {
        #expect(ShareContent.clipboardText(["https://a", "https://b"]) == "https://a\nhttps://b")
    }
}
