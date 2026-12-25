// language: Swift 5.9, file: AnixArtApp.swift, target: iOS 16+
import SwiftUI

@main
struct AnixArtApp: App {
    @StateObject private var session = Session.shared
    @UIApplicationDelegateAdaptor(DownloadAppDelegate.self) private var downloadDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .onOpenURL { url in
                    DeepLink.handle(url, session: session)
                }
        }
    }
}

enum DeepLink {
    private static let domains = ["anixart.tv", "anixart.app", "anixartapp.com", "anixart-app.com"]

    private static func parts(_ url: URL) -> [String] {
        guard let host = url.host?.lowercased(), url.port == nil,
              url.user == nil, url.password == nil else { return [] }
        let path = url.pathComponents.filter { $0 != "/" }
        if url.scheme?.lowercased() == "anixart" { return [host] + path }
        guard url.scheme?.lowercased() == "https",
              domains.contains(where: { host == $0 || host == "mirror." + $0 }) else { return [] }
        return path
    }

    static func qrKey(_ url: URL) -> String? {
        guard parts(url) == ["sign-in", "qr"], url.fragment == nil,
              let params = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let keys = params.queryItems?.filter({ $0.name == "key" }),
              keys.count == 1, let key = keys.first?.value, (1...512).contains(key.utf8.count),
              key.utf8.allSatisfy({ (33...126).contains($0) }) else { return nil }
        return key
    }

    @MainActor
    static func handle(_ url: URL, session: Session) {
        if let key = qrKey(url) {
            session.pendingDeepLink = .qrLogin(key)
            return
        }
        let path = parts(url)
        guard path.count >= 2, let id = Int(path[1]), id > 0 else { return }
        switch path[0] {
        case "release": session.pendingDeepLink = .release(id)
        case "collection": session.pendingDeepLink = .collection(id)
        case "profile": session.pendingDeepLink = .profile(id)
        case "channel": session.pendingDeepLink = .channel(id)
        case "article": session.pendingDeepLink = .article(id)
        default: break
        }
    }
}
