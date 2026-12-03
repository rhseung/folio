import AVFoundation
import FolioDomain
import Foundation
import Observation
import Speech

// Claude 패널의 음성 입력이다. 말하는 동안에는 강의 녹음과 같은 받아쓰기(`SpeechAnalyzer`)로 글을 보여 주고, 멈추면 같은 소리를
// Whisper로 다시 받아써 바꾼다. `SpeechAnalyzer`는 한 언어만 받아 한국어 문장 속 영어 용어를 자주 틀리기 때문이다. 소리는 메모리에만
// 두고 파일로 남기지 않는다.
@MainActor @Observable
final class VoiceInput {
    enum State { case idle, preparing, listening, refining }

    private(set) var state = State.idle
    // 지금까지 받아쓴 글이다. 굳은 글 뒤에 아직 바뀔 수 있는 글이 붙는다.
    private(set) var text = ""
    // 시작하지 못한 이유다.
    private(set) var failure: String?

    @ObservationIgnored private var settled = ""
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var analyzer: SpeechAnalyzer?
    @ObservationIgnored private var sink: VoiceSink?
    @ObservationIgnored private var results: Task<Void, Never>?
    @ObservationIgnored private var hints: TranscriptionHints?
    @ObservationIgnored private var held: Task<Bool, Never>?

    func start(locale: Locale, hints: TranscriptionHints?) async {
        guard state == .idle else { return }
        state = .preparing
        text = ""
        settled = ""
        failure = nil
        do {
            guard await AVAudioApplication.requestRecordPermission() else { throw RecorderError.microphoneDenied }
            #if os(iOS)
            try AVAudioSession.sharedInstance().setCategory(
                .playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try AVAudioSession.sharedInstance().setActive(true)
            #endif
            guard SpeechTranscriber.isAvailable, let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
                throw RecorderError.localeUnsupported
            }
            let transcriber = SpeechTranscriber(
                locale: supported, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [])
            if let request = try await SpeechAssets.request(for: transcriber, locale: supported) {
                Task.detached { try? await request.downloadAndInstall() }
                failure = String(localized: .claudeVoiceDownloading)
                state = .idle
                return
            }
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
                throw RecorderError.localeUnsupported
            }
            let (stream, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
            let analyzer = SpeechAnalyzer(modules: [transcriber])
            if let hints { try? await analyzer.setContext(SpeechAssets.context(hints)) }
            try await analyzer.start(inputSequence: stream)

            // 마이크 형식은 위의 대기가 끝난 지금 읽는다. 장치가 없으면 rate가 0이고, 그 형식으로 tap을 걸면 Objective-C 예외가
            // 나서 앱이 종료된다.
            let engine = AVAudioEngine()
            let input = engine.inputNode.outputFormat(forBus: 0)
            guard input.sampleRate > 0, input.channelCount > 0, let sink = VoiceSink(input: input, format: format, analyzer: continuation)
            else {
                continuation.finish()
                throw RecorderError.noMicrophone
            }
            // 준비하는 동안 사용자가 그만뒀으면 마이크를 켜지 않는다.
            guard state == .preparing else {
                continuation.finish()
                return
            }
            sink.install(on: engine.inputNode, format: input)
            engine.prepare()
            try engine.start()
            self.engine = engine
            self.analyzer = analyzer
            self.sink = sink
            self.hints = hints
            state = .listening
            held = Task { await WhisperTranscriber.shared.hold() }
            results = Task { [weak self] in
                do {
                    for try await result in transcriber.results { self?.take(result) }
                } catch {}
            }
        } catch {
            failure = ErrorReason(error).text
            await stop()
        }
    }

    // 마이크를 끄고, 아직 받아쓰는 중인 끝부분까지 기다린 글을 돌려준다.
    @discardableResult
    func stop() async -> String {
        guard state == .preparing || state == .listening else { return text }
        let listening = state == .listening
        state = listening ? .refining : .idle
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        let samples = sink?.close() ?? []
        sink = nil
        if listening { try? await analyzer?.finalizeAndFinishThroughEndOfInput() }
        analyzer = nil
        results?.cancel()
        results = nil
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        if await held?.value == true {
            // 0.5초보다 짧은 소리에서는 Whisper가 없는 말을 지어낸다.
            if samples.count >= VoiceSink.whisperRate / 2,
                let better = try? await WhisperTranscriber.shared.dictate(samples, hints: hints), !better.isEmpty
            {
                settled = better
                text = better
            }
            await WhisperTranscriber.shared.release()
        }
        held = nil
        state = .idle
        return text
    }

    private func take(_ result: SpeechTranscriber.Result) {
        let piece = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
        if result.isFinal {
            if !piece.isEmpty { settled += (settled.isEmpty ? "" : " ") + piece }
            text = settled
        } else {
            text = settled + (settled.isEmpty || piece.isEmpty ? "" : " ") + piece
        }
    }
}

// 오디오 스레드에서 불리므로 잠금으로 지킨다. 마이크의 형식을 받아쓰기가 받는 형식으로 바꿔 넘긴다.
private final class VoiceSink: @unchecked Sendable {
    private let lock = NSLock()
    private let converter: AVAudioConverter
    private let format: AVAudioFormat
    private let analyzer: AsyncStream<AnalyzerInput>.Continuation
    // Whisper가 받는 형식이다.
    static let whisperRate = 16_000
    // 10분이다. 끄지 않고 둔 마이크가 메모리를 끝없이 쓰지 않게 하고, 넘은 뒤의 말은 `SpeechAnalyzer`의 글로 남는다.
    private static let limit = whisperRate * 600
    private let whisperFormat: AVAudioFormat
    private let whisperConverter: AVAudioConverter
    private var samples: [Float] = []
    private var overflowed = false

    init?(input: AVAudioFormat, format: AVAudioFormat, analyzer: AsyncStream<AnalyzerInput>.Continuation) {
        guard let converter = AVAudioConverter(from: input, to: format),
            let whisperFormat = AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: Double(Self.whisperRate), channels: 1, interleaved: false),
            let whisperConverter = AVAudioConverter(from: input, to: whisperFormat)
        else { return nil }
        self.converter = converter
        self.whisperFormat = whisperFormat
        self.whisperConverter = whisperConverter
        self.format = format
        self.analyzer = analyzer
    }

    func install(on node: AVAudioInputNode, format: AVAudioFormat) {
        node.installTap(onBus: 0, bufferSize: 4096, format: format) { [self] buffer, _ in consume(buffer) }
    }

    func consume(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            if let out = convert(buffer, with: converter, to: format) { analyzer.yield(AnalyzerInput(buffer: out)) }
            guard !overflowed, let out = convert(buffer, with: whisperConverter, to: whisperFormat), let data = out.floatChannelData else {
                return
            }
            samples.append(contentsOf: UnsafeBufferPointer(start: data[0], count: Int(out.frameLength)))
            if samples.count > Self.limit {
                overflowed = true
                samples = []
            }
        }
    }

    private func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate).rounded(.up)) + 16
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        nonisolated(unsafe) var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed {
                status.pointee = .noDataNow
                return nil
            }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        return error == nil && out.frameLength > 0 ? out : nil
    }

    // 모아 둔 소리를 돌려준다. 한도를 넘겼으면 비어 있다. 앞부분만 다시 받아쓰면 뒤에 한 말이 글에서 사라진다.
    func close() -> [Float] {
        analyzer.finish()
        return lock.withLock { samples }
    }
}
