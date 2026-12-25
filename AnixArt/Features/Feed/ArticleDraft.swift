import Foundation

// Decode text locally. Importing untrusted HTML through WebKit would load remote resources.
extension String {
    var articleText: String {
        guard contains("<") || contains("&") else { return self }
        var result = replacingOccurrences(of: #"(?i)<br\s*/?>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"<[^>\n]*>"#, with: "", options: .regularExpression)
        if let regex = try? NSRegularExpression(pattern: #"&#(x[0-9a-fA-F]+|[0-9]+);"#) {
            for match in regex.matches(in: result, range: NSRange(result.startIndex..., in: result)).reversed() {
                guard let r = Range(match.range(at: 1), in: result), let whole = Range(match.range, in: result) else { continue }
                let id = String(result[r])
                let code = id.hasPrefix("x") ? UInt32(id.dropFirst(), radix: 16) : UInt32(id)
                if let code, let scalar = UnicodeScalar(code) { result.replaceSubrange(whole, with: String(scalar)) }
            }
        }
        for (entity, value) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&amp;", "&")] {
            result = result.replacingOccurrences(of: entity, with: value)
        }
        return result
    }

    var escapedPostText: String {
        replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\n", with: "<br>")
    }

    var trimmedPostText: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

struct PostBlock: Identifiable, Codable, Hashable {
    let id: String
    let type: String
    let original: JSON
    var text = ""
    var caption = ""
    var ordered = false

    init(_ type: String, data: JSON = [:]) {
        id = String(UUID().uuidString.prefix(10)).replacingOccurrences(of: "-", with: "x")
        self.type = type
        original = ["id": .string(id), "name": .string(type), "type": .string(type), "data": data]
    }

    init(_ block: ArticleBlock) {
        let resolvedId = block.id.isEmpty ? String(UUID().uuidString.prefix(10)) : block.id
        id = resolvedId
        type = block.type
        // Server blocks always carry an id; keep the synthesized one for legacy payloads (missing or empty id).
        if block.id.isEmpty {
            var obj = block.raw.objectValue ?? [:]
            obj["id"] = .string(resolvedId)
            original = .object(obj)
        } else {
            original = block.raw
        }
        text = type == "list" ? block.items.map(\.articleText).joined(separator: "\n") : block.text.articleText
        caption = block.raw["data"].str("caption").articleText
        ordered = block.raw["data"].str("style") == "ordered"
    }

    var list: [String] {
        text.components(separatedBy: .newlines).map(\.trimmedPostText).filter { !$0.isEmpty }
    }

    var encoded: JSON {
        let old = original["data"]
        var data = old.objectValue ?? [:]
        switch type {
        case "paragraph", "quote", "header":
            if !old["text"].exists || old.str("text").articleText != text {
                let escaped = text.escapedPostText
                data["text"] = .string(escaped)
                // The server measures and validates the serialized (escaped) text.
                data["text_length"] = .num(escaped.utf16.count)
            }
            if type == "header", data["level"] == nil { data["level"] = 2 }
            if type == "quote" {
                if old.str("caption").articleText != caption {
                    let escapedCaption = caption.escapedPostText
                    data["caption"] = caption.isEmpty ? .null : .string(escapedCaption)
                    data["caption_length"] = caption.isEmpty ? .null : .num(escapedCaption.utf16.count)
                }
                if data["alignment"] == nil { data["alignment"] = "left" }
            }
        case "list":
            if old.strings("items").map(\.articleText) != list {
                data["items"] = .array(list.map { .string($0.escapedPostText) })
                data["item_count"] = .num(list.count)
            }
            data["style"] = .string(ordered ? "ordered" : "unordered")
        default: return original
        }
        var block = original.objectValue ?? [:]
        block["data"] = .object(data)
        return .object(block)
    }

    func valid(_ limits: JSON) -> Bool {
        switch type {
        case "paragraph", "quote", "header":
            return !text.trimmedPostText.isEmpty && text.escapedPostText.utf16.count <= limits.int("max_\(type)_text_length", .max)
                && caption.escapedPostText.utf16.count <= limits.int("max_quote_caption_length", .max)
        case "list":
            return !list.isEmpty && list.count <= limits.int("max_list_item_count", .max)
                && list.allSatisfy { $0.escapedPostText.utf16.count <= limits.int("max_list_item_text_length", .max) }
        case "unsupported": return false
        default: return true
        }
    }
}

struct ArticleDraft: Codable, Hashable {
    var blocks: [PostBlock]
    var signed: Bool
    var revision: Int

