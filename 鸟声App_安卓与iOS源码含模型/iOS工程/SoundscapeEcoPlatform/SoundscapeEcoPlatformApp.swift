import SwiftUI
import AVFoundation
import Accelerate
import MapKit
import UniformTypeIdentifiers

enum AppConfig {
    static let apiBase = URL(string: "https://webird.icu")!

    static func resourceURL(_ path: String) -> URL? {
        if path.hasPrefix("http") {
            return URL(string: path)
        }
        return URL(string: path, relativeTo: apiBase)?.absoluteURL
    }

    static func apiURL(_ components: String...) -> URL {
        components.reduce(apiBase) { url, component in
            url.appendingPathComponent(component)
        }
    }
}

struct HealthResponse: Decodable {
    let status: String?
    let modelReady: Bool?
    let classes: Int?
    let device: String?
    let audioSeconds: Int?

    enum CodingKeys: String, CodingKey {
        case status
        case modelReady = "model_ready"
        case classes
        case device
        case audioSeconds = "audio_seconds"
    }
}

enum InferenceProvince: String, CaseIterable, Identifiable {
    case jiangsu
    case hainan
    case guangdong

    var id: String { rawValue }

    var title: String {
        switch self {
        case .jiangsu: return "江苏"
        case .hainan: return "海南"
        case .guangdong: return "广东"
        }
    }

    var classCount: Int {
        switch self {
        case .jiangsu: return 481
        case .hainan: return 337
        case .guangdong: return 422
        }
    }
}

enum RecognitionPhase: Equatable {
    case idle
    case recording
    case uploading
    case inferencing
    case completed
    case failed
}

struct BirdResult: Identifiable, Decodable, Hashable {
    let rank: Int
    let code: String
    let name: String
    let prob: String
    let confidencePercent: Double?
    let scientific: String?
    let description: String
    let image: String?

    var id: String { "\(rank)-\(code)-\(name)" }

    var imageURL: URL? {
        guard let image, !image.isEmpty else { return nil }
        return AppConfig.resourceURL(image)
    }

    enum CodingKeys: String, CodingKey {
        case rank
        case code
        case name
        case prob
        case confidencePercent = "confidence_percent"
        case scientific
        case description
        case image
    }

    init(
        rank: Int,
        code: String,
        name: String,
        prob: String,
        confidencePercent: Double? = nil,
        scientific: String? = nil,
        description: String,
        image: String? = nil
    ) {
        self.rank = rank
        self.code = code
        self.name = name
        self.prob = prob
        self.confidencePercent = confidencePercent
        self.scientific = scientific
        self.description = description
        self.image = image
    }
}

struct BirdSummary: Identifiable, Decodable, Hashable {
    let id: Int
    let code: String
    let name: String
    let image: String?
    let description: String
    let commonName: String?
    let scientificName: String?
    let models: [String]?
    let provinceNames: [String]?
    let taxonCategoryName: String?
    let distributionPoints: [DistributionPoint]?
    let gbifDistribution: GBIFDistribution?

    var imageURL: URL? {
        guard let image, !image.isEmpty else { return nil }
        return AppConfig.resourceURL(image)
    }

    var isModelSupported: Bool {
        !(models ?? []).isEmpty
    }

    enum CodingKeys: String, CodingKey {
        case id
        case code
        case name
        case image
        case description
        case commonName = "common_name"
        case scientificName = "scientific_name"
        case models
        case provinceNames = "province_names"
        case taxonCategoryName = "taxon_category_name"
        case distributionPoints = "distribution_points"
        case gbifDistribution = "gbif_distribution"
    }
}

struct BirdDetailItem: Identifiable, Hashable {
    let code: String
    let name: String
    let probability: String?
    let description: String
    let image: String?
    let province: InferenceProvince
    let scientificName: String?
    let meta: String?
    let regionNames: [String]
    let distributionPoints: [DistributionPoint]
    let gbifDistribution: GBIFDistribution?

    var id: String { code.isEmpty ? name : code }

    var imageURL: URL? {
        guard let image, !image.isEmpty else { return nil }
        return AppConfig.resourceURL(image)
    }

    var distribution: BirdDistribution {
        if !distributionPoints.isEmpty {
            let regions = regionNames.isEmpty ? distributionPoints.map(\.label) : regionNames
            return BirdDistribution(regions: Array(regions.prefix(5)), points: Array(distributionPoints.prefix(6)))
        }
        return BirdDistribution.from(name: name, code: code, description: description, province: province)
    }

    init(result: BirdResult, province: InferenceProvince = .jiangsu) {
        code = result.code
        name = result.name
        probability = result.prob
        description = result.description
        image = result.image
        self.province = province
        scientificName = result.scientific
        meta = result.scientific
        regionNames = []
        distributionPoints = []
        gbifDistribution = nil
    }

    init(summary: BirdSummary, province: InferenceProvince = .jiangsu) {
        code = summary.code
        name = summary.name
        probability = nil
        description = summary.description
        image = summary.image
        self.province = province
        scientificName = summary.scientificName
        meta = [summary.taxonCategoryName, summary.commonName].compactMap { $0 }.joined(separator: " · ")
        regionNames = summary.provinceNames ?? []
        distributionPoints = summary.distributionPoints ?? []
        gbifDistribution = summary.gbifDistribution
    }
}

struct DistributionPoint: Identifiable, Decodable, Hashable {
    let label: String
    let lat: Double
    let lon: Double
    let records: Int?
    let latestYear: Int?
    let country: String?
    let stateProvince: String?
    let locality: String?
    let source: String?

    var id: String { "\(label)-\(lat)-\(lon)" }

    init(
        label: String,
        lat: Double,
        lon: Double,
        records: Int? = nil,
        latestYear: Int? = nil,
        country: String? = nil,
        stateProvince: String? = nil,
        locality: String? = nil,
        source: String? = nil
    ) {
        self.label = label
        self.lat = lat
        self.lon = lon
        self.records = records
        self.latestYear = latestYear
        self.country = country
        self.stateProvince = stateProvince
        self.locality = locality
        self.source = source
    }

    enum CodingKeys: String, CodingKey {
        case label
        case lat
        case lon
        case records
        case latestYear = "latest_year"
        case country
        case stateProvince
        case locality
        case source
    }
}

struct GBIFDistribution: Decodable, Hashable {
    let code: String?
    let scientificName: String?
    let commonName: String?
    let source: String?
    let gbifTotalChina: Int?
    let gbifRecordsUsed: Int?
    let scope: String?
    let points: [DistributionPoint]

    enum CodingKeys: String, CodingKey {
        case code
        case scientificName = "scientific_name"
        case commonName = "common_name"
        case source
        case gbifTotalChina = "gbif_total_china"
        case gbifRecordsUsed = "gbif_records_used"
        case scope
        case points
    }

    init(
        code: String? = nil,
        scientificName: String? = nil,
        commonName: String? = nil,
        source: String? = nil,
        gbifTotalChina: Int? = nil,
        gbifRecordsUsed: Int? = nil,
        scope: String? = nil,
        points: [DistributionPoint] = []
    ) {
        self.code = code
        self.scientificName = scientificName
        self.commonName = commonName
        self.source = source
        self.gbifTotalChina = gbifTotalChina
        self.gbifRecordsUsed = gbifRecordsUsed
        self.scope = scope
        self.points = points
    }
}

struct BirdDistributionFileResponse: Decodable {
    let bird: GBIFDistribution
}

struct BirdDistribution: Hashable {
    let regions: [String]
    let points: [DistributionPoint]

    static func provinceFallback(_ province: InferenceProvince) -> BirdDistribution {
        switch province {
        case .jiangsu:
            return BirdDistribution(
                regions: ["江苏省", "苏州/太湖湿地", "盐城滨海湿地", "南京/长江沿岸"],
                points: [
                    DistributionPoint(label: "江苏省", lat: 32.9, lon: 119.8),
                    DistributionPoint(label: "苏州/太湖湿地", lat: 31.3, lon: 120.6),
                    DistributionPoint(label: "盐城滨海湿地", lat: 33.3, lon: 120.2),
                    DistributionPoint(label: "南京/长江沿岸", lat: 32.1, lon: 118.8)
                ]
            )
        case .hainan:
            return BirdDistribution(
                regions: ["海南省", "海口/琼北湿地", "三亚/陵水沿海", "五指山/霸王岭山地"],
                points: [
                    DistributionPoint(label: "海南省", lat: 19.2, lon: 109.7),
                    DistributionPoint(label: "海口/琼北湿地", lat: 20.0, lon: 110.3),
                    DistributionPoint(label: "三亚/陵水沿海", lat: 18.3, lon: 109.8),
                    DistributionPoint(label: "五指山/霸王岭山地", lat: 18.8, lon: 109.5)
                ]
            )
        case .guangdong:
            return BirdDistribution(
                regions: ["广东省", "珠三角湿地", "粤东沿海", "南岭山地"],
                points: [
                    DistributionPoint(label: "广东省", lat: 23.4, lon: 113.4),
                    DistributionPoint(label: "珠三角湿地", lat: 22.9, lon: 113.4),
                    DistributionPoint(label: "粤东沿海", lat: 23.4, lon: 116.7),
                    DistributionPoint(label: "南岭山地", lat: 24.9, lon: 113.0)
                ]
            )
        }
    }

    static func from(name: String, code: String, description: String, province: InferenceProvince = .jiangsu) -> BirdDistribution {
        let text = "\(name) \(code) \(description)"
        let rules: [(String, [String], Double, Double)] = [
            ("海南省", ["海南", "琼北", "海口", "三亚", "陵水", "五指山", "霸王岭", "尖峰岭"], 19.2, 109.7),
            ("广东省", ["广东", "广州", "深圳", "珠三角", "珠江", "南岭", "粤东", "粤西"], 23.4, 113.4),
            ("江苏省", ["江苏", "苏州", "南京", "盐城", "太湖", "长江下游"], 32.9, 119.8),
            ("广西", ["广西", "北部湾"], 23.8, 108.3),
            ("云南", ["云南", "西双版纳", "滇西"], 25.0, 102.7),
            ("福建", ["福建", "闽江", "厦门"], 26.1, 119.3),
            ("浙江", ["浙江", "杭州湾", "舟山"], 29.2, 120.2),
            ("上海", ["上海", "崇明"], 31.2, 121.5),
            ("华南区域", ["华南", "中国南方", "南方"], 23.1, 113.3),
            ("华东区域", ["华东", "中国东部", "东部"], 31.3, 120.6),
            ("中国北方", ["华北", "中国北方", "北方", "北京", "河北", "内蒙古"], 39.9, 116.4),
            ("东北亚", ["东北亚", "日本", "韩国", "朝鲜", "俄罗斯远东"], 38.5, 137.0),
            ("东南亚", ["东南亚", "泰国", "越南", "马来", "菲律宾", "印尼"], 12.5, 104.8),
            ("南亚", ["南亚", "印度", "斯里兰卡", "尼泊尔", "孟加拉"], 20.6, 78.9),
            ("中亚", ["中亚", "蒙古", "哈萨克", "新疆"], 43.2, 74.8),
            ("欧洲", ["欧洲", "英国", "地中海"], 50.6, 10.0),
            ("北美", ["北美", "美国", "加拿大"], 45.0, -100.0),
            ("阿拉斯加", ["阿拉斯加"], 64.2, -149.5),
            ("澳大利亚", ["澳大利亚", "新西兰"], -25.3, 133.8)
        ]

        var regions: [String] = []
        var points: [DistributionPoint] = []

        for rule in rules where rule.1.contains(where: { text.contains($0) }) {
            if !regions.contains(rule.0) {
                regions.append(rule.0)
                points.append(DistributionPoint(label: rule.0, lat: rule.2, lon: rule.3))
            }
        }

        let fallback = provinceFallback(province)
        if regions.isEmpty {
            regions = fallback.regions
            points = fallback.points
        } else {
            for point in fallback.points where !regions.contains(point.label) {
                regions.append(point.label)
                points.append(point)
            }
        }

        if text.contains("迁徙"), !regions.contains("东亚迁徙通道") {
            regions.append("东亚迁徙通道")
            points.append(DistributionPoint(label: "东亚迁徙通道", lat: 34.5, lon: 121.0))
        }

        return BirdDistribution(regions: Array(regions.prefix(5)), points: Array(points.prefix(6)))
    }
}

struct SupportedBirdsResponse: Decodable {
    let birds: [BirdSummary]
}

struct BirdAtlasResponse: Decodable {
    let count: Int?
    let modelSupportedCount: Int?
    let birds: [BirdSummary]

    enum CodingKeys: String, CodingKey {
        case count
        case modelSupportedCount = "model_supported_count"
        case birds
    }
}

struct PredictionResponse: Decodable {
    let inferMs: Int?
    let results: [BirdResult]?
    let bird1: String?
    let conf1: String?
    let code1: String?
    let info1: String?
    let image1: String?
    let bird2: String?
    let conf2: String?
    let code2: String?
    let info2: String?
    let image2: String?
    let bird3: String?
    let conf3: String?
    let code3: String?
    let info3: String?
    let image3: String?
    let bird4: String?
    let conf4: String?
    let code4: String?
    let info4: String?
    let image4: String?
    let bird5: String?
    let conf5: String?
    let code5: String?
    let info5: String?
    let image5: String?

    enum CodingKeys: String, CodingKey {
        case inferMs = "infer_ms"
        case results
        case bird1, conf1, code1, info1, image1
        case bird2, conf2, code2, info2, image2
        case bird3, conf3, code3, info3, image3
        case bird4, conf4, code4, info4, image4
        case bird5, conf5, code5, info5, image5
    }

    var normalizedResults: [BirdResult] {
        if let results, !results.isEmpty {
            return results
        }

        let fallback = [
            (1, bird1, conf1, code1, info1, image1),
            (2, bird2, conf2, code2, info2, image2),
            (3, bird3, conf3, code3, info3, image3),
            (4, bird4, conf4, code4, info4, image4),
            (5, bird5, conf5, code5, info5, image5)
        ]

        return fallback.compactMap { rank, bird, conf, code, info, image in
            guard let bird, !bird.isEmpty else { return nil }
            return BirdResult(
                rank: rank,
                code: code ?? "",
                name: bird,
                prob: conf ?? "--",
                description: info ?? "暂无简介",
                image: image
            )
        }
    }
}

struct StationListResponse: Decodable {
    let stations: [Station]
}

struct StationRecordingPage: Decodable {
    let recordings: [StationRecording]
    let nextCursor: String?
    let hasMore: Bool
    let total: Int

    enum CodingKeys: String, CodingKey {
        case recordings
        case nextCursor = "next_cursor"
        case hasMore = "has_more"
        case total
    }
}

struct StationSessionPage: Decodable {
    let sessions: [ContinuousSession]
    let nextCursor: String?
    let hasMore: Bool
    let total: Int

    enum CodingKeys: String, CodingKey {
        case sessions
        case nextCursor = "next_cursor"
        case hasMore = "has_more"
        case total
    }
}

struct StationStats: Decodable, Hashable {
    let recordings: Int?
    let singleRecordings: Int?
    let continuousRecordings: Int?
    let continuousSessions: Int?
    let today: Int?
    let speciesSeen: Int?

    enum CodingKeys: String, CodingKey {
        case recordings
        case singleRecordings = "single_recordings"
        case continuousRecordings = "continuous_recordings"
        case continuousSessions = "continuous_sessions"
        case today
        case speciesSeen = "species_seen"
    }
}

struct StationMonitoring: Decodable, Hashable {
    let enabled: Bool?
    let intervalSeconds: Int?
    let sessionGapSeconds: Int?
    let recentCount: Int?

    enum CodingKeys: String, CodingKey {
        case enabled
        case intervalSeconds = "interval_seconds"
        case sessionGapSeconds = "session_gap_seconds"
        case recentCount = "recent_count"
    }
}

struct SessionBirdSummary: Decodable, Hashable {
    let name: String?
    let code: String?
    let count: Int?
}

struct StationRecording: Identifiable, Decodable, Hashable {
    let id: String
    let stationID: String?
    let receivedAt: String?
    let mode: String?
    let filename: String?
    let audioPath: String?
    let size: Int?
    let durationSec: Int?
    let inferMs: Int?
    let bestBird: String?
    let bestConf: String?
    let bestCode: String?
    let modelType: String?
    let province: String?
    let modelLabel: String?
    let deviceID: String?
    let commandID: String?
    let sessionID: String?
    let gpsLat: Double?
    let gpsLon: Double?
    let results: [BirdResult]

    var audioURL: URL? {
        guard let audioPath, !audioPath.isEmpty else { return nil }
        return AppConfig.resourceURL(audioPath)
    }

    var displayTitle: String {
        bestBird?.isEmpty == false ? bestBird! : "未识别到可信鸟类"
    }

    var provinceValue: InferenceProvince {
        InferenceProvince(rawValue: province ?? "") ?? .jiangsu
    }

    enum CodingKeys: String, CodingKey {
        case id
        case stationID = "station_id"
        case receivedAt = "received_at"
        case mode
        case filename
        case audioPath = "audio_url"
        case size
        case durationSec = "duration_sec"
        case inferMs = "infer_ms"
        case bestBird = "best_bird"
        case bestConf = "best_conf"
        case bestCode = "best_code"
        case modelType = "model_type"
        case province
        case modelLabel = "model_label"
        case deviceID = "device_id"
        case commandID = "command_id"
        case sessionID = "session_id"
        case gpsLat = "gps_lat"
        case gpsLon = "gps_lon"
        case results
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        stationID = try container.decodeIfPresent(String.self, forKey: .stationID)
        receivedAt = try container.decodeIfPresent(String.self, forKey: .receivedAt)
        mode = try container.decodeIfPresent(String.self, forKey: .mode)
        filename = try container.decodeIfPresent(String.self, forKey: .filename)
        audioPath = try container.decodeIfPresent(String.self, forKey: .audioPath)
        size = try container.decodeIfPresent(Int.self, forKey: .size)
        durationSec = try container.decodeIfPresent(Int.self, forKey: .durationSec)
        inferMs = try container.decodeIfPresent(Int.self, forKey: .inferMs)
        bestBird = try container.decodeIfPresent(String.self, forKey: .bestBird)
        bestConf = try container.decodeIfPresent(String.self, forKey: .bestConf)
        bestCode = try container.decodeIfPresent(String.self, forKey: .bestCode)
        modelType = try container.decodeIfPresent(String.self, forKey: .modelType)
        province = try container.decodeIfPresent(String.self, forKey: .province)
        modelLabel = try container.decodeIfPresent(String.self, forKey: .modelLabel)
        deviceID = try container.decodeIfPresent(String.self, forKey: .deviceID)
        commandID = try container.decodeIfPresent(String.self, forKey: .commandID)
        sessionID = try container.decodeIfPresent(String.self, forKey: .sessionID)
        gpsLat = try container.decodeIfPresent(Double.self, forKey: .gpsLat)
        gpsLon = try container.decodeIfPresent(Double.self, forKey: .gpsLon)
        results = try container.decodeIfPresent([BirdResult].self, forKey: .results) ?? []
    }
}

struct ContinuousSession: Identifiable, Decodable, Hashable {
    let id: String
    let startedAt: String?
    let endedAt: String?
    let lastSeen: String?
    let lastRecordAt: String?
    let isActive: Bool?
    let status: String?
    let durationSec: Int?
    let deviceID: String?
    let gpsLat: Double?
    let gpsLon: Double?
    let recordingCount: Int?
    let totalAudioBytes: Int?
    let speciesCount: Int?
    let topBirds: [SessionBirdSummary]
    let recordings: [StationRecording]

    enum CodingKeys: String, CodingKey {
        case id
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case lastSeen = "last_seen"
        case lastRecordAt = "last_record_at"
        case isActive = "is_active"
        case status
        case durationSec = "duration_sec"
        case deviceID = "device_id"
        case gpsLat = "gps_lat"
        case gpsLon = "gps_lon"
        case recordingCount = "recording_count"
        case totalAudioBytes = "total_audio_bytes"
        case speciesCount = "species_count"
        case topBirds = "top_birds"
        case recordings
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        startedAt = try container.decodeIfPresent(String.self, forKey: .startedAt)
        endedAt = try container.decodeIfPresent(String.self, forKey: .endedAt)
        lastSeen = try container.decodeIfPresent(String.self, forKey: .lastSeen)
        lastRecordAt = try container.decodeIfPresent(String.self, forKey: .lastRecordAt)
        isActive = try container.decodeIfPresent(Bool.self, forKey: .isActive)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        durationSec = try container.decodeIfPresent(Int.self, forKey: .durationSec)
        deviceID = try container.decodeIfPresent(String.self, forKey: .deviceID)
        gpsLat = try container.decodeIfPresent(Double.self, forKey: .gpsLat)
        gpsLon = try container.decodeIfPresent(Double.self, forKey: .gpsLon)
        recordingCount = try container.decodeIfPresent(Int.self, forKey: .recordingCount)
        totalAudioBytes = try container.decodeIfPresent(Int.self, forKey: .totalAudioBytes)
        speciesCount = try container.decodeIfPresent(Int.self, forKey: .speciesCount)
        topBirds = try container.decodeIfPresent([SessionBirdSummary].self, forKey: .topBirds) ?? []
        recordings = try container.decodeIfPresent([StationRecording].self, forKey: .recordings) ?? []
    }
}

struct Station: Identifiable, Decodable, Hashable {
    let id: String
    let name: String
    let shortName: String
    let location: String
    let lat: Double?
    let lon: Double?
    let hardware: String
    let role: String
    let planned: Bool
    let gpsLat: Double?
    let gpsLon: Double?
    let status: String
    let online: Bool
    let lastSeen: String
    let lastMode: String
    let deviceID: String
    let monitoring: StationMonitoring?
    let stats: StationStats?
    let recordings: [StationRecording]
    let continuousSessions: [ContinuousSession]

    var color: Color {
        if planned { return .gray }
        return online ? .green : .orange
    }

    var coordinateText: String {
        let latitude = gpsLat ?? lat
        let longitude = gpsLon ?? lon
        guard let latitude, let longitude else { return "GPS 待回传" }
        return String(format: "%.5f, %.5f", latitude, longitude)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case shortName = "short_name"
        case location
        case lat
        case lon
        case hardware
        case role
        case planned
        case gpsLat = "gps_lat"
        case gpsLon = "gps_lon"
        case status
        case online
        case lastSeen = "last_seen"
        case lastMode = "last_mode"
        case deviceID = "device_id"
        case monitoring
        case stats
        case recordings
        case continuousSessions = "continuous_sessions"
    }

    init(
        id: String,
        name: String,
        shortName: String,
        location: String,
        lat: Double? = nil,
        lon: Double? = nil,
        hardware: String,
        role: String,
        planned: Bool = false,
        gpsLat: Double? = nil,
        gpsLon: Double? = nil,
        status: String,
        online: Bool = false,
        lastSeen: String = "",
        lastMode: String = "",
        deviceID: String = "",
        monitoring: StationMonitoring? = nil,
        stats: StationStats? = nil,
        recordings: [StationRecording] = [],
        continuousSessions: [ContinuousSession] = []
    ) {
        self.id = id
        self.name = name
        self.shortName = shortName
        self.location = location
        self.lat = lat
        self.lon = lon
        self.hardware = hardware
        self.role = role
        self.planned = planned
        self.gpsLat = gpsLat
        self.gpsLon = gpsLon
        self.status = status
        self.online = online
        self.lastSeen = lastSeen
        self.lastMode = lastMode
        self.deviceID = deviceID
        self.monitoring = monitoring
        self.stats = stats
        self.recordings = recordings
        self.continuousSessions = continuousSessions
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "未命名站点"
        shortName = try container.decodeIfPresent(String.self, forKey: .shortName) ?? name
        location = try container.decodeIfPresent(String.self, forKey: .location) ?? "位置待定"
        lat = try container.decodeIfPresent(Double.self, forKey: .lat)
        lon = try container.decodeIfPresent(Double.self, forKey: .lon)
        hardware = try container.decodeIfPresent(String.self, forKey: .hardware) ?? "硬件待接入"
        role = try container.decodeIfPresent(String.self, forKey: .role) ?? ""
        planned = try container.decodeIfPresent(Bool.self, forKey: .planned) ?? false
        gpsLat = try container.decodeIfPresent(Double.self, forKey: .gpsLat)
        gpsLon = try container.decodeIfPresent(Double.self, forKey: .gpsLon)
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? "待确认"
        online = try container.decodeIfPresent(Bool.self, forKey: .online) ?? false
        lastSeen = try container.decodeIfPresent(String.self, forKey: .lastSeen) ?? ""
        lastMode = try container.decodeIfPresent(String.self, forKey: .lastMode) ?? ""
        deviceID = try container.decodeIfPresent(String.self, forKey: .deviceID) ?? ""
        monitoring = try container.decodeIfPresent(StationMonitoring.self, forKey: .monitoring)
        stats = try container.decodeIfPresent(StationStats.self, forKey: .stats)
        recordings = try container.decodeIfPresent([StationRecording].self, forKey: .recordings) ?? []
        continuousSessions = try container.decodeIfPresent([ContinuousSession].self, forKey: .continuousSessions) ?? []
    }

    static let placeholders = [
        Station(id: "site-1", name: "苏州站点 1", shortName: "站点 1", location: "苏州区域示范点", lat: 31.298, lon: 120.585, hardware: "ESP32-S3-SIM7679G + M5CoreS3 + ES8388", role: "硬件实测接入", status: "连接中"),
        Station(id: "site-2", name: "苏州站点 2", shortName: "站点 2", location: "待部署", lat: 31.24, lon: 120.64, hardware: "待接入", role: "预留扩展站点", planned: true, status: "待部署"),
        Station(id: "site-3", name: "苏州站点 3", shortName: "站点 3", location: "待部署", lat: 31.36, lon: 120.52, hardware: "待接入", role: "预留扩展站点", planned: true, status: "待部署")
    ]
}

