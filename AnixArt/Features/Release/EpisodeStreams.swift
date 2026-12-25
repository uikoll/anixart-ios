// language: Swift 5.9, file: EpisodeStreams.swift, target: iOS 16+
import Foundation
import AVFoundation

struct EpisodeStream: Hashable {
    let url: URL
    var height = 0
    var referer: String? = nil
    var hls: Bool { url.pathExtension.lowercased() == "m3u8" }
    var label: String { height > 0 ? "\(height)p" : hls ? "Авто · HLS" : "MP4" }

    var httpHeaders: [String: String] {
        var headers: [String: String] = ["User-Agent": EpisodeStreams.playerUA]
        if let referer { headers["Referer"] = referer }
        return headers
    }

    /// String keys on purpose: `AVURLAssetHTTPHeaderFieldsKey` / `AVURLAssetHTTPUserAgentKey` are not
    /// exposed as Swift constants on every SDK, but the asset loader reads these exact option names.
    func assetOptions(wifiOnly: Bool = false) -> [String: Any] {
        [
            "AVURLAssetHTTPHeaderFieldsKey": httpHeaders,
            "AVURLAssetHTTPUserAgentKey": EpisodeStreams.playerUA,
            "AVURLAssetAllowsCellularAccessKey": !wifiOnly
        ]
    }

    var asset: AVURLAsset {
        AVURLAsset(url: url, options: assetOptions())
    }
}

/// Resolves direct / HLS links from the episode page URL using the same parsers as the Android app.
/// Anything unknown returns [] — the player falls back to the source web page in WKWebView.
enum EpisodeStreams {
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.0 Mobile/15E148 Safari/604.1"
    static let parserUA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/86.0.4240.198 Safari/537.36"
    static let playerUA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/96.0.4664.45 Safari/537.36"
    static let kodikPartner = "56a768d08f43091901c44b54fe970049"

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

    /// AnixArt's iframe proxy (`IFRAME_EMBED_URL`): raw embed pages refuse to load outside it (they answer
    /// "Извините, но данной страницы не существует"), so iframe sources are wrapped as `/iframe?url=<encoded>`.
    static func iframeEmbedURL(_ target: URL) -> URL? {
        let encoded = target.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        guard !encoded.isEmpty else { return nil }
        return URL(string: "https://anixmirai.com/iframe?url=" + encoded)
    }

