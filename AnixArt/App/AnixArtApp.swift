// language: Swift 5.9, file: AnixArtApp.swift, target: iOS 16+
import SwiftUI

@main
struct AnixArtApp: App {
    @StateObject private var session = Session.shared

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
    @MainActor
    static func handle(_ url: URL, session: Session) {
        // anixart://release/123, https://anixart.tv/release/123, etc.
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        var pathParts: [String] = []
        if let host = url.host, url.scheme?.hasPrefix("http") == false {
            pathParts.append(host)
        }
        pathParts.append(contentsOf: url.pathComponents.filter { $0 != "/" })
        if let first = pathParts.first {
            switch first {
            case "release":
                if pathParts.count > 1, let id = Int(pathParts[1]) { session.pendingDeepLink = .release(id) }
            case "collection":
                if pathParts.count > 1, let id = Int(pathParts[1]) { session.pendingDeepLink = .collection(id) }
            case "profile":
                if pathParts.count > 1, let id = Int(pathParts[1]) { session.pendingDeepLink = .profile(id) }
            case "channel":
                if pathParts.count > 1, let id = Int(pathParts[1]) { session.pendingDeepLink = .channel(id) }
            case "article":
                if pathParts.count > 1, let id = Int(pathParts[1]) { session.pendingDeepLink = .article(id) }
            default:
                break
            }
        }
        _ = comps
    }
}
