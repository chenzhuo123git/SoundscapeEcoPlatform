import CryptoKit
import Foundation

actor StationSummaryRepository {
    static let shared = StationSummaryRepository()

    enum RepositoryError: LocalizedError {
        case invalidResponse

        var errorDescription: String? {
            "站点概况数据无效"
        }
    }

    private let decoder = JSONDecoder()
    private let fileManager = FileManager.default

    func loadCached() -> [Station]? {
        guard let url = try? cacheFileURL(),
              let data = try? Data(contentsOf: url),
              let response = try? decodeAndValidate(data) else {
            return nil
        }
        return response.stations
    }

    func refresh() async throws -> [Station] {
        var request = URLRequest(url: AppConfig.apiURL("api", "mobile", "stations"))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            throw RepositoryError.invalidResponse
        }

        let decoded = try decodeAndValidate(data)
        let destination = try cacheFileURL(createDirectory: true)
        try data.write(to: destination, options: .atomic)
        try excludeFromBackup(destination)
        return decoded.stations
    }

    private func decodeAndValidate(_ data: Data) throws -> StationListResponse {
        let response = try decoder.decode(StationListResponse.self, from: data)
        guard !response.stations.isEmpty,
              Set(response.stations.map(\.id)).count == response.stations.count else {
            throw RepositoryError.invalidResponse
        }
        return response
    }

    private func cacheFileURL(createDirectory: Bool = false) throws -> URL {
        let root = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = root
            .appendingPathComponent("SoundscapeEcoPlatform", isDirectory: true)
            .appendingPathComponent("Stations", isDirectory: true)
        if createDirectory {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try excludeFromBackup(directory)
        }
        return directory.appendingPathComponent("station-summaries.json")
    }

    private func excludeFromBackup(_ url: URL) throws {
        var mutableURL = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try mutableURL.setResourceValues(values)
    }
}

actor StationAudioRepository {
    static let shared = StationAudioRepository()

    enum RepositoryError: LocalizedError {
        case invalidResponse
        case invalidAudio

        var errorDescription: String? {
            switch self {
            case .invalidResponse:
                return "音频服务器返回异常"
            case .invalidAudio:
                return "录音文件无效"
            }
        }
    }

    private let fileManager = FileManager.default
    private let maximumCacheBytes: Int64 = 100 * 1_024 * 1_024

    func localAudio(for remoteURL: URL) async throws -> URL {
        let destination = cacheFileURL(for: remoteURL)
        if isUsableAudio(destination) {
            try? fileManager.setAttributes(
                [.modificationDate: Date()],
                ofItemAtPath: destination.path
            )
            return destination
        }

        var request = URLRequest(url: remoteURL)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 45
        request.setValue("audio/wav,audio/*;q=0.9,*/*;q=0.1", forHTTPHeaderField: "Accept")

        let (temporaryURL, response) = try await URLSession.shared.download(for: request)
        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            throw RepositoryError.invalidResponse
        }

        let directory = destination.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.moveItem(at: temporaryURL, to: destination)
        guard isUsableAudio(destination) else {
            try? fileManager.removeItem(at: destination)
            throw RepositoryError.invalidAudio
        }

        try pruneCache(keeping: destination)
        return destination
    }

    private func cacheFileURL(for remoteURL: URL) -> URL {
        let digest = SHA256.hash(data: Data(remoteURL.absoluteString.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let root = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return root
            .appendingPathComponent("SoundscapeEcoPlatform", isDirectory: true)
            .appendingPathComponent("StationAudio", isDirectory: true)
            .appendingPathComponent("\(digest).wav")
    }

    private func isUsableAudio(_ url: URL) -> Bool {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else {
            return false
        }
        return size.int64Value >= 44
    }

    private func pruneCache(keeping protectedURL: URL) throws {
        let directory = protectedURL.deletingLastPathComponent()
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .fileSizeKey,
            .contentModificationDateKey,
        ]
        var entries = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ).compactMap { url -> (url: URL, size: Int64, date: Date)? in
            guard let values = try? url.resourceValues(forKeys: keys),
                  values.isRegularFile == true else {
                return nil
            }
            return (
                url,
                Int64(values.fileSize ?? 0),
                values.contentModificationDate ?? .distantPast
            )
        }

        var total = entries.reduce(Int64(0)) { $0 + $1.size }
        entries.sort { $0.date < $1.date }
        for entry in entries where total > maximumCacheBytes && entry.url != protectedURL {
            try? fileManager.removeItem(at: entry.url)
            total -= entry.size
        }
    }
}
