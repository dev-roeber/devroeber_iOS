import Testing
import UIKit
@testable import DesignSystem

@MainActor
@Suite struct DesignSystemTests {
    @Test func bundledFontsRegister() {
        SchaltwerkFonts.register()
        for name in SchaltwerkFonts.allPostScriptNames {
            #expect(UIFont(name: name, size: 15) != nil, "Schrift fehlt: \(name)")
        }
    }

    @Test func statusLabelsAreHonest() {
        #expect(StatusLevel.unknown.label == "keine Daten")
        #expect(!StatusLevel.online.blinks)
        #expect(StatusLevel.offline.blinks)
    }

    @Test func heatmapNoDataCovers24Hours() {
        #expect(HeatmapStrip.noData.values.count == 48)
    }
}
