import Foundation
import XCTest
@testable import SpeechDetector

final class SentenceBreakerDetectorTests: XCTestCase {
    func testDetectsBreakpointAfterSilenceAndStableTranscription() {
        var currentTime = Date(timeIntervalSince1970: 0)
        let configuration = SentenceBreakerDetector.Configuration(
            energyFrameSize: 4,
            energyThresholdPercentile: 0.2,
            silenceDurationThreshold: 0.3,
            stableResultCount: 2,
            historyCapacity: 20,
            minimumEnergy: 1e-4
        )
        let detector = SentenceBreakerDetector(configuration: configuration) { currentTime }

        func advance(_ delta: TimeInterval) {
            currentTime = currentTime.addingTimeInterval(delta)
        }

        for _ in 0..<5 {
            _ = detector.ingestEnergyLevel(rms: 0.01, at: currentTime)
            advance(0.05)
        }

        for _ in 0..<4 {
            _ = detector.ingestEnergyLevel(rms: 0.8, at: currentTime)
            advance(0.05)
        }
        XCTAssertEqual(detector.state, .speechDetected)

        advance(0.1)
        XCTAssertNil(detector.updateTranscriptionResult("你好"))
        advance(0.1)
        XCTAssertNil(detector.updateTranscriptionResult("你好"))
        XCTAssertEqual(detector.getCurrentStableText(), "你好")

        var breakpoint: BreakpointDetected?
        for _ in 0..<10 {
            breakpoint = detector.ingestEnergyLevel(rms: 0.01, at: currentTime)
            advance(0.05)
            if breakpoint != nil { break }
        }

        XCTAssertNotNil(breakpoint)
        XCTAssertEqual(breakpoint?.text, "你好")
        XCTAssertEqual(detector.state, .listening)
        XCTAssertNil(detector.getCurrentStableText())
    }

    func testDoesNotBreakWhenTranscriptionKeepsChanging() {
        var currentTime = Date(timeIntervalSince1970: 1)
        let configuration = SentenceBreakerDetector.Configuration(
            energyFrameSize: 4,
            energyThresholdPercentile: 0.3,
            silenceDurationThreshold: 0.4,
            stableResultCount: 3,
            historyCapacity: 30,
            minimumEnergy: 1e-4
        )
        let detector = SentenceBreakerDetector(configuration: configuration) { currentTime }

        func advance(_ delta: TimeInterval) {
            currentTime = currentTime.addingTimeInterval(delta)
        }

        for _ in 0..<6 {
            _ = detector.ingestEnergyLevel(rms: 0.02, at: currentTime)
            advance(0.05)
        }

        for index in 0..<6 {
            _ = detector.ingestEnergyLevel(rms: 0.7, at: currentTime)
            advance(0.05)
            let text = index % 2 == 0 ? "今天天气" : "今天天气不错"
            XCTAssertNil(detector.updateTranscriptionResult(text))
        }

        var detected: BreakpointDetected?
        for _ in 0..<20 {
            detected = detector.ingestEnergyLevel(rms: 0.01, at: currentTime)
            advance(0.05)
            if detected != nil { break }
        }

        XCTAssertNil(detected)
        XCTAssertEqual(detector.state, .readyToBreak)
        XCTAssertNil(detector.getCurrentStableText())
    }

    func testStableTextTracking() {
        var currentTime = Date(timeIntervalSince1970: 5)
        let configuration = SentenceBreakerDetector.Configuration(
            energyFrameSize: 2,
            energyThresholdPercentile: 0.1,
            silenceDurationThreshold: 0.5,
            stableResultCount: 2,
            historyCapacity: 10,
            minimumEnergy: 1e-4
        )
        let detector = SentenceBreakerDetector(configuration: configuration) { currentTime }

        func advance(_ delta: TimeInterval) {
            currentTime = currentTime.addingTimeInterval(delta)
        }

        XCTAssertNil(detector.getCurrentStableText())

        advance(0.1)
        detector.updateTranscriptionResult("你好")
        XCTAssertNil(detector.getCurrentStableText())

        advance(0.1)
        detector.updateTranscriptionResult("你好")
        XCTAssertEqual(detector.getCurrentStableText(), "你好")

        advance(0.1)
        detector.updateTranscriptionResult("你好世界")
        XCTAssertNil(detector.getCurrentStableText())
    }
}