enum DisplayFormat {
    static func dateTime(_ value: String?) -> String {
        guard let date = parseDate(value) else { return "--" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = .current
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }

    static func fullDateTime(_ value: String?) -> String {
        guard let date = parseDate(value) else { return "--" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }

    static func duration(_ seconds: Int) -> String {
        if seconds <= 0 { return "--" }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        if days > 0 { return "\(days)天\(hours)小时" }
        if hours > 0 { return "\(hours)小时\(minutes)分钟" }
        return "\(max(1, minutes))分钟"
    }

    static func bytes(_ value: Int?) -> String {
        guard let value, value > 0 else { return "--" }
        if value >= 1_048_576 {
            return String(format: "%.1f MB", Double(value) / 1_048_576.0)
        }
        return String(format: "%.0f KB", Double(value) / 1024.0)
    }

    static func parseDate(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) {
            return date
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: value)
    }
}

final class PredictionUploadDelegate: NSObject, URLSessionTaskDelegate {
    private let onProgress: (Double) -> Void

    init(onProgress: @escaping (Double) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        guard totalBytesExpectedToSend > 0 else { return }
        onProgress(min(1, Double(totalBytesSent) / Double(totalBytesExpectedToSend)))
    }
}

struct PlatformAPI {
    private func decode<T: Decodable>(_ type: T.Type, from url: URL) async throws -> T {
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(type, from: data)
    }

    func ping() async throws -> HealthResponse {
        try await decode(HealthResponse.self, from: AppConfig.apiURL("ping"))
    }

    func birdAtlas() async throws -> BirdAtlasResponse {
        try await decode(BirdAtlasResponse.self, from: AppConfig.apiURL("china-bird-atlas.json"))
    }

    func birdDistribution(code: String) async throws -> GBIFDistribution {
        let response = try await decode(BirdDistributionFileResponse.self, from: AppConfig.apiURL("distributions", "\(code).json"))
        return response.bird
    }

    func supportedBirds() async throws -> [BirdSummary] {
        var components = URLComponents(url: AppConfig.apiURL("supported_birds"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "model_type", value: "webird"),
            URLQueryItem(name: "province", value: "jiangsu"),
        ]
        return try await decode(SupportedBirdsResponse.self, from: components.url!).birds
    }

    func stations() async throws -> [Station] {
        try await decode(
            StationListResponse.self,
            from: AppConfig.apiURL("api", "mobile", "stations")
        ).stations
    }

    func stationOverview(id: String) async throws -> Station {
        try await decode(
            Station.self,
            from: AppConfig.apiURL("api", "mobile", "stations", id, "overview")
        )
    }

    func stationRecordings(
        id: String,
        mode: String,
        limit: Int = 20,
        cursor: String? = nil
    ) async throws -> StationRecordingPage {
        var components = URLComponents(
            url: AppConfig.apiURL("api", "mobile", "stations", id, "recordings"),
            resolvingAgainstBaseURL: false
        )!
        var items = [
            URLQueryItem(name: "mode", value: mode),
            URLQueryItem(name: "limit", value: String(limit)),
        ]
        if let cursor, !cursor.isEmpty {
            items.append(URLQueryItem(name: "cursor", value: cursor))
        }
        components.queryItems = items
        return try await decode(StationRecordingPage.self, from: components.url!)
    }

    func stationSessions(
        id: String,
        limit: Int = 20,
        cursor: String? = nil
    ) async throws -> StationSessionPage {
        var components = URLComponents(
            url: AppConfig.apiURL("api", "mobile", "stations", id, "sessions"),
            resolvingAgainstBaseURL: false
        )!
        var items = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor, !cursor.isEmpty {
            items.append(URLQueryItem(name: "cursor", value: cursor))
        }
        components.queryItems = items
        return try await decode(StationSessionPage.self, from: components.url!)
    }

    func sessionRecordings(
        stationID: String,
        sessionID: String,
        limit: Int = 20,
        cursor: String? = nil
    ) async throws -> StationRecordingPage {
        var components = URLComponents(
            url: AppConfig.apiURL(
                "api",
                "mobile",
                "stations",
                stationID,
                "sessions",
                sessionID,
                "recordings"
            ),
            resolvingAgainstBaseURL: false
        )!
        var items = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor, !cursor.isEmpty {
            items.append(URLQueryItem(name: "cursor", value: cursor))
        }
        components.queryItems = items
        return try await decode(StationRecordingPage.self, from: components.url!)
    }

    func stationRecordingDetail(
        stationID: String,
        recordingID: String
    ) async throws -> StationRecording {
        try await decode(
            StationRecording.self,
            from: AppConfig.apiURL(
                "api",
                "mobile",
                "stations",
                stationID,
                "recordings",
                recordingID
            )
        )
    }

    func predict(
        audioURL: URL,
        province: InferenceProvince,
        onUploadProgress: @escaping (Double) -> Void
    ) async throws -> PredictionResponse {
        let boundary = "SoundscapeBoundary-\(UUID().uuidString)"
        var request = URLRequest(url: AppConfig.apiURL("predict"))
        request.httpMethod = "POST"
        request.timeoutInterval = 75
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.append("--\(boundary)\r\n")
        body.append("Content-Disposition: form-data; name=\"model_type\"\r\n\r\n")
        body.append("webird\r\n")
        body.append("--\(boundary)\r\n")
        body.append("Content-Disposition: form-data; name=\"province\"\r\n\r\n")
        body.append("\(province.rawValue)\r\n")
        body.append("--\(boundary)\r\n")
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"recording.wav\"\r\n")
        body.append("Content-Type: audio/wav\r\n\r\n")
        body.append(try Data(contentsOf: audioURL))
        body.append("\r\n--\(boundary)--\r\n")

        let delegate = PredictionUploadDelegate(onProgress: onUploadProgress)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.upload(for: request, from: body)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(PredictionResponse.self, from: data)
    }
}

extension Data {
    mutating func append(_ string: String) {
        append(Data(string.utf8))
    }
}

struct SpectrogramFrame: Codable, Equatable {
    let time: Double
    let levels: [Float]
}

struct SpectrogramSelection: Equatable {
    let startTime: Double
    let endTime: Double
    let lowFrequency: Double
    let highFrequency: Double

    var duration: Double { endTime - startTime }

    func clamped(duration: Double, frequencyMax: Double) -> SpectrogramSelection {
        let safeDuration = max(0.01, duration)
        let firstTime = min(safeDuration, max(0, min(startTime, endTime)))
        let lastTime = min(safeDuration, max(firstTime, max(startTime, endTime)))
        let firstFrequency = min(frequencyMax, max(0, min(lowFrequency, highFrequency)))
        let lastFrequency = min(
            frequencyMax,
            max(firstFrequency, max(lowFrequency, highFrequency))
        )
        return SpectrogramSelection(
            startTime: firstTime,
            endTime: lastTime,
            lowFrequency: firstFrequency,
            highFrequency: lastFrequency
        )
    }
}

enum RecognitionPlaybackMode: String, CaseIterable, Identifiable {
    case original
    case selection

    var id: String { rawValue }
}

enum ListeningAudioExportFormat: String, CaseIterable, Identifiable {
    case wav
    case m4a

    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}

enum ListeningSpectrogramPNGStyle: String, CaseIterable, Identifiable {
    case coordinates
    case boxed
    case clean

    var id: String { rawValue }
    var title: String {
        switch self {
        case .coordinates: return "带时间与频率坐标"
        case .boxed: return "带选框"
        case .clean: return "干净的选区裁剪"
        }
    }
}

struct ListeningShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ListeningShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private struct StoredSpectrogram: Codable {
    let duration: Double
    let frequencyMax: Double
    let frames: [SpectrogramFrame]
}

final class LiveSpectrogramAnalyzer {
    private let fftSize = 2048
    private let frequencyBins = 128
    private let frequencyMax: Double = 16_000
    private let log2n: vDSP_Length
    private let fftSetup: FFTSetup
    private var window: [Float]
    private(set) var frames: [SpectrogramFrame] = []

    init?() {
        log2n = vDSP_Length(log2(Float(fftSize)))
        guard let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            return nil
        }
        fftSetup = setup
        window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
    }

    deinit {
        vDSP_destroy_fftsetup(fftSetup)
    }

    func process(samples: [Float], sampleRate: Double, time: Double) -> SpectrogramFrame? {
        guard !samples.isEmpty, sampleRate > 0 else { return nil }

        var input = [Float](repeating: 0, count: fftSize)
        let copiedCount = min(samples.count, fftSize)
        if samples.count > fftSize {
            input.replaceSubrange(0..<copiedCount, with: samples.suffix(copiedCount))
        } else {
            input.replaceSubrange(0..<copiedCount, with: samples.prefix(copiedCount))
        }

        var mean: Float = 0
        vDSP_meanv(input, 1, &mean, vDSP_Length(fftSize))
        var negativeMean = -mean
        vDSP_vsadd(input, 1, &negativeMean, &input, 1, vDSP_Length(fftSize))

        var windowed = [Float](repeating: 0, count: fftSize)
        vDSP_vmul(input, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))

        var real = [Float](repeating: 0, count: fftSize / 2)
        var imaginary = [Float](repeating: 0, count: fftSize / 2)
        var magnitudes = [Float](repeating: 0, count: fftSize / 2)

        real.withUnsafeMutableBufferPointer { realBuffer in
            imaginary.withUnsafeMutableBufferPointer { imaginaryBuffer in
                var split = DSPSplitComplex(
                    realp: realBuffer.baseAddress!,
                    imagp: imaginaryBuffer.baseAddress!
                )
                windowed.withUnsafeBytes { rawBuffer in
                    let complex = rawBuffer.bindMemory(to: DSPComplex.self)
                    vDSP_ctoz(
                        complex.baseAddress!,
                        2,
                        &split,
                        1,
                        vDSP_Length(fftSize / 2)
                    )
                }
                vDSP_fft_zrip(
                    fftSetup,
                    &split,
                    1,
                    log2n,
                    FFTDirection(kFFTDirection_Forward)
                )
                vDSP_zvabs(&split, 1, &magnitudes, 1, vDSP_Length(fftSize / 2))
            }
        }

        var scale = 2 / Float(fftSize)
        var scaled = [Float](repeating: 0, count: fftSize / 2)
        vDSP_vsmul(magnitudes, 1, &scale, &scaled, 1, vDSP_Length(fftSize / 2))

        let availableFrequencyMax = min(frequencyMax, sampleRate / 2)
        let maxSourceBin = min(
            scaled.count - 1,
            max(1, Int(availableFrequencyMax / sampleRate * Double(fftSize)))
        )
        let availableTargetBins = max(
            1,
            min(
                frequencyBins,
                Int(round(Double(frequencyBins) * availableFrequencyMax / frequencyMax))
            )
        )
        var levels = [Float](repeating: 0, count: frequencyBins)

        for targetBin in 0..<availableTargetBins {
            let start = targetBin * maxSourceBin / availableTargetBins
            let end = max(
                start + 1,
                (targetBin + 1) * maxSourceBin / availableTargetBins
            )
            let upperBound = min(end, scaled.count)
            guard start < upperBound else { continue }
            let peak = scaled[start..<upperBound].max() ?? 0
            let decibels = 20 * log10(max(peak, 0.000_001))
            let normalized = min(1, max(0, (decibels + 92) / 68))
            levels[targetBin] = pow(normalized, 0.78)
        }

        let frame = SpectrogramFrame(time: time, levels: levels)
        frames.append(frame)
        return frame
    }
}

private final class AudioCaptureSink {
    private let sampleRate: Double
    private var capturedFrames: AVAudioFramePosition = 0
    private(set) var samples: [Float] = []

    init(format: AVAudioFormat) {
        sampleRate = format.sampleRate
        samples.reserveCapacity(Int(format.sampleRate * 5.2))
    }

    func consume(_ buffer: AVAudioPCMBuffer) -> Double {
        if let channel = buffer.floatChannelData?.pointee {
            samples.append(
                contentsOf: UnsafeBufferPointer(
                    start: channel,
                    count: Int(buffer.frameLength)
                )
            )
        }
        let frameCount = AVAudioFramePosition(buffer.frameLength)
        let center = Double(capturedFrames + frameCount / 2) / sampleRate
        capturedFrames += frameCount
        return center
    }

    var capturedAudio: CapturedAudio {
        CapturedAudio(samples: samples, sampleRate: sampleRate)
    }
}

private struct CapturedAudio {
    let samples: [Float]
    let sampleRate: Double
}

private struct PersistedRecognitionAudio {
    let playbackURL: URL
    let uploadURL: URL
}

private enum RecognitionAudioStorage {
    static let frequencyMax: Double = 16_000
    static let playbackSampleRate: Double = 48_000
    static let uploadSampleRate: Double = 16_000
    static let spectrogramBinCount = 128

    static func latestAudioURL(createDirectory: Bool) throws -> URL {
        try storageDirectory(create: createDirectory)
            .appendingPathComponent("latest-recording.wav")
    }

    static func latestUploadURL(createDirectory: Bool) throws -> URL {
        try storageDirectory(create: createDirectory)
            .appendingPathComponent("latest-upload.wav")
    }

    static func loadSpectrogram() -> StoredSpectrogram? {
        guard let url = try? storageDirectory(create: false)
            .appendingPathComponent("latest-spectrogram.json"),
              let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode(StoredSpectrogram.self, from: data)
    }

    static func saveSpectrogram(frames: [SpectrogramFrame], duration: Double) throws {
        let directory = try storageDirectory(create: true)
        let archive = StoredSpectrogram(
            duration: duration,
            frequencyMax: frequencyMax,
            frames: frames
        )
        let data = try JSONEncoder().encode(archive)
        try data.write(
            to: directory.appendingPathComponent("latest-spectrogram.json"),
            options: .atomic
        )
    }

    static func persistAsLatestRecording(
        _ capturedAudio: CapturedAudio
    ) throws -> PersistedRecognitionAudio {
        let directory = try storageDirectory(create: true)
        let identifier = UUID().uuidString
        let temporaryPlayback = directory
            .appendingPathComponent("recording-\(identifier)")
            .appendingPathExtension("wav")
        let temporaryUpload = directory
            .appendingPathComponent("upload-\(identifier)")
            .appendingPathExtension("wav")
        let latestPlayback = directory.appendingPathComponent("latest-recording.wav")
        let latestUpload = directory.appendingPathComponent("latest-upload.wav")
        let backupPlayback = directory.appendingPathComponent("previous-recording.wav")
        let backupUpload = directory.appendingPathComponent("previous-upload.wav")
        let fileManager = FileManager.default

        do {
            try writeMonoWAV(
                capturedAudio,
                destinationURL: temporaryPlayback,
                outputSampleRate: playbackSampleRate
            )
            try writeMonoWAV(
                capturedAudio,
                destinationURL: temporaryUpload,
                outputSampleRate: uploadSampleRate
            )

            for url in [temporaryPlayback, temporaryUpload] {
                let attributes = try fileManager.attributesOfItem(atPath: url.path)
                let fileSize = (attributes[.size] as? NSNumber)?.intValue ?? 0
                guard fileSize > 44 else {
                    throw NSError(
                        domain: "Soundscape",
                        code: 5,
                        userInfo: [NSLocalizedDescriptionKey: "录音文件为空，请重新录音"]
                    )
                }
            }

            try? fileManager.removeItem(at: backupPlayback)
            try? fileManager.removeItem(at: backupUpload)
            if fileManager.fileExists(atPath: latestPlayback.path) {
                try fileManager.moveItem(at: latestPlayback, to: backupPlayback)
            }
            if fileManager.fileExists(atPath: latestUpload.path) {
                try fileManager.moveItem(at: latestUpload, to: backupUpload)
            }

            do {
                try fileManager.moveItem(at: temporaryPlayback, to: latestPlayback)
                try fileManager.moveItem(at: temporaryUpload, to: latestUpload)
                try? fileManager.removeItem(at: backupPlayback)
                try? fileManager.removeItem(at: backupUpload)
            } catch {
                try? fileManager.removeItem(at: latestPlayback)
                try? fileManager.removeItem(at: latestUpload)
                if fileManager.fileExists(atPath: backupPlayback.path) {
                    try? fileManager.moveItem(at: backupPlayback, to: latestPlayback)
                }
                if fileManager.fileExists(atPath: backupUpload.path) {
                    try? fileManager.moveItem(at: backupUpload, to: latestUpload)
                }
                throw error
            }

            return PersistedRecognitionAudio(
                playbackURL: latestPlayback,
                uploadURL: latestUpload
            )
        } catch {
            try? fileManager.removeItem(at: temporaryPlayback)
            try? fileManager.removeItem(at: temporaryUpload)
            throw error
        }
    }

    private static func storageDirectory(create: Bool) throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: create
        )
        let directory = base
            .appendingPathComponent("SoundscapeEcoPlatform", isDirectory: true)
            .appendingPathComponent("RecognitionAudio", isDirectory: true)
        if create {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var mutableDirectory = directory
            try? mutableDirectory.setResourceValues(values)
        }
        return directory
    }

    private static func writeMonoWAV(
        _ capturedAudio: CapturedAudio,
        destinationURL: URL,
        outputSampleRate: Double
    ) throws {
        guard !capturedAudio.samples.isEmpty, capturedAudio.sampleRate > 0 else {
            throw NSError(
                domain: "Soundscape",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "没有录到有效音频，请检查麦克风输入"]
            )
        }
        guard let inputFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: capturedAudio.sampleRate,
            channels: 1,
            interleaved: false
        ) else {
            throw NSError(domain: "Soundscape", code: 4)
        }
        guard let processingFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: outputSampleRate,
            channels: 1,
            interleaved: false
        ), let converter = AVAudioConverter(
            from: inputFormat,
            to: processingFormat
        ) else {
            throw NSError(
                domain: "Soundscape",
                code: 4,
                userInfo: [NSLocalizedDescriptionKey: "无法建立音频格式转换器"]
            )
        }

        let fileSettings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: outputSampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        let outputFile = try AVAudioFile(
            forWriting: destinationURL,
            settings: fileSettings,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        let inputCapacity = AVAudioFrameCount(capturedAudio.samples.count)
        guard let inputBuffer = AVAudioPCMBuffer(
            pcmFormat: inputFormat,
            frameCapacity: inputCapacity
        ) else {
            throw NSError(domain: "Soundscape", code: 6)
        }
        inputBuffer.frameLength = inputCapacity
        if let destination = inputBuffer.floatChannelData?.pointee {
            capturedAudio.samples.withUnsafeBufferPointer { source in
                destination.update(from: source.baseAddress!, count: source.count)
            }
        }

        let targetOutputFrames = Int(outputSampleRate * 5)
        let estimatedOutputFrames = Int(
            ceil(Double(capturedAudio.samples.count) * outputSampleRate / capturedAudio.sampleRate)
        )
        let outputCapacity = AVAudioFrameCount(max(1_024, estimatedOutputFrames + 1_024))
        var suppliedInput = false
        var writtenFrames = 0

        while writtenFrames < targetOutputFrames {
            guard let outputBuffer = AVAudioPCMBuffer(
                pcmFormat: processingFormat,
                frameCapacity: outputCapacity
            ) else {
                throw NSError(
                    domain: "Soundscape",
                    code: 7
                )
            }
            var conversionError: NSError?
            let status = converter.convert(to: outputBuffer, error: &conversionError) { _, outputStatus in
                if suppliedInput {
                    outputStatus.pointee = .endOfStream
                    return nil
                }
                suppliedInput = true
                outputStatus.pointee = .haveData
                return inputBuffer
            }

            if let conversionError { throw conversionError }
            if outputBuffer.frameLength > 0 {
                let remaining = targetOutputFrames - writtenFrames
                outputBuffer.frameLength = min(
                    outputBuffer.frameLength,
                    AVAudioFrameCount(remaining)
                )
                try outputFile.write(from: outputBuffer)
                writtenFrames += Int(outputBuffer.frameLength)
                if writtenFrames >= targetOutputFrames { return }
            }

            switch status {
            case .haveData, .inputRanDry:
                continue
            case .endOfStream:
                try writeSilence(
                    frameCount: targetOutputFrames - writtenFrames,
                    format: processingFormat,
                    to: outputFile
                )
                return
            case .error:
                throw NSError(
                    domain: "Soundscape",
                    code: 8,
                    userInfo: [NSLocalizedDescriptionKey: "音频转换失败"]
                )
            @unknown default:
                return
            }
        }
    }

    private static func writeSilence(
        frameCount: Int,
        format: AVAudioFormat,
        to outputFile: AVAudioFile
    ) throws {
        guard frameCount > 0 else { return }
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: AVAudioFrameCount(frameCount)
        ) else {
            throw NSError(domain: "Soundscape", code: 7)
        }
        buffer.frameLength = AVAudioFrameCount(frameCount)
        if let channel = buffer.floatChannelData?.pointee {
            channel.initialize(repeating: 0, count: frameCount)
        }
        try outputFile.write(from: buffer)
    }
}

@MainActor
final class AudioRecorder: NSObject, ObservableObject {
    @Published var isRecording = false
    @Published var remainingSeconds = 5
    @Published private(set) var elapsedSeconds = 0.0
    @Published private(set) var spectrogramFrames: [SpectrogramFrame] = []
    @Published private(set) var hasRecording = false
    @Published private(set) var isPlaying = false
    @Published private(set) var playbackTime = 0.0
    @Published private(set) var recordingDuration = 5.0
    @Published private(set) var playbackError: String?
    @Published private(set) var spectrogramSelection: SpectrogramSelection?
    @Published private(set) var playbackMode: RecognitionPlaybackMode = .original
    @Published private(set) var loopsSelection = false

    private let analysisQueue = DispatchQueue(
        label: "com.soundscape.ecoplatform.spectrogram",
        qos: .userInitiated
    )
    private var audioEngine: AVAudioEngine?
    private var captureSink: AudioCaptureSink?
    private var activeAnalyzer: LiveSpectrogramAnalyzer?
    private var tapInstalled = false
    private var currentCaptureID: UUID?
    private var latestRecordingURL: URL?
    private var player: AVAudioPlayer?
    private var playbackTimer: Timer?
    private var activePlaybackMode: RecognitionPlaybackMode?
    private var selectionEngine: AVAudioEngine?
    private var selectionPlayerNode: AVAudioPlayerNode?
    private var selectionFilter: AVAudioUnitEQ?
    private var selectionFile: AVAudioFile?
    private var selectionPlaybackID: UUID?
    private var selectionPlaybackAnchorTime = 0.0
    private var selectionPlaybackAnchorUptime = 0.0

    override init() {
        super.init()
        restoreLatestRecording()
    }

    var localInferenceAudioURL: URL? {
        latestRecordingURL
    }

    func recordFiveSeconds() async throws -> URL {
        try await requestPermission()

        stopPlayback(resetPosition: true)
        hasRecording = false
        playbackError = nil
        spectrogramFrames = []
        spectrogramSelection = nil
        playbackMode = .original
        loopsSelection = false
        elapsedSeconds = 0
        remainingSeconds = 5

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try? session.setPreferredSampleRate(RecognitionAudioStorage.playbackSampleRate)
        try? session.setPreferredIOBufferDuration(0.02)
        try session.setActive(true, options: [])

        do {
            try startCapture()
            isRecording = true

            for second in stride(from: 5, through: 1, by: -1) {
                remainingSeconds = second
                try await Task.sleep(nanoseconds: 1_000_000_000)
            }

            guard let rawCapturedAudio = finishCapture(), !rawCapturedAudio.samples.isEmpty else {
                throw NSError(
                    domain: "Soundscape",
                    code: 3,
                    userInfo: [NSLocalizedDescriptionKey: "没有录到有效音频，请检查系统麦克风权限或输入设备"]
                )
            }
            let targetSampleCount = Int(rawCapturedAudio.sampleRate * 5)
            var exactSamples = Array(rawCapturedAudio.samples.prefix(targetSampleCount))
            if exactSamples.count < targetSampleCount {
                exactSamples.append(
                    contentsOf: repeatElement(
                        Float(0),
                        count: targetSampleCount - exactSamples.count
                    )
                )
            }
            let capturedAudio = CapturedAudio(
                samples: exactSamples,
                sampleRate: rawCapturedAudio.sampleRate
            )

            let analyzer = activeAnalyzer
            let finalFrames = analysisQueue.sync {
                (analyzer?.frames ?? []).filter { $0.time <= 5 }
            }
            activeAnalyzer = nil
            currentCaptureID = nil
            spectrogramFrames = finalFrames

            let persistedAudio = try await Task.detached(priority: .userInitiated) {
                try RecognitionAudioStorage.persistAsLatestRecording(capturedAudio)
            }.value

            latestRecordingURL = persistedAudio.playbackURL
            try preparePlayer(for: persistedAudio.playbackURL)
            hasRecording = true
            elapsedSeconds = recordingDuration
            try? RecognitionAudioStorage.saveSpectrogram(
                frames: finalFrames,
                duration: recordingDuration
            )
            return persistedAudio.uploadURL
        } catch {
            _ = finishCapture()
            activeAnalyzer = nil
            currentCaptureID = nil
            restoreLatestRecording()
            throw error
        }
    }

    func importAudio(from sourceURL: URL) async throws -> URL {
        let hasScopedAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if hasScopedAccess { sourceURL.stopAccessingSecurityScopedResource() }
        }

        stopPlayback(resetPosition: true)
        playbackError = nil
        spectrogramSelection = nil
        playbackMode = .original
        loopsSelection = false

