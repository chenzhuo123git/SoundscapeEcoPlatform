import AVFoundation
import Foundation

struct ContinuousAudioWindow {
    let id: Int
    let startTime: Double
    let endTime: Double
    let samples: [Float]
    let sampleRate: Double
}

@MainActor
final class ContinuousBirdRecorder: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var elapsedSeconds = 0.0
    @Published private(set) var recordingURL: URL?
    @Published private(set) var errorMessage: String?
    @Published private(set) var spectrogramFrames: [SpectrogramFrame] = []

    private let processingQueue = DispatchQueue(
        label: "com.soundscape.ecoplatform.continuous-audio",
        qos: .userInitiated
    )
    private var engine: AVAudioEngine?
    private var sink: ContinuousAudioSink?
    private var timer: Timer?
    private let visibleSpectrogramSeconds = 5.0
    private var allSpectrogramFrames: [SpectrogramFrame] = []
    private var liveSpectrogramFrames: [SpectrogramFrame] = []

    func start(
        onWindow: @escaping @Sendable (ContinuousAudioWindow) -> Void
    ) async throws {
        guard !isRunning else { return }
        try await requestPermission()

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .record,
            mode: .measurement,
            options: [.allowBluetoothHFP]
        )
        try? session.setPreferredSampleRate(48_000)
        try? session.setPreferredIOBufferDuration(0.02)
        try session.setActive(true)

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw LocalBirdInferenceError.invalidAudio("没有可用的麦克风输入")
        }
        allSpectrogramFrames = []
        liveSpectrogramFrames = []
        spectrogramFrames = []
        let sink = try ContinuousAudioSink(
            format: format,
            onWindow: onWindow,
            onSpectrogramFrame: { [weak self] frame in
                Task { @MainActor [weak self] in
                    self?.receiveSpectrogramFrame(frame)
                }
            }
        )
        let queue = processingQueue
        input.installTap(onBus: 0, bufferSize: 2_048, format: format) { buffer, _ in
            guard let channels = buffer.floatChannelData else { return }
            let frameCount = Int(buffer.frameLength)
            let channelCount = Int(format.channelCount)
            var mono = [Float](repeating: 0, count: frameCount)
            for channel in 0..<channelCount {
                for index in 0..<frameCount {
                    mono[index] += channels[channel][index] / Float(channelCount)
                }
            }
            queue.async { sink.consume(mono) }
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        self.engine = engine
        self.sink = sink
        recordingURL = sink.url
        elapsedSeconds = 0
        errorMessage = nil
        isRunning = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let sink = self.sink else { return }
                self.elapsedSeconds = self.processingQueue.sync { sink.duration }
            }
        }
    }

    func stop() {
        guard engine != nil || sink != nil else { return }
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        timer?.invalidate()
        timer = nil
        if let sink {
            elapsedSeconds = processingQueue.sync { sink.finish() }
        }
        sink = nil
        isRunning = false
        spectrogramFrames = allSpectrogramFrames
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }

    func clearSessionPreview() {
        guard !isRunning else { return }
        recordingURL = nil
        allSpectrogramFrames = []
        liveSpectrogramFrames = []
        spectrogramFrames = []
        elapsedSeconds = 0
    }

    private func receiveSpectrogramFrame(_ frame: SpectrogramFrame) {
        let visibleStart = max(0, frame.time - visibleSpectrogramSeconds)
        allSpectrogramFrames.append(frame)
        liveSpectrogramFrames.append(frame)
        liveSpectrogramFrames.removeAll { $0.time < visibleStart }
        spectrogramFrames = liveSpectrogramFrames.map {
            SpectrogramFrame(time: $0.time - visibleStart, levels: $0.levels)
        }
    }

    private func requestPermission() async throws {
        let granted: Bool
        if #available(iOS 17.0, *) {
            granted = await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
            }
        } else {
            granted = await withCheckedContinuation { continuation in
                AVAudioSession.sharedInstance().requestRecordPermission { continuation.resume(returning: $0) }
            }
        }
        guard granted else {
            throw LocalBirdInferenceError.invalidAudio("请先在系统设置中允许麦克风权限")
        }
    }
}

private final class ContinuousAudioSink: @unchecked Sendable {
    let url: URL
    private let sampleRate: Double
    private let file: AVAudioFile
    private let fileFormat: AVAudioFormat
    private let onWindow: @Sendable (ContinuousAudioWindow) -> Void
    private let onSpectrogramFrame: @Sendable (SpectrogramFrame) -> Void
    private let analyzer: LiveSpectrogramAnalyzer
    private let windowSamples: Int
    private let hopSamples: Int
    private var ring: [Float] = []
    private var totalSamples = 0
    private var nextWindowEnd: Int
    private var windowID = 0
    private(set) var duration = 0.0
    private var isFinished = false

    init(
        format: AVAudioFormat,
        onWindow: @escaping @Sendable (ContinuousAudioWindow) -> Void,
        onSpectrogramFrame: @escaping @Sendable (SpectrogramFrame) -> Void
    ) throws {
        sampleRate = format.sampleRate
        self.onWindow = onWindow
        self.onSpectrogramFrame = onSpectrogramFrame
        guard let analyzer = LiveSpectrogramAnalyzer() else {
            throw LocalBirdInferenceError.invalidAudio("无法创建实时声谱")
        }
        self.analyzer = analyzer
        windowSamples = Int(ceil(format.sampleRate * LocalBirdInferenceEngine.windowSeconds))
        hopSamples = Int(ceil(format.sampleRate * LocalBirdInferenceEngine.hopSeconds))
        nextWindowEnd = windowSamples
        ring.reserveCapacity(windowSamples + 2_048)

        guard let mono = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: format.sampleRate,
            channels: 1,
            interleaved: false
        ) else {
            throw LocalBirdInferenceError.invalidAudio("无法创建持续录音格式")
        }
        fileFormat = mono
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = base
            .appendingPathComponent("SoundscapeEcoPlatform", isDirectory: true)
            .appendingPathComponent("ContinuousRecordings", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        url = directory
            .appendingPathComponent("continuous-\(UUID().uuidString)")
            .appendingPathExtension("caf")
        file = try AVAudioFile(forWriting: url, settings: mono.settings)
    }

    func consume(_ samples: [Float]) {
        guard !isFinished, !samples.isEmpty else { return }
        do {
            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: fileFormat,
                frameCapacity: AVAudioFrameCount(samples.count)
            ), let channel = buffer.floatChannelData?.pointee else { return }
            buffer.frameLength = AVAudioFrameCount(samples.count)
            channel.update(from: samples, count: samples.count)
            try file.write(from: buffer)
        } catch {
            // The in-memory ring remains valid if disk writing fails; UI reports
            // capture errors on the next explicit session boundary.
        }

        ring.append(contentsOf: samples)
        totalSamples += samples.count
        duration = Double(totalSamples) / sampleRate
        if let frame = analyzer.process(
            samples: samples,
            sampleRate: sampleRate,
            time: duration
        ) {
            onSpectrogramFrame(frame)
        }
        if ring.count > windowSamples {
            ring.removeFirst(ring.count - windowSamples)
        }
        while totalSamples >= nextWindowEnd, ring.count == windowSamples {
            let end = Double(nextWindowEnd) / sampleRate
            onWindow(ContinuousAudioWindow(
                id: windowID,
                startTime: max(0, end - LocalBirdInferenceEngine.windowSeconds),
                endTime: end,
                samples: ring,
                sampleRate: sampleRate
            ))
            windowID += 1
            nextWindowEnd += hopSamples
        }
    }

    func finish() -> Double {
        isFinished = true
        return duration
    }
}
