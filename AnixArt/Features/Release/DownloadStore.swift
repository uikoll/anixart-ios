import AVFoundation
import Foundation
import Network
import SwiftUI
import UIKit

@MainActor
final class DownloadAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        DownloadStore.shared.handleEvents(identifier, completion: completionHandler)
    }
}

struct DownloadedEpisode: Codable, Identifiable {
    enum Status: String, Codable { case queued, running, paused, failed, ready }

    let id: UUID
    let releaseId: Int
    let sourceId: Int
    let typeId: Int
    let position: Int
    let title: String
    let episode: String
    let poster: String
    let quality: String
    let hls: Bool
    var status = Status.queued
    var transfer: String?
    var relativePath: String?
    var progress: Double = 0
    var bytes: Int64 = 0
    var message: String?
    var playhead: Double = 0

    enum CodingKeys: String, CodingKey {
        case id, releaseId, sourceId, typeId, position, title, episode, poster, quality, hls
        case status, transfer, relativePath, progress, bytes, message, playhead
    }

    init(id: UUID, releaseId: Int, sourceId: Int, typeId: Int, position: Int, title: String, episode: String,
         poster: String, quality: String, hls: Bool) {
        self.id = id
        self.releaseId = releaseId
        self.sourceId = sourceId
        self.typeId = typeId
        self.position = position
        self.title = title
        self.episode = episode
        self.poster = poster
        self.quality = quality
        self.hls = hls
    }

    /// Tolerant decoding: fields added in later versions keep their defaults instead of wiping the whole list.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        releaseId = try c.decode(Int.self, forKey: .releaseId)
        sourceId = try c.decode(Int.self, forKey: .sourceId)
        typeId = try c.decodeIfPresent(Int.self, forKey: .typeId) ?? 0
        position = try c.decode(Int.self, forKey: .position)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        episode = try c.decodeIfPresent(String.self, forKey: .episode) ?? ""
        poster = try c.decodeIfPresent(String.self, forKey: .poster) ?? ""
        quality = try c.decodeIfPresent(String.self, forKey: .quality) ?? ""
        hls = try c.decodeIfPresent(Bool.self, forKey: .hls) ?? false
        if let rawStatus = try? c.decode(String.self, forKey: .status) {
            status = Status(rawValue: rawStatus) ?? .failed
        } else {
            status = .queued
        }
        transfer = try c.decodeIfPresent(String.self, forKey: .transfer)
        relativePath = try c.decodeIfPresent(String.self, forKey: .relativePath)
        progress = try c.decodeIfPresent(Double.self, forKey: .progress) ?? 0
        bytes = try c.decodeIfPresent(Int64.self, forKey: .bytes) ?? 0
        message = try c.decodeIfPresent(String.self, forKey: .message)
        playhead = try c.decodeIfPresent(Double.self, forKey: .playhead) ?? 0
    }

    // iOS may change the sandbox's absolute path on updates.
    var localURL: URL? {
        guard let relativePath, !relativePath.isEmpty else { return nil }
        let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).standardizedFileURL
        let file = home.appendingPathComponent(relativePath).standardizedFileURL
        guard file.path.hasPrefix(home.path + "/"),
              ["mp4", "movpkg"].contains(file.pathExtension.lowercased()) else { return nil }
        return file
    }
}

@MainActor
final class DownloadStore: NSObject, ObservableObject {
    static let shared = DownloadStore()

    @Published private(set) var items: [DownloadedEpisode] = []
    @Published private(set) var onWiFi = false
    @Published private(set) var connected = false
    @Published private(set) var diskError: String?
    @Published var wifiOnly = UserDefaults.standard.object(forKey: "downloads_wifi_only") as? Bool ?? true {
        didSet {
            guard wifiOnly != oldValue else { return }
            UserDefaults.standard.set(wifiOnly, forKey: "downloads_wifi_only")
            // Recreate live tasks if the network policy changes. Background sessions
            // keep their original allowsCellularAccess value while the app sleeps.
            for i in items.indices where items[i].transfer != nil && items[i].status != .ready {
                let paused = items[i].status == .paused
                cancelTransfer(i)
                items[i].status = paused ? .paused : .queued
            }
            persist()
            schedule()
        }
    }

    private let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Downloads", isDirectory: true)
    private var indexURL: URL { folder.appendingPathComponent("index.json") }
    private var sessions: [String: URLSession] = [:]
    private var transfers: [String: URLSessionTask] = [:]
    private var handlers: [String: () -> Void] = [:]
    private var sources: [UUID: EpisodeStream] = [:]
    private var preparing: Task<Void, Never>?
    private var restored = false
    private var loadFailed = false
    private let monitor = NWPathMonitor()