        let imported = try await Task.detached(priority: .userInitiated) {
            let file = try AVAudioFile(
                forReading: sourceURL,
                commonFormat: .pcmFormatFloat32,
                interleaved: false
            )
            let format = file.processingFormat
            guard format.sampleRate > 0, format.channelCount > 0 else {
                throw NSError(
                    domain: "Soundscape",
                    code: 13,
                    userInfo: [NSLocalizedDescriptionKey: "无法读取该音频的采样格式"]
                )
            }
            let maximumFrames = min(
                file.length,
                AVAudioFramePosition(ceil(format.sampleRate * 5))
            )
            guard maximumFrames > 0,
                  let buffer = AVAudioPCMBuffer(
                    pcmFormat: format,
                    frameCapacity: AVAudioFrameCount(maximumFrames)
                  ) else {
                throw NSError(
                    domain: "Soundscape",
                    code: 14,
                    userInfo: [NSLocalizedDescriptionKey: "音频文件为空或无法解码"]
                )
            }
            try file.read(into: buffer, frameCount: AVAudioFrameCount(maximumFrames))
            guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else {
                throw NSError(
                    domain: "Soundscape",
                    code: 14,
                    userInfo: [NSLocalizedDescriptionKey: "暂时无法解码该音频，请转换为 WAV、MP3 或 M4A 后重试"]
                )
            }
            let frameCount = Int(buffer.frameLength)
            let channelCount = Int(format.channelCount)
            var samples = [Float](repeating: 0, count: frameCount)
            for channelIndex in 0..<channelCount {
                let source = channels[channelIndex]
                for index in 0..<frameCount {
                    samples[index] += source[index] / Float(channelCount)
                }
            }
            return CapturedAudio(samples: samples, sampleRate: format.sampleRate)
        }.value

        guard let analyzer = LiveSpectrogramAnalyzer() else {
            throw NSError(
                domain: "Soundscape",
                code: 9,
                userInfo: [NSLocalizedDescriptionKey: "无法生成导入音频的声谱"]
            )
        }
        let generatedFrames = await Task.detached(priority: .userInitiated) {
            let chunkSize = 2_048
            var offset = 0
            while offset < imported.samples.count {
                let end = min(imported.samples.count, offset + chunkSize)
                let chunk = Array(imported.samples[offset..<end])
                let time = Double(end) / imported.sampleRate
                _ = analyzer.process(samples: chunk, sampleRate: imported.sampleRate, time: time)
                offset = end
            }
            return analyzer.frames
        }.value

        let persistedAudio = try await Task.detached(priority: .userInitiated) {
            try RecognitionAudioStorage.persistAsLatestRecording(imported)
        }.value
        latestRecordingURL = persistedAudio.playbackURL
        try preparePlayer(for: persistedAudio.playbackURL)
        spectrogramFrames = generatedFrames
        hasRecording = true
        elapsedSeconds = recordingDuration
        try? RecognitionAudioStorage.saveSpectrogram(
            frames: generatedFrames,
            duration: recordingDuration
        )
        return persistedAudio.uploadURL
    }

    /// Attaches the just-finished continuous CAF to the existing playback and
    /// selection pipeline without copying or altering the source recording.
    func attachContinuousRecording(
        at url: URL,
        spectrogramFrames frames: [SpectrogramFrame],
        duration: Double
    ) throws {
        stopPlayback(resetPosition: true)
        latestRecordingURL = url
        try preparePlayer(for: url)
        recordingDuration = max(duration, player?.duration ?? 0.01)
        elapsedSeconds = recordingDuration
        playbackTime = 0
        spectrogramFrames = frames
        spectrogramSelection = nil
        playbackMode = .original
        loopsSelection = false
        playbackError = nil
        hasRecording = true
    }

    func stopRecording() {
        _ = finishCapture()
    }

    func togglePlayback() {
        guard hasRecording, !isRecording else { return }
        if isPlaying {
            pausePlayback()
        } else if playbackMode == .selection, spectrogramSelection != nil {
            startSelectionPlayback(restart: !isInsideSelection(playbackTime))
        } else {
            startOriginalPlayback(restart: playbackTime >= recordingDuration - 0.05)
        }
    }

    func replayFromBeginning() {
        guard hasRecording, !isRecording else { return }
        if playbackMode == .selection, spectrogramSelection != nil {
            startSelectionPlayback(restart: true)
        } else {
            startOriginalPlayback(restart: true)
        }
    }

    func seekPlayback(to fraction: Double) {
        guard hasRecording, let player else { return }
        if isPlaying { pausePlayback() }
        let clamped = min(1, max(0, fraction))
        // A deliberate scrub always means free review of the complete recording.
        // The selected box remains highlighted, but no longer constrains playback.
        playbackMode = .original
        loopsSelection = false
        let requestedTime = recordingDuration * clamped
        player.currentTime = requestedTime
        playbackTime = player.currentTime
    }

    func setSpectrogramSelection(_ candidate: SpectrogramSelection) {
        applySpectrogramSelection(candidate, maximumDuration: 5)
    }

    func setContinuousReviewSelection(_ candidate: SpectrogramSelection) {
        applySpectrogramSelection(candidate, maximumDuration: nil)
    }

    private func applySpectrogramSelection(
        _ candidate: SpectrogramSelection,
        maximumDuration: Double?
    ) {
        guard hasRecording, !isRecording else { return }
        let initialSelection = candidate.clamped(
            duration: recordingDuration,
            frequencyMax: RecognitionAudioStorage.frequencyMax
        )
        var startTime = initialSelection.startTime
        var endTime = initialSelection.endTime
        if let maximumDuration, endTime - startTime > maximumDuration {
            endTime = min(recordingDuration, startTime + maximumDuration)
        }
        if endTime - startTime < 0.5 {
            endTime = min(recordingDuration, startTime + 0.5)
            startTime = max(0, endTime - 0.5)
        }
        var lowFrequency = initialSelection.lowFrequency
        var highFrequency = initialSelection.highFrequency
        if highFrequency - lowFrequency < 400 {
            highFrequency = min(
                RecognitionAudioStorage.frequencyMax,
                lowFrequency + 400
            )
            lowFrequency = max(0, highFrequency - 400)
        }
        let selection = SpectrogramSelection(
            startTime: startTime,
            endTime: endTime,
            lowFrequency: lowFrequency,
            highFrequency: highFrequency
        )

        stopPlayback(resetPosition: false)
        spectrogramSelection = selection
        playbackMode = .selection
        playbackTime = selection.startTime
        player?.currentTime = selection.startTime
        playbackError = nil
    }

    func clearSpectrogramSelection() {
        guard spectrogramSelection != nil else { return }
        stopPlayback(resetPosition: false)
        spectrogramSelection = nil
        playbackMode = .original
        loopsSelection = false
        player?.currentTime = min(recordingDuration, max(0, playbackTime))
    }

    func setPlaybackMode(_ mode: RecognitionPlaybackMode) {
        guard mode != playbackMode else { return }
        guard mode != .selection || spectrogramSelection != nil else { return }

        let shouldResume = isPlaying
        let referenceTime = playbackTime
        pausePlayback()
        playbackMode = mode

        if mode == .selection, let selection = spectrogramSelection {
            playbackTime = min(selection.endTime, max(selection.startTime, referenceTime))
        } else {
            playbackTime = min(recordingDuration, max(0, referenceTime))
        }
        player?.currentTime = playbackTime

        if shouldResume {
            if mode == .selection {
                startSelectionPlayback(restart: !isInsideSelection(playbackTime))
            } else {
                startOriginalPlayback(restart: playbackTime >= recordingDuration - 0.05)
            }
        }
    }

    func exportAudio(
        selection requestedSelection: SpectrogramSelection?,
        format: ListeningAudioExportFormat
    ) async throws -> URL {
        guard let sourceURL = latestRecordingURL else {
            throw NSError(
                domain: "Soundscape",
                code: 30,
                userInfo: [NSLocalizedDescriptionKey: "当前没有可导出的录音"]
            )
        }
        let selection = (requestedSelection ?? SpectrogramSelection(
            startTime: 0,
            endTime: recordingDuration,
            lowFrequency: 0,
            highFrequency: RecognitionAudioStorage.frequencyMax
        )).clamped(
            duration: recordingDuration,
            frequencyMax: RecognitionAudioStorage.frequencyMax
        )
        let wavURL = try await Task.detached(priority: .userInitiated) {
            try Self.renderAudioSelection(
                sourceURL: sourceURL,
                selection: selection
            )
        }.value
        guard format == .m4a else { return wavURL }
        return try await Self.transcodeWAVToM4A(wavURL)
    }

    func toggleSelectionLoop() {
        guard spectrogramSelection != nil else { return }
        loopsSelection.toggle()
    }

    private func startCapture() throws {
        guard let analyzer = LiveSpectrogramAnalyzer() else {
            throw NSError(
                domain: "Soundscape",
                code: 9,
                userInfo: [NSLocalizedDescriptionKey: "无法启动声谱分析器"]
            )
        }

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let inputFormat = inputNode.inputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw NSError(
                domain: "Soundscape",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "没有可用的麦克风输入"]
            )
        }

        let sink = AudioCaptureSink(format: inputFormat)
        let captureID = UUID()
        let queue = analysisQueue
        audioEngine = engine
        captureSink = sink
        activeAnalyzer = analyzer
        currentCaptureID = captureID

        inputNode.installTap(onBus: 0, bufferSize: 2_048, format: inputFormat) { [weak self] buffer, _ in
            let time = sink.consume(buffer)
            guard let channel = buffer.floatChannelData?.pointee else { return }
            let samples = Array(
                UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))
            )
            queue.async { [weak self] in
                guard let frame = analyzer.process(
                    samples: samples,
                    sampleRate: inputFormat.sampleRate,
                    time: time
                ) else { return }
                Task { @MainActor [weak self] in
                    self?.receiveSpectrogramFrame(frame, captureID: captureID)
                }
            }
        }
        tapInstalled = true

        do {
            engine.prepare()
            try engine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            tapInstalled = false
            audioEngine = nil
            captureSink = nil
            activeAnalyzer = nil
            currentCaptureID = nil
            throw error
        }
    }

    private func receiveSpectrogramFrame(_ frame: SpectrogramFrame, captureID: UUID) {
        guard currentCaptureID == captureID else { return }
        if let last = spectrogramFrames.last, frame.time <= last.time { return }
        spectrogramFrames.append(frame)
        elapsedSeconds = min(5, frame.time)
    }

    @discardableResult
    private func finishCapture() -> CapturedAudio? {
        guard audioEngine != nil || tapInstalled || captureSink != nil else {
            isRecording = false
            remainingSeconds = 5
            return nil
        }

        if tapInstalled {
            audioEngine?.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        audioEngine?.stop()
        audioEngine = nil
        let capturedAudio = captureSink?.capturedAudio
        captureSink = nil
        isRecording = false
        remainingSeconds = 5
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return capturedAudio
    }

    private func restoreLatestRecording() {
        guard let url = try? RecognitionAudioStorage.latestAudioURL(createDirectory: false),
              FileManager.default.fileExists(atPath: url.path)
        else {
            latestRecordingURL = nil
            hasRecording = false
            spectrogramFrames = []
            return
        }

        do {
            latestRecordingURL = url
            try preparePlayer(for: url)
            if let archive = RecognitionAudioStorage.loadSpectrogram() {
                spectrogramFrames = restoredFrames(from: archive)
                recordingDuration = archive.duration
                elapsedSeconds = archive.duration
            }
            spectrogramSelection = nil
            playbackMode = .original
            loopsSelection = false
            hasRecording = true
        } catch {
            latestRecordingURL = nil
            hasRecording = false
            playbackError = "最近一次录音无法读取"
        }
    }

    private func preparePlayer(for url: URL) throws {
        selectionPlaybackID = nil
        cleanupSelectionPlayback()
        playbackTimer?.invalidate()
        playbackTimer = nil
        player = try AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
        recordingDuration = max(player?.duration ?? 5, 0.01)
        playbackTime = 0
        isPlaying = false
    }

    private func restoredFrames(from archive: StoredSpectrogram) -> [SpectrogramFrame] {
        let targetCount = RecognitionAudioStorage.spectrogramBinCount
        if abs(archive.frequencyMax - RecognitionAudioStorage.frequencyMax) < 1,
           archive.frames.allSatisfy({ $0.levels.count == targetCount }) {
            return archive.frames
        }

        let supportedFraction = min(
            1,
            max(0, archive.frequencyMax / RecognitionAudioStorage.frequencyMax)
        )
        let supportedTargetBins = max(1, Int(round(Double(targetCount) * supportedFraction)))
        return archive.frames.map { frame in
            guard !frame.levels.isEmpty else {
                return SpectrogramFrame(
                    time: frame.time,
                    levels: [Float](repeating: 0, count: targetCount)
                )
            }
            var levels = [Float](repeating: 0, count: targetCount)
            for targetIndex in 0..<supportedTargetBins {
                let start = targetIndex * frame.levels.count / supportedTargetBins
                let end = max(
                    start + 1,
                    (targetIndex + 1) * frame.levels.count / supportedTargetBins
                )
                levels[targetIndex] = frame.levels[start..<min(end, frame.levels.count)].max() ?? 0
            }
            return SpectrogramFrame(time: frame.time, levels: levels)
        }
    }

    private func startOriginalPlayback(restart: Bool) {
        guard let player else { return }
        do {
            selectionPlaybackID = nil
            cleanupSelectionPlayback()
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            if restart { player.currentTime = 0 }
            guard player.play() else {
                throw NSError(
                    domain: "Soundscape",
                    code: 10,
                    userInfo: [NSLocalizedDescriptionKey: "无法播放最近录音"]
                )
            }
            playbackError = nil
            playbackTime = player.currentTime
            isPlaying = true
            activePlaybackMode = .original
            startPlaybackTimer()
        } catch {
            playbackError = error.localizedDescription
            isPlaying = false
        }
    }

    private func startSelectionPlayback(restart: Bool) {
        guard let url = latestRecordingURL,
              let selection = spectrogramSelection
        else { return }

        do {
            player?.pause()
            selectionPlaybackID = nil
            cleanupSelectionPlayback()

            let file = try AVAudioFile(forReading: url)
            let sampleRate = file.processingFormat.sampleRate
            let nyquist = sampleRate / 2
            guard selection.lowFrequency < nyquist - 80 else {
                throw NSError(
                    domain: "Soundscape",
                    code: 11,
                    userInfo: [NSLocalizedDescriptionKey: "所选频段超出这段录音的可用范围"]
                )
            }

            let requestedStart = restart || !isInsideSelection(playbackTime)
                ? selection.startTime
                : playbackTime
            let startFrame = min(
                max(0, AVAudioFramePosition(requestedStart * sampleRate)),
                max(0, file.length - 1)
            )
            let endFrame = min(
                file.length,
                AVAudioFramePosition(selection.endTime * sampleRate)
            )
            guard endFrame > startFrame else {
                throw NSError(
                    domain: "Soundscape",
                    code: 12,
                    userInfo: [NSLocalizedDescriptionKey: "选区太短，请重新框选"]
                )
            }

            let engine = AVAudioEngine()
            let node = AVAudioPlayerNode()
            let filter = AVAudioUnitEQ(numberOfBands: 4)
            configureSelectionFilter(
                filter,
                selection: selection,
                nyquist: nyquist
            )
            engine.attach(node)
            engine.attach(filter)
            engine.connect(node, to: filter, format: file.processingFormat)
            engine.connect(filter, to: engine.mainMixerNode, format: file.processingFormat)

            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)

            let playbackID = UUID()
            selectionEngine = engine
            selectionPlayerNode = node
            selectionFilter = filter
            selectionFile = file
            selectionPlaybackID = playbackID
            selectionPlaybackAnchorTime = Double(startFrame) / sampleRate
            playbackTime = selectionPlaybackAnchorTime
            activePlaybackMode = .selection

            node.scheduleSegment(
                file,
                startingFrame: startFrame,
                frameCount: AVAudioFrameCount(endFrame - startFrame),
                at: nil,
                completionCallbackType: .dataPlayedBack
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.selectionPlaybackDidFinish(id: playbackID)
                }
            }
            engine.prepare()
            try engine.start()
            selectionPlaybackAnchorUptime = ProcessInfo.processInfo.systemUptime
            node.play()

            playbackError = nil
            isPlaying = true
            startPlaybackTimer()
        } catch {
            selectionPlaybackID = nil
            cleanupSelectionPlayback()
            activePlaybackMode = nil
            playbackError = error.localizedDescription
            isPlaying = false
        }
    }

    private func configureSelectionFilter(
        _ filter: AVAudioUnitEQ,
        selection: SpectrogramSelection,
        nyquist: Double
    ) {
        let highPassEnabled = selection.lowFrequency > 20
        let highPassFrequency = Float(
            min(max(20, selection.lowFrequency), max(20, nyquist - 100))
        )
        for index in 0..<2 {
            let band = filter.bands[index]
            band.filterType = .highPass
            band.frequency = highPassFrequency
            band.bandwidth = 0.5
            band.bypass = !highPassEnabled
        }

        let lowPassEnabled = selection.highFrequency < nyquist - 80
        let lowPassFrequency = Float(
            min(max(20, selection.highFrequency), max(20, nyquist - 80))
        )
        for index in 2..<4 {
            let band = filter.bands[index]
            band.filterType = .lowPass
            band.frequency = lowPassFrequency
            band.bandwidth = 0.5
            band.bypass = !lowPassEnabled
        }
    }

    nonisolated private static func renderAudioSelection(
        sourceURL: URL,
        selection: SpectrogramSelection
    ) throws -> URL {
        let file = try AVAudioFile(forReading: sourceURL)
        let format = file.processingFormat
        let sampleRate = format.sampleRate
        let startFrame = min(
            max(0, AVAudioFramePosition(selection.startTime * sampleRate)),
            max(0, file.length - 1)
        )
        let endFrame = min(
            file.length,
            AVAudioFramePosition(selection.endTime * sampleRate)
        )
        guard endFrame > startFrame else {
            throw NSError(
                domain: "Soundscape",
                code: 31,
                userInfo: [NSLocalizedDescriptionKey: "选区太短，无法导出"]
            )
        }

        let engine = AVAudioEngine()
        let node = AVAudioPlayerNode()
        let filter = AVAudioUnitEQ(numberOfBands: 4)
        let nyquist = sampleRate / 2
        let highPassEnabled = selection.lowFrequency > 20
        let highPassFrequency = Float(
            min(max(20, selection.lowFrequency), max(20, nyquist - 100))
        )
        for index in 0..<2 {
            let band = filter.bands[index]
            band.filterType = .highPass
            band.frequency = highPassFrequency
            band.bandwidth = 0.5
            band.bypass = !highPassEnabled
        }
        let lowPassEnabled = selection.highFrequency < nyquist - 80
        let lowPassFrequency = Float(
            min(max(20, selection.highFrequency), max(20, nyquist - 80))
        )
        for index in 2..<4 {
            let band = filter.bands[index]
            band.filterType = .lowPass
            band.frequency = lowPassFrequency
            band.bandwidth = 0.5
            band.bypass = !lowPassEnabled
        }

        engine.attach(node)
        engine.attach(filter)
        engine.connect(node, to: filter, format: format)
        engine.connect(filter, to: engine.mainMixerNode, format: format)
        try engine.enableManualRenderingMode(
            .offline,
            format: format,
            maximumFrameCount: 4_096
        )

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                String(
                    format: "听鸟_%.1f-%.1fs_%.0f-%.0fHz_%@.wav",
                    selection.startTime,
                    selection.endTime,
                    selection.lowFrequency,
                    selection.highFrequency,
                    String(UUID().uuidString.prefix(8))
                )
            )
        let outputSettings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: Int(format.channelCount),
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        let outputFile = try AVAudioFile(forWriting: outputURL, settings: outputSettings)
        let totalFrames = AVAudioFrameCount(endFrame - startFrame)
        node.scheduleSegment(
            file,
            startingFrame: startFrame,
            frameCount: totalFrames,
            at: nil
        )
        engine.prepare()
        try engine.start()
        node.play()

        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: engine.manualRenderingFormat,
            frameCapacity: engine.manualRenderingMaximumFrameCount
        ) else {
            throw NSError(domain: "Soundscape", code: 32)
        }
        while engine.manualRenderingSampleTime < AVAudioFramePosition(totalFrames) {
            let remaining = AVAudioFrameCount(
                AVAudioFramePosition(totalFrames) - engine.manualRenderingSampleTime
            )
            let requested = min(remaining, buffer.frameCapacity)
            switch try engine.renderOffline(requested, to: buffer) {
            case .success:
                try outputFile.write(from: buffer)
            case .insufficientDataFromInputNode, .cannotDoInCurrentContext:
                continue
            case .error:
                throw NSError(
                    domain: "Soundscape",
                    code: 33,
                    userInfo: [NSLocalizedDescriptionKey: "无法生成选区音频"]
                )
            @unknown default:
                throw NSError(domain: "Soundscape", code: 33)
            }
        }
        node.stop()
        engine.stop()
        return outputURL
    }

    private static func transcodeWAVToM4A(_ wavURL: URL) async throws -> URL {
        let outputURL = wavURL
            .deletingPathExtension()
            .appendingPathExtension("m4a")
        try? FileManager.default.removeItem(at: outputURL)
        guard let exporter = AVAssetExportSession(
            asset: AVURLAsset(url: wavURL),
            presetName: AVAssetExportPresetAppleM4A
        ) else {
            throw NSError(
                domain: "Soundscape",
                code: 34,
                userInfo: [NSLocalizedDescriptionKey: "无法创建 M4A 导出任务"]
            )
        }
        exporter.outputURL = outputURL
        exporter.outputFileType = .m4a
        await exporter.export()
        guard exporter.status == .completed else {
            throw exporter.error ?? NSError(
                domain: "Soundscape",
                code: 35,
                userInfo: [NSLocalizedDescriptionKey: "M4A 导出失败"]
            )
        }
        return outputURL
    }

    private func selectionPlaybackDidFinish(id: UUID) {
        guard selectionPlaybackID == id,
              activePlaybackMode == .selection,
              let selection = spectrogramSelection
        else { return }

        selectionPlaybackID = nil
        cleanupSelectionPlayback()
        playbackTimer?.invalidate()
        playbackTimer = nil

        if loopsSelection, isPlaying, playbackMode == .selection {
            playbackTime = selection.startTime
            startSelectionPlayback(restart: true)
        } else {
            playbackTime = selection.endTime
            isPlaying = false
            activePlaybackMode = nil
            try? AVAudioSession.sharedInstance().setActive(
                false,
                options: .notifyOthersOnDeactivation
            )
        }
    }

    private func isInsideSelection(_ time: Double) -> Bool {
        guard let selection = spectrogramSelection else { return false }
        return time >= selection.startTime && time < selection.endTime - 0.02
    }

    private func updateSelectionPlaybackTime() {
        guard activePlaybackMode == .selection,
              let selection = spectrogramSelection
        else { return }
        let elapsed = max(
            0,
            ProcessInfo.processInfo.systemUptime - selectionPlaybackAnchorUptime
        )
        playbackTime = min(
            selection.endTime,
            selectionPlaybackAnchorTime + elapsed
        )
    }

    private func cleanupSelectionPlayback() {
        selectionPlayerNode?.stop()
        selectionEngine?.stop()
        selectionPlayerNode = nil
        selectionFilter = nil
        selectionFile = nil
        selectionEngine = nil
    }

    private func pausePlayback() {
        if activePlaybackMode == .selection {
            updateSelectionPlaybackTime()
            selectionPlaybackID = nil
            cleanupSelectionPlayback()
        } else {
            player?.pause()
            playbackTime = player?.currentTime ?? playbackTime
        }
        isPlaying = false
        activePlaybackMode = nil
        playbackTimer?.invalidate()
        playbackTimer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func stopPlayback(resetPosition: Bool) {
        selectionPlaybackID = nil
        cleanupSelectionPlayback()
        player?.stop()
        if resetPosition {
            let resetTime = playbackMode == .selection
                ? (spectrogramSelection?.startTime ?? 0)
                : 0
            player?.currentTime = resetTime
            playbackTime = resetTime
        }
        isPlaying = false
        activePlaybackMode = nil
        playbackTimer?.invalidate()
        playbackTimer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func startPlaybackTimer() {
        playbackTimer?.invalidate()
        playbackTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            Task { @MainActor in
                if self.activePlaybackMode == .selection {
                    self.updateSelectionPlaybackTime()
                    return
                }

                guard let player = self.player else {
                    timer.invalidate()
                    return
                }
                self.playbackTime = min(self.recordingDuration, player.currentTime)
                if !player.isPlaying {
                    self.isPlaying = false
                    self.activePlaybackMode = nil
                    if self.playbackTime >= self.recordingDuration - 0.08 {
                        self.playbackTime = self.recordingDuration
                    }
                    timer.invalidate()
                    self.playbackTimer = nil
                    try? AVAudioSession.sharedInstance().setActive(
                        false,
                        options: .notifyOthersOnDeactivation
                    )
                }
            }
        }
    }

    private func requestPermission() async throws {
        let granted: Bool
        if #available(iOS 17.0, *) {
            granted = await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { allowed in
                    continuation.resume(returning: allowed)
                }
            }
        } else {
            granted = await withCheckedContinuation { continuation in
                AVAudioSession.sharedInstance().requestRecordPermission { allowed in
                    continuation.resume(returning: allowed)
                }
            }
        }

        if !granted {
            throw NSError(domain: "Soundscape", code: 1, userInfo: [NSLocalizedDescriptionKey: "请在系统设置中允许“声景生态”使用麦克风，然后再开始识别"])
        }
    }
}

@MainActor
final class PlatformStore: ObservableObject {
    @Published var selectedTab = PlatformStore.initialTab()
    @Published var health: HealthResponse?
    @Published var results: [BirdResult] = []
    @Published var birds: [BirdSummary] = []
    @Published var atlasCount = 1840
    @Published var modelSupportedCount = 481
    @Published var stations: [Station] = []
    @Published var selectedStationID = "site-1"
    @Published var isLoadingStations = false
    @Published var stationStatusText = "正在同步站点网络"
    @Published var expandedSessionIDs: Set<String> = []
    @Published var singleRecordings: [StationRecording] = []
    @Published var continuousSessions: [ContinuousSession] = []
    @Published var sessionRecordings: [String: [StationRecording]] = [:]
    @Published var isLoadingStationContent = false
    @Published var isLoadingMoreSingleRecordings = false
    @Published var isLoadingMoreSessions = false
    @Published var loadingSessionIDs: Set<String> = []
    @Published var hasMoreSingleRecordings = false
    @Published var hasMoreSessions = false
    @Published var sessionHasMore: [String: Bool] = [:]
    @Published var isAnalyzing = false
    @Published var recognitionPhase: RecognitionPhase = .idle
    @Published var uploadProgress = 0.0
    @Published var statusText = "云端模型连接中"
    @Published var errorMessage: String?
    @Published var selectedProvince: InferenceProvince = .jiangsu
    @Published var localEvents: [LocalRecognitionEvent] = []
    @Published var localWindows: [LocalInferenceWindow] = []
    @Published var localRawWindowCount = 0
    @Published var localAnalyzedDuration = 0.0
    @Published var continuousDroppedWindowCount = 0
    @Published private(set) var isPreparingLocalModel = false
    @Published private(set) var localWarmupMilliseconds = 0.0
    @Published private(set) var latestInferenceMilliseconds = 0.0
    @Published private(set) var peakInferenceMilliseconds = 0.0
    @Published private(set) var isContinuousSessionActive = false

