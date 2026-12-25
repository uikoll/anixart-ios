// language: Swift 5.9, file: APIClient.swift, target: iOS 16+
import Foundation

enum APIError: LocalizedError {
    case network(String)
    case server(code: Int, message: String?)
    case unauthorized
    case banned(permanent: Bool)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .network: return "Нет соединения с сервером"
        case .unauthorized: return "Требуется авторизация"
        case .banned(let permanent): return permanent ? "Аккаунт заблокирован навсегда" : "Аккаунт заблокирован"
        case .server(let code, let message):
            if let message, !message.isEmpty { return message }
            return "Ошибка сервера (\(code))"
        case .badResponse: return "Некорректный ответ сервера"
        }
    }
}

/// HTTP client for the Anixart API (https://api-s.anixsekai.com/).
/// Mirrors the Retrofit layer of the Android app: every request carries `token` (empty for anonymous)
/// and the app User-Agent. Falls back through the public mirrors if the primary host is unreachable.
final class APIClient {
    static let shared = APIClient()

    private var baseURLs = [
        "https://api-s.anixsekai.com/",
        "https://api.anixsekai.com/",
        "https://api-s2.anixsekai.com/"
    ]
    private var activeBaseIndex = 0

    func setBaseURLs(_ urls: [String]) {
        let list = urls.filter { !$0.isEmpty }
        guard !list.isEmpty else { return }
        baseURLs = list
        activeBaseIndex = 0
    }

    private let session: URLSession
    private var base: String { baseURLs[activeBaseIndex] }