    private override init() {
        super.init()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var directory = folder
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try directory.setResourceValues(values)
            if FileManager.default.fileExists(atPath: indexURL.path) {
                items = try JSONDecoder().decode([DownloadedEpisode].self, from: Data(contentsOf: indexURL))
            }
        } catch {
            loadFailed = true
            let backup = folder.appendingPathComponent("index.corrupt.json")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.moveItem(at: indexURL, to: backup)
            diskError = "Не удалось прочитать список загрузок. Файл сохранён как index.corrupt.json."
        }

        for wifi in [true, false] {
            for hls in [true, false] {
                let key = sessionKey(wifi: wifi, hls: hls)
                let config = URLSessionConfiguration.background(withIdentifier: key)
                config.allowsCellularAccess = !wifi
                config.isDiscretionary = false
                config.sessionSendsLaunchEvents = true
                if hls {
                    sessions[key] = AVAssetDownloadURLSession(configuration: config, assetDownloadDelegate: self, delegateQueue: .main)
                } else {
                    sessions[key] = URLSession(configuration: config, delegate: self, delegateQueue: .main)
                }
            }
        }
        monitor.pathUpdateHandler = { [weak self] path in
            let available = path.status == .satisfied
            let wireless = available && path.usesInterfaceType(.wifi)
            Task { @MainActor in
                self?.connected = available
                self?.onWiFi = wireless
                self?.schedule()
            }
        }
        monitor.start(queue: DispatchQueue(label: "AnixArt.downloads.network"))
        Task { await restore() }
    }

    private func sessionKey(wifi: Bool, hls: Bool) -> String {
        let prefix = Bundle.main.bundleIdentifier ?? "com.swiftsoft.anixart"
        return "\(prefix).downloads.\(wifi ? "wifi" : "any").\(hls ? "hls" : "file")"
    }

    func handleEvents(_ identifier: String, completion: @escaping () -> Void) {
        guard sessions[identifier] != nil else { completion(); return }
        handlers[identifier] = completion
    }

    private func restore() async {
        for session in sessions.values {
            for task in await session.allTasks {
                guard let run = task.taskDescription, let i = items.firstIndex(where: { $0.transfer == run }),
                      items[i].status != .ready else {
                    // If index.json could not be read, leave live tasks alone instead of cancelling them.
                    if !loadFailed { task.cancel() }
                    continue
                }
                transfers[run] = task
                if items[i].status == .paused, task.state == .running { task.suspend() }
                if items[i].status == .running, task.state == .suspended { task.resume() }
            }
        }
        // Delegates for tasks that finished while the app was not running are delivered on the main
        // queue right after the sessions are created. Give them a beat before reconciling, otherwise
        // a finished task that is missing from allTasks looks orphaned and gets cancelled and re-queued.
        if !loadFailed { try? await Task.sleep(nanoseconds: 700_000_000) }
        if loadFailed {
            // The corrupt index has already been moved to index.corrupt.json; start a fresh list so new
            // downloads persist again instead of living only in memory for the rest of the session.
            loadFailed = false
            restored = true
            schedule()
            return
        }
        for i in items.indices {
            if items[i].status == .ready {
                if !exists(items[i]) { fail(i, "Файл удалён системой. Скачайте серию ещё раз.") }
            } else if let transfer = items[i].transfer, transfers[transfer] == nil {
                if !items[i].hls && exists(items[i]) {
                    complete(i)
                } else {
                    let paused = items[i].status == .paused
                    cancelTransfer(i)
                    items[i].status = paused ? .paused : .queued
                }
            } else if items[i].status == .running && items[i].transfer == nil {
                items[i].status = .queued
            }
        }
        restored = true
        persist()
        schedule()
    }

    func exists(_ item: DownloadedEpisode) -> Bool {
        guard let location = item.localURL else { return false }
        return FileManager.default.fileExists(atPath: location.path)
    }

    private func persist() {
        guard !loadFailed else { return }
        do {
            try JSONEncoder().encode(items).write(to: indexURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            diskError = nil
        } catch {
            diskError = "Не удалось сохранить список загрузок. Проверьте свободное место."
        }
    }

    func enqueue(request: PlayerRequest, episode: Episode, stream: EpisodeStream, title: String) -> Bool {
        let sourceID = episode.sourceId > 0 ? episode.sourceId : request.sourceId
        guard request.downloadsAllowed && EpisodeStreams.allowsDownload(episode),
              !items.contains(where: {
                  $0.releaseId == request.releaseId && $0.sourceId == sourceID && $0.position == episode.position && $0.quality == stream.label
              }) else { return false }
        let item = DownloadedEpisode(id: UUID(), releaseId: request.releaseId, sourceId: sourceID, typeId: request.typeId,
                                     position: episode.position, title: title,
                                     episode: episode.name.isEmpty ? "Серия \(episode.position)" : episode.name,
                                     poster: request.release?.image ?? episode.release?.image ?? "",
                                     quality: stream.label, hls: stream.hls)
        // Do not write signed network URLs, cookies or credentials to index.json.
        sources[item.id] = stream
        items.append(item)
        persist()
        schedule()
        return true
    }

    func pause(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }), [.queued, .running].contains(items[i].status) else { return }
        if let run = items[i].transfer {
            if let task = transfers[run], task.state == .running { task.suspend() }
        } else if items[i].status == .running {
            preparing?.cancel()
            preparing = nil
        }
        items[i].status = .paused
        persist()
        schedule()
    }

    func retry(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }), [.paused, .failed].contains(items[i].status) else { return }
        items[i].status = .queued
        items[i].message = nil
        persist()
        schedule()
    }

    func remove(_ ids: Set<UUID>) {
        for i in items.indices where ids.contains(items[i].id) {
            cancelTransfer(i)
            sources[items[i].id] = nil
        }
        items.removeAll { ids.contains($0.id) }
        if loadFailed && items.isEmpty { loadFailed = false }
        persist()
        schedule()
    }

    func savePlayhead(_ item: DownloadedEpisode, seconds: Double) {
        guard seconds.isFinite, seconds >= 0, let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[i].playhead = seconds
        persist()
    }

    private func cancelTransfer(_ i: Int) {
        if let key = items[i].transfer {
            transfers.removeValue(forKey: key)?.cancel()
        } else if items[i].status == .running {
            preparing?.cancel()
            preparing = nil
        }
        if let url = items[i].localURL { try? FileManager.default.removeItem(at: url) }
        items[i].transfer = nil
        items[i].relativePath = nil
        items[i].progress = 0
        items[i].bytes = 0
    }

    private func schedule() {
        guard restored, connected, !wifiOnly || onWiFi, !items.contains(where: { $0.status == .running }),
              let i = items.firstIndex(where: { $0.status == .queued }) else { return }
        items[i].status = .running
        let item = items[i]
        if let key = item.transfer, let task = transfers[key] {
            persist()
            task.resume()
            return
        }
        preparing = Task {
            var stream = sources[item.id]
            var failureText: String?
            if stream == nil {
                do {
                    // `download=true` makes the server enforce release/source download restrictions (codes 2 and 3).
                    let ep = try await APIClient.shared.episodeDownloadTarget(releaseId: item.releaseId, sourceId: item.sourceId, position: item.position)
                    if EpisodeStreams.allowsDownload(ep), let url = EpisodeStreams.webURL(ep.url) {
                        let options = await EpisodeStreams.resolve(url, wifiOnly: wifiOnly)
                        stream = options.first(where: { $0.label == item.quality && $0.hls == item.hls })
                            ?? options.first(where: { $0.hls == item.hls })
                            ?? options.first
                    }
                } catch {
                    if let api = error as? APIError, case .server(let code, _) = api {
                        if code == 2 { failureText = "Скачивание этого релиза ограничено." }
                        else if code == 3 { failureText = "Источник запрещает скачивание." }
                    }
                    stream = nil
                }
            }
            guard !Task.isCancelled, let index = items.firstIndex(where: { $0.id == item.id }), items[index].status == .running else { return }
            preparing = nil
            guard let stream else {
                fail(index, failureText ?? "Прямая ссылка недоступна. Откройте серию в плеере ещё раз.")
                schedule()
                return
            }
            if !connected || (wifiOnly && !onWiFi) {
                items[index].status = .queued
                persist()
                return
            }
            start(index, stream: stream)
        }
    }

    private func start(_ i: Int, stream: EpisodeStream) {
        let key = sessionKey(wifi: wifiOnly, hls: stream.hls)
        let task: URLSessionTask
        if let hls = sessions[key] as? AVAssetDownloadURLSession {
            let asset = AVURLAsset(url: stream.url, options: stream.assetOptions(wifiOnly: wifiOnly))
            let config = AVAssetDownloadConfiguration(asset: asset, title: "\(items[i].title) · \(items[i].episode)")
            task = hls.makeAssetDownloadTask(downloadConfiguration: config)
        } else if let session = sessions[key] {
            var request = URLRequest(url: stream.url)
            request.allowsCellularAccess = !wifiOnly
            for (field, value) in stream.httpHeaders { request.setValue(value, forHTTPHeaderField: field) }
            request.setValue(EpisodeStreams.playerUA, forHTTPHeaderField: "User-Agent")
            task = session.downloadTask(with: request)
        } else {
            fail(i, "Сеанс загрузки недоступен.")
            schedule()
            return
        }
        let transfer = UUID().uuidString
        task.taskDescription = transfer
        transfers[transfer] = task
        items[i].transfer = transfer
        persist()
        task.resume()
    }

    private func fail(_ i: Int, _ message: String) {
        cancelTransfer(i)
        sources[items[i].id] = nil
        items[i].status = .failed
        items[i].message = message
        persist()
    }

    private func complete(_ i: Int) {
        guard let file = items[i].localURL, exists(items[i]) else {
            fail(i, "Серия не сохранилась. Проверьте свободное место и доступность видео.")
            return
        }
        if let transfer = items[i].transfer { transfers[transfer] = nil }
        sources[items[i].id] = nil
        items[i].status = .ready
        items[i].progress = 1
        items[i].transfer = nil
        let id = items[i].id
        persist()
        Task {
            let size = await Task.detached(priority: .utility) { Self.size(of: file) }.value
            if let index = items.firstIndex(where: { $0.id == id }) {
                items[index].bytes = size
                persist()
            }
        }
    }

    private nonisolated static func size(of url: URL) -> Int64 {
        if url.pathExtension.lowercased() == "mp4" {
            return Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        guard let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var result: Int64 = 0
        for case let file as URL in files {
            result += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return result
    }

    private func index(for task: URLSessionTask) -> Int? {
        guard let run = task.taskDescription else { return nil }
        return items.firstIndex(where: { $0.transfer == run })
    }

    private func remember(_ location: URL, task: URLSessionTask) {
        guard let i = index(for: task) else { return }
        let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).resolvingSymlinksInPath().path + "/"
        let path = location.resolvingSymlinksInPath().path
        guard path.hasPrefix(home) else { return }
        items[i].relativePath = String(path.dropFirst(home.count))
        persist()
    }

    private func progress(_ task: URLSessionTask, value: Double, bytes: Int64) {
        guard value.isFinite, let i = index(for: task) else { return }
        let progress = min(0.999, max(0, value))
        if abs(progress - items[i].progress) >= 0.005 || bytes - items[i].bytes > 1_000_000 {
            items[i].progress = progress
            items[i].bytes = max(0, bytes)
        }
    }
}

