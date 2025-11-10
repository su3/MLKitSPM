import Foundation
#if canImport(AVFoundation)
import AVFoundation
#endif

public struct BreakpointDetected: Equatable {
    public let text: String
    public let timestamp: Date
    public let confidence: Double

    public init(text: String, timestamp: Date, confidence: Double) {
        self.text = text
        self.timestamp = timestamp
        self.confidence = confidence
    }
}

public enum DetectorState: Equatable {
    case listening
    case speechDetected
    case silenceDetected
    case readyToBreak
}

public protocol SentenceBreakerDetectorDelegate: AnyObject {
    func onBreakpointDetected(text: String)
}

public final class SentenceBreakerDetector {
    public struct Configuration {
        public let energyFrameSize: Int
        public let energyThresholdPercentile: Double
        public let silenceDurationThreshold: TimeInterval
        public let stableResultCount: Int
        public let historyCapacity: Int
        public let minimumEnergy: Double

        public static let `default` = Configuration(
            energyFrameSize: 1024,
            energyThresholdPercentile: 0.2,
            silenceDurationThreshold: 0.8,
            stableResultCount: 3,
            historyCapacity: 50,
            minimumEnergy: 1e-4
        )

        public init(
            energyFrameSize: Int,
            energyThresholdPercentile: Double,
            silenceDurationThreshold: TimeInterval,
            stableResultCount: Int,
            historyCapacity: Int,
            minimumEnergy: Double
        ) {
            self.energyFrameSize = max(1, energyFrameSize)
            self.energyThresholdPercentile = min(max(energyThresholdPercentile, 0.0), 1.0)
            self.silenceDurationThreshold = max(0.05, silenceDurationThreshold)
            self.stableResultCount = max(1, stableResultCount)
            self.historyCapacity = max(historyCapacity, stableResultCount)
            self.minimumEnergy = max(minimumEnergy, 1e-8)
        }
    }

    private struct EnergyFrame {
        let timestamp: Date
        let rms: Double
    }

    private struct TranscriptionSnapshot {
        let timestamp: Date
        let text: String
    }

    public private(set) var state: DetectorState = .listening
    public weak var delegate: SentenceBreakerDetectorDelegate?
    public private(set) var lastDetectedBreakpoint: BreakpointDetected?

    public let configuration: Configuration
    private let timestampProvider: () -> Date

    private var energyHistory: [EnergyFrame] = []
    private var transcriptionHistory: [TranscriptionSnapshot] = []

    private var silenceStartDate: Date?
    private var stableSinceDate: Date?
    private var currentStableText: String?

    public init(
        configuration: Configuration = .default,
        timestampProvider: @escaping () -> Date = Date.init
    ) {
        self.configuration = configuration
        self.timestampProvider = timestampProvider
    }

    #if canImport(AVFoundation)
    public func analyzeAudioBuffer(_ buffer: AVAudioPCMBuffer) -> BreakpointDetected? {
        guard let channelData = buffer.floatChannelData else { return nil }
        let channelCount = Int(buffer.format.channelCount)
        guard channelCount > 0 else { return nil }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return nil }

        let sampleRate = buffer.format.sampleRate > 0 ? buffer.format.sampleRate : 16_000
        let now = timestampProvider()
        let frameSize = configuration.energyFrameSize
        var index = 0
        var latestBreakpoint: BreakpointDetected?

        while index < frameLength {
            let currentFrameCount = min(frameSize, frameLength - index)
            var energyAccumulator: Double = 0

            for channel in 0..<channelCount {
                let channelPointer = channelData[channel]
                for sampleIndex in 0..<currentFrameCount {
                    let sample = channelPointer[index + sampleIndex]
                    energyAccumulator += Double(sample * sample)
                }
            }

            let totalSamples = currentFrameCount * channelCount
            let rms = sqrt(energyAccumulator / Double(max(totalSamples, 1)))
            let timeOffset = Double(index) / max(sampleRate, 1)
            let timestamp = now.addingTimeInterval(timeOffset)
            latestBreakpoint = ingestEnergyLevel(rms: rms, at: timestamp) ?? latestBreakpoint
            index += currentFrameCount
        }

