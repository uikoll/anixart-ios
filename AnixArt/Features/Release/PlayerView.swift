import SwiftUI
import AVKit
import AVFoundation
import WebKit
import UIKit

struct PlayerRequest: Identifiable {
    let id = UUID()
    let releaseId: Int
    let sourceId: Int
    let typeId: Int
    let episodes: [Episode]
    let startIndex: Int
    let startPosition: Int
    var release: Release? = nil
    var downloadsAllowed = true
}

struct PlayerView: View {
    let request: PlayerRequest
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var session: Session
    @AppStorage("player_autoplay") private var autoplay = true
    @AppStorage("player_resume") private var resume = true
    @AppStorage("player_landscape") private var landscape = false
    @AppStorage("player_rate") private var speed = 1.0
    @AppStorage("player_max_height") private var maxHeight = 0

    @State private var index: Int
    @State private var generation = UUID()
    @State private var episode: Episode?
    @State private var loading = true
    @State private var error: String?
    @State private var lastPosition: Double = 0
    @State private var watchedSent = false
    @State private var webURL: URL?
    @State private var streams: [EpisodeStream] = []
    @State private var active: EpisodeStream?
    @State private var seekTo: Double?
    @State private var note: String?
    @State private var savedOrientation: UIInterfaceOrientationMask?

    init(request: PlayerRequest) {
        self.request = request
        _index = State(initialValue: request.startIndex)
    }

    private var currentEpisode: Episode? {
        request.episodes.indices.contains(index) ? request.episodes[index] : nil
    }

    private var title: String {
        request.release?.title ?? episode?.release?.title ?? request.episodes.first?.release?.title ?? "Релиз \(request.releaseId)"
    }

    private var episodeName: String {
        let name = episode?.name ?? currentEpisode?.name ?? ""
        return name.isEmpty ? "Серия \(currentEpisode?.position ?? 0)" : name
    }

    private var hasNext: Bool { index + 1 < request.episodes.count }