    static func allowsDownload(_ episode: Episode) -> Bool {
        guard episode.source?.isDownloadDisabled != true, let host = webURL(episode.url)?.host?.lowercased() else { return false }
        // Mail.ru, AniLibria, RuTube and OK.ru forbid downloading in the original app.
        let blocked = ["mail.ru", "anilibria.tv", "anilibria.top", "anilibria.one", "anilib.one", "libria.fun", "rutube.ru", "ok.ru"]
        return !blocked.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    static func resolve(_ url: URL, wifiOnly: Bool = false) async -> [EpisodeStream] {
        if direct(url) {
            var stream = EpisodeStream(url: url)
            stream.referer = url.absoluteString
            return [stream]
        }
        guard let host = url.host?.lowercased() else { return [] }
        let params = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func query(_ name: String) -> String? { params.first(where: { $0.name == name })?.value }

        func fetch(_ endpoint: URL, referer: String? = nil, method: String = "GET", headers: [String: String] = [:]) async throws -> Data {
            var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
            request.httpMethod = method
            request.allowsCellularAccess = !wifiOnly
            request.setValue(parserUA, forHTTPHeaderField: "User-Agent")
            request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
            if let referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
            for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { throw APIError.badResponse }
            return data
        }

        func stream(_ path: String, height: Int = 0, referer: String? = nil) -> EpisodeStream? {
            guard let media = webURL(path, relativeTo: url), direct(media) else { return nil }
            var s = EpisodeStream(url: media, height: height)
            s.referer = referer
            return s
        }

        let heights = [2160, 1440, 1080, 720, 480, 360, 240]
        let pageReferer = url.absoluteString

        do {
            switch host {
            case "kodik.cc", "kodik.info", "aniqit.com", "kodikplayer.com", "kodik.biz", "kodik.vip":
                return try await kodik(url, heights: heights, fetch: fetch, stream: stream, pageReferer: pageReferer)

            case "anilibria.tv", "new.anilib.one", "anixart.libria.fun", "anilibria.top", "anilibria.one":
                if let id = query("id").flatMap({ Int($0) }), let number = query("ep").flatMap({ Int($0) }),
                   let api = URL(string: "https://anilibria.top/api/v1/anime/releases/\(id)"),
                   let data = try? await fetch(api), let json = try? JSON.parse(data),
                   let ep = json.arr("episodes").first(where: { $0.int("ordinal") == number }) {
                    let hls: [EpisodeStream] = [1080, 720, 480].compactMap { h in
                        let src = ep.str("hls_\(h)")
                        return src.isEmpty ? nil : stream(src, height: h, referer: pageReferer)
                    }
                    if !hls.isEmpty { return hls }
                }
                // Fallback: the page embeds per-episode "s<N>": { ... "file": "[720p]url,[480p]url" }.
                guard let pageData = try? await fetch(url, referer: pageReferer) else { return [] }
                let pageHTML = String(decoding: pageData, as: UTF8.self)
                    .replacingOccurrences(of: #"\/"#, with: "/")
                    .replacingOccurrences(of: #"\u0026"#, with: "&")
                let episodeKey = "\"s\(query("ep") ?? "1")\""
                let segment: String
                if let range = pageHTML.range(of: episodeKey) { segment = String(pageHTML[range.lowerBound...]) }
                else { segment = pageHTML }
                for file in allCaptures(segment, #""file"\s*:\s*"(.*?)""#) {
                    let found = parseFileList(file, url: url, pageReferer: pageReferer)
                    if !found.isEmpty { return found }
                }
                return htmlSources(segment, url: url, pageReferer: pageReferer)

            case "rutube.ru", "www.rutube.ru":
                let parts = url.pathComponents
                guard let id = parts.first(where: { $0.count == 32 && $0.allSatisfy(\.isHexDigit) }),
                      var api = URLComponents(string: "https://rutube.ru/api/play/options/\(id)/?no_404=true&referer&pver=v2") else { return [] }
                if let value = query("p") { api.queryItems?.append(URLQueryItem(name: "p", value: value)) }
                guard let endpoint = api.url else { return [] }
                let data = try await fetch(endpoint, referer: "https://rutube.ru/")
                let json = try JSON.parse(data)
                if json["detail"].exists && !json["detail"].isNull { return [] }
                let liveHLS = json["live_streams"]["hls"]
                if let liveString = liveHLS.stringValue, !liveString.isEmpty { return [] }
                if let liveArray = liveHLS.arrayValue, !liveArray.isEmpty { return [] }
                let balancer = json["video_balancer"].str("m3u8")
                guard !balancer.isEmpty, let m3u8 = webURL(balancer, relativeTo: url) else { return [] }
                let playlist = String(decoding: try await fetch(m3u8, referer: "https://rutube.ru/"), as: UTF8.self)
                var variants: [(bw: Int, stream: EpisodeStream)] = []
                let lines = playlist.components(separatedBy: .newlines)
                var pendingWidth = 0
                var pendingHeight = 0
                var pendingBw = 0
                for raw in lines {
                    let line = raw.trimmingCharacters(in: .whitespaces)
                    if line.hasPrefix("#EXT-X-STREAM-INF") {
                        pendingBw = Int(line.components(separatedBy: "BANDWIDTH=").dropFirst().first?.components(separatedBy: CharacterSet.decimalDigits.inverted).first ?? "0") ?? 0
                        if let res = line.components(separatedBy: "RESOLUTION=").dropFirst().first?.components(separatedBy: CharacterSet(charactersIn: "x,")).prefix(2), res.count == 2 {
                            pendingWidth = Int(res[res.startIndex]) ?? 0
                            pendingHeight = Int(res[res.index(after: res.startIndex)]) ?? 0
                        } else {
                            pendingWidth = 0
                            pendingHeight = 0
                        }
                    } else if !line.isEmpty && !line.hasPrefix("#") {
                        if let variant = webURL(line, relativeTo: m3u8) {
                            let maxSide = max(pendingWidth, pendingHeight)
                            let h: Int
                            switch maxSide {
                            case 3840...: h = 2160
                            case 2560..<3840: h = 1440
                            case 1920..<2560: h = 1080
                            case 1280..<1920: h = 720
                            case 854..<1280: h = 480
                            case 640..<854: h = 360
                            default: h = 0
                            }
                            var s = EpisodeStream(url: variant, height: h)
                            s.referer = "https://rutube.ru/"
                            variants.append((pendingBw, s))
                        }
                        pendingWidth = 0
                        pendingHeight = 0
                        pendingBw = 0
                    }
                }
                if variants.isEmpty {
                    var s = EpisodeStream(url: m3u8)
                    s.referer = "https://rutube.ru/"
                    return [s]
                }
                return variants.sorted { $0.bw > $1.bw }.map(\.stream)

            case "video.sibnet.ru":
                let data = try await fetch(url, referer: pageReferer)
                let html = String(decoding: data, as: UTF8.self)
                return try await sibnet(html, url: url, fetch: fetch, pageReferer: pageReferer)

            case "sovetromantica.com":
                let data = try await fetch(url, referer: pageReferer)
                let html = String(decoding: data, as: UTF8.self)
                guard let file = firstCapture(html, #""file"\s*:\s*"(.*?)""#), let master = webURL(file, relativeTo: url) else { return [] }
                let text = String(decoding: try await fetch(master, referer: pageReferer), as: UTF8.self)
                var out: [EpisodeStream] = []
                let lines = text.components(separatedBy: .newlines)
                for line in lines where line.contains("RESOLUTION=") {
                    guard let h = firstCapture(line, #"RESOLUTION=.*x(\d+)"#).flatMap({ Int($0) }) else { continue }
                    if let rawPath = lines.drop(while: { $0 != line }).dropFirst().first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty && !$0.hasPrefix("#") }),
                       let media = webURL(rawPath.trimmingCharacters(in: .whitespaces), relativeTo: master), direct(media) {
                        var s = EpisodeStream(url: media, height: h)
                        s.referer = pageReferer
                        out.append(s)
                    }
                }
                if out.isEmpty {
                    var s = EpisodeStream(url: master)
                    s.referer = pageReferer
                    out = [s]
                }
                return out

            case "www.myvi.top", "myvi.top":
                let data = try await fetch(url, referer: pageReferer)
                let html = String(decoding: data, as: UTF8.self)
                guard let raw = firstCapture(html, #"CreatePlayer\("v=(.*?)\\u0026"#) else { return [] }
                let decoded = raw.removingPercentEncoding ?? raw
                let cleaned = decoded.replacingOccurrences(of: #"\/"#, with: "/").replacingOccurrences(of: #"\u0026"#, with: "&")
                guard let media = webURL(cleaned, relativeTo: url), direct(media) else { return [] }
                var s = EpisodeStream(url: media, height: 0)
                s.referer = pageReferer
                return [s]

            case "secvideo1.online", "csst.online", "sstrge.online", "allvideo.pro":
                return await fallbackHtml(url, fetch: fetch, referer: pageReferer)

            case "studiomir.club", "api.studiomir.club":
                guard let ani = query("ani") ?? firstCapture(url.absoluteString, #"ani=(\d+)"#), let ep = query("ep").flatMap({ Int($0) }),
                      let api = URL(string: "https://api.studiomir.club/api?ani=\(ani)&apikey=80b2d3e9c4ff27eb2e924c4d38f7daec") else {
                    return await fallbackHtml(url, fetch: fetch, referer: pageReferer)
                }
                guard let data = try? await fetch(api), let json = try? JSON.parse(data) else { return [] }
                let players = json[0]["players"]
                let tsm = players["tsm"].arrayValue ?? []
                let entry = tsm.first(where: { $0.int("episode") == ep && $0.str("type") == "TV" })
                    ?? tsm.first(where: { $0.int("episode") == ep && $0.str("type") != "TR" })
                guard let entry else { return [] }
                var out: [EpisodeStream] = []
                let hls = entry["hls"]
                for h in [2160, 1080, 720] {
                    if let s = stream(hls.str("hls_\(h)"), height: h, referer: pageReferer) { out.append(s) }
                }
                if out.isEmpty, let urlStr = entry.optStr("url"), var s = stream(urlStr, height: 0, referer: pageReferer) {
                    s.referer = pageReferer
                    out.append(s)
                }
                return out

            case "vkvideo.ru", "vk.com", "m.vk.com", "www.vk.com":
                return try await vkVideo(url, fetch: fetch, stream: stream, pageReferer: pageReferer)

            default:
                return []
            }
        } catch {
            return []
        }
    }

    // MARK: Kodik

    private static func kodik(_ url: URL, heights: [Int], fetch: (URL, String?, String, [String: String]) async throws -> Data, stream: (String, Int, String?) -> EpisodeStream?, pageReferer: String) async throws -> [EpisodeStream] {
        let absolute = url.absoluteString
        // Kodik signed URLs look like ...?d=2026122522&s=<sig>&ip=<ip>
        guard let range = absolute.range(of: "d=") else { return [] }
        var link = String(absolute[..<range.lowerBound])
        while link.hasSuffix("?") || link.hasSuffix("&") { link.removeLast() }
        if link.hasPrefix("https://") { link = "//" + link.dropFirst("https://".count) }
        else if link.hasPrefix("http://") { link = "//" + link.dropFirst("http://".count) }
        let rest = String(absolute[range.upperBound...])
        let pieces = rest.split(separator: "&", omittingEmptySubsequences: true).map(String.init)
        guard let datePart = pieces.first, !datePart.isEmpty,
              var api = URLComponents(string: "https://kodikres.com/api/video-links") else { return [] }
        var items = [
            URLQueryItem(name: "p", value: kodikPartner),
            URLQueryItem(name: "link", value: link),
            URLQueryItem(name: "d", value: datePart)
        ]
        for piece in pieces.dropFirst() {
            if let eq = piece.firstIndex(of: "=") {
                let key = String(piece[..<eq])
                let value = String(piece[piece.index(after: eq)...])
                if !key.isEmpty { items.append(URLQueryItem(name: key, value: value)) }
            }
        }
        api.queryItems = items
        guard let endpoint = api.url else { return [] }
        let data = try await fetch(endpoint, "https://kodikplayer.com/", "GET", [:])
        let json = try JSON.parse(data)
        // kodikres answers {"links":{"360":{"Src":"//cdn/…/360.mp4:hls:manifest.m3u8","Type":"application/x-mpegURL"}, …}}.
        // Older mirrors returned the quality map at the top level with lowercase "src"; accept both shapes.
        let links: JSON = json["links"].objectValue != nil ? json["links"] : json
        return heights.compactMap { h in
            let quality = links["\(h)"]
            var src = quality.str("Src", quality.str("src", quality[0].str("Src", quality[0].str("src"))))
            guard !src.isEmpty else { return nil }
            // Legacy maps point at the media playlist; primary ones already use the master manifest.
            if src.contains(":hls:hls.m3u8") {
                src = src.replacingOccurrences(of: ":hls:hls.m3u8", with: ":hls:manifest.m3u8")
            }
            return stream(src, h, pageReferer)
        }
    }

    // MARK: VK Video

    private static func vkVideo(_ url: URL, fetch: (URL, String?, String, [String: String]) async throws -> Data, stream: (String, Int, String?) -> EpisodeStream?, pageReferer: String) async throws -> [EpisodeStream] {
        let absolute = url.absoluteString.removingPercentEncoding ?? url.absoluteString
        var oid: String?
        var vid: String?
        var hash: String?
        let params = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let o = params.first(where: { $0.name == "oid" })?.value, let i = params.first(where: { $0.name == "id" })?.value {
            oid = o; vid = i
            hash = params.first(where: { $0.name == "hash" })?.value
        } else if let m = firstMatch(absolute, #"video(-?\d+)_(\d+)(?:_([0-9a-zA-Z]+))?"#) {
            oid = m[0]; vid = m[1]; hash = m.count > 2 ? m[2] : nil
        } else if let z = params.first(where: { $0.name == "z" })?.value {
            let decoded = z.removingPercentEncoding ?? z
            if let m = firstMatch(decoded, #"video(-?\d+)_(\d+)"#) { oid = m[0]; vid = m[1] }
        }
        guard let oid, let vid, !vid.isEmpty else { return [] }
        let device = UUID().uuidString
        let vkUA = "com.vk.vkvideo.prod/822 (iPhone, iOS 16.7.7, iPhone10,4, Scale/2.0) SAK/1.119"
        guard var tokenURL = URLComponents(string: "https://oauth.vk.com/oauth/get_anonym_token") else { return [] }
        tokenURL.queryItems = [
            URLQueryItem(name: "client_id", value: "51552953"),
            URLQueryItem(name: "client_secret", value: "qgr0yWwXCrsxA1jnRtRX"),
            URLQueryItem(name: "device_id", value: device)
        ]
        guard let turl = tokenURL.url else { return [] }
        let tdata = try await fetch(turl, nil, "GET", ["User-Agent": vkUA])
        let tjson = try JSON.parse(tdata)
        let token = tjson.optStr("token") ?? tjson.optStr("access_token") ?? ""
        guard !token.isEmpty else { return [] }
        let videos: String
        if let hash, !hash.isEmpty { videos = "\(oid)_\(vid)_\(hash)" } else { videos = "\(oid)_\(vid)" }
        let body = "anonymous_token=\(token.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? token)&device_id=\(device)&lang=en&v=5.244&videos=\(videos.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? videos)"
        var req = URLRequest(url: URL(string: "https://api.vk.com/method/video.get")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue(vkUA, forHTTPHeaderField: "User-Agent")
        req.httpBody = body.data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return [] }
        let json = try JSON.parse(data)
        let items = json["response"]["items"].arrayValue ?? []
        guard let item = items.first(where: { $0.objectValue != nil }) else { return [] }
        let files = item["files"]
        let map: [(String, Int)] = [("mp4_2160", 2160), ("mp4_1440", 1440), ("mp4_1080", 1080), ("mp4_720", 720), ("mp4_480", 480), ("mp4_360", 360)]
        return map.compactMap { key, h in
            let src = files.str(key)
            return src.isEmpty ? nil : stream(src, h, pageReferer)
        }
    }

    // MARK: HTML-based parsers

    private static func fallbackHtml(_ url: URL, fetch: (URL, String?, String, [String: String]) async throws -> Data, referer: String) async -> [EpisodeStream] {
        guard let data = try? await fetch(url, referer, "GET", [:]) else { return [] }
        return htmlSources(String(decoding: data, as: UTF8.self), url: url, pageReferer: referer)
    }

    private static func sibnet(_ html: String, url: URL, fetch: (URL, String?, String, [String: String]) async throws -> Data, pageReferer: String) async throws -> [EpisodeStream] {
        var candidates: [String] = []
        if let value = firstCapture(html, #"src:\s*"(.*?)""#) { candidates.append(value) }
        candidates.append(contentsOf: allCaptures(html, #"src="(.*?\.mp4.*?)""#))
        let base = URL(string: "https://video.sibnet.ru/")
        var firstFallback: URL?
        for src in candidates {
            guard let absolute = webURL(src, relativeTo: base) else { continue }
            if firstFallback == nil { firstFallback = absolute }
            for method in ["HEAD", "GET"] {
                var req = URLRequest(url: absolute, timeoutInterval: 6)
                req.httpMethod = method
                req.setValue(parserUA, forHTTPHeaderField: "User-Agent")
                req.setValue(pageReferer, forHTTPHeaderField: "Referer")
                var final: URL?
                if method == "HEAD" {
                    if let (_, response) = try? await URLSession.shared.data(for: req) { final = response.url }
                } else if let (bytes, response) = try? await URLSession.shared.bytes(for: req) {
                    bytes.task.cancel()
                    final = response.url
                }
                if let final, final != absolute, direct(final) {
                    var s = EpisodeStream(url: final, height: 0)
                    s.referer = pageReferer
                    return [s]
                }
            }
            if direct(absolute) {
                var s = EpisodeStream(url: absolute, height: 0)
                s.referer = pageReferer
                return [s]
            }
        }
        if let firstFallback, direct(firstFallback) {
            var s = EpisodeStream(url: firstFallback, height: 0)
            s.referer = pageReferer
            return [s]
        }
        return []
    }

    /// Parses Allvideo-style `[360p]url,[480p]url` lists or a single direct URL.
    private static func parseFileList(_ raw: String, url: URL, pageReferer: String) -> [EpisodeStream] {
        var out: [EpisodeStream] = []
        if raw.contains("[") {
            let regex = try? NSRegularExpression(pattern: #"\[(\d{3,4})p\]([^,\[]+)"#)
            let ns = raw as NSString
            regex?.enumerateMatches(in: raw, range: NSRange(location: 0, length: ns.length)) { match, _, _ in
                guard let match else { return }
                let height = Int(ns.substring(with: match.range(at: 1))) ?? 0
                let link = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
                if let media = webURL(link, relativeTo: url), direct(media) {
                    var s = EpisodeStream(url: media, height: height)
                    s.referer = pageReferer
                    out.append(s)
                }
            }
        } else if let media = webURL(raw, relativeTo: url), direct(media) {
            var s = EpisodeStream(url: media, height: 0)
            s.referer = pageReferer
            out.append(s)
        }
        return out
    }

    /// Extracts `file` / `src` direct links from an HTML page (Allvideo, Myvi, etc.).
    private static func htmlSources(_ html: String, url: URL, pageReferer: String) -> [EpisodeStream] {
        let text = html.replacingOccurrences(of: #"\/"#, with: "/")
        var urls: [String] = []
        for pattern in [#""file"\s*:\s*"(.*?)""#, #"file:"(.*?)""#, #"src:\s*"(.*?)""#] {
            for value in allCaptures(text, pattern) { urls.append(value) }
        }
        var out: [EpisodeStream] = []
        var seen = Set<String>()
        for raw in urls {
            for item in parseFileList(raw, url: url, pageReferer: pageReferer) {
                let key = "\(item.url.absoluteString)#\(item.height)"
                if seen.insert(key).inserted { out.append(item) }
            }
        }
        return out.sorted { $0.height > $1.height }
    }

    private static func allCaptures(_ text: String, _ pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            guard match.numberOfRanges > 1, match.range(at: 1).location != NSNotFound else { return nil }
            return ns.substring(with: match.range(at: 1))
        }
    }

    // MARK: helpers

    private static func firstCapture(_ text: String, _ pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return nil }
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    private static func firstMatch(_ text: String, _ pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern), let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        var out: [String] = []
        for i in 1..<m.numberOfRanges {
            if let r = Range(m.range(at: i), in: text) { out.append(String(text[r])) }
        }
        return out
    }

    static func embeddedSources(_ html: String, base: URL) -> [EpisodeStream] {
        htmlSources(html, url: base, pageReferer: base.absoluteString)
    }
}