    init(article: Article?, repost: Bool) {
        blocks = article?.blocks.map(PostBlock.init) ?? (repost ? [] : [PostBlock("paragraph")])
        signed = article?.isSigned ?? false
        revision = article?.raw["payload"].int("time") ?? 0
    }

    var payload: JSON {
        ["version": "2.26.5", "time": .num(Int(Date().timeIntervalSince1970 * 1000)),
         "blocks": .array(blocks.map(\.encoded)), "block_count": .num(blocks.count)]
    }

    func publish(channel: Int, article: Int?, suggestion: Bool, repostId: Int?) async throws {
        let api = APIClient.shared
        let prefix = suggestion ? "article/suggestion" : "article"
        let path = article.map { "\(prefix)/edit/\($0)" } ?? "\(prefix)/create/\(channel)"
        // `payload` is a raw JSON object on the wire (@JsonRawValue on Android), not a stringified JSON.
        var body: [String: JSON] = ["payload": payload]
        if !suggestion {
            body["is_signed"] = .bool(signed)
            body["repost_article_id"] = repostId.map { .num($0) } ?? .null
        }
        let result = try await api.post(path, body: .object(body))
        _ = try api.editorResponse(result, messages: [
            2: "Исходная запись недоступна", 3: "Проверьте содержимое блоков", 4: "Проверьте теги",
            5: "Публикация временно отключена", 6: "Лимит публикаций исчерпан", 7: "Канал не найден",
            8: "Недостаточно прав", 9: "Автор канала заблокирован", 10: "Доступ к каналу ограничен",
            11: "Запись не найдена", 12: "Запись удалена", 13: "Сначала создайте блог"
        ])
    }
}

enum EditorContent {
    // The editor service has its own short-lived upload token, separate from the account token.
    static func fetch(token: String, jpeg: Data? = nil, link: String? = nil) async throws -> PostBlock {
        let failure = APIError.server(code: -1, message: "Не удалось прикрепить материал. Проверьте файл или ссылку и повторите попытку.")
        guard !token.isEmpty, var parts = URLComponents(string: "https://editor.anixsekai.com/") else { throw failure }
        var service = "link"
        if let link {
            guard link.count <= 2048, let url = URL(string: link),
                  let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host != nil else { throw failure }
            service = isYouTubeLink(link) ? "youtube" : "link"
            parts.path = "/embed/\(service)"
            parts.queryItems = [URLQueryItem(name: "url", value: link)]
        } else {
            parts.path = "/content/upload"
        }
        guard let url = parts.url else { throw failure }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let jpeg {
            let boundary = UUID().uuidString
            var data = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"photo.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8)
            data.append(jpeg)
            data.append(Data("\r\n--\(boundary)--\r\n".utf8))
            request.httpMethod = "POST"
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            request.httpBody = data
        }
        let (bytes, response) = try await URLSession.shared.data(for: request)
        if (response as? HTTPURLResponse)?.statusCode == 401 { throw APIError.unauthorized }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSON.parse(bytes), json.bool("success") else { throw failure }
        if let link {
            guard var map = json.objectValue, json["hash"].exists else { throw failure }
            map.removeValue(forKey: "success")
            map["url"] = .string(link)
            map["service"] = .string(service)
            return PostBlock("embed", data: .object(map))
        }
        let file = json["file"]
        guard file.str("url").hasPrefix("https://"), file["hash"].exists else { throw failure }
        return PostBlock("media", data: ["items": .array([file]), "item_count": 1])
    }

    /// Same hosts as Android's `EditorLinks` YouTube regex: youtube.com (watch/embed/shorts/live/v/e) and youtu.be.
    static func isYouTubeLink(_ link: String) -> Bool {
        guard let host = URL(string: link)?.host?.lowercased() else { return false }
        if host == "youtu.be" || host == "www.youtu.be" { return true }
        let bases = ["youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com"]
        return bases.contains(host)
    }
}