    var body: some View {
        VStack(spacing: 0) {
            controls
            ZStack {
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
                if active != nil, let segment = skippable {
                    VStack {
                        HStack {
                            Spacer()
                            Button { seekTo = Double(segment.end) } label: {
                                Label(segment.title.isEmpty ? "Пропустить" : "Пропустить · \(segment.title)", systemImage: "forward.fill")
                                    .font(.subheadline).padding(10).background(.black.opacity(0.75), in: Capsule())
                            }
                        }
                        Spacer()
                    }.padding()
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundColor(.white)
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .task(id: generation) { await loadCurrent() }
        .onAppear {
            if landscape, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }) {
                savedOrientation = scene.interfaceOrientation.isPortrait ? .portrait : .landscape
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape))
            }
        }
        .onChange(of: phase) { if $0 != .active { persistProgress() } }
        .onDisappear {
            persistProgress()
            if let savedOrientation, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }) {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: savedOrientation))
            }
        }
        .alert("Плеер", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) {
            Button("Хорошо", role: .cancel) {}
        } message: { Text(note ?? "") }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").frame(width: 40, height: 44)
            }.accessibilityLabel("Закрыть")
            VStack(alignment: .leading, spacing: 2) {
                Text(episodeName).font(.subheadline.bold()).lineLimit(1)
                Text(title).font(.caption).foregroundColor(.white.opacity(0.7)).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let episode, let stream = active ?? streams.first {
                Menu {
                    if active != nil {
                        Picker("Скорость", selection: $speed) {
                            ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0], id: \.self) { value in
                                Text(String(format: "%g×", value)).tag(value)
                            }
                        }
                        if streams.count > 1 {
                            Picker("Качество", selection: $active) {
                                ForEach(streams, id: \.self) { option in
                                    Text(option.label).tag(Optional(option))
                                }
                            }
                        }
                        if stream.hls {
                            Picker("Максимальное разрешение HLS", selection: $maxHeight) {
                                Text("Авто").tag(0)
                                ForEach([360, 480, 720, 1080, 1440, 2160], id: \.self) { h in
                                    Text(verbatim: "\(h)p").tag(h)
                                }
                            }
                        }
                        if webURL != nil {
                            Button("Плеер источника") { active = nil }
                        }
                    } else {
                        Button("Открыть в AVPlayer") { active = stream }
                    }
                    if request.downloadsAllowed && EpisodeStreams.allowsDownload(episode) {
                        Button {
                            let queued = DownloadStore.shared.enqueue(request: request, episode: episode, stream: stream, title: title)
                            note = queued ? "Серия добавлена в «Загрузки» в настройках." : "Эта серия уже есть в «Загрузках»."
                        } label: {
                            Label("Скачать · \(stream.label)", systemImage: "arrow.down.circle")
                        }
                    }
                    if let link = vlcURL(stream.url), UIApplication.shared.canOpenURL(link) {
                        Button("Открыть в VLC") { UIApplication.shared.open(link) }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3).frame(width: 40, height: 44)
                }.accessibilityLabel("Параметры плеера")
            }
            if hasNext {
                Button(action: goNext) {
                    Image(systemName: "forward.end.fill").frame(width: 40, height: 44)
                }.accessibilityLabel("Следующая серия")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
    }

    private func vlcURL(_ media: URL) -> URL? {
        var components = URLComponents(string: "vlc-x-callback://x-callback-url/stream")
        components?.queryItems = [URLQueryItem(name: "url", value: media.absoluteString)]
        return components?.url
    }

    private var skippable: EpisodeSegment? {
        episode?.segments.values.first { $0.isSkippable && Double($0.start) <= lastPosition && lastPosition < Double($0.end) }
    }

    @ViewBuilder private var content: some View {
        let key = generation
        if loading {
            ProgressView("Открываем серию…").tint(.white)
        } else if let error {
            VStack(spacing: 14) {
                Image(systemName: "exclamationmark.triangle").font(.largeTitle)
                Text(error).multilineTextAlignment(.center)
                Button("Повторить") { reload() }.buttonStyle(.bordered)
                if let url = webURL ?? episode.flatMap({ EpisodeStreams.webURL($0.url) }) {
                    Link("Открыть в Safari", destination: url)
                }
            }.padding()
        } else if let stream = active {
            AVPlayerContainer(asset: stream.asset, startTime: lastPosition, speed: speed, maxHeight: maxHeight, seekTo: $seekTo,
                              onTime: { seconds in
                guard key == generation, active == stream else { return }
                record(seconds: seconds)
            }, onEnd: {
                guard key == generation, active == stream else { return }
                finished()
            }, onFailure: {
                guard key == generation, active == stream else { return }
                active = nil
                if webURL == nil { self.error = "Не удалось воспроизвести видео" }
                streams = []
            }).id(stream)
        } else if let webURL {
            WebPlayerView(url: webURL, start: lastPosition, onProgress: { seconds, source in
                guard generation == key, active == nil else { return }
                record(seconds: seconds)
                if streams.isEmpty, let source, EpisodeStreams.direct(source) { streams = [EpisodeStream(url: source)] }
            }, onEnd: {
                if key == generation && active == nil { finished() }
            }, onFailure: {
                if key == generation && active == nil { self.error = "Страница плеера недоступна" }
            }).id(key)
        }
    }

    @MainActor private func loadCurrent() async {
        guard let ep = currentEpisode else {
            error = "Серия не найдена"
            loading = false
            return
        }
        let key = generation
        let sourceID = ep.sourceId > 0 ? ep.sourceId : request.sourceId
        do {
            let target: Episode
            do {
                target = try await APIClient.shared.episodeTarget(releaseId: request.releaseId, sourceId: sourceID, position: ep.position)
            } catch {
                // The embed page from the episode list is still playable when target resolution fails.
                guard ep.iframe else { throw error }
                target = ep
            }
            try Task.checkCancellation()
            guard let url = EpisodeStreams.webURL(target.url) ?? EpisodeStreams.webURL(ep.url) else { throw APIError.badResponse }
            let candidates = await EpisodeStreams.resolve(url)
            guard !Task.isCancelled, key == generation else { return }
            episode = target
            if resume, let saved = Prefs.playerResume(releaseId: request.releaseId), saved.position == ep.position {
                lastPosition = saved.seconds
            } else {
                lastPosition = index == request.startIndex ? Double(request.startPosition) : 0
            }
            if !EpisodeStreams.direct(url) {
                // iframe sources load through anixmirai.com/iframe?url=…; loading the raw page gives
                // the source's 404/"страницы не существует" stub.
                webURL = ep.iframe ? (EpisodeStreams.iframeEmbedURL(url) ?? url) : url
            } else if ep.iframe, let original = EpisodeStreams.webURL(ep.url), !EpisodeStreams.direct(original) {
                webURL = EpisodeStreams.iframeEmbedURL(original) ?? original
            }
            streams = candidates
            active = candidates.first
            loading = false
        } catch {
            guard !Task.isCancelled, key == generation else { return }
            loading = false
            self.error = errorMessage(error)
        }
    }

    private func record(seconds: Double) {
        guard seconds.isFinite, seconds >= 0, let ep = currentEpisode else { return }
        let elapsed = abs(lastPosition - seconds)
        lastPosition = seconds
        if seconds > 0 && !watchedSent {
            watchedSent = true
            let sourceID = ep.sourceId > 0 ? ep.sourceId : request.sourceId
            let defaults = UserDefaults.standard
            defaults.set(title, forKey: "last_release_title")
            defaults.set(episodeName, forKey: "last_episode_name")
            defaults.set(request.typeId, forKey: "watch_type_\(request.releaseId)")
            Prefs.setWatchProgress(releaseId: request.releaseId, sourceId: sourceID, position: ep.position)
            defaults.set(request.releaseId, forKey: "last_release_id")
            persistProgress()
            if session.isAuthorized {
                let profile = session.profileId
                Task {
                    guard session.isAuthorized && profile == session.profileId else { return }
                    _ = try? await APIClient.shared.episodeWatch(releaseId: request.releaseId, sourceId: sourceID, position: ep.position)
                    guard session.isAuthorized && profile == session.profileId else { return }
                    _ = try? await APIClient.shared.historyAdd(releaseId: request.releaseId, sourceId: sourceID, position: ep.position)
                }
            }
        } else if elapsed > 5 || seconds.truncatingRemainder(dividingBy: 10) < 1 {
            persistProgress()
        }
    }

    private func persistProgress() {
        guard watchedSent, let ep = currentEpisode else { return }
        Prefs.setPlayerResume(releaseId: request.releaseId, position: ep.position, seconds: resume ? lastPosition : 0)
    }

    private func finished() {
        lastPosition = 0
        persistProgress()
        if autoplay { goNext() }
    }

    private func goNext() {
        guard hasNext else { return }
        persistProgress()
        index += 1
        reload()
    }

    private func reload() {
        generation = UUID()
        watchedSent = false
        loading = true
        error = nil
        streams = []
        active = nil
        episode = nil
        webURL = nil
        seekTo = nil
    }
}