// Both sessions deliver events on OperationQueue.main. Move the temporary MP4
// synchronously before returning to URLSession. AVFoundation owns HLS packages.
extension DownloadStore: AVAssetDownloadDelegate, URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        MainActor.assumeIsolated {
            guard let i = index(for: downloadTask) else { return }
            let response = downloadTask.response as? HTTPURLResponse
            guard let status = response?.statusCode, (200...299).contains(status),
                  let handle = try? FileHandle(forReadingFrom: location) else {
                fail(i, "Ссылка недоступна. Повторите загрузку.")
                schedule()
                return
            }
            do {
                defer { try? handle.close() }
                let header = try handle.read(upToCount: 64) ?? Data()
                guard header.range(of: Data("ftyp".utf8)) != nil else { throw APIError.badResponse }
                let file = folder.appendingPathComponent(items[i].id.uuidString).appendingPathExtension("mp4")
                try FileManager.default.moveItem(at: location, to: file)
                remember(file, task: downloadTask)
            } catch {
                fail(i, "Не удалось сохранить MP4. Проверьте свободное место и ссылку на серию.")
                schedule()
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                                 totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        MainActor.assumeIsolated {
            let value = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0
            progress(downloadTask, value: value, bytes: totalBytesWritten)
        }
    }

    nonisolated func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadTo location: URL) {
        MainActor.assumeIsolated { remember(location, task: assetDownloadTask) }
    }

    nonisolated func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL) {
        MainActor.assumeIsolated { remember(location, task: assetDownloadTask) }
    }

    nonisolated func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didLoad timeRange: CMTimeRange,
                                 totalTimeRangesLoaded loadedTimeRanges: [NSValue], timeRangeExpectedToLoad: CMTimeRange) {
        let total = timeRangeExpectedToLoad.duration.seconds
        guard total > 0, total.isFinite else { return }
        let loaded = loadedTimeRanges.reduce(0.0) { $0 + $1.timeRangeValue.duration.seconds }
        MainActor.assumeIsolated { progress(assetDownloadTask, value: loaded / total, bytes: assetDownloadTask.countOfBytesReceived) }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        MainActor.assumeIsolated {
            guard let i = index(for: task) else { return }
            if error == nil { complete(i) }
            else { fail(i, "Загрузка прервана. Проверьте сеть и доступность видео.") }
            schedule()
        }
    }

    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        MainActor.assumeIsolated {
            guard let key = session.configuration.identifier else { return }
            handlers.removeValue(forKey: key)?()
        }
    }
}
