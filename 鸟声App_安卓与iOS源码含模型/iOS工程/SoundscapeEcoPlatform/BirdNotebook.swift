import SwiftUI
import AVKit

struct NotebookBird: Codable, Identifiable {
    var code: String
    var name: String
    var probability: Double
    var confirmed = false
    var id: String { code }
}

struct NotebookRecording: Codable, Identifiable {
    var id = UUID()
    var created = Date()
    var title: String
    var audioFile: String
    var sourceKey: String
    var duration: Double
    var favorite = false
    var note = ""
    var localSite = ""
    var birds: [NotebookBird]
}

@MainActor
final class BirdNotebook: ObservableObject {
    static let shared = BirdNotebook()
    @Published private(set) var recordings: [NotebookRecording] = []
    @Published var error: String?
    private var writable = true
    private var pendingSources: Set<String> = []
    private let root: URL
    private var index: URL { root.appendingPathComponent("index.json") }

    init(directory: URL? = nil) {
        root = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("BirdNotebook", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: index.path) {
                recordings = try JSONDecoder().decode([NotebookRecording].self, from: Data(contentsOf: index))
            }
        } catch {
            writable = false
            self.error = "本地记录读取失败，原文件未覆盖：\(error.localizedDescription)"
        }
    }

    var confirmedCodes: Set<String> {
        Set(recordings.flatMap(\.birds).filter(\.confirmed).map(\.code))
    }

    func audioURL(_ record: NotebookRecording) -> URL { root.appendingPathComponent(record.audioFile) }

    func update(_ record: NotebookRecording) {
        guard let offset = recordings.firstIndex(where: { $0.id == record.id }) else { return }
        var next = recordings
        next[offset] = record
        persist(next)
    }

    private func persist(_ next: [NotebookRecording]) {
        guard writable else { return }
        do {
            try JSONEncoder().encode(next).write(to: index, options: .atomic)
            recordings = next
        } catch { self.error = "记录未保存：\(error.localizedDescription)" }
    }

    func saveCurrent(_ store: PlatformStore) async {
        guard !store.isAnalyzing, !store.isContinuousSessionActive,
              let source = store.recorder.localInferenceAudioURL else { return }
        guard let sourceAttributes = try? FileManager.default.attributesOfItem(atPath: source.path),
              let modified = sourceAttributes[.modificationDate] as? Date else { return }
        let key = source.path + "|" + String(modified.timeIntervalSince1970) + "|" + String(store.recorder.recordingDuration)
        guard writable, !pendingSources.contains(key), !recordings.contains(where: { $0.sourceKey == key }) else { return }
        pendingSources.insert(key)
        defer { pendingSources.remove(key) }
        let events = Dictionary(grouping: store.localEvents, by: \.code)
        let birds = events.map { code, values in
            NotebookBird(code: code, name: store.birds.first(where: { $0.code == code })?.name ?? code,
                         probability: values.map(\.peakProbability).max() ?? 0)
        }.sorted { $0.probability > $1.probability }
        let filename = UUID().uuidString + "." + source.pathExtension
        let destination = root.appendingPathComponent(filename)
        let duration = store.recorder.recordingDuration
        do {
            try await Task.detached(priority: .utility) {
                try FileManager.default.copyItem(at: source, to: destination)
                let after = try FileManager.default.attributesOfItem(atPath: source.path)
                guard after[.modificationDate] as? Date == modified else {
                    throw NSError(domain: "Notebook", code: 1, userInfo: [NSLocalizedDescriptionKey: "归档期间录音发生变化，请稍后重试"])
                }
            }.value
            let title = "听鸟 " + Date().formatted(date: .abbreviated, time: .shortened)
            let record = NotebookRecording(title: title, audioFile: filename, sourceKey: key, duration: duration, birds: birds)
            persist([record] + recordings)
        } catch { self.error = "录音未归档：\(error.localizedDescription)" }
    }
}