struct AVPlayerContainer: UIViewControllerRepresentable {
    let asset: AVURLAsset
    var startTime: Double = 0
    var speed: Double = 1
    var maxHeight: Int = 0
    @Binding var seekTo: Double?
    var onTime: (Double) -> Void = { _ in }
    var onEnd: () -> Void = {}
    var onFailure: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        let item = AVPlayerItem(asset: asset)
        let player = AVPlayer(playerItem: item)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        controller.player = player
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        context.coordinator.attach(player, item: item, owner: self)
        player.defaultRate = Float(speed)
        if startTime > 1 { player.seek(to: CMTime(seconds: startTime, preferredTimescale: 600)) }
        player.play()
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        guard let player = controller.player else { return }
        if context.coordinator.speed != speed {
            context.coordinator.speed = speed
            player.defaultRate = Float(speed)
            if player.rate > 0 { player.rate = Float(speed) }
        }
        let h = CGFloat(maxHeight)
        player.currentItem?.preferredMaximumResolution = CGSize(width: h * 16 / 9, height: h)
        if let seekTo {
            player.seek(to: CMTime(seconds: seekTo, preferredTimescale: 600))
            DispatchQueue.main.async { self.seekTo = nil }
        }
    }

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: Coordinator) {
        coordinator.detach()
        controller.player = nil
    }

    final class Coordinator {
        var speed: Double = 1
        private var player: AVPlayer?
        private var periodic: Any?
        private var status: NSKeyValueObservation?
        private var notifications: [NSObjectProtocol] = []

        func attach(_ player: AVPlayer, item: AVPlayerItem, owner: AVPlayerContainer) {
            self.player = player
            self.speed = owner.speed
            periodic = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 600), queue: .main) { [weak self] time in
                guard self?.player != nil, time.seconds.isFinite else { return }
                owner.onTime(time.seconds)
            }
            let center = NotificationCenter.default
            notifications = [
                center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
                    guard self?.player != nil else { return }
                    self?.player?.seek(to: .zero)
                    owner.onEnd()
                },
                center.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in
                    if self?.player != nil { owner.onFailure() }
                }
            ]
            status = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
                if item.status == .failed {
                    DispatchQueue.main.async { [weak self] in
                        if self?.player != nil { owner.onFailure() }
                    }
                }
            }
        }

        func detach() {
            if let periodic { player?.removeTimeObserver(periodic) }
            periodic = nil
            status?.invalidate()
            status = nil
            notifications.forEach { NotificationCenter.default.removeObserver($0) }
            notifications = []
            player?.pause()
            player = nil
        }
        deinit { detach() }
    }
}

