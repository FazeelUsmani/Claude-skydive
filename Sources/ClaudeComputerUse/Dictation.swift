import AVFoundation
import Observation
@preconcurrency import Speech

@MainActor @Observable final class Dictation {
    private(set) var listening = false
    var message = ""
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognition: SFSpeechRecognitionTask?
    private var deadline: Task<Void, Never>?
    private var generation = UUID()

    func start(update: @escaping @MainActor (String) -> Void) {
        guard !listening, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
            SFSpeechRecognizer.authorizationStatus() == .authorized
        else { return }
        guard let recognizer = SFSpeechRecognizer(locale: .current),
            recognizer.supportsOnDeviceRecognition, recognizer.isAvailable
        else {
            message = "On-device speech is unavailable for the current locale."
            return
        }
        let engine = AVAudioEngine()
        let node = engine.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            message = "No microphone available."
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        node.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.tap(for: request))
        self.engine = engine
        self.request = request
        let token = generation
        message = ""
        listening = true
        recognition = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let finished = result?.isFinal == true
            let failed = error != nil
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                if let text { update(text) }
                if failed { self.message = "Dictation ended. Review the transcript." }
                if finished || failed { self.stop() }
            }
        }
        do {
            engine.prepare()
            try engine.start()
            deadline = Task { [weak self] in
                try? await Task.sleep(for: .seconds(30))
                if !Task.isCancelled { self?.stop() }
            }
        } catch {
            stop()
            message = "Could not start the microphone."
        }
    }

    // The audio tap runs on a real-time thread, outside the UI actor.
    private nonisolated static func tap(for request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock
    {
        { buffer, _ in request.append(buffer) }
    }

    func stop() {
        generation = UUID()
        deadline?.cancel()
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        recognition?.cancel()
        engine = nil
        request = nil
        recognition = nil
        listening = false
    }
}