struct NotebookHistoryView: View {
    @ObservedObject var notebook = BirdNotebook.shared
    @ObservedObject var store: PlatformStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                if let error = notebook.error { Text(error).foregroundStyle(.red) }
                if notebook.recordings.isEmpty {
                    VStack(spacing: 12) { Image(systemName: "waveform"); Text("还没有录音记录"); Text("识别完成后会保存在本机。").font(.caption).foregroundStyle(.secondary) }.padding()
                }
                ForEach(notebook.recordings) { record in
                    NavigationLink {
                        NotebookRecordDetail(record: record, store: store)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Label(record.title, systemImage: record.favorite ? "star.fill" : "waveform")
                            Text("\(record.duration, specifier: "%.1f") 秒 · \(record.birds.filter(\.confirmed).count) 种已确认")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("我的录音")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}

struct NotebookRecordDetail: View {
    @State var record: NotebookRecording
    @ObservedObject var store: PlatformStore
    @ObservedObject private var notebook = BirdNotebook.shared
    @State private var player: AVPlayer?
    var body: some View {
        Form {
            Section("录音") {
                TextField("名称", text: $record.title)
                Toggle("收藏录音", isOn: $record.favorite)
                TextField("本地观察地点（不会绑定硬件站点）", text: $record.localSite)
                TextField("备注", text: $record.note, axis: .vertical)
                if let player { VideoPlayer(player: player).frame(height: 80) }
                ShareLink(item: notebook.audioURL(record)) { Label("导出原始音频", systemImage: "square.and.arrow.up") }
            }
            Section("鸟种 · 请结合回听确认") {
                if record.birds.isEmpty { Text("没有保存的本地鸟种候选").foregroundStyle(.secondary) }
                ForEach($record.birds) { $bird in
                    VStack(alignment: .leading) {
                        Toggle(isOn: $bird.confirmed) {
                            HStack {
                                CachedBirdImage(remoteURL: store.birds.first(where: { $0.code == bird.code })?.imageURL, birdCode: bird.code, loadsRemoteUpgrade: false, remoteMaxPixelSize: 240)
                                    .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 10))
                                VStack(alignment: .leading) {
                                    Text(bird.name)
                                    Text("\(bird.probability * 100, specifier: "%.1f")% · \(bird.confirmed ? "用户已确认" : "待确认")").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        if let summary = store.birds.first(where: { $0.code == bird.code }) {
                            NavigationLink("查看物种资料") { BirdDetailView(bird: BirdDetailItem(summary: summary, province: store.selectedProvince)) }
                        }
                    }
                }
            }
            Text("关闭确认开关即可撤回；模型候选本身不会算作已收集。所有记录保存在本机。")
                .font(.caption).foregroundStyle(.secondary)
        }
        .navigationTitle("录音详情")
        .task {
            do {
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
                try AVAudioSession.sharedInstance().setActive(true)
                player = AVPlayer(url: notebook.audioURL(record))
            } catch { notebook.error = "回放准备失败：\(error.localizedDescription)" }
        }
        .onDisappear { player?.pause(); notebook.update(record) }
        .onChange(of: record.title) { _ in notebook.update(record) }
        .onChange(of: record.favorite) { _ in notebook.update(record) }
        .onChange(of: record.note) { _ in notebook.update(record) }
        .onChange(of: record.localSite) { _ in notebook.update(record) }
        .onChange(of: record.birds.map(\.confirmed)) { _ in notebook.update(record) }
    }
}

struct PersonalBirdCollectionView: View {
    @ObservedObject var store: PlatformStore
    @ObservedObject private var notebook = BirdNotebook.shared
    @State private var showCollection = false
    var body: some View {
        VStack(spacing: 0) {
            Picker("图鉴范围", selection: $showCollection) {
                Text("全部鸟类").tag(false)
                Text("我的图册").tag(true)
            }.pickerStyle(.segmented).padding(.horizontal)
            if showCollection {
                NavigationStack {
                    List {
                        if notebook.confirmedCodes.isEmpty {
                            VStack(spacing: 12) { Image(systemName: "book"); Text("从一声鸟鸣开始"); Text("在录音记录中确认鸟种，它就会出现在这里。").font(.caption).foregroundStyle(.secondary) }.padding()
                        }
                        ForEach(store.birds.filter { notebook.confirmedCodes.contains($0.code) }) { bird in
                            NavigationLink {
                                CollectedBirdDetail(bird: bird, store: store)
                            } label: {
                                HStack {
                                    NotebookBirdPortrait(bird: bird)
                                        .frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: 14))
                                    Text(bird.name).font(.headline)
                                }
                            }
                        }
                    }.navigationTitle("我的图册")
                }
            } else { LibraryView(store: store) }
        }
    }
}

struct NotebookBirdPortrait: View {
    let bird: BirdSummary
    var body: some View {
        if let url = Bundle.main.url(forResource: bird.code, withExtension: "jpg", subdirectory: "AtlasResources/NotebookIllustrations"),
           let illustration = UIImage(contentsOfFile: url.path) {
            Image(uiImage: illustration).resizable().scaledToFit()
        } else {
            CachedBirdImage(remoteURL: bird.imageURL, birdCode: bird.code, loadsRemoteUpgrade: false, remoteMaxPixelSize: 480)
        }
    }
}

struct CollectedBirdDetail: View {
    let bird: BirdSummary
    @ObservedObject var store: PlatformStore
    @ObservedObject private var notebook = BirdNotebook.shared
    @State private var shareImage: Image?
    var body: some View {
        List {
            VStack(spacing: 12) {
                NotebookBirdPortrait(bird: bird).frame(height: 220)
                Text(bird.name).font(.title2)
                Text("由你确认的鸟声记录").font(.caption).foregroundStyle(.secondary)
                if let shareImage {
                    ShareLink(item: shareImage, preview: SharePreview(bird.name, image: shareImage)) {
                        Label("分享图册卡片", systemImage: "square.and.arrow.up")
                    }
                }
            }.frame(maxWidth: .infinity)
            NavigationLink("查看真实照片与物种资料") {
                BirdDetailView(bird: BirdDetailItem(summary: bird, province: store.selectedProvince))
            }
            Section("相关录音") {
                ForEach(notebook.recordings.filter { $0.birds.contains { $0.code == bird.code && $0.confirmed } }) { record in
                    NavigationLink(record.title) { NotebookRecordDetail(record: record, store: store) }
                }
            }
            Text("分享的是静态图片，不含音频，也不会自动上传录音。").font(.caption).foregroundStyle(.secondary)
        }
        .navigationTitle(bird.name)
        .task {
            let card = VStack(spacing: 18) {
                NotebookBirdPortrait(bird: bird).frame(width: 320, height: 320)
                Text(bird.name).font(.largeTitle.bold())
                Text("我的鸟声图册 · 用户确认").font(.body)
            }.padding(28).background(Color(red: 0.97, green: 0.96, blue: 0.92))
            let renderer = ImageRenderer(content: card)
            renderer.scale = 2
            if let image = renderer.uiImage { shareImage = Image(uiImage: image) }
        }
    }
}

struct NotebookStationsView: View {
    @ObservedObject var store: PlatformStore
    @ObservedObject private var notebook = BirdNotebook.shared
    @State private var local = true
    var body: some View {
        VStack(spacing: 0) {
            Picker("站点来源", selection: $local) {
                Text("我的观察地点").tag(true)
                Text("硬件监测站点").tag(false)
            }.pickerStyle(.segmented).padding(.horizontal)
            if local {
                NavigationStack {
                    List {
                        let places = Array(Set(notebook.recordings.map(\.localSite).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty })).sorted()
                        if places.isEmpty {
                            Text("在录音详情中填写观察地点，即可在这里按地点整理。手机记录不会自动绑定远程硬件。").foregroundStyle(.secondary)
                        }
                        ForEach(places, id: \.self) { place in
                            Section(place) {
                                ForEach(notebook.recordings.filter { $0.localSite == place }) { record in
                                    NavigationLink(record.title) { NotebookRecordDetail(record: record, store: store) }
                                }
                            }
                        }
                    }.navigationTitle("观察地点")
                }
            } else { StationsView(store: store) }
        }
    }
}
