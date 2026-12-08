import Accelerate
import AVFoundation
import CoreML
import Foundation

struct LocalBirdPrediction: Hashable {
    let index: Int
    let code: String
    let probability: Double
}

struct LocalInferenceWindow: Identifiable, Hashable {
    let id: Int
    let startTime: Double
    let endTime: Double
    let predictions: [LocalBirdPrediction]
}

struct LocalRecognitionEvent: Identifiable, Hashable {
    let id: UUID
    let code: String
    var startTime: Double
    var endTime: Double
    var peakProbability: Double
    var rawWindowIDs: [Int]
}

struct LocalLongAudioResult: Hashable {
    let duration: Double
    let windows: [LocalInferenceWindow]
    let events: [LocalRecognitionEvent]
}

struct LocalInferenceWarmupMetrics: Hashable {
    let totalSeconds: Double
    let featureAndPredictionSeconds: Double
}

enum LocalBirdInferenceError: LocalizedError {
    case unavailable(String)
    case invalidAudio(String)
    case invalidModelOutput

    var errorDescription: String? {
        switch self {
        case .unavailable(let message), .invalidAudio(let message): return message
        case .invalidModelOutput: return "本地模型返回了无效结果"
        }
    }
}

/// Serializes access to the 176 MB Jiangsu WeBird model. Every inference keeps at
/// most one five-second mono window and one [1, 626, 256] feature tensor alive.
actor LocalBirdInferenceEngine {
    static let shared = LocalBirdInferenceEngine()

    static let sampleRate = 32_000.0
    static let windowSeconds = 5.0
    static let hopSeconds = 1.5

    private let model: MLModel
    private let labels: [String]
    private let extractor: WeBirdFeatureExtractor
    private var hasWarmedUp = false

    init(bundle: Bundle = .main) {
        guard let directory = bundle.url(
            forResource: "ModelResources",
            withExtension: nil
        ) else {
            preconditionFailure("本地 WeBird 资源目录不完整")
        }
        do {
            let loaded = try Self.loadResources(from: directory)
            model = loaded.model
            labels = loaded.labels
            extractor = loaded.extractor
        } catch {
            preconditionFailure("本地 WeBird 资源无法加载：\(error.localizedDescription)")
        }
    }

    init(resourceDirectory: URL) throws {
        let loaded = try Self.loadResources(from: resourceDirectory)
        model = loaded.model
        labels = loaded.labels
        extractor = loaded.extractor
    }

    private static func loadResources(
        from directory: URL
    ) throws -> (model: MLModel, labels: [String], extractor: WeBirdFeatureExtractor) {
        do {
            let modelURL = directory.appendingPathComponent(
                "JiangsuWeBirdConvNeXt.mlmodelc",
                isDirectory: true
            )
            let labelsURL = directory.appendingPathComponent("webird_labels.json")
            let melURL = directory.appendingPathComponent("webird_mel_filter_f32.bin")
            let configuration = MLModelConfiguration()
            configuration.computeUnits = .all
            let model = try MLModel(contentsOf: modelURL, configuration: configuration)
            let labels = try JSONDecoder().decode([String].self, from: Data(contentsOf: labelsURL))
            guard labels.count == 481 else {
                throw LocalBirdInferenceError.unavailable("本地 WeBird 标签数量异常")
            }
            return (model, labels, try WeBirdFeatureExtractor(melURL: melURL))
        } catch {
            throw LocalBirdInferenceError.unavailable(
                "本地 WeBird 资源无法加载：\(error.localizedDescription)"
            )
        }
    }

    /// Loads all lazy Core ML state before microphone capture begins. The
    /// silent prediction is deliberately discarded and never reaches the UI.
    func warmUp() throws -> LocalInferenceWarmupMetrics {
        let start = ProcessInfo.processInfo.systemUptime
        if !hasWarmedUp {
            let predictionStart = ProcessInfo.processInfo.systemUptime
            _ = try predict(
                samples: [Float](
                    repeating: 0,
                    count: Int(Self.sampleRate * Self.windowSeconds)
                ),
                topK: 1
            )
            let predictionSeconds = ProcessInfo.processInfo.systemUptime - predictionStart
            hasWarmedUp = true
            return LocalInferenceWarmupMetrics(
                totalSeconds: ProcessInfo.processInfo.systemUptime - start,
                featureAndPredictionSeconds: predictionSeconds
            )
        }
        return LocalInferenceWarmupMetrics(
            totalSeconds: ProcessInfo.processInfo.systemUptime - start,
            featureAndPredictionSeconds: 0
        )
    }

    func predict(samples: [Float], topK: Int = 5) throws -> [LocalBirdPrediction] {
        let features = try extractor.makeFeatures(samples: samples)
        let provider = try MLDictionaryFeatureProvider(dictionary: ["features": features])
        let output = try model.prediction(from: provider)
        guard let logits = output.featureValue(for: "logits")?.multiArrayValue,
              logits.count == labels.count else {
            throw LocalBirdInferenceError.invalidModelOutput
        }

        let ranked = (0..<labels.count).map { index -> LocalBirdPrediction in
            let logit = logits[index].doubleValue
            return LocalBirdPrediction(
                index: index,
                code: labels[index],
                probability: 1 / (1 + exp(-logit))
            )
        }.sorted { $0.probability > $1.probability }
        return Array(ranked.prefix(max(1, min(topK, labels.count))))
    }

    func predict(
        samples: [Float],
        sampleRate: Double,
        topK: Int = 5
    ) throws -> [LocalBirdPrediction] {
        let targetCount = Int(Self.sampleRate * Self.windowSeconds)
        guard sampleRate > 0 else {
            throw LocalBirdInferenceError.invalidAudio("无效的麦克风采样率")
        }
        if sampleRate == Self.sampleRate {
            return try predict(samples: samples, topK: topK)
        }
        let ratio = sampleRate / Self.sampleRate
        var resampled = [Float](repeating: 0, count: targetCount)
        for index in 0..<targetCount {
            let source = Double(index) * ratio
            let lower = Int(source)
            guard lower < samples.count else { break }
            let upper = min(samples.count - 1, lower + 1)
            let fraction = Float(source - Double(lower))
            resampled[index] = samples[lower] * (1 - fraction) + samples[upper] * fraction
        }
        return try predict(samples: resampled, topK: topK)
    }

    func analyzeFile(
        at url: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> LocalLongAudioResult {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }

        let reader = try AudioWindowReader(url: url)
        let duration = reader.duration
        guard duration > 0 else {
            throw LocalBirdInferenceError.invalidAudio("音频文件为空")
        }

        var windowStarts: [Double] = []
        var candidate = 0.0
        while candidate + Self.windowSeconds <= duration + 0.000_001 {
            windowStarts.append(candidate)
            candidate += Self.hopSeconds
        }
        if windowStarts.isEmpty {
            windowStarts = [0]
        } else if let last = windowStarts.last,
                  last + Self.windowSeconds < duration - 0.000_001 {
            windowStarts.append(last + Self.hopSeconds)
        }
        let windowCount = windowStarts.count
        var windows: [LocalInferenceWindow] = []
        windows.reserveCapacity(windowCount)
        var events: [LocalRecognitionEvent] = []

        for (index, start) in windowStarts.enumerated() {
            try Task.checkCancellation()
            let samples = try reader.readWindow(startTime: start, seconds: Self.windowSeconds)
            let predictions = try predict(samples: samples, topK: 5)
            let window = LocalInferenceWindow(
                id: index,
                startTime: start,
                endTime: min(duration, start + Self.windowSeconds),
                predictions: predictions
            )
            windows.append(window)
            Self.merge(window: window, into: &events)
            progress(Double(index + 1) / Double(windowCount))
            await Task.yield()
        }

        return LocalLongAudioResult(duration: duration, windows: windows, events: events)
    }

    private static func merge(
        window: LocalInferenceWindow,
        into events: inout [LocalRecognitionEvent]
    ) {
        // Keep the raw-window mapping. Only adjacent/overlapping windows carrying
        // the same Top5 species are merged; no frequency box is inferred here.
        for prediction in window.predictions {
            if let index = events.lastIndex(where: {
                $0.code == prediction.code && window.startTime <= $0.endTime + 0.001
            }) {
                events[index].endTime = max(events[index].endTime, window.endTime)
                events[index].peakProbability = max(
                    events[index].peakProbability,
                    prediction.probability
                )
                events[index].rawWindowIDs.append(window.id)
            } else {
                events.append(LocalRecognitionEvent(
                    id: UUID(),
                    code: prediction.code,
                    startTime: window.startTime,
                    endTime: window.endTime,
                    peakProbability: prediction.probability,
                    rawWindowIDs: [window.id]
                ))
            }
        }
        events.sort {
            if $0.startTime == $1.startTime { return $0.peakProbability > $1.peakProbability }
            return $0.startTime < $1.startTime
        }
    }
}

