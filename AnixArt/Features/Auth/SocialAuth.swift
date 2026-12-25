import AuthenticationServices
import CryptoKit
import SwiftUI

extension Session {
    func completeLogin(_ response: JSON) throws {
        let profile = response["profile"]
        let token = response["profileToken"].str("token")
        guard response.int("code", -1) == 0, profile.int("id") > 0, !token.isEmpty else {
            throw APIError.badResponse
        }
        guard !isAuthorized, !Task.isCancelled else { throw CancellationError() }
        saveAuth(profileJSON: profile, token: token)
        Task {
            await refreshMe()
            await refreshUnread()
        }
    }
}

struct SocialProvider: Identifiable {
    let id: String
    let clientID: String
    let redirect: URL
    var isVK: Bool { id == "vk" }
    var title: String { isVK ? "VK ID" : "Яндекс" }
    var field: String { isVK ? "vkAccessToken" : "yandexAccessToken" }
    var authURL: String { isVK ? "https://id.vk.ru/authorize" : "https://oauth.yandex.ru/authorize" }
    var tokenURL: String { isVK ? "https://id.vk.ru/oauth2/auth" : "https://oauth.yandex.ru/token" }

    static func available() async -> [Self] {
        let query = ["version_code": "26122510", "is_beta": "false"]
        guard let config = try? await APIClient.shared.getOK("config/urls", query: query, token: "") else { return [] }
        let info = Bundle.main.infoDictionary ?? [:]
        let types = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        var result: [Self] = []
        if config.bool("vk_auth_available"), schemes.contains("vk54701760"),
           let redirect = URL(string: "vk54701760://vk.ru") {
            result.append(Self(id: "vk", clientID: "54701760", redirect: redirect))
        }
        // The Android finish URL is not an associated domain of the iOS app.
        if config.bool("yandex_auth_available"),
           let client = info["AnixartYandexClientID"] as? String, !client.isEmpty,
           let callback = info["AnixartYandexCallback"] as? String,
           let redirect = URL(string: callback), let scheme = redirect.scheme,
           schemes.contains(scheme), redirect.host != nil, redirect.query == nil,
           redirect.fragment == nil, !["http", "https"].contains(scheme) {
            result.append(Self(id: "yandex", clientID: client, redirect: redirect))
        }
        return result
    }
}

struct SocialCredential {
    let provider: SocialProvider
    let token: String
    var fields: [String: String] { [provider.field: token] }
}

private struct Authorization {
    let provider: SocialProvider
    let verifier = UUID().uuidString + UUID().uuidString
    let state = UUID().uuidString.replacingOccurrences(of: "-", with: "")

    var url: URL? {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        let challenge = Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        var parts = URLComponents(string: provider.authURL)
        var items = [
            URLQueryItem(name: "client_id", value: provider.clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: provider.redirect.absoluteString),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state)
        ]
        if provider.isVK { items.append(URLQueryItem(name: "scope", value: "email")) }
        parts?.queryItems = items
        return parts?.url
    }

    func exchange(_ url: URL) async throws -> SocialCredential {
        guard url.scheme == provider.redirect.scheme, url.host == provider.redirect.host,
              url.path == provider.redirect.path, url.port == provider.redirect.port,
              url.user == nil, url.password == nil, url.fragment == nil,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let endpoint = URL(string: provider.tokenURL) else { throw APIError.badResponse }
        func unique(_ name: String) -> String? {
            let entries = items.filter { $0.name == name }
            return entries.count == 1 ? entries.first?.value : nil
        }
        guard unique("state") == state, !items.contains(where: { $0.name == "error" }),
              let code = unique("code"), !code.isEmpty else { throw APIError.badResponse }
        var fields = [
            "client_id": provider.clientID,
            "grant_type": "authorization_code",
            "code": code,
            "code_verifier": verifier,
            "redirect_uri": provider.redirect.absoluteString
        ]
        if provider.isVK {
            guard let device = unique("device_id"), !device.isEmpty else { throw APIError.badResponse }
            fields["device_id"] = device
            fields["state"] = state
        }
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        var form = URLComponents()
        form.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        req.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        let client = URLSession(configuration: .ephemeral)
        defer { client.finishTasksAndInvalidate() }
        let (data, response) = try await client.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let token = try JSON.parse(data).optStr("access_token"), !token.isEmpty else {
            throw APIError.badResponse
        }
        return SocialCredential(provider: provider, token: token)
    }
}

@MainActor
final class SocialAuthSession: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    private var browser: ASWebAuthenticationSession?
    private var window: UIWindow?
    private var exchange: Task<Void, Never>?
    private var state: String?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        window ?? ASPresentationAnchor()
    }

    func cancel() {
        state = nil
        exchange?.cancel()
        exchange = nil
        browser?.cancel()
        browser = nil
        window = nil
    }

    func begin(_ provider: SocialProvider, completion: @escaping (Result<SocialCredential, Error>) -> Void) {
        cancel()
        let request = Authorization(provider: provider)
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }.flatMap { $0.windows }
        guard let url = request.url, let window = windows.first(where: { $0.isKeyWindow }) else {
            completion(.failure(APIError.badResponse))
            return
        }
        state = request.state
        self.window = window
        let browser = ASWebAuthenticationSession(url: url, callbackURLScheme: provider.redirect.scheme) { [weak self] callback, error in
            Task { @MainActor in
                guard let self, self.state == request.state else { return }
                self.browser = nil
                self.window = nil
                guard let callback else {
                    if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                        completion(.failure(CancellationError()))
                    } else {
                        completion(.failure(APIError.badResponse))
                    }
                    return
                }
                self.exchange = Task {
                    do {
                        let credential = try await request.exchange(callback)
                        try Task.checkCancellation()
                        completion(.success(credential))
                    } catch {
                        if !Task.isCancelled { completion(.failure(error)) }
                    }
                }
            }
        }
        browser.presentationContextProvider = self
        browser.prefersEphemeralWebBrowserSession = true
        self.browser = browser
        if !browser.start() {
            cancel()
            completion(.failure(APIError.badResponse))
        }
    }
}
