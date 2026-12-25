// language: Swift 5.9, file: PlayerView.swift, target: iOS 16+
import SwiftUI
import AVKit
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
}

struct PlayerView: View {
    let request: PlayerRequest
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: Session
    @State private var index: Int
    @State private var episode: Episode?
    @State private var loading = true
    @State private var error: String?
    @State private var lastPosition: Double = 0
    @State private var watchedSent = false
    @State private var webURL: URL?

    init(request: PlayerRequest) {
        self.request = request
        _index = State(initialValue: request.startIndex)
    }

    private var currentEpisode: Episode? {
        guard index >= 0, index < request.episodes.count else { return nil }
        return request.episodes[index]
    }

    private var hasNext: Bool { index + 1 < request.episodes.count }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            content
                .ignoresSafeArea()

            // top overlay
            VStack {
                HStack(spacing: 12) {
                    Button {
                        closeAndPersist()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(Color.black.opacity(0.5)))
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(episode?.name ?? "Серия \(currentEpisode?.position ?? 0)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        if let rel = episode?.release ?? request.episodes.first?.release {
                            Text(rel.title).font(.system(size: 11)).foregroundColor(.white.opacity(0.7)).lineLimit(1)
                        }
                    }
                    Spacer()
                    if hasNext {
                        Button {
                            goNext()
                        } label: {
                            HStack(spacing: 4) {
                                Text("Следующая").font(.system(size: 12, weight: .medium))
                                Image(systemName: "forward.end.fill").font(.system(size: 12))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 12).frame(height: 36)
                            .background(Capsule().fill(Color.black.opacity(0.5)))
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                Spacer()
            }
        }
        .statusBarHidden(true)
        .task(id: index) { await loadCurrent() }
        .onDisappear { persistProgress() }
    }

    @ViewBuilder
    private var content: some View {
        if loading {
            VStack(spacing: 14) {
                ProgressView().tint(.white).scaleEffect(1.3)
                Text("Открываем серию...").font(.system(size: 14)).foregroundColor(.white.opacity(0.75))
            }
        } else if let error {
            VStack(spacing: 14) {
                Image(systemName: "exclamationmark.triangle").font(.system(size: 34)).foregroundColor(.white.opacity(0.7))
                Text("Ошибка").font(.system(size: 18, weight: .semibold)).foregroundColor(.white)
                Text(error).font(.system(size: 14)).foregroundColor(.white.opacity(0.7)).multilineTextAlignment(.center).padding(.horizontal, 30)
                HStack(spacing: 10) {
                    Button("Повторить") { Task { await loadCurrent() } }
                        .font(.system(size: 15, weight: .semibold)).foregroundColor(.black)
                        .padding(.horizontal, 20).frame(height: 44).background(Capsule().fill(.white))
                    Button("Выйти") { closeAndPersist() }
                        .font(.system(size: 15, weight: .semibold)).foregroundColor(.white)
                        .padding(.horizontal, 20).frame(height: 44).background(Capsule().fill(Color.white.opacity(0.16)))
                }
            }
        } else if let episode {
            if episode.isDirectVideo, let url = URL(string: episode.url) {
                AVPlayerContainer(url: url, startTime: lastPosition) { t in
                    lastPosition = t
                }
            } else if let webURL {
                WebPlayerView(url: webURL)
            } else {
                VStack(spacing: 10) {
                    Text("Не удалось открыть видео").foregroundColor(.white)
                    if let url = URL(string: episode.url) {
                        Button("Открыть в Safari") { UIApplication.shared.open(url) }
                            .foregroundColor(.white)
                    }
                }
            }
        }
    }

    private func loadCurrent() async {
        guard let ep = currentEpisode else {
            error = "Серия не найдена"
            loading = false
            return
        }
        loading = true
        error = nil
        webURL = nil
        watchedSent = false
        // resume position for the very first opened episode
        if index == request.startIndex {
            if let pr = Prefs.playerResume(releaseId: request.releaseId), pr.position == ep.position {
                lastPosition = pr.seconds
            } else {
                lastPosition = 0
            }
        } else {
            lastPosition = 0
        }
        do {
            let target = try await APIClient.shared.episodeTarget(releaseId: request.releaseId, sourceId: ep.sourceId != 0 ? ep.sourceId : request.sourceId, position: ep.position)
            episode = target
            if target.iframe {
                if let url = URL(string: target.url) {
                    webURL = url
                } else {
                    error = "Некорректная ссылка на видео"
                }
            }
            loading = false
            markWatched(target)
        } catch {
            loading = false
            self.error = errorMessage(error)
        }
    }

    private func markWatched(_ target: Episode) {
        guard !watchedSent else { return }
        watchedSent = true
        Prefs.setWatchProgress(releaseId: request.releaseId, sourceId: request.sourceId, position: target.position)
        Task {
            _ = try? await APIClient.shared.episodeWatch(releaseId: request.releaseId, sourceId: request.sourceId, position: target.position)
            _ = try? await APIClient.shared.historyAdd(releaseId: request.releaseId, sourceId: request.sourceId, position: target.position)
        }
    }

    private func persistProgress() {
        guard let ep = episode ?? currentEpisode else { return }
        let pos = Int(lastPosition)
        if pos > 5 {
            Prefs.setPlayerResume(releaseId: request.releaseId, position: ep.position, seconds: lastPosition)
            Task {
                _ = try? await APIClient.shared.historyAdd(releaseId: request.releaseId, sourceId: request.sourceId, position: ep.position)
            }
        }
    }

    private func goNext() {
        guard hasNext else { return }
        persistProgress()
        index += 1
    }

    private func closeAndPersist() {
        persistProgress()
        dismiss()
    }
}

// MARK: - AVPlayer

struct AVPlayerContainer: UIViewControllerRepresentable {
    let url: URL
    let startTime: Double
    let onTime: (Double) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onTime: onTime) }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        let player = AVPlayer(url: url)
        vc.player = player
        vc.allowsPictureInPicturePlayback = true
        vc.canStartPictureInPictureAutomaticallyFromInline = true
        context.coordinator.attach(player: player)
        if startTime > 1 {
            player.seek(to: CMTime(seconds: startTime, preferredTimescale: 600)) { _ in
                player.play()
            }
        } else {
            player.play()
        }
        return vc
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        if let player = uiViewController.player, let item = player.currentItem, let assetURL = (item.asset as? AVURLAsset)?.url, assetURL != url {
            let newPlayer = AVPlayer(url: url)
            uiViewController.player = newPlayer
            context.coordinator.attach(player: newPlayer)
            newPlayer.play()
        }
    }

    final class Coordinator {
        let onTime: (Double) -> Void
        private var timeObserver: Any?
        private weak var player: AVPlayer?

        init(onTime: @escaping (Double) -> Void) { self.onTime = onTime }

        func attach(player: AVPlayer) {
            if let old = timeObserver, let oldPlayer = self.player {
                oldPlayer.removeTimeObserver(old)
            }
            self.player = player
            let interval = CMTime(seconds: 2, preferredTimescale: 600)
            timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
                guard let self else { return }
                if time.seconds.isFinite && time.seconds > 0 { self.onTime(time.seconds) }
            }
        }

        deinit {
            if let ob = timeObserver, let p = player { p.removeTimeObserver(ob) }
        }
    }
}

// MARK: - WKWebView player

struct WebPlayerView: UIViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.scrollView.isScrollEnabled = false
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if webView.url != url, !webView.isLoading {
            webView.load(URLRequest(url: url))
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
            }
            return nil
        }
    }
}