private final class WeBirdFeatureExtractor {
    private let nFFT = 2_048
    private let hop = 256
    private let melBins = 256
    private let frequencyBins = 1_025
    private let melWeights: [Float]
    private let window: [Float]
    private let dft: OpaquePointer

    init(melURL: URL) throws {
        let data = try Data(contentsOf: melURL, options: .mappedIfSafe)
        let expectedBytes = frequencyBins * melBins * MemoryLayout<Float>.size
        guard data.count == expectedBytes else {
            throw LocalBirdInferenceError.unavailable("本地 mel 滤波矩阵尺寸异常")
        }
        melWeights = data.withUnsafeBytes { raw in
            Array(raw.bindMemory(to: Float.self))
        }
        let fftSize = 2_048
        window = (0..<fftSize).map { index in
            0.5 - 0.5 * cos(2 * .pi * Float(index) / Float(fftSize))
        }
        guard let setup = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(fftSize), .FORWARD) else {
            throw LocalBirdInferenceError.unavailable("无法创建本地 FFT 计划")
        }
        dft = setup
    }

    deinit {
        vDSP_DFT_DestroySetup(dft)
    }

    func makeFeatures(samples input: [Float]) throws -> MLMultiArray {
        let targetCount = Int(LocalBirdInferenceEngine.sampleRate * LocalBirdInferenceEngine.windowSeconds)
        var samples = Array(input.prefix(targetCount))
        if samples.count < targetCount {
            samples.append(contentsOf: repeatElement(0, count: targetCount - samples.count))
        }

        let frameCount = targetCount / hop + 1
        let features = try MLMultiArray(
            shape: [1, NSNumber(value: frameCount), NSNumber(value: melBins)],
            dataType: .float32
        )
        let featurePointer = features.dataPointer.bindMemory(
            to: Float.self,
            capacity: frameCount * melBins
        )
        var realInput = [Float](repeating: 0, count: nFFT)
        var imaginaryInput = [Float](repeating: 0, count: nFFT)
        var realOutput = [Float](repeating: 0, count: nFFT)
        var imaginaryOutput = [Float](repeating: 0, count: nFFT)
        var power = [Float](repeating: 0, count: frequencyBins)

        for frame in 0..<frameCount {
            let paddedStart = frame * hop
            for sampleIndex in 0..<nFFT {
                let sourceIndex = reflectedIndex(
                    paddedStart + sampleIndex - nFFT / 2,
                    count: samples.count
                )
                realInput[sampleIndex] = samples[sourceIndex] * window[sampleIndex]
                imaginaryInput[sampleIndex] = 0
            }
            vDSP_DFT_Execute(
                dft,
                &realInput,
                &imaginaryInput,
                &realOutput,
                &imaginaryOutput
            )
            for frequency in 0..<frequencyBins {
                let real = realOutput[frequency]
                let imaginary = imaginaryOutput[frequency]
                power[frequency] = real * real + imaginary * imaginary
            }
            let rowOffset = frame * melBins
            for mel in 0..<melBins {
                var energy: Float = 0
                var weightIndex = mel
                for frequency in 0..<frequencyBins {
                    energy += power[frequency] * melWeights[weightIndex]
                    weightIndex += melBins
                }
                let decibels = 10 * log10(max(energy, 1.0e-10))
                featurePointer[rowOffset + mel] = (decibels + 13.369) / 13.162
            }
        }
        return features
    }

    private func reflectedIndex(_ index: Int, count: Int) -> Int {
        guard count > 1 else { return 0 }
        var value = index
        while value < 0 || value >= count {
            value = value < 0 ? -value : 2 * count - 2 - value
        }
        return value
    }
}