    let recorder = AudioRecorder()
    let continuousRecorder = ContinuousBirdRecorder()
    private let api = PlatformAPI()
    private var loadedStationContentID: String?
    private var singleRecordingsCursor: String?
    private var sessionsCursor: String?
    private var sessionRecordingCursors: [String: String] = [:]
    private var activeRecognitionTask: Task<Void, Never>?
    private var continuousSessionID: UUID?
    private var continuousPendingWindows = 0
    private var continuousStartTask: Task<Void, Never>?

    private static func initialTab() -> Int {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--tab-identify") { return 1 }
        if arguments.contains("--tab-stations") { return 2 }
        if arguments.contains("--tab-data") { return 1 }
        if arguments.contains("--tab-library") { return 4 }
        return 1
    }

    var modelLabel: String {
        "WeBird ConvNeXt · 江苏"
    }

    var usesLocalInference: Bool {
        selectedProvince == .jiangsu
    }

    var activeClassCount: Int {
        health?.classes ?? selectedProvince.classCount
    }

    var selectedStation: Station? {
        stations.first { $0.id == selectedStationID } ?? stations.first
    }

    var onlineStationCount: Int {
        stations.filter(\.online).count
    }

    var totalRecordings: Int {
        stations.reduce(0) { $0 + ($1.stats?.recordings ?? $1.recordings.count) }
    }

    var totalContinuousSessions: Int {
        stations.reduce(0) { $0 + ($1.stats?.continuousSessions ?? $1.continuousSessions.count) }
    }

    var totalContinuousRecordings: Int {
        stations.reduce(0) { $0 + ($1.stats?.continuousRecordings ?? $1.continuousSessions.reduce(0) { $0 + $1.recordings.count }) }
    }

    var speciesSeen: Int {
        stations.reduce(0) { $0 + ($1.stats?.speciesSeen ?? 0) }
    }

    var activityValues: [CGFloat] {
        let records = singleRecordings
        guard !records.isEmpty else {
            return [0.32, 0.58, 0.46, 0.74, 0.88, 0.64, 0.39, 0.52, 0.71, 0.48, 0.67, 0.83]
        }
        let count = min(records.count, 12)
        return Array((0..<12).map { index in
            index < count ? CGFloat(0.35 + min(0.65, Double(count - index) / Double(max(count, 1)))) : 0.18
        }.reversed())
    }

    func bootstrap() async {
        async let healthTask: Void = loadHealth()
        async let stationsTask: Void = loadStations()
        async let libraryTask: Void = loadLibrary()
        _ = await (healthTask, stationsTask, libraryTask)
    }

    private func loadHealth() async {
        do {
            health = try await api.ping()
            statusText = "云端模型在线 · \(modelLabel) · \(activeClassCount) 种可识别"
        } catch {
            statusText = "云端连接异常"
            errorMessage = error.localizedDescription
        }
    }

    func loadLibrary() async {
        do {
            let atlas = try await AtlasRepository.shared.loadBestAvailable()
            applyAtlas(atlas)
            refreshAtlasInBackground()
        } catch {
            do {
                let atlas = try await api.birdAtlas()
                applyAtlas(atlas)
            } catch {
                do {
                    birds = try await api.supportedBirds()
                    atlasCount = birds.count
                    modelSupportedCount = health?.classes ?? 481
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func applyAtlas(_ atlas: BirdAtlasResponse) {
        birds = atlas.birds
        atlasCount = atlas.count ?? atlas.birds.count
        modelSupportedCount = atlas.modelSupportedCount ?? (health?.classes ?? 481)
    }

    private func refreshAtlasInBackground() {
        Task { [weak self] in
            guard let self else { return }
            if let updated = try? await AtlasRepository.shared.refreshIfNeeded() {
                self.applyAtlas(updated)
            }
        }
    }

    func refreshStations() {
        Task {
            await refreshSelectedStation()
        }
    }

    func selectStation(_ stationID: String) {
        guard selectedStationID != stationID else { return }
        selectedStationID = stationID
        resetStationContent()
    }

    func setSession(_ sessionID: String, expanded: Bool) {
        if expanded {
            expandedSessionIDs.insert(sessionID)
            if sessionRecordings[sessionID] == nil {
                Task {
                    await loadSessionRecordings(sessionID: sessionID, reset: true)
                }
            }
        } else {
            expandedSessionIDs.remove(sessionID)
        }
    }

    func loadStations() async {
        isLoadingStations = true
        defer { isLoadingStations = false }

        if let cached = await StationSummaryRepository.shared.loadCached() {
            applyStationSummaries(cached)
            stationStatusText = "已显示上次站点概况 · 正在后台刷新"
        }

        do {
            let list = try await StationSummaryRepository.shared.refresh()
            applyStationSummaries(list)
            stationStatusText = "已同步 \(stations.count) 个站点 · \(totalRecordings) 段录音 · \(totalContinuousSessions) 次持续监测"
        } catch {
            if stations.isEmpty {
                stationStatusText = "站点同步失败"
                errorMessage = error.localizedDescription
            } else {
                stationStatusText = "当前显示上次站点数据 · 下拉可重试"
            }
        }
    }

    func loadStationDetail(_ stationID: String) async {
        isLoadingStations = true
        defer { isLoadingStations = false }
        do {
            let detail = try await api.stationOverview(id: stationID)
            if let index = stations.firstIndex(where: { $0.id == stationID }) {
                stations[index] = detail
            } else {
                stations.insert(detail, at: 0)
            }
            stationStatusText = "已同步 \(detail.shortName) · \(detail.stats?.recordings ?? 0) 段录音"
        } catch {
            stationStatusText = "站点详情同步失败"
            errorMessage = error.localizedDescription
        }
    }

    func loadStationContent(_ stationID: String, force: Bool = false) async {
        guard force || loadedStationContentID != stationID else { return }
        isLoadingStationContent = true
        defer { isLoadingStationContent = false }

        do {
            async let recordingsTask = api.stationRecordings(
                id: stationID,
                mode: "single",
                limit: 20
            )
            async let sessionsTask = api.stationSessions(id: stationID, limit: 20)
            let (recordingPage, sessionPage) = try await (recordingsTask, sessionsTask)
            guard selectedStationID == stationID else { return }

            singleRecordings = recordingPage.recordings
            singleRecordingsCursor = recordingPage.nextCursor
            hasMoreSingleRecordings = recordingPage.hasMore
            continuousSessions = sessionPage.sessions
            sessionsCursor = sessionPage.nextCursor
            hasMoreSessions = sessionPage.hasMore
            sessionRecordings = [:]
            sessionRecordingCursors = [:]
            sessionHasMore = [:]
            expandedSessionIDs = []
            loadedStationContentID = stationID
        } catch {
            stationStatusText = "站点记录加载失败"
            errorMessage = error.localizedDescription
        }
    }

    func loadMoreSingleRecordings() async {
        guard hasMoreSingleRecordings,
              !isLoadingMoreSingleRecordings,
              let cursor = singleRecordingsCursor else {
            return
        }
        isLoadingMoreSingleRecordings = true
        defer { isLoadingMoreSingleRecordings = false }

        do {
            let page = try await api.stationRecordings(
                id: selectedStationID,
                mode: "single",
                limit: 20,
                cursor: cursor
            )
            appendUnique(page.recordings, to: &singleRecordings)
            singleRecordingsCursor = page.nextCursor
            hasMoreSingleRecordings = page.hasMore
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadMoreSessions() async {
        guard hasMoreSessions,
              !isLoadingMoreSessions,
              let cursor = sessionsCursor else {
            return
        }
        isLoadingMoreSessions = true
        defer { isLoadingMoreSessions = false }

        do {
            let page = try await api.stationSessions(
                id: selectedStationID,
                limit: 20,
                cursor: cursor
            )
            appendUnique(page.sessions, to: &continuousSessions)
            sessionsCursor = page.nextCursor
            hasMoreSessions = page.hasMore
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadSessionRecordings(sessionID: String, reset: Bool = false) async {
        guard !loadingSessionIDs.contains(sessionID) else { return }
        if !reset, sessionHasMore[sessionID] != true {
            return
        }
        loadingSessionIDs.insert(sessionID)
        defer { loadingSessionIDs.remove(sessionID) }

        do {
            let cursor = reset ? nil : sessionRecordingCursors[sessionID]
            let page = try await api.sessionRecordings(
                stationID: selectedStationID,
                sessionID: sessionID,
                limit: 20,
                cursor: cursor
            )
            if reset {
                sessionRecordings[sessionID] = page.recordings
            } else {
                var current = sessionRecordings[sessionID] ?? []
                appendUnique(page.recordings, to: &current)
                sessionRecordings[sessionID] = current
            }
            sessionRecordingCursors[sessionID] = page.nextCursor
            sessionHasMore[sessionID] = page.hasMore
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refreshSelectedStation() async {
        await loadStations()
        await loadStationDetail(selectedStationID)
        resetStationContent()
        await loadStationContent(selectedStationID, force: true)
    }

    private func applyStationSummaries(_ list: [Station]) {
        stations = list
        if !stations.contains(where: { $0.id == selectedStationID }) {
            selectedStationID = stations.first?.id ?? "site-1"
            resetStationContent()
        }
    }

    private func resetStationContent() {
        singleRecordings = []
        continuousSessions = []
        sessionRecordings = [:]
        sessionRecordingCursors = [:]
        sessionHasMore = [:]
        expandedSessionIDs = []
        singleRecordingsCursor = nil
        sessionsCursor = nil
        hasMoreSingleRecordings = false
        hasMoreSessions = false
        loadedStationContentID = nil
    }

    private func appendUnique<T: Identifiable>(_ incoming: [T], to items: inout [T])
    where T.ID: Hashable {
        let existing = Set(items.map(\.id))
        items.append(contentsOf: incoming.filter { !existing.contains($0.id) })
    }

    func recordAndAnalyze() {
        guard !isAnalyzing else { return }
        activeRecognitionTask = Task {
            isAnalyzing = true
            recognitionPhase = .recording
            uploadProgress = 0
            defer {
                isAnalyzing = false
                recorder.stopRecording()
            }
            do {
                errorMessage = nil
                results = []
                resetLocalAnalysis()
                statusText = "正在录音 · 请保持靠近声源"
                let url = try await recorder.recordFiveSeconds()
                if usesLocalInference {
                    try await analyzeLocally(recorder.localInferenceAudioURL ?? url)
                } else {
                    recognitionPhase = .uploading
                    statusText = "正在上传音频 · 0%"
                    try await uploadAndApply(url)
                }
            } catch {
                let message = friendlyErrorMessage(error)
                recognitionPhase = .failed
                errorMessage = message
                statusText = "识别失败 · \(message)"
            }
        }
    }

    func importAndAnalyze(_ sourceURL: URL) {
        guard !isAnalyzing else { return }
        continuousRecorder.clearSessionPreview()
        activeRecognitionTask = Task {
            isAnalyzing = true
            recognitionPhase = .recording
            uploadProgress = 0
            defer { isAnalyzing = false }
            do {
                errorMessage = nil
                results = []
                resetLocalAnalysis()
                statusText = "正在读取音频并生成声谱"
                let uploadURL = try await recorder.importAudio(from: sourceURL)
                if usesLocalInference {
                    try await analyzeLocally(sourceURL)
                } else {
                    recognitionPhase = .uploading
                    statusText = "已截取前 5 秒 · 正在上传"
                    try await uploadAndApply(uploadURL)
                }
            } catch {
                let message = friendlyErrorMessage(error)
                recognitionPhase = .failed
                errorMessage = message
                statusText = "导入失败 · \(message)"
            }
        }
    }

    func cancelAnalysis() {
        if isContinuousSessionActive {
            stopContinuousListening(reason: "已停止本次识别")
            return
        }
        activeRecognitionTask?.cancel()
        activeRecognitionTask = nil
        recorder.stopRecording()
        isAnalyzing = false
        recognitionPhase = .idle
        statusText = "已取消本次识别"
    }

    func toggleContinuousListening() {
        if isContinuousSessionActive || isPreparingLocalModel {
            stopContinuousListening()
        } else {
            guard usesLocalInference else {
                errorMessage = "现场持续识别目前使用江苏本地模型；海南、广东仍可导入音频使用现有云端识别。"
                return
            }
            startContinuousListening()
        }
    }

    private func startContinuousListening() {
        guard !isAnalyzing, !isContinuousSessionActive, usesLocalInference else { return }
        let sessionID = UUID()
        continuousSessionID = sessionID
        isPreparingLocalModel = true
        continuousPendingWindows = 0
        continuousDroppedWindowCount = 0
        resetLocalAnalysis()
        results = []
        errorMessage = nil
        isAnalyzing = true
        recognitionPhase = .recording
        statusText = "首次使用，正在准备识别模型…"
        continuousStartTask?.cancel()
        continuousStartTask = Task {
            do {
                let metrics = try await Task.detached(priority: .userInitiated) {
                    try await LocalBirdInferenceEngine.shared.warmUp()
                }.value
                guard !Task.isCancelled, continuousSessionID == sessionID else {
                    if continuousSessionID == sessionID { continuousSessionID = nil }
                    isPreparingLocalModel = false
                    isContinuousSessionActive = false
                    isAnalyzing = false
                    return
                }
                localWarmupMilliseconds = metrics.totalSeconds * 1_000
                isPreparingLocalModel = false
                isContinuousSessionActive = true
                statusText = "模型已准备 · 正在启动录音"
                try await continuousRecorder.start { [weak self] window in
                    Task { @MainActor [weak self] in
                        self?.enqueueContinuousWindow(window, sessionID: sessionID)
                    }
                }
                guard !Task.isCancelled,
                      continuousSessionID == sessionID,
                      isContinuousSessionActive else {
                    continuousRecorder.stop()
                    return
                }
                statusText = "正在持续识别 · 等待声音"
            } catch {
                guard continuousSessionID == sessionID else { return }
                continuousSessionID = nil
                isPreparingLocalModel = false
                isContinuousSessionActive = false
                isAnalyzing = false
                recognitionPhase = .failed
                errorMessage = friendlyErrorMessage(error)
                statusText = "持续识别启动失败"
            }
        }
    }

    func stopContinuousListening(reason: String? = nil) {
        guard isContinuousSessionActive || isPreparingLocalModel || continuousRecorder.isRunning else { return }
        continuousStartTask?.cancel()
        continuousStartTask = nil
        continuousSessionID = nil
        isPreparingLocalModel = false
        isContinuousSessionActive = false
        continuousRecorder.stop()
        if let url = continuousRecorder.recordingURL {
            do {
                try recorder.attachContinuousRecording(
                    at: url,
                    spectrogramFrames: continuousRecorder.spectrogramFrames,
                    duration: continuousRecorder.elapsedSeconds
                )
            } catch {
                errorMessage = "完整录音已保存，但暂时无法在 App 内回放：\(error.localizedDescription)"
            }
        }
        isAnalyzing = false
        recognitionPhase = localRawWindowCount > 0 ? .completed : .idle
        if let reason {
            statusText = localRawWindowCount > 0
                ? "\(reason) · 已完成\(localRawWindowCount)次分析 · 完整录音已保存"
                : "\(reason) · 完整录音已保存"
        } else {
            statusText = localRawWindowCount > 0
                ? "识别已停止 · 已完成\(localRawWindowCount)次分析 · 完整录音已保存"
                : "识别已停止 · 完整录音已保存"
        }
    }

    private func enqueueContinuousWindow(
        _ window: ContinuousAudioWindow,
        sessionID: UUID
    ) {
        guard continuousSessionID == sessionID else { return }
        guard continuousPendingWindows < 2 else {
            continuousDroppedWindowCount += 1
            return
        }
        continuousPendingWindows += 1
        recognitionPhase = .inferencing
        statusText = "正在持续识别 · 第\(window.id + 1)次分析"
        Task {
            defer { continuousPendingWindows = max(0, continuousPendingWindows - 1) }
            do {
                let inferenceStarted = ProcessInfo.processInfo.systemUptime
                let predictions = try await LocalBirdInferenceEngine.shared.predict(
                    samples: window.samples,
                    sampleRate: window.sampleRate,
                    topK: 5
                )
                let inferenceMilliseconds = (
                    ProcessInfo.processInfo.systemUptime - inferenceStarted
                ) * 1_000
                guard continuousSessionID == sessionID else { return }
                let raw = LocalInferenceWindow(
                    id: window.id,
                    startTime: window.startTime,
                    endTime: window.endTime,
                    predictions: predictions
                )
                latestInferenceMilliseconds = inferenceMilliseconds
                peakInferenceMilliseconds = max(peakInferenceMilliseconds, inferenceMilliseconds)
                localWindows.append(raw)
                mergeContinuousWindow(raw)
                localRawWindowCount += 1
                localAnalyzedDuration = window.endTime
                results = makeLocalResults(from: localEvents)
                recognitionPhase = .recording
                let dropped = continuousDroppedWindowCount > 0
                    ? " · 设备忙跳过\(continuousDroppedWindowCount)窗"
                    : ""
                statusText = "正在持续识别 · 已分析\(localRawWindowCount)次·\(localEvents.count)事件\(dropped)"
            } catch {
                guard continuousSessionID == sessionID else { return }
                errorMessage = friendlyErrorMessage(error)
            }
        }
    }

    private func mergeContinuousWindow(_ window: LocalInferenceWindow) {
        for prediction in window.predictions {
            if let index = localEvents.lastIndex(where: {
                $0.code == prediction.code && window.startTime <= $0.endTime + 0.001
            }) {
                localEvents[index].endTime = max(localEvents[index].endTime, window.endTime)
                localEvents[index].peakProbability = max(
                    localEvents[index].peakProbability,
                    prediction.probability
                )
                localEvents[index].rawWindowIDs.append(window.id)
            } else {
                localEvents.append(LocalRecognitionEvent(
                    id: UUID(),
                    code: prediction.code,
                    startTime: window.startTime,
                    endTime: window.endTime,
                    peakProbability: prediction.probability,
                    rawWindowIDs: [window.id]
                ))
            }
        }
        localEvents.sort {
            if $0.startTime == $1.startTime { return $0.peakProbability > $1.peakProbability }
            return $0.startTime < $1.startTime
        }
    }

    private func resetLocalAnalysis() {
        localEvents = []
        localWindows = []
        localRawWindowCount = 0
        localAnalyzedDuration = 0
    }

    private func analyzeLocally(_ url: URL) async throws {
        recognitionPhase = .inferencing
        uploadProgress = 0
        statusText = "本地 WeBird 正在分窗识别 · 0%"
        let analysis = try await LocalBirdInferenceEngine.shared.analyzeFile(
            at: url,
            progress: { [weak self] progress in
                Task { @MainActor in
                    guard let self else { return }
                    self.uploadProgress = progress
                    self.statusText = "本地 WeBird 正在分窗识别 · \(Int(progress * 100))%"
                }
            }
        )
        try Task.checkCancellation()
        localEvents = analysis.events
        localWindows = analysis.windows
        localRawWindowCount = analysis.windows.count
        localAnalyzedDuration = analysis.duration
        results = makeLocalResults(from: analysis.events)
        recognitionPhase = .completed
        statusText = "本地识别完成 · \(analysis.windows.count) 个滑窗 · 原始音频未上传"
    }

    private func makeLocalResults(
        from events: [LocalRecognitionEvent]
    ) -> [BirdResult] {
        var bestByCode: [String: LocalRecognitionEvent] = [:]
        for event in events {
            if event.peakProbability > (bestByCode[event.code]?.peakProbability ?? -1) {
                bestByCode[event.code] = event
            }
        }
        return bestByCode.values
            .sorted { $0.peakProbability > $1.peakProbability }
            .prefix(5)
            .enumerated()
            .map { offset, event in
                let atlas = birds.first { $0.code == event.code }
                return BirdResult(
                    rank: offset + 1,
                    code: event.code,
                    name: atlas?.name ?? atlas?.commonName ?? event.code,
                    prob: String(format: "%.1f%%", event.peakProbability * 100),
                    confidencePercent: event.peakProbability * 100,
                    scientific: atlas?.scientificName,
                    description: atlas?.description ?? "本地 WeBird 候选，请结合原声与图鉴人工核验。",
                    image: atlas?.image
                )
            }
    }

    private func uploadAndApply(_ url: URL) async throws {
        let response = try await api.predict(
            audioURL: url,
            province: selectedProvince,
            onUploadProgress: { [weak self] progress in
                Task { @MainActor in
                    guard let self else { return }
                    self.uploadProgress = progress
                    if progress >= 0.999 {
                        self.recognitionPhase = .inferencing
                        self.statusText = "上传完成 · WeBird 正在推理"
                    } else {
                        self.statusText = "正在上传音频 · \(Int(progress * 100))%"
                    }
                }
            }
        )
        results = response.normalizedResults
        recognitionPhase = .completed
        statusText = "识别完成 · WeBird \(response.inferMs ?? 0) ms"
    }

    private func friendlyErrorMessage(_ error: Error) -> String {
        if error is CancellationError {
            return "录音已取消"
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet:
                return "当前没有网络，无法上传音频"
            case .timedOut:
                return "云端推理超时，请稍后重试"
            case .badServerResponse:
                return "云端服务暂时没有返回有效结果"
            default:
                return urlError.localizedDescription
            }
        }
        let message = error.localizedDescription
        return message.isEmpty ? "录音或上传失败，请重试" : message
    }
}

@main
struct SoundscapeEcoPlatformApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = PlatformStore()
    @State private var showIntro = true

    var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--debug-distribution-detail") {
            BirdDistributionDebugView()
        } else {
            mainContent
        }
        #else
        mainContent
        #endif
    }

    private var mainContent: some View {
        ZStack {
            TabView(selection: $store.selectedTab) {
                IdentifyView(store: store)
                    .tabItem { Label("听鸟", systemImage: "waveform.circle.fill") }
                    .tag(1)

                NotebookStationsView(store: store)
                    .tabItem { Label("站点", systemImage: "map.fill") }
                    .tag(2)

                PersonalBirdCollectionView(store: store)
                    .tabItem { Label("图鉴", systemImage: "book.closed.fill") }
                    .tag(4)
            }
            .tint(.green)
            .task {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--debug-auto-record") {
                    Task { await store.bootstrap() }
                    store.selectedTab = 1
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    store.recordAndAnalyze()
                } else if ProcessInfo.processInfo.arguments.contains("--debug-auto-continuous") {
                    Task { await store.bootstrap() }
                    store.selectedTab = 1
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    store.toggleContinuousListening()
                } else {
                    await store.bootstrap()
                }
                #else
                await store.bootstrap()
                #endif
            }

            if showIntro {
                IntroOverlay {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        showIntro = false
                    }
                }
                .transition(.opacity)
                .zIndex(2)
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
                guard showIntro else { return }
                withAnimation(.easeInOut(duration: 0.45)) {
                    showIntro = false
                }
            }
        }
        .onChange(of: scenePhase) { phase in
            guard phase != .active, store.isContinuousSessionActive else { return }
            store.stopContinuousListening(reason: "App 已离开前台")
        }
    }
}

#if DEBUG
struct BirdDistributionDebugView: View {
    private let bird = BirdDetailItem(
        result: BirdResult(
            rank: 1,
            code: "ettwoo1",
            name: "三趾啄木鸟",
            prob: "",
            scientific: "Picoides tridactylus",
            description: "用于验证图鉴详情真实分布模块的调试入口。正常打开 App 时不会出现这个页面。",
            image: "https://cdn.download.ams.birds.cornell.edu/api/v1/asset/64175671/1200"
        )
    )

    var body: some View {
        NavigationStack {
            BirdDetailView(bird: bird)
        }
    }
}
#endif

struct IntroOverlay: View {
    let dismiss: () -> Void

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.11, blue: 0.09),
                    Color(red: 0.10, green: 0.25, blue: 0.22),
                    Color(red: 0.68, green: 0.78, blue: 0.49)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ForEach(0..<9, id: \.self) { index in
                RoundedRectangle(cornerRadius: 999)
                    .stroke(.white.opacity(0.08 + Double(index) * 0.018), lineWidth: 1.2)
                    .frame(width: 120 + CGFloat(index) * 34, height: 120 + CGFloat(index) * 34)
                    .rotationEffect(.degrees(Double(index) * 8))
                    .offset(x: CGFloat(index % 3) * 22 - 20, y: CGFloat(index) * 12 - 70)
            }

            VStack(alignment: .leading, spacing: 18) {
                Spacer()

                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 42, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(18)
                    .background(.white.opacity(0.14), in: Circle())

                Text("声音是自然留下的信号。")
                    .font(.system(size: 35, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineSpacing(4)

                Text("生态声景仍有大量未知，等待被听见。")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.78))

                Spacer()

                Button(action: dismiss) {
                    Label("进入平台", systemImage: "arrow.right.circle.fill")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(.white.opacity(0.16), in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.bottom, 34)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 28)
        }
    }
}

struct OverviewView: View {
    @ObservedObject var store: PlatformStore

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        OverviewHero(store: store)
                        SoundLayerGrid()
                        EvidencePanel()
                        FlowPanel()
                    }
                    .padding(18)
                }
            }
            .navigationTitle("总览")
        }
    }
}

struct OverviewHero: View {
    @ObservedObject var store: PlatformStore

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            OverviewBirdVisual()

