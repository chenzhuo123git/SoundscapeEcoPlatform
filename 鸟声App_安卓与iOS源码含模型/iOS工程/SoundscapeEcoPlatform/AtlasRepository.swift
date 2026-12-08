import Foundation

actor AtlasRepository {
    static let shared = AtlasRepository()

    private struct ResourceManifest: Decodable {
        let atlasEtag: String?
        let atlasLastModified: String?

        enum CodingKeys: String, CodingKey {
            case atlasEtag = "atlas_etag"
            case atlasLastModified = "atlas_last_modified"
        }
    }

    private struct CacheMetadata: Codable {
        let etag: String?
        let lastModified: String?
        let savedAt: Date
    }

    enum RepositoryError: LocalizedError {
        case bundledAtlasMissing
        case invalidAtlas
        case badServerResponse

        var errorDescription: String? {
            switch self {
            case .bundledAtlasMissing:
                return "App 内置图鉴资源缺失"
            case .invalidAtlas:
                return "图鉴数据不完整或无法解析"
            case .badServerResponse:
                return "图鉴更新服务返回异常"
            }
        }
    }

    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()
    private let fileManager = FileManager.default

    func loadBestAvailable() throws -> BirdAtlasResponse {
        if let cachedURL = try? cacheFileURL(),
           let atlas = try? decodeAndValidate(Data(contentsOf: cachedURL)) {
            return atlas
        }

        guard let bundledURL = Bundle.main.url(
            forResource: "china-bird-atlas",
            withExtension: "json",
            subdirectory: "AtlasResources"
        ) else {
            throw RepositoryError.bundledAtlasMissing
        }
        return try decodeAndValidate(Data(contentsOf: bundledURL))
    }

    func refreshIfNeeded() async throws -> BirdAtlasResponse? {
        var request = URLRequest(url: AppConfig.apiURL("china-bird-atlas.json"))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let etag = currentMetadata()?.etag, !etag.isEmpty {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        if let modified = currentMetadata()?.lastModified, !modified.isEmpty {
            request.setValue(modified, forHTTPHeaderField: "If-Modified-Since")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw RepositoryError.badServerResponse
        }
        if http.statusCode == 304 {
            return nil
        }
        guard (200...299).contains(http.statusCode) else {
            throw RepositoryError.badServerResponse
        }

        let atlas = try decodeAndValidate(data)
        let destination = try cacheFileURL(createDirectory: true)
        try data.write(to: destination, options: .atomic)
        try excludeFromBackup(destination)

        let metadata = CacheMetadata(
            etag: http.value(forHTTPHeaderField: "ETag"),
            lastModified: http.value(forHTTPHeaderField: "Last-Modified"),
            savedAt: Date()
        )
        try save(metadata: metadata)
        return atlas
    }

    private func decodeAndValidate(_ data: Data) throws -> BirdAtlasResponse {
        let atlas: BirdAtlasResponse
        do {
            atlas = try decoder.decode(BirdAtlasResponse.self, from: data)
        } catch {
            throw RepositoryError.invalidAtlas
        }

        guard atlas.birds.count >= 1_800,
              atlas.count == nil || atlas.count == atlas.birds.count,
              Set(atlas.birds.map(\.code)).count == atlas.birds.count else {
            throw RepositoryError.invalidAtlas
        }
        return atlas
    }

    private func currentMetadata() -> CacheMetadata? {
        if let metadataURL = try? cacheMetadataURL(),
           let data = try? Data(contentsOf: metadataURL),
           let metadata = try? decoder.decode(CacheMetadata.self, from: data) {
            return metadata
        }

        guard let manifestURL = Bundle.main.url(
            forResource: "atlas-resource-manifest",
            withExtension: "json",
            subdirectory: "AtlasResources"
        ),
        let data = try? Data(contentsOf: manifestURL),
        let manifest = try? decoder.decode(ResourceManifest.self, from: data) else {
            return nil
        }

        return CacheMetadata(
            etag: manifest.atlasEtag,
            lastModified: manifest.atlasLastModified,
            savedAt: .distantPast
        )
    }

    private func cacheDirectory(create: Bool = false) throws -> URL {
        let root = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = root
            .appendingPathComponent("SoundscapeEcoPlatform", isDirectory: true)
            .appendingPathComponent("Atlas", isDirectory: true)
        if create {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try excludeFromBackup(directory)
        }
        return directory
    }

    private func cacheFileURL(createDirectory: Bool = false) throws -> URL {
        try cacheDirectory(create: createDirectory)
            .appendingPathComponent("china-bird-atlas.json")
    }

    private func cacheMetadataURL(createDirectory: Bool = false) throws -> URL {
        try cacheDirectory(create: createDirectory)
            .appendingPathComponent("atlas-cache-metadata.json")
    }

    private func save(metadata: CacheMetadata) throws {
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(metadata)
        let url = try cacheMetadataURL(createDirectory: true)
        try data.write(to: url, options: .atomic)
        try excludeFromBackup(url)
    }

    private func excludeFromBackup(_ url: URL) throws {
        var mutableURL = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try mutableURL.setResourceValues(values)
    }
}