        return latestBreakpoint
    }
    #endif

    @discardableResult
    public func ingestEnergyLevel(rms: Double, at timestamp: Date? = nil) -> BreakpointDetected? {
        let now = timestamp ?? timestampProvider()
        appendEnergy(rms: rms, at: now)

        let threshold = currentEnergyThreshold()
        let isSpeech = rms > (threshold + configuration.minimumEnergy)

        if isSpeech {
            silenceStartDate = nil
            switch state {
            case .listening, .silenceDetected, .readyToBreak:
                state = .speechDetected
            case .speechDetected:
                break
            }
        } else {
            if state == .speechDetected {
                state = .silenceDetected
                silenceStartDate = now
            }

            if silenceStartDate == nil {
                silenceStartDate = now
            }

            if let silenceStartDate {
                let silenceDuration = now.timeIntervalSince(silenceStartDate)
                if silenceDuration >= configuration.silenceDurationThreshold {
                    state = .readyToBreak
                } else if state == .speechDetected {
                    state = .silenceDetected
                } else if state == .listening {
                    state = .silenceDetected
                }
            }
        }

        return evaluateForBreakpoint(now: now)
    }

    @discardableResult
    public func updateTranscriptionResult(_ text: String) -> BreakpointDetected? {
        let normalizedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = timestampProvider()

        appendTranscription(text: normalizedText, at: now)

        let stableCount = consecutiveStableCount()
        if stableCount >= configuration.stableResultCount && !normalizedText.isEmpty {
            currentStableText = normalizedText
            if stableSinceDate == nil {
                stableSinceDate = now
            }
        } else {
            currentStableText = nil
            stableSinceDate = nil
        }

        return evaluateForBreakpoint(now: now)
    }

    public func getCurrentStableText() -> String? {
        currentStableText
    }

    public func reset() {
        state = .listening
        energyHistory.removeAll()
        transcriptionHistory.removeAll()
        silenceStartDate = nil
        stableSinceDate = nil
        currentStableText = nil
        lastDetectedBreakpoint = nil
    }

    private func appendEnergy(rms: Double, at timestamp: Date) {
        energyHistory.append(EnergyFrame(timestamp: timestamp, rms: rms))
        if energyHistory.count > configuration.historyCapacity {
            energyHistory.removeFirst(energyHistory.count - configuration.historyCapacity)
        }
    }

    private func appendTranscription(text: String, at timestamp: Date) {
        transcriptionHistory.append(TranscriptionSnapshot(timestamp: timestamp, text: text))
        if transcriptionHistory.count > configuration.historyCapacity {
            transcriptionHistory.removeFirst(transcriptionHistory.count - configuration.historyCapacity)
        }
    }

    private func currentEnergyThreshold() -> Double {
        guard !energyHistory.isEmpty else { return configuration.minimumEnergy }
        let values = energyHistory.map { $0.rms }.sorted()
        let clampedPercentile = min(max(configuration.energyThresholdPercentile, 0.0), 1.0)
        let index = Int(Double(values.count - 1) * clampedPercentile)
        return max(configuration.minimumEnergy, values[max(0, min(index, values.count - 1))])
    }

    private func consecutiveStableCount() -> Int {
        guard let last = transcriptionHistory.last else { return 0 }
        var count = 0
        for snapshot in transcriptionHistory.reversed() {
            if snapshot.text == last.text {
                count += 1
            } else {
                break
            }
        }
        return count
    }

    private func evaluateForBreakpoint(now: Date) -> BreakpointDetected? {
        guard state == .readyToBreak else { return nil }
        guard let stableText = currentStableText, !stableText.isEmpty else { return nil }
        let stabilityCount = consecutiveStableCount()
        guard stabilityCount >= configuration.stableResultCount else { return nil }
        guard let silenceStartDate else { return nil }

        let silenceDuration = now.timeIntervalSince(silenceStartDate)
        guard silenceDuration >= configuration.silenceDurationThreshold else { return nil }

        let stabilityScore = min(1.0, Double(stabilityCount) / Double(configuration.stableResultCount))
        let stabilityDuration = stableSinceDate.map { max(0, now.timeIntervalSince($0)) } ?? 0
        let stabilityDurationScore = min(1.0, stabilityDuration / configuration.silenceDurationThreshold)
        let silenceScore = min(1.0, silenceDuration / configuration.silenceDurationThreshold)
        let confidence = max(0.0, min(1.0, 0.4 * stabilityScore + 0.3 * silenceScore + 0.3 * stabilityDurationScore))

        let breakpoint = BreakpointDetected(text: stableText, timestamp: now, confidence: confidence)
        lastDetectedBreakpoint = breakpoint
        delegate?.onBreakpointDetected(text: stableText)
        transitionToListening()
        return breakpoint
    }

    private func transitionToListening() {
        state = .listening
        transcriptionHistory.removeAll()
        silenceStartDate = nil
        stableSinceDate = nil
        currentStableText = nil
    }
}