            Text("生命声 × 环境声 × 人类活动声")
                .font(.caption.weight(.black))
                .foregroundStyle(.green)

            Text("把一片土地的声音，翻译成生态感知数据。")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .lineSpacing(3)

            Text("鸟、蛙、虫、兽，风雨、水流、雷声，以及交通、机械和施工，都会在时间轴上留下生态线索。")
                .foregroundStyle(.secondary)
                .lineSpacing(5)

            ViewThatFits {
                HStack(spacing: 12) {
                    MetricPill(value: "\(store.modelSupportedCount)", title: "可识别鸟类")
                    MetricPill(value: "\(store.atlasCount)", title: "全国图鉴")
                    MetricPill(value: "\(store.totalRecordings)", title: "站点录音")
                }
                VStack(spacing: 10) {
                    MetricPill(value: "\(store.modelSupportedCount)", title: "可识别鸟类")
                    MetricPill(value: "\(store.atlasCount)", title: "全国图鉴")
                    MetricPill(value: "\(store.totalRecordings)", title: "站点录音")
                }
            }

            HStack(spacing: 12) {
                Button {
                    store.selectedTab = 1
                } label: {
                    Label("开始识别", systemImage: "mic.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)

                Button {
                    store.selectedTab = 2
                } label: {
                    Label("查看站点", systemImage: "map.fill")
                }
                .buttonStyle(.bordered)
                .tint(.green)
            }
            .font(.headline.weight(.bold))
        }
        .padding(22)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    }
}

struct OverviewBirdVisual: View {
    private let imageURL = AppConfig.resourceURL("birds/whiwag.jpg")

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [.green.opacity(0.16), .blue.opacity(0.12)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            CachedBirdImage(
                remoteURL: imageURL,
                birdCode: "whiwag",
                loadsRemoteUpgrade: false,
                placeholderSystemImage: "bird.fill"
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 210)
        .padding(10)
        .background(.white.opacity(0.76), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            Text("声音里，有自然留下的线索。")
                .font(.caption.weight(.black))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.black.opacity(0.36), in: Capsule())
                .padding(14)
        }
    }
}

struct SoundLayerGrid: View {
    private let layers = [
        ("生命声", "物种存在、繁殖行为、昼夜节律和群落变化。", "bird.fill", Color.green),
        ("环境声", "风雨、水文、雷声和栖息地背景条件。", "cloud.rain.fill", Color.blue),
        ("人类声", "交通、机械、施工与保护区干扰压力。", "road.lanes", Color.orange)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("声景信息来源")
                .font(.title2.weight(.heavy))
            ForEach(layers, id: \.0) { layer in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: layer.2)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(layer.3)
                        .frame(width: 34)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(layer.0).font(.headline.weight(.heavy))
                        Text(layer.1).font(.footnote).foregroundStyle(.secondary).lineSpacing(3)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
    }
}

struct EvidencePanel: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("为什么要听见生态")
                .font(.title2.weight(.heavy))
            Text("自动站点能覆盖清晨、夜晚、雨前雨后和迁徙季；音频本身也会保留为可复查证据，今天听不懂的声音，未来仍能被新模型和专家重新分析。")
                .foregroundStyle(.secondary)
                .lineSpacing(5)
        }
        .padding(20)
        .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

