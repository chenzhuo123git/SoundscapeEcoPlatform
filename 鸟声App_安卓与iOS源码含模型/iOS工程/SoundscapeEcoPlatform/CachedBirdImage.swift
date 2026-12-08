import CryptoKit
import ImageIO
import SwiftUI
import UIKit

enum BirdImageAsset {
    static func bundledThumbnailURL(for code: String) -> URL? {
        guard !code.isEmpty else { return nil }
        return Bundle.main.url(
            forResource: code,
            withExtension: "jpg",
            subdirectory: "AtlasResources/BirdThumbnails"
        )
    }
}

actor BirdImageRepository {
    static let shared = BirdImageRepository()

    private let memory = NSCache<NSString, UIImage>()
    private let fileManager = FileManager.default

    init() {
        memory.countLimit = 120
        memory.totalCostLimit = 80 * 1_024 * 1_024
    }

    func bundledThumbnail(for code: String, maxPixelSize: Int = 480) -> UIImage? {
        guard let url = BirdImageAsset.bundledThumbnailURL(for: code),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return downsample(data: data, maxPixelSize: maxPixelSize)
    }

    func remoteImage(for url: URL, maxPixelSize: Int = 1_400) async -> UIImage? {
        let key = "\(url.absoluteString)|\(maxPixelSize)" as NSString
        if let image = memory.object(forKey: key) {
            return image
        }

        let diskURL = cacheFileURL(for: url)
        if let data = try? Data(contentsOf: diskURL),
           let image = downsample(data: data, maxPixelSize: maxPixelSize) {
            memory.setObject(image, forKey: key, cost: imageCost(image))
            return image
        }

        do {
            var request = URLRequest(url: url)
            request.cachePolicy = .returnCacheDataElseLoad
            request.timeoutInterval = 45
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse,
               !(200...299).contains(http.statusCode) {
                return nil
            }
            guard data.count >= 500,
                  let image = downsample(data: data, maxPixelSize: maxPixelSize) else {
                return nil
            }

            let directory = diskURL.deletingLastPathComponent()
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: diskURL, options: .atomic)
            memory.setObject(image, forKey: key, cost: imageCost(image))
            return image
        } catch {
            return nil
        }
    }

    private func cacheFileURL(for remoteURL: URL) -> URL {
        let digest = SHA256.hash(data: Data(remoteURL.absoluteString.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let root = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return root
            .appendingPathComponent("SoundscapeEcoPlatform", isDirectory: true)
            .appendingPathComponent("BirdImages", isDirectory: true)
            .appendingPathComponent("\(digest).image")
    }

    private func downsample(data: Data, maxPixelSize: Int) -> UIImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else {
            return nil
        }
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    private func imageCost(_ image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 0 }
        return cgImage.bytesPerRow * cgImage.height
    }
}

struct CachedBirdImage: View {
    let remoteURL: URL?
    let birdCode: String?
    var loadsRemoteUpgrade = true
    var placeholderSystemImage = "leaf.fill"
    var remoteMaxPixelSize = 1_400

    @State private var image: UIImage?

    private var taskID: String {
        [
            birdCode ?? "",
            remoteURL?.absoluteString ?? "",
            loadsRemoteUpgrade ? "remote" : "local",
        ].joined(separator: "|")
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: placeholderSystemImage)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.green)
            }
        }
        .task(id: taskID) {
            await load()
        }
    }

    private func load() async {
        var loadedBundledThumbnail = false
        if let birdCode,
           let thumbnail = await BirdImageRepository.shared.bundledThumbnail(for: birdCode) {
            image = thumbnail
            loadedBundledThumbnail = true
            if !loadsRemoteUpgrade {
                return
            }
        }

        guard (!loadedBundledThumbnail || loadsRemoteUpgrade), let remoteURL,
              let remote = await BirdImageRepository.shared.remoteImage(
                for: remoteURL,
                maxPixelSize: remoteMaxPixelSize
              ) else {
            return
        }
        image = remote
    }
}
