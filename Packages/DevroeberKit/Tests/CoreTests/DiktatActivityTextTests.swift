import Foundation
import Testing
@testable import Core

@Suite struct DiktatActivityTextTests {
    @Test func quantizesLevel() {
        #expect(DiktatActivityText.quantized(0.04) == 0)
        #expect(DiktatActivityText.quantized(0.46) == 0.5)
        #expect(DiktatActivityText.quantized(3) == 1)
        #expect(DiktatActivityText.quantized(-1) == 0)
    }

    @Test func snippetKeepsLastWords() {
        #expect(DiktatActivityText.snippet("  ") == nil)
        #expect(DiktatActivityText.snippet("kurz") == "kurz")
        let long = "eins zwei drei vier fünf sechs sieben acht neun zehn"
        #expect(DiktatActivityText.snippet(long, maxLength: 20) == "…acht neun zehn")
    }

    @Test func formatsDuration() {
        #expect(DiktatActivityText.duration(0) == "0:00")
        #expect(DiktatActivityText.duration(125.9) == "2:05")
    }

    @MainActor @Test func controlStopsRegisteredRecording() {
        let flag = Flag()
        DiktatControl.stopHandler = { flag.value = true }
        #expect(DiktatControl.stop())
        #expect(flag.value)
        DiktatControl.stopHandler = nil
        #expect(!DiktatControl.stop())
    }
}

@MainActor private final class Flag { var value = false }
