import Foundation
import AVFoundation

struct EpisodeStream: Hashable {
    let url: URL
    var height = 0
    var hls: Bool { url.pathExtension.lowercased() == "m3u8" }
    var label: String { height > 0 ? "\(height)p" : hls ? "Авто · HLS" : "MP4" }

    var asset: AVURLAsset {
        AVURLAsset(url: url, options: [AVURLAssetHTTPUserAgentKey: EpisodeStreams.userAgent])
    }
}

/// Only links explicitly exposed by the source. Keep iframe playback as a fallback.
enum EpisodeStreams {
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.0 Mobile/15E148 Safari/604.1"

    static func webURL(_ string: String, relativeTo base: URL? = nil) -> URL? {
        let cleaned = string.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\/"#, with: "/")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: #"\u0026"#, with: "&")
        guard !cleaned.isEmpty, let url = URL(string: cleaned.hasPrefix("//") ? "https:" + cleaned : cleaned, relativeTo: base)?.absoluteURL,
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.user == nil, url.password == nil, url.host != nil else { return nil }
        return url
    }

    static func direct(_ url: URL) -> Bool {
        ["m3u8", "mp4", "m4v"].contains(url.pathExtension.lowercased())
    }

    static func allowsDownload(_ episode: Episode) -> Bool {
        guard episode.source?.isDownloadDisabled != true, let host = webURL(episode.url)?.host?.lowercased() else { return false }
        let blocked = ["mail.ru", "anilibria.tv", "anilibria.top", "anilib.one", "libria.fun", "rutube.ru", "ok.ru"]
        return !blocked.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    static func resolve(_ url: URL, wifiOnly: Bool = false) async -> [EpisodeStream] {
        if direct(url) { return [EpisodeStream(url: url)] }
        guard let host = url.host?.lowercased() else { return [] }
        let params = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func query(_ name: String) -> String? { params.first(where: { $0.name == name })?.value }
        func metadata(_ endpoint: URL, referer: String? = nil) async throws -> Data {
            var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 6)
            request.allowsCellularAccess = !wifiOnly
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            request.setValue(referer, forHTTPHeaderField: "Referer")
            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  response.expectedContentLength < 2_000_000 else { throw APIError.badResponse }
            var body = Data()
            for try await byte in bytes {
                if body.count >= 2_000_000 { throw APIError.badResponse }
                body.append(byte)
            }
            return body
        }
        func stream(_ path: String, height: Int = 0) -> EpisodeStream? {
            guard let media = webURL(path, relativeTo: url), direct(media) else { return nil }
            return EpisodeStream(url: media, height: height)
        }
        let heights = [2160, 1440, 1080, 720, 480, 360, 240]
        do {
            switch host {
            case "kodik.cc", "kodik.info", "aniqit.com", "kodikplayer.com":
                // Use a partner identifier supplied by the source or by this build's operator.
                if let partner = query("p") ?? (Bundle.main.object(forInfoDictionaryKey: "KodikPartnerID") as? String),
                   !partner.isEmpty, query("d") != nil, query("s") != nil,
                   var api = URLComponents(string: "https://kodikres.com/api/video-links") {
                    let signed = params.filter { ["d", "s", "ip"].contains($0.name) }
                    api.queryItems = [URLQueryItem(name: "p", value: partner),
                                      URLQueryItem(name: "link", value: "//\(host)\(url.path)")] + signed
                    guard let endpoint = api.url else { return [] }
                    let data = try await metadata(endpoint)
                    let json = try JSON.parse(data)
                    return heights.compactMap { h in
                        let quality = json["\(h)"]
                        let src = quality.str("src", quality[0].str("src"))
                        return stream(src, height: h)
                    }
                }
                return []
            case "anilibria.tv", "new.anilib.one", "anixart.libria.fun", "anilibria.top":
                guard let id = Int(query("id") ?? ""), let number = Int(query("ep") ?? ""),
                      let api = URL(string: "https://anilibria.top/api/v1/anime/releases/\(id)") else { return [] }
                let data = try await metadata(api)
                let json = try JSON.parse(data)
                guard let ep = json.arr("episodes").first(where: { $0.int("ordinal") == number }) else { return [] }
                return heights.compactMap { stream(ep.str("hls_\($0)"), height: $0) }
            case "rutube.ru", "www.rutube.ru":
                guard let id = url.pathComponents.first(where: { $0.count == 32 && $0.allSatisfy(\.isHexDigit) }),
                      var api = URLComponents(string: "https://rutube.ru/api/play/options/\(id)/?no_404=true&referer&pver=v2") else { return [] }
                if let value = query("p") { api.queryItems?.append(URLQueryItem(name: "p", value: value)) }
                guard let endpoint = api.url else { return [] }
                let data = try await metadata(endpoint, referer: "https://rutube.ru/")
                let json = try JSON.parse(data)
                guard !json["detail"].exists, !json["live_streams"]["hls"].exists,
                      let video = stream(json["video_balancer"].str("m3u8")) else { return [] }
                return [video]
            case "video.sibnet.ru", "sovetromantica.com", "secvideo1.online", "csst.online", "sstrge.online",
                 "studiomir.club", "api.studiomir.club", "myvi.top", "www.myvi.top":
                let data = try await metadata(url)
                let html = String(decoding: data, as: UTF8.self)
                var options = embeddedSources(html, base: url)
                if host == "video.sibnet.ru", let first = options.first, first.url.host == host {
                    var head = URLRequest(url: first.url, timeoutInterval: 5)
                    head.allowsCellularAccess = !wifiOnly
                    head.httpMethod = "HEAD"
                    head.setValue(url.absoluteString, forHTTPHeaderField: "Referer")
                    head.setValue(userAgent, forHTTPHeaderField: "User-Agent")
                    if let response = try? await URLSession.shared.data(for: head).1,
                       let final = response.url, direct(final) { options = [EpisodeStream(url: final)] }
                }
                return options
            default:
                return []
            }
        } catch { return [] }
    }

    static func embeddedSources(_ html: String, base: URL) -> [EpisodeStream] {
        let text = html.replacingOccurrences(of: #"\/"#, with: "/")
        let pattern = #"(?i)(?:\[(\d{3,4})p\]|(?:\bsrc|\bfile)["']?\s*[:=]\s*["'])([^"'\s,\[\]]+?\.(?:mp4|m3u8)(?:\?[^"'\s,\[\]]*)?)(?=["',\s]|$)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var seen = Set<URL>()
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match -> EpisodeStream? in
            guard let range = Range(match.range(at: 2), in: text),
                  let url = webURL(String(text[range]), relativeTo: base), direct(url), seen.insert(url).inserted else { return nil }
            let height = Range(match.range(at: 1), in: text).flatMap { Int(text[$0]) } ?? 0
            return EpisodeStream(url: url, height: height)
        }.sorted { $0.height > $1.height }
    }
}
