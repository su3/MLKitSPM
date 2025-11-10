import Foundation

#if canImport(Speech) && canImport(AVFoundation)
import Speech
import AVFoundation

/// 示例引擎：展示如何在 Apple 语音识别回调中集成 `SentenceBreakerDetector`。
public final class AppleSTTEngine: NSObject {
    public enum EngineError: Error {
        case recognizerUnavailable
        case permissionDenied
    }

    private let audioEngine = AVAudioEngine()
    private var recognitionTask: SFSpeechRecognitionTask?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private let speechRecognizer: SFSpeechRecognizer
    private let detector: SentenceBreakerDetector
    private var breakpointHandler: ((BreakpointDetected) -> Void)?
    private var isTapInstalled = false
    private var isRestarting = false

    public init(locale: Locale = Locale(identifier: "zh-CN"), detector: SentenceBreakerDetector = SentenceBreakerDetector()) throws {
        guard let recognizer = SFSpeechRecognizer(locale: locale) else {
            throw EngineError.recognizerUnavailable
        }
        self.speechRecognizer = recognizer
        self.detector = detector
        super.init()
        self.detector.delegate = self
    }

    /// 开始语音识别，并在检测到断句时通过闭包回调。
    public func startRecognition(onBreakpoint: @escaping (BreakpointDetected) -> Void) throws {
        let authorizationStatus = SFSpeechRecognizer.authorizationStatus()
        guard authorizationStatus == .authorized else {
            throw EngineError.permissionDenied
        }
        breakpointHandler = onBreakpoint
        try configureRecognitionSession()
    }

    /// 停止当前识别流程。
    public func stopRecognition() {
        if isTapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            isTapInstalled = false
        }
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.reset()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        detector.reset()
    }

    private func configureRecognitionSession() throws {
        if audioEngine.isRunning || isTapInstalled {
            stopRecognition()
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        recognitionRequest = request

        installAudioTap()
        audioEngine.prepare()
        try audioEngine.start()

        recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }

            if let text = result?.bestTranscription.formattedString {
                if let breakpoint = self.detector.updateTranscriptionResult(text) {
                    self.breakpointHandler?(breakpoint)
                    try? self.restartRecognition()
                }
            }

            if error != nil || (result?.isFinal ?? false) {
                try? self.restartRecognition()
            }
        }
    }

    private func installAudioTap() {
        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: AVAudioFrameCount(detector.configuration.energyFrameSize), format: format) { [weak self] buffer, _ in
            guard let self else { return }
            _ = self.detector.analyzeAudioBuffer(buffer)
            self.recognitionRequest?.append(buffer)
        }
        isTapInstalled = true
    }

    private func restartRecognition() throws {
        if isRestarting {
            return
        }
        isRestarting = true
        defer { isRestarting = false }
        stopRecognition()
        try configureRecognitionSession()
    }
}

extension AppleSTTEngine: SentenceBreakerDetectorDelegate {
    public func onBreakpointDetected(text: String) {
        // `updateTranscriptionResult` 回调中已经传递了完整信息，这里无需重复回调。
    }
}
#endif