struct WebPlayerView: UIViewRepresentable {
    let url: URL
    let start: Double
    let onProgress: (Double, URL?) -> Void
    let onEnd: () -> Void
    let onFailure: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(owner: self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        // Observe the page's actual HTML5 player in an isolated content world.
        let script = """
        (() => {
          let last = -1;
          let resumed = false;
          const start = \(start.isFinite ? max(0, start) : 0);
          function update(event) {
            const video = event.target;
            if (!(video instanceof HTMLVideoElement) || video.mediaKeys || video.duration < 60) return;
            if (event.type === "playing" && !resumed && Number.isFinite(video.duration)) {
              resumed = true;
              if (start > 1 && start < video.duration - 5) video.currentTime = start;
            }
            const seconds = Math.floor(video.currentTime);
            if (event.type === "timeupdate" && seconds === last) return;
            last = seconds;
            window.webkit.messageHandlers.playback.postMessage({
              time: seconds, ended: video.ended, src: video.currentSrc
            });
          }
          ["playing", "timeupdate", "ended"].forEach(type => document.addEventListener(type, update, true));
        })();
        """
        config.userContentController.add(context.coordinator, contentWorld: .defaultClient, name: "playback")
        // Inject into subframes too: the iframe proxy embeds the actual player (Kodik etc.) as a child frame,
        // so the <video> element lives there and top-document listeners would never see its events.
        config.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .defaultClient))
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.customUserAgent = EpisodeStreams.userAgent
        // Some embeds reject requests without a matching Referer; playback audio should ignore the silent switch.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        var request = URLRequest(url: url)
        request.setValue(url.absoluteString, forHTTPHeaderField: "Referer")
        webView.load(request)
        return webView
    }

    // Identity changes with the episode. Never reload redirects on progress updates.
    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "playback", contentWorld: .defaultClient)
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.stopLoading()
        webView.pauseAllMediaPlayback()
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        let owner: WebPlayerView
        init(owner: WebPlayerView) { self.owner = owner }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if !message.frameInfo.isMainFrame {
                // Subframe playback is tracked only inside AnixArt's own iframe wrapper (anixmirai.com/iframe).
                guard owner.url.host?.lowercased().hasSuffix("anixmirai.com") == true else { return }
            }
            guard let values = message.body as? [String: Any],
                  let time = values["time"] as? Double, time.isFinite, time >= 0, time < 86400 else { return }
            owner.onProgress(time, EpisodeStreams.webURL(values["src"] as? String ?? ""))
            if values["ended"] as? Bool == true { owner.onEnd() }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { owner.onFailure() }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { owner.onFailure() }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            owner.onFailure()
        }

        private func sameHost(_ lhs: URL?, _ rhs: URL?) -> Bool {
            guard let a = lhs?.host?.lowercased(), let b = rhs?.host?.lowercased() else { return false }
            return a == b
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let target = navigationAction.request.url else { decisionHandler(.cancel); return }
            let scheme = target.scheme?.lowercased() ?? ""
            if !["http", "https", "about", "blob", "data"].contains(scheme) {
                decisionHandler(.cancel)
                if UIApplication.shared.canOpenURL(target) { UIApplication.shared.open(target) }
                return
            }
            if navigationAction.navigationType == .linkActivated && !sameHost(target, owner.url) {
                decisionHandler(.cancel)
                if UIApplication.shared.canOpenURL(target) { UIApplication.shared.open(target) }
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let target = navigationAction.request.url {
                if sameHost(target, owner.url) {
                    webView.load(URLRequest(url: target))
                } else if UIApplication.shared.canOpenURL(target) {
                    UIApplication.shared.open(target)
                }
            }
            return nil
        }
    }
}