    var token: String = ""
    var userAgent = "AnixartApp/11.2-26122510 (iOS 18.0; iPhone)"

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 25
        cfg.timeoutIntervalForResource = 60
        cfg.httpAdditionalHeaders = ["Accept": "application/json"]
        cfg.urlCache = URLCache(memoryCapacity: 32 * 1024 * 1024, diskCapacity: 160 * 1024 * 1024)
        cfg.requestCachePolicy = .useProtocolCachePolicy
        session = URLSession(configuration: cfg)
    }

    // MARK: building requests

    private func makeURL(path: String, query: [String: String?], includeToken: Bool, overrideToken: String?) throws -> URL {
        let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard var comps = URLComponents(string: base + trimmed) else { throw APIError.network("bad url") }
        var items: [URLQueryItem] = []
        if includeToken {
            items.append(URLQueryItem(name: "token", value: overrideToken ?? token))
        }
        for (k, v) in query.sorted(by: { $0.key < $1.key }) {
            if let v { items.append(URLQueryItem(name: k, value: v)) }
        }
        if !items.isEmpty { comps.queryItems = items }
        guard let url = comps.url else { throw APIError.network("bad url") }
        return url
    }

    private func execute(_ request: URLRequest, attempt: Int = 0) async throws -> JSON {
        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                // Some errors still carry a JSON body with a code
                if let json = try? JSON.parse(data), json["code"].intValue != nil {
                    let code = json["code"].intValue ?? http.statusCode
                    if code == 401 { throw APIError.unauthorized }
                    throw APIError.server(code: code, message: json.optStr("message"))
                }
                throw APIError.server(code: http.statusCode, message: nil)
            }
            guard !data.isEmpty else { return .object([:]) }
            return try JSON.parse(data)
        } catch let e as APIError {
            throw e
        } catch is DecodingError {
            throw APIError.badResponse
        } catch {
            // Switch mirror once on transport failure
            if attempt == 0, baseURLs.count > 1, (error as NSError).domain == NSURLErrorDomain {
                let next = (activeBaseIndex + 1) % baseURLs.count
                activeBaseIndex = next
                if let url = request.url, let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) {
                    var path = comps.path
                    if path.hasPrefix("/") { path.removeFirst() }
                    let oldBase = baseURLs[(next - 1 + baseURLs.count) % baseURLs.count]
                    _ = oldBase
                    var newReq = request
                    var newComps = URLComponents(string: base + path)!
                    newComps.queryItems = comps.queryItems
                    newReq.url = newComps.url
                    return try await execute(newReq, attempt: attempt + 1)
                }
            }
            throw APIError.network(error.localizedDescription)
        }
    }

    private func applyHeaders(_ req: inout URLRequest) {
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
    }

    // MARK: verbs

    func get(_ path: String, query: [String: String?] = [:], token override: String? = nil, headers: [String: String] = [:]) async throws -> JSON {
        var req = URLRequest(url: try makeURL(path: path, query: query, includeToken: true, overrideToken: override))
        req.httpMethod = "GET"
        applyHeaders(&req)
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        return try await execute(req)
    }

    func post(_ path: String, query: [String: String?] = [:], body: JSON? = nil, token override: String? = nil, headers: [String: String] = [:]) async throws -> JSON {
        var req = URLRequest(url: try makeURL(path: path, query: query, includeToken: true, overrideToken: override))
        req.httpMethod = "POST"
        applyHeaders(&req)
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONEncoder().encode(body)
        }
        return try await execute(req)
    }

    func postForm(_ path: String, query: [String: String?] = [:], fields: [String: String] = [:], token override: String? = nil, headers: [String: String] = [:]) async throws -> JSON {
        var req = URLRequest(url: try makeURL(path: path, query: query, includeToken: true, overrideToken: override))
        req.httpMethod = "POST"
        applyHeaders(&req)
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = Self.formEncode(fields).data(using: .utf8)
        return try await execute(req)
    }

    func upload(_ path: String, query: [String: String?] = [:], fileField: String = "image", filename: String = "image.jpg", mime: String = "image/jpeg", data: Data, fields: [String: String] = [:]) async throws -> JSON {
        var req = URLRequest(url: try makeURL(path: path, query: query, includeToken: true, overrideToken: nil))
        req.httpMethod = "POST"
        applyHeaders(&req)
        let boundary = "----AnixArt\(UUID().uuidString)"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = Data()
        func append(_ s: String) { body.append(s.data(using: .utf8)!) }
        for (k, v) in fields {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"\(k)\"\r\n\r\n")
            append(v)
            append("\r\n")
        }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"\(fileField)\"; filename=\"\(filename)\"\r\n")
        append("Content-Type: \(mime)\r\n\r\n")
        body.append(data)
        append("\r\n--\(boundary)--\r\n")
        req.httpBody = body
        return try await execute(req)
    }

    private static func formEncode(_ fields: [String: String]) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=")
        return fields
            .map { key, value in
                let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
                let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
                return "\(k)=\(v)"
            }
            .joined(separator: "&")
    }

    // MARK: response validation

    /// Validates the `code` field that every API response carries. Returns the same JSON.
    @discardableResult
    func check(_ json: JSON) throws -> JSON {
        let code = json["code"].intValue ?? 0
        if code == 0 { return json }
        if code == 401 { throw APIError.unauthorized }
        if code == 403 { throw APIError.banned(permanent: true) }
        if code == 402 { throw APIError.banned(permanent: false) }
        throw APIError.server(code: code, message: json.optStr("message"))
    }

    /// GET + validate.
    func getOK(_ path: String, query: [String: String?] = [:], token: String? = nil, headers: [String: String] = [:]) async throws -> JSON {
        try check(try await get(path, query: query, token: token, headers: headers))
    }

    /// POST JSON + validate.
    func postOK(_ path: String, query: [String: String?] = [:], body: JSON? = nil, token: String? = nil, headers: [String: String] = [:]) async throws -> JSON {
        try check(try await post(path, query: query, body: body, token: token, headers: headers))
    }

    /// POST form + validate.
    func formOK(_ path: String, query: [String: String?] = [:], fields: [String: String] = [:], token: String? = nil, headers: [String: String] = [:]) async throws -> JSON {
        try check(try await postForm(path, query: query, fields: fields, token: token, headers: headers))
    }
}