private final class AudioWindowReader {
    private let file: AVAudioFile
    private let sourceFormat: AVAudioFormat
    let duration: Double

    init(url: URL) throws {
        file = try AVAudioFile(
            forReading: url,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        sourceFormat = file.processingFormat
        guard sourceFormat.sampleRate > 0, sourceFormat.channelCount > 0 else {
            throw LocalBirdInferenceError.invalidAudio("无法读取该音频格式")
        }
        duration = Double(file.length) / sourceFormat.sampleRate
    }

    func readWindow(startTime: Double, seconds: Double) throws -> [Float] {
        let startFrame = AVAudioFramePosition(startTime * sourceFormat.sampleRate)
        let requested = AVAudioFrameCount(ceil(seconds * sourceFormat.sampleRate))
        let available = max(0, file.length - startFrame)
        let count = AVAudioFrameCount(min(AVAudioFramePosition(requested), available))
        guard count > 0 else {
            return [Float](repeating: 0, count: Int(LocalBirdInferenceEngine.sampleRate * seconds))
        }
        file.framePosition = startFrame
        guard let sourceBuffer = AVAudioPCMBuffer(
            pcmFormat: sourceFormat,
            frameCapacity: count
        ) else {
            throw LocalBirdInferenceError.invalidAudio("无法创建音频窗口")
        }
        try file.read(into: sourceBuffer, frameCount: count)
        guard let channels = sourceBuffer.floatChannelData else {
            throw LocalBirdInferenceError.invalidAudio("无法解码音频样本")
        }
        let frameCount = Int(sourceBuffer.frameLength)
        let channelCount = Int(sourceFormat.channelCount)
        var mono = [Float](repeating: 0, count: frameCount)
        for channel in 0..<channelCount {
            for index in 0..<frameCount {
                mono[index] += channels[channel][index] / Float(channelCount)
            }
        }
        return try resample(mono)
    }

    private func resample(_ mono: [Float]) throws -> [Float] {
        let targetCount = Int(LocalBirdInferenceEngine.sampleRate * LocalBirdInferenceEngine.windowSeconds)
        guard sourceFormat.sampleRate != LocalBirdInferenceEngine.sampleRate else {
            var exact = Array(mono.prefix(targetCount))
            if exact.count < targetCount {
                exact.append(contentsOf: repeatElement(0, count: targetCount - exact.count))
            }
            return exact
        }
        // Window-local linear interpolation is deterministic and bounded. The
        // fixed 32 kHz reference path bypasses this branch; device resampling is
        // separately covered by the true-device checklist.
        let ratio = sourceFormat.sampleRate / LocalBirdInferenceEngine.sampleRate
        var output = [Float](repeating: 0, count: targetCount)
        for index in 0..<targetCount {
            let source = Double(index) * ratio
            let lower = Int(source)
            guard lower < mono.count else { break }
            let upper = min(mono.count - 1, lower + 1)
            let fraction = Float(source - Double(lower))
            output[index] = mono[lower] * (1 - fraction) + mono[upper] * fraction
        }
        return output
    }
}