struct FlowPanel: View {
    private let steps = [("采集", "站点与公众录音"), ("识别", "物种与声音事件"), ("沉淀", "位置、时间、音频证据"), ("判断", "趋势、异常、治理成效")]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("生态感知链路")
                .font(.title2.weight(.heavy))
            ForEach(steps, id: \.0) { step in
                HStack {
                    Text(step.0)
                        .font(.headline.weight(.black))
                        .foregroundStyle(.green)
                        .frame(width: 54, alignment: .leading)
                    Text(step.1)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(14)
                .background(.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .padding(20)
        .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

enum ListeningTheme: String, CaseIterable, Identifiable {
    case mistBlue
    case warmPaper
    case seaSalt

    var id: String { rawValue }
    var title: String {
        switch self {
        case .mistBlue: return "雾蓝自然"
        case .warmPaper: return "暖灰纸感"
        case .seaSalt: return "海盐蓝"
        }
    }
    var pageBackground: Color {
        switch self {
        case .mistBlue: return Color(red: 0.94, green: 0.97, blue: 0.98)
        case .warmPaper: return Color(red: 0.97, green: 0.95, blue: 0.90)
        case .seaSalt: return Color(red: 0.91, green: 0.97, blue: 0.96)
        }
    }
    var plotBackground: Color {
        switch self {
        case .mistBlue: return Color(red: 0.88, green: 0.94, blue: 0.97)
        case .warmPaper: return Color(red: 0.93, green: 0.91, blue: 0.84)
        case .seaSalt: return Color(red: 0.83, green: 0.94, blue: 0.94)
        }
    }
    var accent: Color {
        switch self {
        case .mistBlue: return Color(red: 0.16, green: 0.43, blue: 0.62)
        case .warmPaper: return Color(red: 0.36, green: 0.43, blue: 0.39)
        case .seaSalt: return Color(red: 0.05, green: 0.49, blue: 0.50)
        }
    }
}

private struct ListeningBirdSummary: Identifiable {
    let code: String
    let peakProbability: Double
    let supportCount: Int
    let latestEndTime: Double
    let windows: [LocalInferenceWindow]
    var id: String { code }
}

struct IdentifyView: View {
    @ObservedObject var store: PlatformStore
    @ObservedObject private var recorder: AudioRecorder
    @ObservedObject private var continuousRecorder: ContinuousBirdRecorder
    @State private var isImportingAudio = false
    @State private var showsNotebook = false
    @State private var selectionMode: ListeningSelectionMode = .time
    @State private var selections: [SpectrogramSelection] = []
    @State private var selectionIDs: [UUID] = []
    @State private var selectionAnalysisResults: [UUID: [LocalRecognitionEvent]] = [:]
    @State private var activeSelectionIndex: Int?
    @State private var selectionTrayExpanded = false
    @State private var showsAnalysisTools = false
    @State private var drawerIsRaised = false
    @State private var confidenceExpanded = false
    @State private var selectedBirdDetail: BirdDetailItem?
    @State private var spectrogramViewportStart = 0.0
    @State private var continuousReviewTask: Task<Void, Never>?
    @State private var continuousReviewBirdCode: String?
    @State private var selectionAnalysisEvents: [LocalRecognitionEvent] = []
    @State private var isAnalyzingSelection = false
    @State private var analyzingSelectionID: UUID?
    @State private var isPreparingExport = false
    @State private var shareItem: ListeningShareItem?
    @AppStorage("listening-theme") private var themeRawValue = ListeningTheme.mistBlue.rawValue
    @AppStorage("listening-confidence-threshold") private var confidenceThreshold = 0.45

    init(store: PlatformStore) {
        self.store = store
        _recorder = ObservedObject(wrappedValue: store.recorder)
        _continuousRecorder = ObservedObject(wrappedValue: store.continuousRecorder)
    }

    private var theme: ListeningTheme {
        ListeningTheme(rawValue: themeRawValue) ?? .mistBlue
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.pageBackground.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 0) {
                        spectrogramStage
                        discoveryDrawer
                    }
                    .padding(.bottom, 26)
                }
            }
            .navigationTitle("听鸟")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await BirdNotebook.shared.saveCurrent(store); showsNotebook = true }
                    } label: { Image(systemName: "clock.arrow.circlepath") }
                        .accessibilityLabel("我的录音")
                        .disabled(store.isAnalyzing || store.isContinuousSessionActive)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("声谱主题", selection: $themeRawValue) {
                            ForEach(ListeningTheme.allCases) { option in
                                Text(option.title).tag(option.rawValue)
                            }
                        }
                    } label: {
                        Label(theme.title, systemImage: "paintpalette.fill")
                            .font(.caption.weight(.bold))
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("识别地区", selection: $store.selectedProvince) {
                            ForEach(InferenceProvince.allCases) { province in
                                Text("\(province.title) · \(province.classCount) 种")
                                    .tag(province)
                            }
                        }
                    } label: {
                        Label(store.selectedProvince.title, systemImage: "location.fill")
                            .font(.subheadline.weight(.bold))
                    }
                    .disabled(store.isAnalyzing)
                }
            }
            .sheet(isPresented: $showsNotebook) { NotebookHistoryView(store: store) }
            .onChange(of: store.isAnalyzing) { analyzing in
                if !analyzing { Task { await BirdNotebook.shared.saveCurrent(store) } }
            }
            .fileImporter(
                isPresented: $isImportingAudio,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    resetSelections()
                    store.importAndAnalyze(url)
                case .failure(let error):
                    store.errorMessage = error.localizedDescription
                }
            }
            .alert("提示", isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )) {
                Button("知道了", role: .cancel) { store.errorMessage = nil }
            } message: {
                Text(store.errorMessage ?? "")
            }
            .onChange(of: recorder.isRecording) { recording in
                if recording {
                    stopContinuousReview()
                    spectrogramViewportStart = 0
                    resetSelections()
                }
            }
            .onChange(of: recorder.playbackTime) { time in
                followPlaybackInSpectrogram(time)
            }
            .onChange(of: recorder.recordingDuration) { _ in
                clampSpectrogramViewport()
            }
            .onDisappear {
                stopContinuousReview()
            }
            .sheet(item: $selectedBirdDetail) { bird in
                NavigationStack {
                    BirdDetailView(bird: bird)
                        .safeAreaInset(edge: .top) {
                            if store.isContinuousSessionActive {
                                Label("录音与实时识别仍在继续", systemImage: "waveform.circle.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.green)
                                    .padding(.vertical, 7)
                                    .frame(maxWidth: .infinity)
                                    .background(.ultraThinMaterial)
                            }
                        }
                }
            }
            .sheet(item: $shareItem) { item in
                ListeningShareSheet(url: item.url)
            }
        }
    }

    private var spectrogramStage: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                theme.pageBackground

                VStack(spacing: 14) {
                    if !selectionInteractionAvailable {
                        stageHeader
                            .padding(.horizontal, 16)
                    }
                    stageToolControls
                        .padding(.horizontal, 16)

                    SpectrogramPlot(
                        frames: displayedSpectrogramFrames,
                        progress: visualProgress,
                        showsPlayhead: !store.isContinuousSessionActive && (recorder.hasRecording || recorder.isRecording),
                        selection: recorder.spectrogramSelection,
                        selections: selections,
                        activeSelectionIndex: activeSelectionIndex,
                        canSeek: recorder.hasRecording && !recorder.isRecording && !selectionInteractionAvailable,
                        canSelect: selectionInteractionAvailable,
                        onSeek: recorder.seekPlayback,
                        onSelectionCommit: addSelection,
                        onSelectionActivate: activateSelection,
                        theme: theme,
                        duration: displayedSpectrogramDuration,
                        visibleStartTime: spectrogramViewportStart,
                        visibleDuration: spectrogramViewportDuration
                    )
                    .frame(height: 300)

                    stageTimeline
                        .padding(.horizontal, 16)
                    if !selectionInteractionAvailable {
                        continuousControl
                            .padding(.horizontal, 16)
                    }
                    if selectionInteractionAvailable {
                        reviewPlaybackControls
                            .padding(.horizontal, 16)
                    } else {
                        secondaryControls
                            .padding(.horizontal, 16)
                    }

                    if selectionInteractionAvailable {
                        reviewScopeTabs
                            .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 14)
                .padding(.bottom, 34)
            }

            if let playbackError = recorder.playbackError {
                Label(playbackError, systemImage: "speaker.slash.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.red)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
        }
        .background(theme.pageBackground)
    }

    private var stageHeader: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(recorder.isRecording || continuousRecorder.isRunning ? Color.red : Color.mint)
                        .frame(width: 8, height: 8)
                    Text(panelTitle)
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(.primary)
                }
                Text(store.isContinuousSessionActive ? "正在持续捕捉 0–16 kHz 声景" : "点击开始后会一直识别，直到你手动停止")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Label(store.selectedProvince.title, systemImage: "location.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.accent)
                Text(store.usesLocalInference ? "本地模型 · 音频不上传" : "云端模型 · 仅支持导入")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var selectionInteractionAvailable: Bool {
        recorder.hasRecording &&
        !recorder.isRecording &&
        !store.isContinuousSessionActive &&
        !store.isPreparingLocalModel &&
        !store.isAnalyzing
    }

    private var stageToolControls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                if selectionInteractionAvailable {
                    Picker("选区类型", selection: $selectionMode) {
                        ForEach(ListeningSelectionMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 230)
                }
                Spacer(minLength: 8)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        confidenceExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "slider.horizontal.3")
                        Text("置信度 \(Int(confidenceThreshold * 100))%")
                        Image(systemName: confidenceExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption2)
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.accent)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(.white.opacity(0.65), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if confidenceExpanded {
                Slider(value: $confidenceThreshold, in: 0.05...0.95, step: 0.01)
                    .tint(theme.accent)
                    .accessibilityLabel("识别置信度阈值")
                    .onChange(of: confidenceThreshold) { _ in
                        // Raw window evidence remains intact; only presentation changes.
                    }
            }
        }
    }

    private var stageTimeline: some View {
        VStack(spacing: 7) {
            if recorder.hasRecording && !recorder.isRecording && !store.isContinuousSessionActive {
                Slider(
                    value: Binding(
                        get: { recorder.playbackTime },
                        set: { newTime in
                            recorder.seekPlayback(
                                to: newTime / max(recorder.recordingDuration, 0.01)
                            )
                            revealTimeInSpectrogram(newTime, centered: true)
                        }
                    ),
                    in: 0...max(recorder.recordingDuration, 0.01)
                )
                .tint(theme.accent)
                .accessibilityLabel("完整录音播放进度")

                HStack {
                    Text(formatted(recorder.playbackTime))
                    Spacer()
                    Text(formatted(recorder.recordingDuration))
                }

                if spectrogramViewportMaximumStart > 0 {
                    HStack(spacing: 9) {
                        Image(systemName: "waveform.path")
                        Slider(
                            value: $spectrogramViewportStart,
                            in: 0...spectrogramViewportMaximumStart
                        )
                        .tint(theme.accent.opacity(0.65))
                        Text(viewportTimeLabel)
                            .frame(minWidth: 82, alignment: .trailing)
                    }
                    .font(.caption2.weight(.semibold))
                    .accessibilityLabel("声谱时间视窗")
                }
            } else {
                HStack {
                    Text(formatted(store.isContinuousSessionActive ? continuousRecorder.elapsedSeconds : recorder.playbackTime))
                    Spacer()
                    Text(
                        store.isContinuousSessionActive
                            ? "正在识别"
                            : (continuousRecorder.recordingURL == nil ? "等待开始" : "会话已保存")
                    )
                }
            }
        }
        .font(.system(.caption, design: .monospaced).weight(.bold))
        .foregroundStyle(.secondary)
    }

    private var secondaryControls: some View {
        HStack(spacing: 12) {
            Button { isImportingAudio = true } label: {
                Label("导入现有音频", systemImage: "square.and.arrow.down")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
            }
            .buttonStyle(.bordered)
            .tint(theme.accent)
            .disabled(store.isAnalyzing)

            if store.isAnalyzing && !store.isContinuousSessionActive {
                Button(role: .cancel) { store.cancelAnalysis() } label: {
                    Image(systemName: "xmark")
                        .font(.headline.weight(.bold))
                        .frame(width: 22, height: 22)
                        .padding(10)
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .accessibilityLabel("取消识别")
            }

            if !store.isContinuousSessionActive && !store.isPreparingLocalModel && recorder.hasRecording {
                Button { recorder.togglePlayback() } label: {
                Image(systemName: recorder.isPlaying ? "pause.fill" : "play.fill")
                    .font(.headline)
                    .frame(width: 22, height: 22)
                    .padding(10)
            }
            .buttonStyle(.bordered)
            .tint(recorder.playbackMode == .selection ? .orange : theme.accent)
            .disabled(!recorder.hasRecording || recorder.isRecording)
                .accessibilityLabel(recorder.isPlaying ? "暂停" : "播放")

                Button { recorder.replayFromBeginning() } label: {
                Image(systemName: "backward.end.fill")
                    .font(.headline)
                    .frame(width: 22, height: 22)
                    .padding(10)
            }
            .buttonStyle(.bordered)
            .tint(theme.accent)
            .disabled(!recorder.hasRecording || recorder.isRecording)
                .accessibilityLabel("从头重播")
            }
        }
    }

    private var continuousControl: some View {
        Button {
            resetSelections()
            store.toggleContinuousListening()
        } label: {
            HStack {
                Label(
                    store.isPreparingLocalModel
                        ? "取消准备"
                        : (store.isContinuousSessionActive ? "停止识别" : "开始识别"),
                    systemImage: (store.isContinuousSessionActive || store.isPreparingLocalModel)
                        ? "stop.circle.fill"
                        : "waveform.circle.fill"
                )
                Spacer()
                if store.isPreparingLocalModel {
                    ProgressView()
                    Text("模型加载与预热中")
                        .font(.caption.weight(.bold))
                } else if store.isContinuousSessionActive {
                    Text("\(formatted(continuousRecorder.elapsedSeconds)) · 已分析 \(store.localRawWindowCount) 次")
                        .font(.caption.monospacedDigit().weight(.bold))
                } else {
                    Text("手动停止")
                        .font(.caption.weight(.bold))
                }
            }
            .font(.subheadline.weight(.bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
        .buttonStyle(.bordered)
        .tint((store.isContinuousSessionActive || store.isPreparingLocalModel) ? .red : theme.accent)
        .disabled(store.isAnalyzing && !store.isContinuousSessionActive && !store.isPreparingLocalModel)
    }

    private var discoveryDrawer: some View {
        VStack(spacing: 0) {
            if !selectionInteractionAvailable {
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                        drawerIsRaised.toggle()
                    }
                } label: {
                    Capsule()
                        .fill(Color.secondary.opacity(0.28))
                        .frame(width: 42, height: 5)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 10)
                        .padding(.bottom, 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(drawerIsRaised ? "收回实时发现" : "展开实时发现")
                .simultaneousGesture(
                    DragGesture(minimumDistance: 8)
                        .onEnded { value in
                            guard abs(value.translation.height) > 20 else { return }
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                                drawerIsRaised = value.translation.height < 0
                            }
                        }
                )
            }

            VStack(spacing: 16) {
                if !selectionInteractionAvailable {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(discoveryTitle)
                                .font(.title2.weight(.heavy))
                            Text(discoverySubtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if store.isAnalyzing {
                            ProgressView()
                        } else {
                            Text(displayedDiscoveryCount == 0 ? "等待声音" : "TOP \(displayedDiscoveryCount)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(displayedDiscoveryCount == 0 ? Color.secondary : Color.green)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.secondary.opacity(0.09), in: Capsule())
                        }
                    }
                }

                if activeSelectionIndex != nil {
                    selectionDiscoveryContent
                } else if !visibleBirdSummaries.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(visibleBirdSummaries) { summary in
                            listeningBirdRow(summary)
                        }
                    }
                } else if hasLocalWindowEvidence {
                    confidenceFilteredEmptyState
                } else if !filteredLegacyResults.isEmpty {
                    VStack(spacing: 10) {
                        ForEach(filteredLegacyResults) { result in
                            discoveryRow(result)
                        }
                    }
                } else {
                    discoveryEmptyState
                }

            }
            .padding(.horizontal, 16)
            .padding(.bottom, 22)
        }
        .background {
            if selectionInteractionAvailable {
                theme.pageBackground
            } else {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.regularMaterial)
            }
        }
        .padding(.horizontal, selectionInteractionAvailable ? 0 : 8)
        .offset(y: selectionInteractionAvailable ? 0 : (drawerIsRaised ? -118 : -18))
        .padding(.bottom, selectionInteractionAvailable ? 0 : (drawerIsRaised ? -118 : -18))
        .shadow(
            color: .black.opacity(selectionInteractionAvailable ? 0 : 0.12),
            radius: 18,
            y: -5
        )
    }

    private var discoverySubtitle: String {
        if let index = activeSelectionIndex, selections.indices.contains(index) {
            if isAnalyzingSelection, analyzingSelectionID == activeSelectionID {
                return "正在识别选区 \(index + 1)…"
            }
            return "\(selectionLabel(selections[index])) · 结果与整段录音相互独立"
        }
        if store.isPreparingLocalModel { return "首次使用，正在准备识别模型…" }
        if store.isContinuousSessionActive, !visibleBirdSummaries.isEmpty {
            return "鸟种会随声音出现，并在没有新支持后淡出"
        }
        if hasLocalWindowEvidence, visibleBirdSummaries.isEmpty {
            return "当前没有达到 \(Int(confidenceThreshold * 100))% 置信度的鸟种"
        }
        if !visibleBirdSummaries.isEmpty {
            return "按鸟种汇总 · 点击查看支持它的5秒片段"
        }
        return filteredLegacyResults.isEmpty ? "候选鸟种会在识别后出现在这里" : "整段候选 · 点击鸟种进入图鉴核验"
    }

    private var hasLocalWindowEvidence: Bool {
        store.isContinuousSessionActive || !store.localWindows.isEmpty
    }

    private var filteredLegacyResults: [BirdResult] {
        store.results.filter { result in
            if let percent = result.confidencePercent {
                return percent / 100 >= confidenceThreshold
            }
            let numeric = Double(result.prob.replacingOccurrences(of: "%", with: "")) ?? 0
            return numeric / 100 >= confidenceThreshold
        }
    }

    private var displayedDiscoveryCount: Int {
        if activeSelectionIndex != nil { return visibleSelectionAnalysisEvents.count }
        if hasLocalWindowEvidence { return visibleBirdSummaries.count }
        return filteredLegacyResults.count
    }

    private var discoveryTitle: String {
        if let index = activeSelectionIndex {
            return "选区 \(index + 1)识别结果"
        }
        return store.isContinuousSessionActive ? "正在听到" : "本次识别"
    }

    private var visibleSelectionAnalysisEvents: [LocalRecognitionEvent] {
        selectionAnalysisEvents
            .filter { $0.peakProbability >= confidenceThreshold }
            .sorted { $0.peakProbability > $1.peakProbability }
    }

    private var activeSelectionID: UUID? {
        guard let index = activeSelectionIndex, selectionIDs.indices.contains(index) else { return nil }
        return selectionIDs[index]
    }

    @ViewBuilder
    private var selectionDiscoveryContent: some View {
        if isAnalyzingSelection,
           let index = activeSelectionIndex,
           analyzingSelectionID == activeSelectionID {
            HStack(spacing: 12) {
                ProgressView()
                Text("正在识别当前选区")
                    .font(.subheadline.weight(.semibold))
                Spacer()
            }
            .padding(14)
        } else if visibleSelectionAnalysisEvents.isEmpty {
            HStack(spacing: 14) {
                Image(systemName: "waveform.badge.exclamationmark")
                    .font(.title2)
                    .foregroundStyle(theme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("当前选区没有符合条件的结果")
                        .font(.subheadline.weight(.bold))
                    Text("可以调低置信度，或从选区菜单重新识别。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(14)
            .background(theme.accent.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))
        } else {
            VStack(spacing: 8) {
                ForEach(Array(visibleSelectionAnalysisEvents.prefix(8))) { event in
                    selectionDiscoveryRow(event)
                }
            }
        }
    }

    private func selectionDiscoveryRow(_ event: LocalRecognitionEvent) -> some View {
        let bird = store.birds.first { $0.code == event.code }
        return Button {
            if let bird {
                selectedBirdDetail = BirdDetailItem(summary: bird, province: store.selectedProvince)
            }
        } label: {
            HStack(spacing: 12) {
                CachedBirdImage(
                    remoteURL: bird?.imageURL,
                    birdCode: event.code,
                    loadsRemoteUpgrade: true,
                    remoteMaxPixelSize: 300
                )
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 4) {
                    Text(bird?.name ?? bird?.commonName ?? event.code)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("当前选区候选")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(String(format: "%.1f%%", event.peakProbability * 100))
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(theme.accent)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(10)
            .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }

    private var filteredBirdSummaries: [ListeningBirdSummary] {
        var grouped: [String: (peak: Double, latest: Double, windows: [LocalInferenceWindow])] = [:]
        for window in store.localWindows {
            for prediction in window.predictions where prediction.probability >= confidenceThreshold {
                var value = grouped[prediction.code] ?? (0, 0, [])
                value.peak = max(value.peak, prediction.probability)
                value.latest = max(value.latest, window.endTime)
                if !value.windows.contains(where: { $0.id == window.id }) {
                    value.windows.append(window)
                }
                grouped[prediction.code] = value
            }
        }
        return grouped.map { code, value in
            ListeningBirdSummary(
                code: code,
                peakProbability: value.peak,
                supportCount: value.windows.count,
                latestEndTime: value.latest,
                windows: value.windows.sorted { $0.startTime < $1.startTime }
            )
        }
        .sorted {
            if store.isContinuousSessionActive, $0.latestEndTime != $1.latestEndTime {
                return $0.latestEndTime > $1.latestEndTime
            }
            return $0.peakProbability > $1.peakProbability
        }
    }

    private var visibleBirdSummaries: [ListeningBirdSummary] {
        if store.isContinuousSessionActive {
            let cutoff = max(0, continuousRecorder.elapsedSeconds - 7)
            return Array(filteredBirdSummaries.filter { $0.latestEndTime >= cutoff }.prefix(3))
        }
        return filteredBirdSummaries
    }

    private func listeningBirdRow(_ summary: ListeningBirdSummary) -> some View {
        let bird = store.birds.first { $0.code == summary.code }
        let age = max(0, continuousRecorder.elapsedSeconds - summary.latestEndTime)
        let opacity = store.isContinuousSessionActive ? max(0.3, 1 - age / 7) : 1
        return VStack(spacing: 8) {
            Button {
                if let bird {
                    selectedBirdDetail = BirdDetailItem(summary: bird, province: store.selectedProvince)
                } else if let result = store.results.first(where: { $0.code == summary.code }) {
                    selectedBirdDetail = BirdDetailItem(result: result, province: store.selectedProvince)
                }
            } label: {
                HStack(spacing: 12) {
                CachedBirdImage(
                    remoteURL: bird?.imageURL,
                    birdCode: summary.code,
                    loadsRemoteUpgrade: true,
                    remoteMaxPixelSize: 360
                )
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(bird?.name ?? bird?.commonName ?? summary.code)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text(store.isContinuousSessionActive
                         ? (age < 1.8 ? "刚刚识别到" : (age < 4 ? "\(String(format: "%.1f", age))秒前" : "正在淡出"))
                         : "\(summary.supportCount) 个窗口支持")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(String(format: "%.1f%%", summary.peakProbability * 100))
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(theme.accent)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !store.isContinuousSessionActive {
                let reviewSegments = mergedReviewSegments(summary.windows)
                if !reviewSegments.isEmpty {
                    Button {
                        toggleContinuousReview(summary)
                    } label: {
                        Label(
                            continuousReviewBirdCode == summary.code
                                ? "停止连续核验"
                                : "连续核验 \(reviewSegments.count) 段",
                            systemImage: continuousReviewBirdCode == summary.code
                                ? "stop.fill"
                                : "play.rectangle.on.rectangle.fill"
                        )
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                    }
                    .buttonStyle(.bordered)
                    .tint(continuousReviewBirdCode == summary.code ? .orange : theme.accent)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(Array(summary.windows.prefix(8))) { window in
                            Button {
                                playWindow(window)
                            } label: {
                                Label(
                                    String(format: "%.1f–%.1fs", window.startTime, window.endTime),
                                    systemImage: "play.fill"
                                )
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(theme.accent.opacity(0.1), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(theme.accent)
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .opacity(opacity)
    }

    private func playWindow(_ window: LocalInferenceWindow) {
        stopContinuousReview()
        let selection = SpectrogramSelection(
            startTime: window.startTime,
            endTime: min(window.startTime + 5, recorder.recordingDuration),
            lowFrequency: 0,
            highFrequency: 16_000
        )
        recorder.setSpectrogramSelection(selection)
        recorder.setPlaybackMode(.selection)
        recorder.replayFromBeginning()
        revealTimeInSpectrogram(selection.startTime, centered: false)
    }

    private func mergedReviewSegments(_ windows: [LocalInferenceWindow]) -> [SpectrogramSelection] {
        let sorted = windows.sorted { $0.startTime < $1.startTime }
        guard let first = sorted.first else { return [] }
        var ranges: [(start: Double, end: Double)] = [
            (first.startTime, min(first.endTime, recorder.recordingDuration))
        ]
        for window in sorted.dropFirst() {
            let nextEnd = min(window.endTime, recorder.recordingDuration)
            guard var current = ranges.popLast() else { continue }
            if window.startTime <= current.end + 0.25 {
                current.end = max(current.end, nextEnd)
                ranges.append(current)
            } else {
                ranges.append(current)
                ranges.append((window.startTime, nextEnd))
            }
        }
        return ranges.compactMap { range in
            guard range.end > range.start else { return nil }
            return SpectrogramSelection(
                startTime: range.start,
                endTime: range.end,
                lowFrequency: 0,
                highFrequency: 16_000
            )
        }
    }

    private func toggleContinuousReview(_ summary: ListeningBirdSummary) {
        if continuousReviewBirdCode == summary.code {
            stopContinuousReview()
            return
        }
        stopContinuousReview()
        let segments = mergedReviewSegments(summary.windows)
        guard !segments.isEmpty else { return }
        continuousReviewBirdCode = summary.code
        continuousReviewTask = Task { @MainActor in
            for segment in segments {
                guard !Task.isCancelled else { return }
                recorder.setContinuousReviewSelection(segment)
                recorder.setPlaybackMode(.selection)
                revealTimeInSpectrogram(segment.startTime, centered: false)
                recorder.replayFromBeginning()
                let waitNanoseconds = UInt64(max(0.1, segment.duration + 0.12) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: waitNanoseconds)
            }
            guard !Task.isCancelled else { return }
            recorder.setPlaybackMode(.original)
            continuousReviewBirdCode = nil
            continuousReviewTask = nil
        }
    }

    private func stopContinuousReview() {
        continuousReviewTask?.cancel()
        continuousReviewTask = nil
        continuousReviewBirdCode = nil
        if recorder.isPlaying {
            recorder.togglePlayback()
        }
    }

    private var localEventTimeline: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("事件时间线", systemImage: "waveform.badge.magnifyingglass")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("原始音频未上传")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.green)
            }
            ForEach(Array(store.localEvents.prefix(12))) { event in
                HStack(spacing: 10) {
                    Text(String(format: "%05.1f–%05.1fs", event.startTime, event.endTime))
                        .font(.system(.caption, design: .monospaced).weight(.bold))
                        .foregroundStyle(.secondary)
                    Text(localEventName(event.code))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Spacer()
                    Text(String(format: "%.1f%%", event.peakProbability * 100))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.green)
                    Text("\(event.rawWindowIDs.count)窗")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            if store.localEvents.count > 12 {
                Text("还有 \(store.localEvents.count - 12) 个事件；当前抽屉仅展示前 12 个。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(13)
        .background(.green.opacity(0.055), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func localEventName(_ code: String) -> String {
        store.birds.first(where: { $0.code == code })?.name ?? code
    }

    private var discoveryEmptyState: some View {
        HStack(spacing: 14) {
            Image(systemName: "bird.fill")
                .font(.title2)
                .foregroundStyle(.green)
                .frame(width: 46, height: 46)
                .background(.green.opacity(0.1), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text("还没有发现")
                    .font(.subheadline.weight(.bold))
                Text("现场录制 5 秒，或从文件中导入一段音频。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .background(Color.green.opacity(0.055), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var confidenceFilteredEmptyState: some View {
        HStack(spacing: 14) {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.title2)
                .foregroundStyle(theme.accent)
                .frame(width: 46, height: 46)
                .background(theme.accent.opacity(0.1), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text("暂无符合条件的鸟种")
                    .font(.subheadline.weight(.bold))
                Text("当前结果均低于 \(Int(confidenceThreshold * 100))% 置信度；调低阈值后会重新显示。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .background(theme.accent.opacity(0.055), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func discoveryRow(_ result: BirdResult) -> some View {
        NavigationLink {
            BirdDetailView(bird: BirdDetailItem(result: result, province: store.selectedProvince))
        } label: {
            HStack(spacing: 12) {
                CachedBirdImage(
                    remoteURL: result.imageURL,
                    birdCode: result.code,
                    loadsRemoteUpgrade: true,
                    remoteMaxPixelSize: 480
                )
                .frame(width: 58, height: 58)
                .background(.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Text("TOP (result.rank)")
                            .font(.caption2.weight(.black))
                            .foregroundStyle(.green)
                        Text("整段候选")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Text(result.name)
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(.primary)
                    Text("待人工核验")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    Text(result.prob)
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(.green)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(12)
            .background(.background.opacity(0.74), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var reviewPlaybackControls: some View {
        HStack(spacing: 12) {
            Button {
                recorder.togglePlayback()
            } label: {
                Image(systemName: recorder.isPlaying ? "pause.fill" : "play.fill")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(
                        recorder.playbackMode == .selection ? Color.orange : theme.accent,
                        in: Circle()
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(recorder.isPlaying ? "暂停" : "播放")

            Spacer()

            Menu {
                Button {
                    isImportingAudio = true
                } label: {
                    Label("导入其他音频", systemImage: "square.and.arrow.down")
                }
                Button {
                    recorder.setPlaybackMode(.original)
                    recorder.replayFromBeginning()
                } label: {
                    Label("从头播放全部", systemImage: "backward.end.fill")
                }
                Menu("导出完整录音") {
                    ForEach(ListeningAudioExportFormat.allCases) { format in
                        Button(format.title) {
                            prepareAudioExport(selection: nil, format: format)
                        }
                    }
                }
                Divider()
                Button {
                    resetSelections()
                    store.toggleContinuousListening()
                } label: {
                    Label("开始新的识别", systemImage: "waveform.circle.fill")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.headline.weight(.bold))
                    .frame(width: 38, height: 38)
            }
            .buttonStyle(.bordered)
            .tint(theme.accent)
        }
    }

    private var reviewScopeTabs: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        activateAllRecording()
                    } label: {
                        Label("全部", systemImage: "arrow.left.and.right")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 9)
                            .foregroundStyle(activeSelectionIndex == nil ? .white : theme.accent)
                            .background(
                                activeSelectionIndex == nil
                                    ? theme.accent
                                    : theme.accent.opacity(0.09),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)

                    ForEach(Array(selections.enumerated()), id: \.offset) { index, selection in
                        Button {
                            activateSelection(at: index)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: isTimeSelection(selection) ? "arrow.left.and.right" : "waveform")
                                Text("选区 " + String(index + 1))
                            }
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 9)
                            .foregroundStyle(activeSelectionIndex == index ? .white : selectionColor(selection))
                            .background(
                                activeSelectionIndex == index
                                    ? selectionColor(selection)
                                    : selectionColor(selection).opacity(0.09),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            selectionContextMenu(index: index, selection: selection)
                        }
                    }
                }
            }

            if let index = activeSelectionIndex, selections.indices.contains(index) {
                Menu {
                    selectionContextMenu(index: index, selection: selections[index])
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.headline.weight(.bold))
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.bordered)
                .tint(selectionColor(selections[index]))
                .accessibilityLabel("当前选区操作")
            }
        }
    }

    @ViewBuilder
    private func selectionContextMenu(index: Int, selection: SpectrogramSelection) -> some View {
        Button {
            activateSelection(at: index)
            analyzeSelection(at: index)
        } label: {
            Label("重新识别", systemImage: "waveform.badge.magnifyingglass")
        }
        if !isTimeSelection(selection) {
            Button {
                activateSelection(at: index)
                recorder.setPlaybackMode(.selection)
                recorder.togglePlayback()
            } label: {
                Label("试听所选频段", systemImage: "slider.horizontal.below.square.filled.and.square")
            }
        }
        Menu("导出音频") {
            ForEach(ListeningAudioExportFormat.allCases) { format in
                Button(format.title) {
                    prepareAudioExport(selection: selection, format: format)
                }
            }
        }
        Menu("导出声谱 PNG") {
            ForEach(ListeningSpectrogramPNGStyle.allCases) { style in
                Button(style.title) {
                    activateSelection(at: index)
                    prepareSpectrogramExport(style: style, selection: selection)
                }
            }
        }
        Divider()
        Button(role: .destructive) {
            removeSelection(at: index)
        } label: {
            Label("删除选区", systemImage: "trash")
        }
    }

    private var selectionControls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Text("已选 \(selections.count) 个区域")
                    .font(.caption.weight(.heavy))
                    .fixedSize()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(selections.enumerated()), id: \.offset) { index, selection in
                            Button {
                                activateSelection(at: index)
                            } label: {
                                Text("\(index + 1) \(isTimeSelection(selection) ? "时间" : "频谱")")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(activeSelectionIndex == index ? .white : selectionColor(selection))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                activeSelectionIndex == index
                                    ? selectionColor(selection)
                                    : selectionColor(selection).opacity(0.1),
                                in: Capsule()
                            )
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectionTrayExpanded.toggle()
                    }
                } label: {
                    Image(systemName: selectionTrayExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.bordered)
                .tint(theme.accent)
                .accessibilityLabel(selectionTrayExpanded ? "收起选区详情" : "展开选区详情")
            }

            if selectionTrayExpanded {
                VStack(spacing: 9) {
                    ForEach(Array(selections.enumerated()), id: \.offset) { index, selection in
                        VStack(spacing: 8) {
                            HStack(spacing: 9) {
                                Text("\(index + 1)")
                                    .font(.caption.weight(.black))
                                    .foregroundStyle(.white)
                                    .frame(width: 26, height: 26)
                                    .background(selectionColor(selection), in: RoundedRectangle(cornerRadius: 8))
                                Button {
                                    activateSelection(at: index)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(isTimeSelection(selection) ? "时间选区" : "频谱选区")
                                            .font(.caption.weight(.heavy))
                                        Text(selectionLabel(selection))
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)

                                Button(role: .destructive) {
                                    removeSelection(at: index)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("删除选区 \(index + 1)")
                            }

                            HStack(spacing: 8) {
                                Button {
                                    playSelection(at: index)
                                } label: {
                                    Label("试听", systemImage: "play.fill")
                                }
                                Button {
                                    analyzeSelection(at: index)
                                } label: {
                                    Label("识别", systemImage: "waveform.badge.magnifyingglass")
                                }
                                .disabled(isAnalyzingSelection || isPreparingExport)

                                Menu {
                                    ForEach(ListeningAudioExportFormat.allCases) { format in
                                        Button("音频 \(format.title)") {
                                            prepareAudioExport(selection: selection, format: format)
                                        }
                                    }
                                    Menu("声谱 PNG") {
                                        ForEach(ListeningSpectrogramPNGStyle.allCases) { style in
                                            Button(style.title) {
                                                activateSelection(at: index)
                                                prepareSpectrogramExport(style: style, selection: selection)
                                            }
                                        }
                                    }
                                } label: {
                                    Label("导出", systemImage: "square.and.arrow.up")
                                }
                                .disabled(isAnalyzingSelection || isPreparingExport)
                            }
                            .font(.caption.weight(.bold))
                            .buttonStyle(.bordered)
                            .tint(selectionColor(selection))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(10)
                        .background(
                            activeSelectionIndex == index
                                ? selectionColor(selection).opacity(0.13)
                                : Color.secondary.opacity(0.055),
                            in: RoundedRectangle(cornerRadius: 14)
                        )
                    }
                }

                Picker(
                    "回听范围",
                    selection: Binding(
                        get: { recorder.playbackMode },
                        set: recorder.setPlaybackMode
                    )
                ) {
                    Text("完整原声").tag(RecognitionPlaybackMode.original)
                    Text("当前选区").tag(RecognitionPlaybackMode.selection)
                }
                .pickerStyle(.segmented)

                HStack(spacing: 10) {
                    Menu {
                        ForEach(ListeningAudioExportFormat.allCases) { format in
                            Button(format.title) {
                                prepareAudioExport(selection: nil, format: format)
                            }
                        }
                    } label: {
                        Label(
                            isPreparingExport ? "正在生成" : "导出完整录音",
                            systemImage: "square.and.arrow.up"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(isAnalyzingSelection || isPreparingExport)
                }

                if isAnalyzingSelection || isPreparingExport {
                    ProgressView()
                        .tint(theme.accent)
                }

                if !selectionAnalysisEvents.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("当前选区的独立识别")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.secondary)
                        ForEach(Array(selectionAnalysisEvents.prefix(5))) { event in
                            let bird = store.birds.first { $0.code == event.code }
                            HStack(spacing: 9) {
                                CachedBirdImage(
                                    remoteURL: bird?.imageURL,
                                    birdCode: event.code,
                                    loadsRemoteUpgrade: true,
                                    remoteMaxPixelSize: 180
                                )
                                .frame(width: 34, height: 34)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                Text(bird?.name ?? bird?.commonName ?? event.code)
                                    .font(.caption.weight(.bold))
                                Spacer()
                                Text(String(format: "%.1f%%", event.peakProbability * 100))
                                    .font(.caption.weight(.heavy))
                                    .foregroundStyle(theme.accent)
                            }
                        }
                    }
                    .padding(10)
                    .background(theme.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
                }
        }
    }
    }

    private func analyzeSelection(at index: Int) {
        guard selections.indices.contains(index), selectionIDs.indices.contains(index) else { return }
        activateSelection(at: index)
        analyzeSelection(selections[index], id: selectionIDs[index])
    }

    private func analyzeSelection(_ selection: SpectrogramSelection, id: UUID) {
        isAnalyzingSelection = true
        analyzingSelectionID = id
        selectionAnalysisEvents = []
        Task { @MainActor in
            do {
                let url = try await recorder.exportAudio(selection: selection, format: .wav)
                let result = try await LocalBirdInferenceEngine.shared.analyzeFile(
                    at: url,
                    progress: { _ in }
                )
                let events = result.events
                    .sorted { $0.peakProbability > $1.peakProbability }
                if selectionIDs.contains(id) {
                    selectionAnalysisResults[id] = events
                }
                if activeSelectionID == id {
                    selectionAnalysisEvents = events
                }
                if analyzingSelectionID == id {
                    isAnalyzingSelection = false
                    analyzingSelectionID = nil
                }
            } catch {
                if analyzingSelectionID == id {
                    isAnalyzingSelection = false
                    analyzingSelectionID = nil
                }
                store.errorMessage = "选区重新识别失败：\(error.localizedDescription)"
            }
        }
    }

    private func playSelection(at index: Int) {
        guard selections.indices.contains(index) else { return }
        activateSelection(at: index)
        recorder.setPlaybackMode(.selection)
        recorder.togglePlayback()
    }

    private func prepareAudioExport(
        selection: SpectrogramSelection?,
        format: ListeningAudioExportFormat
    ) {
        isPreparingExport = true
        Task { @MainActor in
            do {
                let url = try await recorder.exportAudio(selection: selection, format: format)
                isPreparingExport = false
                shareItem = ListeningShareItem(url: url)
            } catch {
                isPreparingExport = false
                store.errorMessage = "音频导出失败：\(error.localizedDescription)"
            }
        }
    }

    @MainActor
    private func prepareSpectrogramExport(
        style: ListeningSpectrogramPNGStyle,
        selection: SpectrogramSelection? = nil
    ) {
        guard let selection = selection ?? recorder.spectrogramSelection else { return }
        isPreparingExport = true
        let content = ListeningSpectrogramExportView(
            frames: displayedSpectrogramFrames,
            selection: selection,
            theme: theme,
            style: style
        )
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(width: 1_200, height: 720)
        guard let data = renderer.uiImage?.pngData() else {
            isPreparingExport = false
            store.errorMessage = "无法生成选区声谱 PNG"
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            String(
                format: "听鸟声谱_%.1f-%.1fs_%@.png",
                selection.startTime,
                selection.endTime,
                style.rawValue
            )
        )
        do {
            try data.write(to: url, options: .atomic)
            isPreparingExport = false
            shareItem = ListeningShareItem(url: url)
        } catch {
            isPreparingExport = false
            store.errorMessage = "声谱 PNG 导出失败：\(error.localizedDescription)"
        }
    }

    private var recognitionStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                phasePill("采集", .recording)
                phasePill(store.usesLocalInference ? "分窗" : "上传", .uploading)
                phasePill("识别", .inferencing)
                phasePill("结果", .completed)
            }
            Text(store.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
            if store.isAnalyzing && store.usesLocalInference && store.uploadProgress > 0 {
                ProgressView(value: store.uploadProgress)
                    .tint(.green)
            }
        }
    }

    private var automaticBoxStatus: some View {
        HStack(spacing: 12) {
            Image(systemName: "viewfinder.rectangular")
                .font(.title2.weight(.bold))
                .foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 3) {
                Text("自动鸟声框 · 尚未接入")
                    .font(.subheadline.weight(.bold))
                Text("当前模型返回整段 Top 候选；请用手动时间或频谱选区定位声音证据。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(13)
        .background(.blue.opacity(0.07), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var panelTitle: String {
        if store.isContinuousSessionActive { return "持续识别与实时发现" }
        if recorder.isRecording { return "实时声谱" }
        if recorder.isPlaying { return "正在回听" }
        return recorder.hasRecording ? "声音工作区" : "等待声音"
    }

    private var displayedSpectrogramFrames: [SpectrogramFrame] {
        if store.isContinuousSessionActive || continuousRecorder.recordingURL != nil {
            return continuousRecorder.spectrogramFrames
        }
        return recorder.spectrogramFrames
    }

    private var visualProgress: Double {
        if store.isContinuousSessionActive { return 1 }
        if recorder.isRecording { return min(1, recorder.elapsedSeconds / 5) }
        return recorder.hasRecording
            ? min(1, recorder.playbackTime / max(recorder.recordingDuration, 0.01))
            : 0
    }

    private var displayedSpectrogramDuration: Double {
        store.isContinuousSessionActive ? 5 : max(5, recorder.recordingDuration)
    }

    private var spectrogramViewportDuration: Double {
        min(displayedSpectrogramDuration, 15)
    }

    private var spectrogramViewportMaximumStart: Double {
        max(0, displayedSpectrogramDuration - spectrogramViewportDuration)
    }

    private var viewportTimeLabel: String {
        let end = min(
            displayedSpectrogramDuration,
            spectrogramViewportStart + spectrogramViewportDuration
        )
        return "\(formatted(spectrogramViewportStart))–\(formatted(end))"
    }

    private func clampSpectrogramViewport() {
        spectrogramViewportStart = min(
            spectrogramViewportMaximumStart,
            max(0, spectrogramViewportStart)
        )
    }

    private func revealTimeInSpectrogram(_ time: Double, centered: Bool) {
        guard spectrogramViewportMaximumStart > 0 else {
            spectrogramViewportStart = 0
            return
        }
        let clampedTime = min(displayedSpectrogramDuration, max(0, time))
        if centered {
            spectrogramViewportStart = min(
                spectrogramViewportMaximumStart,
                max(0, clampedTime - spectrogramViewportDuration / 2)
            )
        } else if clampedTime < spectrogramViewportStart ||
                    clampedTime > spectrogramViewportStart + spectrogramViewportDuration {
            spectrogramViewportStart = min(
                spectrogramViewportMaximumStart,
                max(0, clampedTime - spectrogramViewportDuration * 0.15)
            )
        }
    }

    private func followPlaybackInSpectrogram(_ time: Double) {
        guard recorder.isPlaying, spectrogramViewportMaximumStart > 0 else { return }
        let trailingThreshold = spectrogramViewportStart + spectrogramViewportDuration * 0.88
        let leadingThreshold = spectrogramViewportStart + spectrogramViewportDuration * 0.08
        if time > trailingThreshold || time < leadingThreshold {
            spectrogramViewportStart = min(
                spectrogramViewportMaximumStart,
                max(0, time - spectrogramViewportDuration * 0.18)
            )
        }
    }

    private func addSelection(_ candidate: SpectrogramSelection) {
        let selection: SpectrogramSelection
        if selectionMode == .time {
            selection = SpectrogramSelection(
                startTime: candidate.startTime,
                endTime: candidate.endTime,
                lowFrequency: 0,
                highFrequency: 16_000
            )
        } else {
            selection = candidate
        }
        let selectionID = UUID()
        selections.append(selection)
        selectionIDs.append(selectionID)
        activeSelectionIndex = selections.count - 1
        recorder.setSpectrogramSelection(selection)
        selectionAnalysisEvents = []
        analyzeSelection(at: selections.count - 1)
    }

    private func activateSelection(at index: Int) {
        guard selections.indices.contains(index), selectionIDs.indices.contains(index) else { return }
        activeSelectionIndex = index
        selectionAnalysisEvents = selectionAnalysisResults[selectionIDs[index]] ?? []
        recorder.setSpectrogramSelection(selections[index])
        revealTimeInSpectrogram(selections[index].startTime, centered: true)
    }

    private func activateAllRecording() {
        activeSelectionIndex = nil
        selectionAnalysisEvents = []
        recorder.clearSpectrogramSelection()
    }

    private func removeSelection(at index: Int) {
        guard selections.indices.contains(index), selectionIDs.indices.contains(index) else { return }
        let removedID = selectionIDs[index]
        selectionAnalysisEvents = []
        selections.remove(at: index)
        selectionIDs.remove(at: index)
        selectionAnalysisResults.removeValue(forKey: removedID)
        if selections.isEmpty {
            activeSelectionIndex = nil
            recorder.clearSpectrogramSelection()
        } else {
            let nextIndex = min(index, selections.count - 1)
            activeSelectionIndex = nextIndex
            selectionAnalysisEvents = selectionAnalysisResults[selectionIDs[nextIndex]] ?? []
            recorder.setSpectrogramSelection(selections[nextIndex])
        }
    }

    private func resetSelections() {
        selections = []
        selectionIDs = []
        selectionAnalysisResults = [:]
        activeSelectionIndex = nil
        selectionAnalysisEvents = []
        isAnalyzingSelection = false
        analyzingSelectionID = nil
        recorder.clearSpectrogramSelection()
    }

    private func isTimeSelection(_ selection: SpectrogramSelection) -> Bool {
        selection.lowFrequency < 1 && selection.highFrequency > 15_999
    }

    private func selectionColor(_ selection: SpectrogramSelection) -> Color {
        isTimeSelection(selection) ? .orange : .cyan
    }

    private func selectionLabel(_ selection: SpectrogramSelection) -> String {
        if selection.lowFrequency < 1, selection.highFrequency > 15_999 {
            return String(format: "%.1f–%.1fs", selection.startTime, selection.endTime)
        }
        return String(
            format: "%.1f–%.1fs · %.1f–%.1fk",
            selection.startTime,
            selection.endTime,
            selection.lowFrequency / 1_000,
            selection.highFrequency / 1_000
        )
    }

    private func formatted(_ seconds: Double) -> String {
        let safe = max(0, seconds)
        return String(format: "%02d:%04.1f", Int(safe) / 60, safe.truncatingRemainder(dividingBy: 60))
    }

    @ViewBuilder
    private func phasePill(_ title: String, _ phase: RecognitionPhase) -> some View {
        let active = store.recognitionPhase == phase
        Text(title)
            .font(.caption.weight(.bold))
            .foregroundStyle(active ? .white : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(active ? Color.green : Color.secondary.opacity(0.1), in: Capsule())
    }
}

enum ListeningSelectionMode: String, CaseIterable, Identifiable {
    case time
    case spectrum

    var id: String { rawValue }
    var title: String { self == .time ? "时间选区" : "频谱选区" }
    var icon: String { self == .time ? "selection.pin.in.out" : "viewfinder.rectangular" }
    var instruction: String {
        self == .time
            ? "在声谱上横向拖动，选择要识别或回听的时间。"
            : "在声谱上拖出矩形，同时限定时间与频率。"
    }
}

struct HeroHeader: View {
    @ObservedObject var store: PlatformStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Soundscape Intelligence")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.green)
                Spacer()
                Text("持续录音 · 实时识别")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.white.opacity(0.72), in: Capsule())
            }

            Text("把一次鸟声，变成可解释、可回流的生态记录。")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .lineSpacing(2)

            Text(store.statusText)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            ViewThatFits {
                HStack(spacing: 12) {
                    MetricPill(value: "\(store.activeClassCount)", title: "支持鸟类")
                    MetricPill(value: "\(store.onlineStationCount)", title: "在线站点")
                    MetricPill(value: "\(store.atlasCount)", title: "图鉴条目")
                }

                VStack(spacing: 10) {
                    MetricPill(value: "\(store.activeClassCount)", title: "支持鸟类")
                    MetricPill(value: "\(store.onlineStationCount)", title: "在线站点")
                    MetricPill(value: "\(store.atlasCount)", title: "图鉴条目")
                }
            }
        }
        .padding(22)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    }
}

struct RecorderCard: View {
    @ObservedObject var store: PlatformStore
    @ObservedObject private var recorder: AudioRecorder

    init(store: PlatformStore) {
        self.store = store
        _recorder = ObservedObject(wrappedValue: store.recorder)
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "bolt.horizontal.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text("WeBird 常驻识别")
                        .font(.headline.weight(.bold))
                    Text("江苏模型 · \(store.activeClassCount) 种可识别")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("约 2 秒")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.green.opacity(0.12), in: Capsule())
            }
            .padding(14)
            .background(.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            SpectrogramRecorderPanel(recorder: recorder)

            HStack(spacing: 8) {
                phasePill("录音", phase: .recording)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                phasePill("上传", phase: .uploading)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                phasePill("推理", phase: .inferencing)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                phasePill("结果", phase: .completed)
            }
            .font(.caption.weight(.bold))

            Button {
                store.recordAndAnalyze()
            } label: {
                HStack {
                    if store.isAnalyzing {
                        ProgressView().tint(.white)
                    }
                    Text(recordButtonTitle)
                        .font(.headline.weight(.bold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .disabled(store.isAnalyzing)

            Text("建议靠近声源，避开人声、风声和桌面震动。识别运行时会持续更新结果。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let playbackError = recorder.playbackError {
                Label(playbackError, systemImage: "speaker.slash.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(22)
        .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    }

    private var recordButtonTitle: String {
        switch store.recognitionPhase {
        case .recording:
            return recorder.isRecording ? "录音中 \(recorder.remainingSeconds)s" : "正在准备麦克风"
        case .uploading:
            return "正在上传 \(Int(store.uploadProgress * 100))%"
        case .inferencing:
            return "WeBird 推理中"
        case .completed:
            return "再次录音识别"
        case .failed:
            return "重新录音识别"
        case .idle:
            return "录音并识别"
        }
    }

    @ViewBuilder
    private func phasePill(_ title: String, phase: RecognitionPhase) -> some View {
        let isCurrent = store.recognitionPhase == phase
        let isComplete: Bool = {
            switch (phase, store.recognitionPhase) {
            case (.recording, .uploading), (.recording, .inferencing), (.recording, .completed),
                 (.uploading, .inferencing), (.uploading, .completed),
                 (.inferencing, .completed):
                return true
            default:
                return false
            }
        }()

        HStack(spacing: 4) {
            Image(systemName: isComplete ? "checkmark.circle.fill" : (isCurrent ? "circle.inset.filled" : "circle"))
            Text(title)
        }
        .foregroundStyle(isCurrent || isComplete ? .green : .secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background((isCurrent ? Color.green.opacity(0.12) : Color.clear), in: Capsule())
    }
}

struct SpectrogramRecorderPanel: View {
    @ObservedObject var recorder: AudioRecorder
    @State private var isSelectingRegion = false

    var body: some View {
        VStack(spacing: 13) {
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(recorder.isRecording ? Color.red : Color.green)
                        .frame(width: 8, height: 8)
                        .shadow(
                            color: (recorder.isRecording ? Color.red : Color.green).opacity(0.35),
                            radius: 5
                        )
                    Text(panelTitle)
                        .font(.subheadline.weight(.bold))
                }
                Spacer()
                Text("0–16 kHz · 48 kHz 录音")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            SpectrogramPlot(
                frames: recorder.spectrogramFrames,
                progress: visualProgress,
                showsPlayhead: recorder.hasRecording || recorder.isRecording,
                selection: recorder.spectrogramSelection,
                selections: [],
                activeSelectionIndex: nil,
                canSeek: recorder.hasRecording && !recorder.isRecording && !isSelectingRegion,
                canSelect: recorder.hasRecording && !recorder.isRecording && isSelectingRegion,
                onSeek: recorder.seekPlayback,
                onSelectionCommit: { selection in
                    recorder.setSpectrogramSelection(selection)
                    isSelectingRegion = false
                },
                onSelectionActivate: { _ in }
            )
            .frame(height: 236)

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(timeText)
                        .font(.system(.title3, design: .monospaced).weight(.black))
                        .contentTransition(.numericText())
                    Text(recorder.isRecording ? "实时采集中" : (recorder.hasRecording ? "最近一次录音" : "等待开始"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if recorder.hasRecording && !recorder.isRecording {
                    Button {
                        recorder.replayFromBeginning()
                    } label: {
                        Label(
                            recorder.playbackMode == .selection ? "选区重播" : "从头重播",
                            systemImage: "arrow.counterclockwise"
                        )
                            .font(.caption.weight(.bold))
                    }
                    .buttonStyle(.bordered)

                    Button {
                        recorder.togglePlayback()
                    } label: {
                        Image(systemName: recorder.isPlaying ? "pause.fill" : "play.fill")
                            .font(.headline.weight(.black))
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(recorder.playbackMode == .selection ? .orange : .green)
                    .accessibilityLabel(playbackButtonLabel)
                }
            }

            if recorder.hasRecording && !recorder.isRecording {
                HStack(spacing: 8) {
                    Button {
                        isSelectingRegion.toggle()
                    } label: {
                        Label(
                            recorder.spectrogramSelection == nil ? "框选频段" : "重新框选",
                            systemImage: "viewfinder.rectangular"
                        )
                        .font(.caption.weight(.bold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(isSelectingRegion ? .orange : .blue)

                    if recorder.spectrogramSelection != nil {
                        Button {
                            isSelectingRegion = false
                            recorder.clearSpectrogramSelection()
                        } label: {
                            Label("清除", systemImage: "xmark")
                                .font(.caption.weight(.bold))
                        }
                        .buttonStyle(.bordered)
                    }

                    Spacer()
                }

                if isSelectingRegion {
                    Label("在声谱图上拖出方框：横向选时间，纵向选频率", systemImage: "hand.draw.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let selection = recorder.spectrogramSelection {
                    VStack(spacing: 9) {
                        HStack {
                            Label(selectionDescription(selection), systemImage: "waveform.badge.magnifyingglass")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.orange)
                            Spacer()
                        }

                        Picker(
                            "回听模式",
                            selection: Binding(
                                get: { recorder.playbackMode },
                                set: recorder.setPlaybackMode
                            )
                        ) {
                            Text("原始录音").tag(RecognitionPlaybackMode.original)
                            Text("选中区域").tag(RecognitionPlaybackMode.selection)
                        }
                        .pickerStyle(.segmented)

                        HStack {
                            Button {
                                recorder.toggleSelectionLoop()
                            } label: {
                                Label(
                                    recorder.loopsSelection ? "循环已开启" : "循环选区",
                                    systemImage: recorder.loopsSelection ? "repeat.circle.fill" : "repeat.circle"
                                )
                                .font(.caption.weight(.bold))
                            }
                            .buttonStyle(.bordered)
                            .tint(recorder.loopsSelection ? .orange : .gray)
                            .disabled(recorder.playbackMode != .selection)

                            Spacer()

                            Text("选区模式只回听方框内的时间与频段")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(10)
                    .background(.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 13))
                }
            }

            if !recorder.hasRecording && !recorder.isRecording {
                Text("开始录音后，这里会实时显示鸟声在 0–16 kHz 内的频率能量。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else if recorder.hasRecording && !recorder.isRecording {
                Text("普通模式拖动声谱可定位；点击“框选频段”后拖出方框即可只听选区。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(15)
        .background(
            LinearGradient(
                colors: [Color.blue.opacity(0.07), Color.cyan.opacity(0.04)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.blue.opacity(0.11), lineWidth: 1)
        }
        .onChange(of: recorder.isRecording) { recording in
            if recording { isSelectingRegion = false }
        }
    }

    private var panelTitle: String {
        if recorder.isRecording { return "实时声谱" }
        if recorder.isPlaying {
            return recorder.playbackMode == .selection ? "正在回听选区" : "正在回听原声"
        }
        if recorder.hasRecording { return "录音声谱" }
        return "实时声谱"
    }

    private var playbackButtonLabel: String {
        if recorder.isPlaying { return "暂停回听" }
        return recorder.playbackMode == .selection ? "播放选区" : "播放原始录音"
    }

    private func selectionDescription(_ selection: SpectrogramSelection) -> String {
        String(
            format: "%.1f–%.1f 秒 · %.1f–%.1f kHz",
            selection.startTime,
            selection.endTime,
            selection.lowFrequency / 1_000,
            selection.highFrequency / 1_000
        )
    }

    private var visualProgress: Double {
        if recorder.isRecording {
            return min(1, recorder.elapsedSeconds / 5)
        }
        guard recorder.hasRecording else { return 0 }
        return min(1, recorder.playbackTime / max(recorder.recordingDuration, 0.01))
    }

    private var timeText: String {
        if recorder.isRecording {
            return "\(formatted(recorder.elapsedSeconds)) / 00:05.0"
        }
        if recorder.hasRecording {
            return "\(formatted(recorder.playbackTime)) / \(formatted(recorder.recordingDuration))"
        }
        return "00:00.0 / 00:05.0"
    }

    private func formatted(_ seconds: Double) -> String {
        let safeSeconds = max(0, seconds)
        let minutes = Int(safeSeconds) / 60
        let remainder = safeSeconds - Double(minutes * 60)
        return String(format: "%02d:%04.1f", minutes, remainder)
    }
}

struct SpectrogramPlot: View {
    let frames: [SpectrogramFrame]
    let progress: Double
    let showsPlayhead: Bool
    let selection: SpectrogramSelection?
    let selections: [SpectrogramSelection]
    let activeSelectionIndex: Int?
    let canSeek: Bool
    let canSelect: Bool
    let onSeek: (Double) -> Void
    let onSelectionCommit: (SpectrogramSelection) -> Void
    let onSelectionActivate: (Int) -> Void
    var theme: ListeningTheme = .mistBlue
    var duration: Double = 5
    var visibleStartTime: Double = 0
    var visibleDuration: Double? = nil
    var showsFrequencyLabels = true

    @State private var draftSelection: SpectrogramSelection?

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Canvas { context, size in
                    drawGrid(context: &context, size: size)
                    drawSpectrogram(context: &context, size: size)
                    for (index, storedSelection) in selections.enumerated() {
                        drawSelection(
                            storedSelection,
                            context: &context,
                            size: size,
                            isDraft: false,
                            isActive: activeSelectionIndex == index,
                            number: index + 1
                        )
                    }
                    if let draftSelection {
                        drawSelection(
                            draftSelection,
                            context: &context,
                            size: size,
                            isDraft: true,
                            isActive: true,
                            number: nil
                        )
                    } else if selections.isEmpty, let selection {
                        drawSelection(
                            selection,
                            context: &context,
                            size: size,
                            isDraft: false,
                            isActive: true,
                            number: nil
                        )
                    }
                    if showsPlayhead {
                        let absoluteTime = progress * duration
                        if absoluteTime >= windowStartTime && absoluteTime <= windowEndTime {
                            let x = min(
                                size.width,
                                max(0, size.width * CGFloat((absoluteTime - windowStartTime) / windowDuration))
                            )
                            let line = Path(CGRect(x: x - 0.75, y: 0, width: 1.5, height: size.height))
                            context.fill(line, with: .color(.red.opacity(0.88)))
                        }
                    }
                }
                .background(theme.plotBackground)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard geometry.size.width > 0, geometry.size.height > 0 else { return }
                            if canSelect {
                                draftSelection = makeSelection(
                                    from: value.startLocation,
                                    to: value.location,
                                    size: geometry.size
                                )
                            } else if canSeek {
                                let localFraction = min(1, max(0, value.location.x / geometry.size.width))
                                let absoluteTime = windowStartTime + Double(localFraction) * windowDuration
                                onSeek(absoluteTime / max(duration, 0.01))
                            }
                        }
                        .onEnded { value in
                            guard canSelect else {
                                draftSelection = nil
                                return
                            }
                            let horizontalDistance = abs(value.location.x - value.startLocation.x)
                            if horizontalDistance >= 12, let completed = draftSelection {
                                onSelectionCommit(completed)
                            } else if let index = selectionIndex(at: value.location, size: geometry.size) {
                                onSelectionActivate(index)
                            }
                            draftSelection = nil
                        }
                )
                .accessibilityLabel(canSelect ? "拖动框选声谱区域" : "录音声谱图")
                .accessibilityValue(selectionAccessibilityValue)

                if showsFrequencyLabels {
                    VStack {
                        Text("16k")
                        Spacer()
                        Text("12k")
                        Spacer()
                        Text("8k")
                        Spacer()
                        Text("4k")
                        Spacer()
                        Text("0")
                    }
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.accent.opacity(0.62))
                    .padding(.vertical, 4)
                    .padding(.leading, 5)
                    .allowsHitTesting(false)
                }
            }
        }
        .onChange(of: canSelect) { selecting in
            if !selecting { draftSelection = nil }
        }
    }

    private func drawGrid(context: inout GraphicsContext, size: CGSize) {
        for index in 0...4 {
            let y = size.height * CGFloat(index) / 4
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(path, with: .color(theme.accent.opacity(0.10)), lineWidth: 0.7)
        }
        for index in 0...5 {
            let x = size.width * CGFloat(index) / 5
            var path = Path()
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(path, with: .color(theme.accent.opacity(0.07)), lineWidth: 0.7)
        }
    }

    private func drawSpectrogram(context: inout GraphicsContext, size: CGSize) {
        guard !frames.isEmpty else { return }
        let columnWidth = max(1.2, size.width / 118 + 0.4)

        for frame in frames where frame.time >= windowStartTime && frame.time <= windowEndTime {
            let x = min(
                size.width,
                max(0, size.width * CGFloat((frame.time - windowStartTime) / windowDuration))
            )
            let binHeight = size.height / CGFloat(max(frame.levels.count, 1))
            for (index, level) in frame.levels.enumerated() where level > 0.025 {
                let y = size.height - CGFloat(index + 1) * binHeight
                let intensity = Double(level)
                let color = theme.accent.opacity(0.12 + 0.88 * intensity)
                context.fill(
                    Path(CGRect(
                        x: x,
                        y: y,
                        width: columnWidth,
                        height: binHeight + 0.45
                    )),
                    with: .color(color)
                )
            }
        }
    }

    private func makeSelection(
        from start: CGPoint,
        to end: CGPoint,
        size: CGSize
    ) -> SpectrogramSelection {
        let startX = min(size.width, max(0, start.x))
        let endX = min(size.width, max(0, end.x))
        let startY = min(size.height, max(0, start.y))
        let endY = min(size.height, max(0, end.y))
        let firstTime = windowStartTime + Double(min(startX, endX) / size.width) * windowDuration
        let unconstrainedLastTime = windowStartTime + Double(max(startX, endX) / size.width) * windowDuration
        let lastTime = min(unconstrainedLastTime, firstTime + 5)
        let firstFrequency = (1 - max(startY, endY) / size.height) * 16_000
        let lastFrequency = (1 - min(startY, endY) / size.height) * 16_000
        return SpectrogramSelection(
            startTime: firstTime,
            endTime: lastTime,
            lowFrequency: firstFrequency,
            highFrequency: lastFrequency
        )
    }

    private func drawSelection(
        _ selection: SpectrogramSelection,
        context: inout GraphicsContext,
        size: CGSize,
        isDraft: Bool,
        isActive: Bool,
        number: Int?
    ) {
        let clippedStart = max(windowStartTime, selection.startTime)
        let clippedEnd = min(windowEndTime, selection.endTime)
        guard clippedEnd > clippedStart else { return }
        let x = size.width * CGFloat((clippedStart - windowStartTime) / windowDuration)
        let width = size.width * CGFloat((clippedEnd - clippedStart) / windowDuration)
        let top = size.height * CGFloat(1 - selection.highFrequency / 16_000)
        let bottom = size.height * CGFloat(1 - selection.lowFrequency / 16_000)
        let rect = CGRect(
            x: min(size.width, max(0, x)),
            y: min(size.height, max(0, top)),
            width: min(size.width - x, max(0, width)),
            height: min(size.height - top, max(0, bottom - top))
        )
        guard rect.width > 0, rect.height > 0 else { return }

        let isTimeSelection = selection.lowFrequency < 1 && selection.highFrequency > 15_999
        let selectionColor = isTimeSelection ? Color.orange : Color.cyan
        context.fill(Path(rect), with: .color(selectionColor.opacity(isDraft ? 0.22 : 0.1)))
        context.stroke(
            Path(rect),
            with: .color(selectionColor.opacity(isActive ? 0.96 : 0.7)),
            style: StrokeStyle(
                lineWidth: isDraft ? 2.4 : (isActive ? 2 : 1.4),
                dash: isDraft ? [6, 4] : []
            )
        )

        let handleSize: CGFloat = 7
        for point in [
            CGPoint(x: rect.minX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.minX, y: rect.maxY),
            CGPoint(x: rect.maxX, y: rect.maxY)
        ] {
            context.fill(
                Path(ellipseIn: CGRect(
                    x: point.x - handleSize / 2,
                    y: point.y - handleSize / 2,
                    width: handleSize,
                    height: handleSize
                )),
                with: .color(selectionColor)
            )
        }

        if let number {
            context.fill(
                Path(ellipseIn: CGRect(x: rect.minX + 2, y: rect.minY + 2, width: 18, height: 18)),
                with: .color(selectionColor)
            )
            context.draw(
                Text("\(number)")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundColor(.white),
                at: CGPoint(x: rect.minX + 11, y: rect.minY + 11)
            )
        }
    }

    private func selectionIndex(at location: CGPoint, size: CGSize) -> Int? {
        for (index, storedSelection) in selections.enumerated().reversed() {
            let clippedStart = max(windowStartTime, storedSelection.startTime)
            let clippedEnd = min(windowEndTime, storedSelection.endTime)
            guard clippedEnd > clippedStart else { continue }
            let x = size.width * CGFloat((clippedStart - windowStartTime) / windowDuration)
            let width = size.width * CGFloat((clippedEnd - clippedStart) / windowDuration)
            let top = size.height * CGFloat(1 - storedSelection.highFrequency / 16_000)
            let bottom = size.height * CGFloat(1 - storedSelection.lowFrequency / 16_000)
            let rect = CGRect(x: x, y: top, width: width, height: bottom - top).insetBy(dx: -6, dy: -6)
            if rect.contains(location) { return index }
        }
        return nil
    }

    private var selectionAccessibilityValue: String {
        guard let selection else { return "尚未选择频段" }
        return String(
            format: "已选择 %.1f 到 %.1f 秒，%.1f 到 %.1f 千赫",
            selection.startTime,
            selection.endTime,
            selection.lowFrequency / 1_000,
            selection.highFrequency / 1_000
        )
    }

    private var windowDuration: Double {
        min(max(visibleDuration ?? duration, 0.01), max(duration, 0.01))
    }

    private var windowStartTime: Double {
        min(max(0, duration - windowDuration), max(0, visibleStartTime))
    }

    private var windowEndTime: Double {
        min(duration, windowStartTime + windowDuration)
    }
}

struct ListeningSpectrogramExportView: View {
    let frames: [SpectrogramFrame]
    let selection: SpectrogramSelection
    let theme: ListeningTheme
    let style: ListeningSpectrogramPNGStyle

    var body: some View {
        VStack(spacing: style == .clean ? 0 : 12) {
            if style != .clean {
                HStack {
                    Text("听鸟选区声谱")
                        .font(.title2.weight(.heavy))
                    Spacer()
                    Text(
                        String(
                            format: "%.1f–%.1fs  %.1f–%.1fkHz",
                            selection.startTime,
                            selection.endTime,
                            selection.lowFrequency / 1_000,
                            selection.highFrequency / 1_000
                        )
                    )
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                }
                .foregroundStyle(theme.accent)
            }

            SpectrogramPlot(
                frames: frames,
                progress: 0,
                showsPlayhead: false,
                selection: style == .boxed ? selection : nil,
                selections: [],
                activeSelectionIndex: nil,
                canSeek: false,
                canSelect: false,
                onSeek: { _ in },
                onSelectionCommit: { _ in },
                onSelectionActivate: { _ in },
                theme: theme,
                duration: max(selection.endTime, 0.01),
                visibleStartTime: selection.startTime,
                visibleDuration: max(selection.duration, 0.01),
                showsFrequencyLabels: style != .clean
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if style == .coordinates {
                HStack {
                    Text(String(format: "%.1fs", selection.startTime))
                    Spacer()
                    Text(String(format: "%.1fs", selection.endTime))
                }
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(theme.accent.opacity(0.8))
            }
        }
        .padding(style == .clean ? 0 : 22)
        .background(theme.pageBackground)
    }
}

struct ResultStack: View {
    let results: [BirdResult]
    let province: InferenceProvince

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("识别结果")
                .font(.title2.weight(.bold))

            if results.isEmpty {
                EmptyResultCard()
            } else {
                ForEach(results) { result in
                    ResultCard(result: result, province: province)
                }
            }
        }
    }
}

struct ResultCard: View {
    let result: BirdResult
    let province: InferenceProvince

    var body: some View {
        NavigationLink {
            BirdDetailView(bird: BirdDetailItem(result: result, province: province))
        } label: {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18).fill(.green.opacity(0.12))
                    CachedBirdImage(
                        remoteURL: result.imageURL,
                        birdCode: result.code,
                        loadsRemoteUpgrade: true,
                        remoteMaxPixelSize: 720
                    )
                }
                .frame(width: 112, height: 112)
                .background(.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("TOP \(result.rank)")
                            .font(.caption.weight(.black))
                            .foregroundStyle(.green)
                        Spacer()
                        Text(result.prob)
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(.green)
                    }

                    Text(result.name)
                        .font(.title3.weight(.heavy))

                    Text(result.description)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                }
            }
            .padding(14)
            .background(.white.opacity(0.86), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct EmptyResultCard: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 38, weight: .bold))
                .foregroundStyle(.green)
            Text("完成一次录音后，这里会显示 Top5 鸟类候选。")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(34)
        .background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

enum StationRecordingMode: String, CaseIterable, Identifiable {
    case single
    case continuous

    var id: String { rawValue }

    var title: String {
        switch self {
        case .single: return "单次监测"
        case .continuous: return "持续监测"
        }
    }
}

struct StationsView: View {
    @ObservedObject var store: PlatformStore
    @State private var recordingMode: StationRecordingMode = .continuous

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 18) {
                        StationMap(stations: store.stations, selectedID: store.selectedStationID)
                        StationSelector(store: store)

                        if let station = store.selectedStation {
                            StationSummaryCard(station: station, statusText: store.stationStatusText)

                            Picker("录音类型", selection: $recordingMode) {
                                ForEach(StationRecordingMode.allCases) { mode in
                                    Text(mode.title).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)

                            if recordingMode == .continuous {
                                ContinuousSessionList(store: store, station: station)
                            } else {
                                StationRecordingList(
                                    title: "单次监测录音",
                                    recordings: store.singleRecordings,
                                    isLoading: store.isLoadingStationContent,
                                    isLoadingMore: store.isLoadingMoreSingleRecordings,
                                    hasMore: store.hasMoreSingleRecordings
                                ) {
                                    Task { await store.loadMoreSingleRecordings() }
                                }
                            }
                        }
                    }
                    .padding(18)
                }
                .refreshable { await store.refreshSelectedStation() }
            }
            .navigationTitle("站点网络")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.refreshStations()
                    } label: {
                        Image(systemName: store.isLoadingStations ? "arrow.triangle.2.circlepath" : "arrow.clockwise")
                    }
                    .disabled(store.isLoadingStations)
                }
            }
            .task(id: store.selectedStationID) {
                await store.loadStationContent(store.selectedStationID)
            }
        }
    }
}

struct StationMap: View {
    let stations: [Station]
    let selectedID: String

    var body: some View {
        ZStack(alignment: .topLeading) {
            StationMapKitView(stations: stations, selectedID: selectedID)
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .stroke(.white.opacity(0.74), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 6) {
                Text(selectedStation?.name ?? "声景站点地图")
                    .font(.title2.weight(.heavy))
                Text(selectedStation?.coordinateText ?? "按站点 GPS 显示真实位置")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(16)
        }
        .frame(height: 330)
    }

    private var selectedStation: Station? {
        stations.first { $0.id == selectedID } ?? stations.first
    }
}

extension Station {
    var mapCoordinate: CLLocationCoordinate2D? {
        let latitude = gpsLat ?? lat
        let longitude = gpsLon ?? lon
        guard let latitude, let longitude, (-90...90).contains(latitude), (-180...180).contains(longitude) else {
            return nil
        }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct StationMapKitView: UIViewRepresentable {
    let stations: [Station]
    let selectedID: String

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView(frame: .zero)
        mapView.delegate = context.coordinator
        mapView.mapType = .standard
        mapView.showsCompass = false
        mapView.showsScale = true
        mapView.pointOfInterestFilter = .excludingAll
        mapView.isRotateEnabled = false
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let annotations = stations.compactMap { station -> StationPointAnnotation? in
            guard let coordinate = station.mapCoordinate else { return nil }
            return StationPointAnnotation(station: station, coordinate: coordinate, isSelected: station.id == selectedID)
        }

        mapView.removeAnnotations(mapView.annotations)
        mapView.addAnnotations(annotations)

        if let selected = annotations.first(where: { $0.stationID == selectedID }) ?? annotations.first {
            let region = MKCoordinateRegion(
                center: selected.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.16, longitudeDelta: 0.16)
            )
            mapView.setRegion(region, animated: false)
            mapView.selectAnnotation(selected, animated: false)
        } else {
            let suzhou = CLLocationCoordinate2D(latitude: 31.35322, longitude: 120.381531)
            mapView.setRegion(MKCoordinateRegion(center: suzhou, span: MKCoordinateSpan(latitudeDelta: 0.18, longitudeDelta: 0.18)), animated: false)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let annotation = annotation as? StationPointAnnotation else { return nil }
            let identifier = "StationPointAnnotation"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView
                ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: identifier)
            view.annotation = annotation
            view.canShowCallout = true
            view.markerTintColor = annotation.markerColor
            view.glyphImage = UIImage(systemName: annotation.isSelected ? "antenna.radiowaves.left.and.right" : "mappin")
            view.titleVisibility = annotation.isSelected ? .visible : .adaptive
            view.subtitleVisibility = .adaptive
            return view
        }
    }
}

final class StationPointAnnotation: NSObject, MKAnnotation {
    let stationID: String
    let markerColor: UIColor
    let isSelected: Bool
    let coordinate: CLLocationCoordinate2D
    let title: String?
    let subtitle: String?

    init(station: Station, coordinate: CLLocationCoordinate2D, isSelected: Bool) {
        stationID = station.id
        markerColor = station.planned ? .systemGray : (station.online ? .systemGreen : .systemOrange)
        self.isSelected = isSelected
        self.coordinate = coordinate
        title = station.name
        subtitle = "\(station.status) · \(station.coordinateText)"
    }
}

struct StationSelector: View {
    @ObservedObject var store: PlatformStore

    var body: some View {
        VStack(spacing: 10) {
            ForEach(store.stations) { station in
                Button {
                    store.selectStation(station.id)
                } label: {
                    StationRow(station: station, selected: station.id == store.selectedStationID)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct StationRow: View {
    let station: Station
    let selected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Circle()
                .fill(station.color)
                .frame(width: 12, height: 12)
            VStack(alignment: .leading, spacing: 4) {
                Text(station.name).font(.headline.weight(.heavy))
                Text(station.location).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(station.status)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(station.color)
                Text("\(station.stats?.recordings ?? station.recordings.count) 段")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(selected ? .green.opacity(0.12) : .white.opacity(0.78), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(selected ? Color.green.opacity(0.42) : Color.clear, lineWidth: 1.5)
        )
    }
}

struct StationSummaryCard: View {
    let station: Station
    let statusText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(station.shortName)
                        .font(.caption.weight(.black))
                        .foregroundStyle(.green)
                    Text(station.name)
                        .font(.title2.weight(.heavy))
                    Text(station.hardware)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                StatusBadge(text: station.monitoring?.enabled == true ? "持续监测中" : station.status)
            }

            ViewThatFits {
                HStack(spacing: 10) {
                    MetricPill(value: "\(station.stats?.recordings ?? station.recordings.count)", title: "录音总数")
                    MetricPill(value: "\(station.stats?.continuousSessions ?? station.continuousSessions.count)", title: "持续监测")
                    MetricPill(value: "\(station.stats?.speciesSeen ?? 0)", title: "已见物种")
                }
                VStack(spacing: 10) {
                    MetricPill(value: "\(station.stats?.recordings ?? station.recordings.count)", title: "录音总数")
                    MetricPill(value: "\(station.stats?.continuousSessions ?? station.continuousSessions.count)", title: "持续监测")
                    MetricPill(value: "\(station.stats?.speciesSeen ?? 0)", title: "已见物种")
                }
            }

            Label(station.coordinateText, systemImage: "location.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(statusText)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(.white.opacity(0.84), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

struct ContinuousSessionList: View {
    @ObservedObject var store: PlatformStore
    let station: Station

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("持续监测会话")
                .font(.title2.weight(.heavy))

            if store.isLoadingStationContent && store.continuousSessions.isEmpty {
                ProgressView("正在加载最近的监测会话")
                    .frame(maxWidth: .infinity)
                    .padding(24)
            } else if store.continuousSessions.isEmpty {
                EmptyStationCard(text: "还没有持续监测会话。")
            } else {
                ForEach(Array(store.continuousSessions.enumerated()), id: \.element.id) { index, session in
                    ContinuousSessionCard(store: store, station: station, session: session, index: index)
                }

                if store.hasMoreSessions {
                    Button {
                        Task { await store.loadMoreSessions() }
                    } label: {
                        if store.isLoadingMoreSessions {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                        } else {
                            Label("加载更早的监测会话", systemImage: "arrow.down.circle")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(store.isLoadingMoreSessions)
                }
            }
        }
    }
}

struct ContinuousSessionCard: View {
    @ObservedObject var store: PlatformStore
    let station: Station
    let session: ContinuousSession
    let index: Int

    var body: some View {
        DisclosureGroup(
            isExpanded: Binding(
                get: { store.expandedSessionIDs.contains(session.id) },
                set: { store.setSession(session.id, expanded: $0) }
            )
        ) {
            VStack(alignment: .leading, spacing: 12) {
                SessionMetaGrid(station: station, session: session)
                if store.loadingSessionIDs.contains(session.id) &&
                    (store.sessionRecordings[session.id] ?? []).isEmpty {
                    ProgressView("正在加载这次监测的录音")
                        .frame(maxWidth: .infinity)
                        .padding(20)
                } else if (store.sessionRecordings[session.id] ?? []).isEmpty {
                    EmptyStationCard(text: "这次持续监测还没有录到音频。")
                } else {
                    ForEach(store.sessionRecordings[session.id] ?? []) { recording in
                        NavigationLink {
                            StationRecordingDetailView(recording: recording)
                        } label: {
                            StationRecordingRow(recording: recording)
                        }
                        .buttonStyle(.plain)
                    }

                    if store.sessionHasMore[session.id] == true {
                        Button {
                            Task {
                                await store.loadSessionRecordings(
                                    sessionID: session.id,
                                    reset: false
                                )
                            }
                        } label: {
                            if store.loadingSessionIDs.contains(session.id) {
                                ProgressView()
                                    .frame(maxWidth: .infinity)
                            } else {
                                Label("加载这次监测的更多录音", systemImage: "arrow.down.circle")
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(store.loadingSessionIDs.contains(session.id))
                    }
                }
            }
            .padding(.top, 12)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("持续监测 \(String(format: "%02d", index + 1))")
                        .font(.headline.weight(.heavy))
                    Text(sessionBirdText(session))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(session.recordingCount ?? session.recordings.count)段")
                    .font(.headline.weight(.black))
                    .foregroundStyle(.green)
            }
        }
        .padding(16)
        .background(.white.opacity(0.84), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func sessionBirdText(_ session: ContinuousSession) -> String {
        let birds = session.topBirds.prefix(3).compactMap { item -> String? in
            guard let name = item.name, !name.isEmpty else { return nil }
            return "\(name)×\(item.count ?? 0)"
        }
        return "\(session.status ?? "待确认") · " + (birds.isEmpty ? "暂无识别结果" : birds.joined(separator: " / "))
    }
}

struct SessionMetaGrid: View {
    let station: Station
    let session: ContinuousSession

    var body: some View {
        let coordinate = session.gpsLat != nil && session.gpsLon != nil
            ? String(format: "%.5f, %.5f", session.gpsLat!, session.gpsLon!)
            : station.coordinateText

        LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 10)], spacing: 10) {
            MetricPill(value: DisplayFormat.dateTime(session.startedAt), title: "开启时间")
            MetricPill(value: session.isActive == true ? DisplayFormat.duration(liveDuration) : DisplayFormat.duration(fixedDuration), title: session.isActive == true ? "已持续" : "总时长")
            MetricPill(value: sessionEndText, title: "结束时间")
            MetricPill(value: coordinate, title: "GPS定位")
            MetricPill(value: "\(session.recordingCount ?? session.recordings.count) 段", title: "录音段数")
            MetricPill(value: "\(session.speciesCount ?? session.topBirds.count) 种", title: "已见物种")
        }
    }

    private var liveDuration: Int {
        guard let start = DisplayFormat.parseDate(session.startedAt) else { return 0 }
        return max(0, Int(Date().timeIntervalSince(start)))
    }

    private var fixedDuration: Int {
        if let start = DisplayFormat.parseDate(session.startedAt) {
            let end = DisplayFormat.parseDate(session.endedAt) ?? DisplayFormat.parseDate(session.lastRecordAt) ?? DisplayFormat.parseDate(session.lastSeen)
            if let end {
                return max(0, Int(end.timeIntervalSince(start)))
            }
        }
        return session.durationSec ?? 0
    }

    private var sessionEndText: String {
        if session.isActive == true { return "进行中" }
        if let endedAt = session.endedAt, !endedAt.isEmpty { return DisplayFormat.dateTime(endedAt) }
        return DisplayFormat.dateTime(session.lastRecordAt ?? session.lastSeen)
    }
}

struct StationRecordingList: View {
    let title: String
    let recordings: [StationRecording]
    let isLoading: Bool
    let isLoadingMore: Bool
    let hasMore: Bool
    let loadMore: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.title2.weight(.heavy))

            if isLoading && recordings.isEmpty {
                ProgressView("正在加载最近20条录音")
                    .frame(maxWidth: .infinity)
                    .padding(24)
            } else if recordings.isEmpty {
                EmptyStationCard(text: "还没有录音记录。")
            } else {
                ForEach(recordings) { recording in
                    NavigationLink {
                        StationRecordingDetailView(recording: recording)
                    } label: {
                        StationRecordingRow(recording: recording)
                    }
                    .buttonStyle(.plain)
                }

                if hasMore {
                    Button(action: loadMore) {
                        if isLoadingMore {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                        } else {
                            Label("加载更早的录音", systemImage: "arrow.down.circle")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isLoadingMore)
                }
            }
        }
    }
}

struct StationRecordingRow: View {
    let recording: StationRecording

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: recording.mode == "continuous" ? "repeat.circle.fill" : "waveform.circle.fill")
                .font(.title2)
                .foregroundStyle(.green)
            VStack(alignment: .leading, spacing: 5) {
                Text(recording.displayTitle)
                    .font(.headline.weight(.heavy))
                Text(DisplayFormat.fullDateTime(recording.receivedAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(recording.bestConf ?? "--")
                    .font(.caption.weight(.black))
                    .foregroundStyle(.green)
                Text(recording.modelLabel ?? "WeBird ConvNeXt · 江苏")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct StationRecordingDetailView: View {
    let recording: StationRecording
    @State private var loadedRecording: StationRecording?
    @State private var isLoadingDetail = false
    @State private var detailError: String?

    private var displayedRecording: StationRecording {
        loadedRecording ?? recording
    }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(displayedRecording.modelLabel ?? "模型输出")
                            .font(.caption.weight(.black))
                            .foregroundStyle(.green)
                        Text(displayedRecording.displayTitle)
                            .font(.system(size: 32, weight: .heavy, design: .rounded))
                        Text(DisplayFormat.fullDateTime(displayedRecording.receivedAt))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.84), in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                    AudioPlaybackCard(url: displayedRecording.audioURL)

                    if isLoadingDetail && displayedRecording.results.isEmpty {
                        ProgressView("正在加载这条记录的 Top5 详情")
                            .frame(maxWidth: .infinity)
                            .padding(24)
                            .background(
                                .white.opacity(0.72),
                                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                            )
                    } else if let detailError, displayedRecording.results.isEmpty {
                        Text(detailError)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(20)
                            .background(
                                .white.opacity(0.72),
                                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                            )
                    } else {
                        ResultStack(
                            results: displayedRecording.results,
                            province: displayedRecording.provinceValue
                        )
                    }
                }
                .padding(18)
            }
        }
        .navigationTitle("录音详情")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: recording.id) {
            await loadDetail()
        }
    }

    @MainActor
    private func loadDetail() async {
        guard loadedRecording == nil,
              let stationID = recording.stationID,
              !stationID.isEmpty else {
            return
        }
        isLoadingDetail = true
        defer { isLoadingDetail = false }
        do {
            loadedRecording = try await PlatformAPI().stationRecordingDetail(
                stationID: stationID,
                recordingID: recording.id
            )
            detailError = nil
        } catch {
            detailError = "Top5 详情加载失败，下拉返回后可以重试。"
        }
    }
}

struct AudioPlaybackCard: View {
    let url: URL?
    @State private var player: AVPlayer?
    @State private var isPlaying = false
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var loadTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("原始音频")
                .font(.title3.weight(.bold))
            if let url {
                Button {
                    togglePlayback(url: url)
                } label: {
                    if isLoading {
                        HStack {
                            ProgressView()
                            Text("正在加载这一条录音")
                        }
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    } else {
                        Label(
                            isPlaying ? "暂停播放" : "播放录音",
                            systemImage: isPlaying ? "pause.fill" : "play.fill"
                        )
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(isLoading)

                if let loadError {
                    Text(loadError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                } else {
                    Text("仅在点击播放后加载；已播放的录音保留在100MB临时缓存中。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("暂无音频文件")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onDisappear {
            loadTask?.cancel()
            player?.pause()
            isPlaying = false
        }
    }

    private func togglePlayback(url: URL) {
        if isPlaying {
            player?.pause()
            isPlaying = false
        } else if let player {
            player.seek(to: .zero)
            player.play()
            isPlaying = true
        } else {
            loadTask?.cancel()
            loadTask = Task {
                await loadAndPlay(url: url)
            }
        }
    }

    @MainActor
    private func loadAndPlay(url: URL) async {
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            let localURL = try await StationAudioRepository.shared.localAudio(for: url)
            try Task.checkCancellation()
            let newPlayer = AVPlayer(url: localURL)
            player = newPlayer
            newPlayer.play()
            isPlaying = true
        } catch is CancellationError {
            return
        } catch {
            loadError = "这条录音加载失败，请检查网络后重试。"
        }
    }
}

struct EmptyStationCard: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(24)
            .background(.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct DataHubView: View {
    @ObservedObject var store: PlatformStore

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("数据中台")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                        Text("把录音、时间、地点、GPS、模型置信度和持续监测会话整理成可以分析、复核和训练的数据资产。")
                            .foregroundStyle(.secondary)

                        ViewThatFits {
                            HStack(spacing: 12) {
                                MetricPill(value: "\(store.totalRecordings)", title: "录音记录")
                                MetricPill(value: "\(store.totalContinuousSessions)", title: "持续会话")
                                MetricPill(value: "\(store.speciesSeen)", title: "已见物种")
                            }
                            VStack(spacing: 10) {
                                MetricPill(value: "\(store.totalRecordings)", title: "录音记录")
                                MetricPill(value: "\(store.totalContinuousSessions)", title: "持续会话")
                                MetricPill(value: "\(store.speciesSeen)", title: "已见物种")
                            }
                        }

                        ActivityChart(values: store.activityValues, title: "最近声景活跃度")

                        VStack(alignment: .leading, spacing: 12) {
                            Text("能力路线")
                                .font(.title2.weight(.bold))
                            ForEach(["鸟类识别", "多物种共现", "行为与生态语义", "局部生态模型", "蛙类/昆虫/蝙蝠扩展"], id: \.self) { item in
                                Label(item, systemImage: "checkmark.seal.fill")
                                    .foregroundStyle(.green)
                                    .padding(14)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                        }
                    }
                    .padding(18)
                }
            }
            .navigationTitle("数据")
        }
    }
}

struct ActivityChart: View {
    let values: [CGFloat]
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.title3.weight(.bold))
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                    RoundedRectangle(cornerRadius: 8)
                        .fill(LinearGradient(colors: [.green, .blue], startPoint: .top, endPoint: .bottom))
                        .frame(height: 150 * value)
                        .overlay(alignment: .bottom) {
                            Text("\(index + 1)")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.82))
                                .padding(.bottom, 4)
                        }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(18)
        .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

struct LibraryView: View {
    @ObservedObject var store: PlatformStore
    @State private var query = ""

    var filteredBirds: [BirdSummary] {
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return Array(store.birds.prefix(80))
        }
        let lower = query.lowercased()
        return store.birds.filter {
            "\($0.name) \($0.code) \($0.commonName ?? "") \($0.scientificName ?? "")".lowercased().contains(lower)
        }.prefix(80).map { $0 }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                List {
                    Section {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("全国鸟类图鉴")
                                .font(.title2.weight(.heavy))
                            Text("当前口径：全国图鉴 \(store.atlasCount) 类，云端模型可识别 \(store.modelSupportedCount) 种。")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 10) {
                                MetricPill(value: "\(store.atlasCount)", title: "图鉴条目")
                                MetricPill(value: "\(store.modelSupportedCount)", title: "可识别")
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .listRowBackground(Color.clear)

                    ForEach(filteredBirds) { bird in
                        NavigationLink {
                            BirdDetailView(bird: BirdDetailItem(summary: bird, province: store.selectedProvince))
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 14).fill(.green.opacity(0.12))
                                    CachedBirdImage(
                                        remoteURL: bird.imageURL,
                                        birdCode: bird.code,
                                        loadsRemoteUpgrade: false,
                                        remoteMaxPixelSize: 480
                                    )
                                }
                                .frame(width: 72, height: 72)
                                .background(.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(bird.name).font(.headline.weight(.bold))
                                        if bird.isModelSupported {
                                            Text("可识别")
                                                .font(.caption2.weight(.black))
                                                .foregroundStyle(.green)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 4)
                                                .background(.green.opacity(0.12), in: Capsule())
                                        }
                                    }
                                    Text([bird.code, bird.scientificName].compactMap { $0 }.joined(separator: " · "))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(bird.description).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                        }
                        .listRowBackground(Color.clear)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("鸟类图鉴")
            .searchable(text: $query, prompt: "搜索鸟名、学名或 code")
        }
    }
}

struct BirdDetailView: View {
    let bird: BirdDetailItem

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 28).fill(.green.opacity(0.12))
                        CachedBirdImage(
                            remoteURL: bird.imageURL,
                            birdCode: bird.code,
                            loadsRemoteUpgrade: true,
                            placeholderSystemImage: "leaf.fill",
                            remoteMaxPixelSize: 1_400
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 280)
                    .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(bird.code)
                                .font(.caption.weight(.black))
                                .foregroundStyle(.green)
                            Spacer()
                            if let probability = bird.probability {
                                Text(probability)
                                    .font(.headline.weight(.heavy))
                                    .foregroundStyle(.green)
                            }
                        }

                        Text(bird.name)
                            .font(.system(size: 34, weight: .heavy, design: .rounded))

                        if let scientificName = bird.scientificName, !scientificName.isEmpty {
                            Text(scientificName)
                                .font(.headline)
                                .italic()
                                .foregroundStyle(.secondary)
                        }

                        if let meta = bird.meta, !meta.isEmpty {
                            Text(meta)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.green)
                        }

                        Text(bird.description)
                            .font(.body)
                            .lineSpacing(6)
                            .foregroundStyle(.secondary)
                    }
                    .padding(18)
                    .background(.white.opacity(0.84), in: RoundedRectangle(cornerRadius: 26, style: .continuous))

                    DistributionCard(bird: bird)
                }
                .padding(18)
            }
        }
        .navigationTitle(bird.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct DistributionCard: View {
    let bird: BirdDetailItem
    @State private var loadedDistribution: GBIFDistribution?
    @State private var isLoading = false
    @State private var loadError: String?

    private var effectiveDistribution: GBIFDistribution? {
        if let loadedDistribution {
            return loadedDistribution
        }
        if let gbifDistribution = bird.gbifDistribution, !gbifDistribution.points.isEmpty {
            return gbifDistribution
        }
        if !bird.distributionPoints.isEmpty {
            return GBIFDistribution(
                code: bird.code,
                scientificName: bird.scientificName,
                source: "图鉴分布点",
                points: bird.distributionPoints
            )
        }
        return nil
    }

    var body: some View {
        let distribution = effectiveDistribution
        let points = distribution?.points ?? []

        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(bird.name) · 真实分布")
                        .font(.title2.weight(.heavy))
                    Text(distributionSubtitle(distribution))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isLoading {
                    ProgressView()
                } else {
                    Image(systemName: "map.fill")
                        .font(.title2)
                        .foregroundStyle(.green)
                }
            }

            if points.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Label("暂未找到该鸟的 GBIF 中国公开分布点", systemImage: "info.circle.fill")
                        .font(.headline.weight(.bold))
                    Text(loadError ?? "图鉴会继续保留鸟名、简介和图片；分布数据后续可由 GBIF 或人工复核记录补齐。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if !bird.regionNames.isEmpty {
                        Text("已有省级线索：\(bird.regionNames.prefix(8).joined(separator: "、"))")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.green)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                BirdDistributionMapView(points: points)
                    .frame(height: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                VStack(spacing: 10) {
                    ForEach(Array(points.prefix(12))) { point in
                        DistributionPointRow(point: point)
                    }
                }
            }
        }
        .padding(18)
        .background(.white.opacity(0.84), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .task(id: bird.code) {
            await loadDistributionIfNeeded()
        }
    }

    private func distributionSubtitle(_ distribution: GBIFDistribution?) -> String {
        guard let distribution else {
            return "正在尝试读取 GBIF / 图鉴分布数据"
        }
        let total = distribution.gbifTotalChina.map { "中国记录 \($0)" }
        let used = distribution.gbifRecordsUsed.map { "聚合 \($0)" }
        let source = distribution.source ?? "真实分布数据"
        return [source, total, used].compactMap { $0 }.joined(separator: " · ")
    }

    private func loadDistributionIfNeeded() async {
        guard !bird.code.isEmpty, loadedDistribution == nil else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let distribution = try await PlatformAPI().birdDistribution(code: bird.code)
            loadedDistribution = distribution
            loadError = nil
        } catch {
            if effectiveDistribution == nil {
                loadError = "线上分布文件暂不可用：\(error.localizedDescription)"
            }
        }
    }
}

struct DistributionPointRow: View {
    let point: DistributionPoint

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "mappin.circle.fill")
                .font(.title3)
                .foregroundStyle(.green)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(point.label)
                    .font(.headline.weight(.bold))
                Text(detailText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                if let records = point.records {
                    Text("\(records)")
                        .font(.headline.weight(.black))
                        .foregroundStyle(.green)
                    Text("记录")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let latestYear = point.latestYear {
                    Text("\(latestYear)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .background(.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var detailText: String {
        let parts = [point.country, point.stateProvince, point.locality].compactMap { value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return value
        }
        if parts.isEmpty {
            return String(format: "%.4f, %.4f", point.lat, point.lon)
        }
        return parts.joined(separator: " · ")
    }
}

struct BirdDistributionMapView: UIViewRepresentable {
    let points: [DistributionPoint]

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView(frame: .zero)
        mapView.delegate = context.coordinator
        mapView.mapType = .standard
        mapView.showsCompass = false
        mapView.showsScale = true
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let annotations = points.compactMap { point -> DistributionPointAnnotation? in
            guard (-90...90).contains(point.lat), (-180...180).contains(point.lon) else { return nil }
            return DistributionPointAnnotation(point: point)
        }

        mapView.removeAnnotations(mapView.annotations)
        mapView.addAnnotations(annotations)

        if annotations.count == 1, let annotation = annotations.first {
            mapView.setRegion(
                MKCoordinateRegion(center: annotation.coordinate, span: MKCoordinateSpan(latitudeDelta: 2.4, longitudeDelta: 2.4)),
                animated: false
            )
        } else if !annotations.isEmpty {
            mapView.showAnnotations(annotations, animated: false)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let annotation = annotation as? DistributionPointAnnotation else { return nil }
            let identifier = "DistributionPointAnnotation"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView
                ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: identifier)
            view.annotation = annotation
            view.canShowCallout = true
            view.markerTintColor = .systemGreen
            view.glyphImage = UIImage(systemName: "circle.fill")
            view.titleVisibility = .adaptive
            view.subtitleVisibility = .adaptive
            return view
        }
    }
}

final class DistributionPointAnnotation: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    let title: String?
    let subtitle: String?

    init(point: DistributionPoint) {
        coordinate = CLLocationCoordinate2D(latitude: point.lat, longitude: point.lon)
        title = point.label
        let records = point.records.map { "\($0) 条记录" }
        let latest = point.latestYear.map { "最近 \($0)" }
        subtitle = [records, latest].compactMap { $0 }.joined(separator: " · ")
    }
}

struct AssistantView: View {
    @ObservedObject var store: PlatformStore

    var topResult: BirdResult? {
        store.results.first
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("生态解释助手")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))

                        AssistantBubble(text: "我会把模型结果翻译成更容易理解的观察笔记，并提示哪些地方需要复核。")

                        if let topResult {
                            AssistantBubble(text: "刚才最可能识别为「\(topResult.name)」，置信度 \(topResult.prob)。建议结合地点、生境和可见行为判断，低置信度结果适合进入复核队列。")
                            AssistantBubble(text: topResult.description)
                        } else {
                            AssistantBubble(text: "完成一次录音后，我会根据 Top1 和 Top5 候选生成解释。比如：常见程度、相似种、建议复核点、是否值得记录到数据中台。")
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            Text("后续可扩展")
                                .font(.title3.weight(.bold))
                            Label("自动生成自然观察笔记", systemImage: "doc.text.fill")
                            Label("低置信度结果提示复核", systemImage: "exclamationmark.triangle.fill")
                            Label("稀有种出现推送专家", systemImage: "bell.badge.fill")
                            Label("按地点生成声景日报", systemImage: "calendar.badge.clock")
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    }
                    .padding(18)
                }
            }
            .navigationTitle("助手")
        }
    }
}

struct AssistantBubble: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.body)
            .lineSpacing(5)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.84), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

struct MetricPill: View {
    let value: String
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.weight(.heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct StatusBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(.green)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.green.opacity(0.12), in: Capsule())
    }
}

struct AppBackground: View {
    var body: some View {
        LinearGradient(
            colors: [
                Color(red: 0.98, green: 0.95, blue: 0.88),
                Color(red: 0.91, green: 0.96, blue: 0.91),
                Color(red: 0.88, green: 0.94, blue: 0.95)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}
