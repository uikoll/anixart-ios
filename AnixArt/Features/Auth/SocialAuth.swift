// language: Swift 5.9, file: SocialAuth.swift, target: iOS 16+
import SwiftUI
import WebKit
import CryptoKit

// MARK: - Provider configuration

enum SocialProvider: String, Identifiable {
    case vk, telegram, yandex

    var id: String { rawValue }

    var title: String {
        switch self {
        case .vk: return "ВКонтакте"
        case .telegram: return "Telegram"
        case .yandex: return "Яндекс"
        }
    }

    var shortTitle: String {
        switch self {
        case .vk: return "VK ID"
        case .telegram: return "Telegram"
        case .yandex: return "Яндекс"
        }
    }

    var icon: String {
        switch self {
        case .vk: return "person.2.fill"
        case .telegram: return "paperplane.fill"
        case .yandex: return "y.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .vk: return Color(hex: 0x0077FF)
        case .telegram: return Color(hex: 0x0088CC)
        case .yandex: return Color(hex: 0xFC3F1D)
        }
    }
}

private func randomURLSafe(_ count: Int) -> String {
    let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    var out = ""
    for _ in 0..<count { out.append(chars[Int.random(in: 0..<chars.count)]) }
    return out
}

private func pkceChallenge(_ verifier: String) -> String {
    let digest = SHA256.hash(data: Data(verifier.utf8))
    let data = Data(digest)
    return data.base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

private func randomHex(_ bytes: Int = 16) -> String {
    var out = ""
    for _ in 0..<bytes { out += String(format: "%02x", Int.random(in: 0..<256)) }
    return out
}

/// OAuth constants extracted from the original Android build (AndroidManifest meta-data, AuthActivity, VkAuthHelper).
enum SocialAuthConfig {
    // VK ID: VKIDClientID / VKIDRedirectScheme / VKIDRedirectHost from AndroidManifest.xml
    static let vkClientID = "54701760"
    static let vkRedirect = "vk54701760://vk.ru"
    // Telegram: TelegramAuthHelper.II111111lI / IIl11lIlI in AuthActivity
    static let telegramClientID = "8789559054"
    static let telegramRedirect = "https://app1593901251-login.tg.dev/tglogin"
    // Yandex: com.yandex.auth.CLIENT_ID / OAUTH_HOST meta-data, redirect built as in ExternalLoginHandler
    static let yandexClientID = "a980f00536554180b4826f7daa76f060"
    static let yandexOAuthHost = "oauth.yandex.ru"
    static let yandexRedirect = "https://yxa980f00536554180b4826f7daa76f060.oauth.yandex.ru/auth/finish?platform=android"
}

struct SocialAuthRequest {
    let url: URL
    let verifier: String?
    let state: String
    let provider: SocialProvider

    static func build(_ provider: SocialProvider) -> SocialAuthRequest? {
        let state = randomHex(12)
        switch provider {
        case .vk:
            let verifier = randomURLSafe(64)
            let challenge = pkceChallenge(verifier)
            var comps = URLComponents(string: "https://id.vk.ru/authorize")!
            comps.queryItems = [
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "client_id", value: SocialAuthConfig.vkClientID),
                URLQueryItem(name: "scope", value: "email"),
                URLQueryItem(name: "redirect_uri", value: SocialAuthConfig.vkRedirect),
                URLQueryItem(name: "state", value: state),
                URLQueryItem(name: "code_challenge", value: challenge),
                URLQueryItem(name: "code_challenge_method", value: "S256")
            ]
            guard let url = comps.url else { return nil }
            return SocialAuthRequest(url: url, verifier: verifier, state: state, provider: provider)

        case .telegram:
            let verifier = randomURLSafe(64)
            let challenge = pkceChallenge(verifier)
            var comps = URLComponents(string: "https://oauth.telegram.org/auth")!
            comps.queryItems = [
                URLQueryItem(name: "client_id", value: SocialAuthConfig.telegramClientID),
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "scope", value: "openid profile"),
                URLQueryItem(name: "redirect_uri", value: SocialAuthConfig.telegramRedirect),
                URLQueryItem(name: "code_challenge", value: challenge),
                URLQueryItem(name: "code_challenge_method", value: "S256")
            ]
            guard let url = comps.url else { return nil }
            return SocialAuthRequest(url: url, verifier: verifier, state: state, provider: provider)

        case .yandex:
            var comps = URLComponents(string: "https://\(SocialAuthConfig.yandexOAuthHost)/authorize")!
            comps.queryItems = [
                URLQueryItem(name: "response_type", value: "token"),
                URLQueryItem(name: "client_id", value: SocialAuthConfig.yandexClientID),
                URLQueryItem(name: "redirect_uri", value: SocialAuthConfig.yandexRedirect),
                URLQueryItem(name: "state", value: state),
                URLQueryItem(name: "force_confirm", value: "true"),
                URLQueryItem(name: "origin", value: "com.swiftsoft.anixart")
            ]
            guard let url = comps.url else { return nil }
            return SocialAuthRequest(url: url, verifier: nil, state: state, provider: provider)
        }
    }
}

// MARK: - Raw token exchange (direct calls to provider OAuth servers)

private func oauthPostForm(_ urlString: String, fields: [String: String]) async throws -> JSON {
    guard let url = URL(string: urlString) else { throw APIError.badResponse }
    var req = URLRequest(url: url)
    req.httpMethod = "POST"
    req.timeoutInterval = 20
    var allowed = CharacterSet.urlQueryAllowed
    allowed.remove(charactersIn: "+&=")
    let body = fields.map { k, v in
        "\(k)=\((v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v))"
    }.joined(separator: "&")
    req.httpBody = body.data(using: .utf8)
    req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    req.setValue("application/json", forHTTPHeaderField: "Accept")
    req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
    let (data, response) = try await URLSession.shared.data(for: req)
    if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
        let text = String(data: data, encoding: .utf8) ?? ""
        throw APIError.server(code: http.statusCode, message: apiServerMessage(text))
    }
    guard let json = try? JSON.parse(data) else { throw APIError.badResponse }
    return json
}

private func extractProviderError(_ json: JSON) -> String? {
    if let desc = json.optStr("error_description"), !desc.isEmpty { return desc }
    if let err = json.optStr("error"), !err.isEmpty { return err }
    if let msg = json.optStr("message"), !msg.isEmpty { return msg }
    return nil
}

private func apiServerMessage(_ text: String) -> String? {
    guard let data = text.data(using: .utf8), let j = try? JSON.parse(data) else { return nil }
    return extractProviderError(j)
}

// MARK: - WebView wrapper for OAuth pages

struct WebAuthView: UIViewRepresentable {
    let url: URL
    let intercept: (URL) -> Bool
    let onHref: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(intercept: intercept, onHref: onHref)
    }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        cfg.preferences.javaScriptCanOpenWindowsAutomatically = true
        let webView = WKWebView(frame: .zero, configuration: cfg)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.intercept = intercept
        context.coordinator.onHref = onHref
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var intercept: (URL) -> Bool
        var onHref: (String) -> Void
        private var started = false

        init(intercept: @escaping (URL) -> Bool, onHref: @escaping (String) -> Void) {
            self.intercept = intercept
            self.onHref = onHref
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if let url = navigationAction.request.url, intercept(url) {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // Read the real URL including the fragment (Yandex returns the access token in #...)
            webView.evaluateJavaScript("window.location.href") { [weak self] value, _ in
                if let href = value as? String {
                    self?.onHref(href)
                }
            }
        }
    }
}

// MARK: - Social auth sheet

struct SocialAuthSheet: View {
    let provider: SocialProvider

    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    @State private var request: SocialAuthRequest?
    @State private var webID = UUID()
    @State private var busy = false
    @State private var busyText = "Входим..."
    @State private var errorText: String?
    @State private var handled = false

    var body: some View {
        NavigationStack {
            ZStack {
                p.bg.ignoresSafeArea()
                if let request {
                    WebAuthView(
                        url: request.url,
                        intercept: { url in handleNavigation(url) },
                        onHref: { href in handleHref(href) }
                    )
                    .id(webID)
                } else {
                    ProgressView().tint(p.accent)
                }
                if busy {
                    Color.black.opacity(0.45).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView().tint(.white).scaleEffect(1.2)
                        Text(busyText).font(.system(size: 14, weight: .medium)).foregroundColor(.white)
                    }
                    .padding(22)
                    .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                if let errorText {
                    Color.black.opacity(0.5).ignoresSafeArea()
                    VStack(spacing: 14) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 34)).foregroundColor(.orange)
                        Text("Не удалось войти").font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary)
                        Text(errorText).font(.system(size: 14)).foregroundColor(p.textSecondary).multilineTextAlignment(.center)
                        HStack(spacing: 10) {
                            Button("Закрыть") { dismiss() }.buttonStyle(SoftButtonStyle(height: 44))
                            Button("Повторить") {
                                self.errorText = nil
                                self.handled = false
                                self.request = SocialAuthRequest.build(provider)
                                self.webID = UUID()
                            }.buttonStyle(PrimaryButtonStyle(height: 44))
                        }
                    }
                    .padding(22)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .padding(24)
                }
            }
            .navigationTitle(provider.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Отмена") { dismiss() }.foregroundColor(p.textSecondary)
                }
            }
        }
        .onAppear {
            if request == nil { request = SocialAuthRequest.build(provider) }
        }
    }

    // MARK: navigation interception

    /// Returns true when the URL is our OAuth redirect and must not be loaded.
    private func handleNavigation(_ url: URL) -> Bool {
        guard !handled else { return false }
        switch provider {
        case .vk:
            guard url.scheme == "vk54701760" else { return false }
            handled = true
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            if let err = comps?.queryItems?.first(where: { $0.name == "error" })?.value {
                let desc = comps?.queryItems?.first(where: { $0.name == "error_description" })?.value
                Task { @MainActor in fail(err + (desc.map { ": \($0)" } ?? "")) }
                return true
            }
            guard let code = comps?.queryItems?.first(where: { $0.name == "code" })?.value else {
                Task { @MainActor in fail("Сервер ВКонтакте не вернул код авторизации") }
                return true
            }
            let deviceId = comps?.queryItems?.first(where: { $0.name == "device_id" })?.value ?? ""
            Task { await exchangeVk(code: code, deviceId: deviceId) }
            return true

        case .telegram:
            let s = url.absoluteString
            guard s.hasPrefix(SocialAuthConfig.telegramRedirect) else { return false }
            handled = true
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            if let err = comps?.queryItems?.first(where: { $0.name == "error" })?.value {
                let desc = comps?.queryItems?.first(where: { $0.name == "error_description" })?.value
                Task { @MainActor in fail(err + (desc.map { ": \($0)" } ?? "")) }
                return true
            }
            guard let code = comps?.queryItems?.first(where: { $0.name == "code" })?.value else {
                Task { @MainActor in fail("Сервер Telegram не вернул код авторизации") }
                return true
            }
            Task { await exchangeTelegram(code: code) }
            return true

        case .yandex:
            // Yandex redirects to an https finish URL; we read the fragment after the page loads.
            return false
        }
    }

    private func handleHref(_ href: String) {
        guard provider == .yandex, !handled else { return }
        guard href.hasPrefix("https://yxa980f00536554180b4826f7daa76f060.oauth.yandex.ru/auth/finish") else { return }
        guard let comps = URLComponents(string: href) else { return }
        var params: [String: String] = [:]
        for pair in (comps.fragment ?? "").split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { params[kv[0]] = kv[1].removingPercentEncoding ?? kv[1] }
        }
        if let err = params["error"] {
            handled = true
            let desc = params["error_description"] ?? ""
            Task { @MainActor in fail(desc.isEmpty ? err : "\(err): \(desc)") }
            return
        }
        guard let token = params["access_token"], !token.isEmpty else { return }
        handled = true
        Task { await exchangeYandex(token: token) }
    }

    // MARK: token exchange + backend login

    @MainActor private func fail(_ message: String) {
        busy = false
        errorText = message
    }

    @MainActor private func beginBusy(_ text: String) {
        busyText = text
        busy = true
    }

    @MainActor private func exchangeVk(code: String, deviceId: String) async {
        beginBusy("Получаем токен ВКонтакте...")
        do {
            let verifier = request?.verifier ?? ""
            let json = try await oauthPostForm("https://id.vk.ru/oauth2/auth", fields: [
                "grant_type": "authorization_code",
                "client_id": SocialAuthConfig.vkClientID,
                "code": code,
                "code_verifier": verifier,
                "device_id": deviceId,
                "redirect_uri": SocialAuthConfig.vkRedirect
            ])
            guard let token = json.optStr("access_token"), !token.isEmpty else {
                fail(extractProviderError(json) ?? "ВКонтакте не выдал access_token")
                return
            }
            await finishWithBackend {
                try await APIClient.shared.signInWithVk(accessToken: token)
            }
        } catch {
            fail(errorMessage(error))
        }
    }

    @MainActor private func exchangeTelegram(code: String) async {
        beginBusy("Получаем токен Telegram...")
        do {
            let verifier = request?.verifier ?? ""
            let json = try await oauthPostForm("https://oauth.telegram.org/token", fields: [
                "grant_type": "authorization_code",
                "client_id": SocialAuthConfig.telegramClientID,
                "code": code,
                "redirect_uri": SocialAuthConfig.telegramRedirect,
                "code_verifier": verifier
            ])
            var idToken = json.str("id_token")
            if idToken.isEmpty { idToken = json.str("result") }
            guard !idToken.isEmpty else {
                fail(extractProviderError(json) ?? "Telegram не выдал id_token")
                return
            }
            await finishWithBackend {
                try await APIClient.shared.signInWithTelegram(idToken: idToken)
            }
        } catch {
            fail(errorMessage(error))
        }
    }

    @MainActor private func exchangeYandex(token: String) async {
        beginBusy("Входим через Яндекс...")
        await finishWithBackend {
            try await APIClient.shared.signInWithYandex(accessToken: token)
        }
    }

    @MainActor private func finishWithBackend(_ call: () async throws -> JSON) async {
        beginBusy("Входим в аккаунт Anixart...")
        do {
            let j = try await call()
            let token = j["profileToken"].str("token")
            let profile = j["profile"]
            guard !token.isEmpty, profile.int("id") != 0 else {
                fail("Anixart не вернул токен. Попробуйте ещё раз.")
                return
            }
            session.saveAuth(profileJSON: profile, token: token)
            busy = false
            dismiss()
            await session.refreshMe()
            await session.refreshUnread()
        } catch {
            busy = false
            if let api = error as? APIError {
                switch api {
                case .network:
                    errorText = "Нет соединения с сервером Anixart"
                case .banned:
                    errorText = api.errorDescription
                case .server(let code, let msg):
                    if (code == 401 || code == 402 || code == 403), code != 402 && code != 403 {
                        errorText = "Сервис отклонил токен. Возможно, аккаунт с этим сервисом ещё не привязан — войдите по логину и паролю или зарегистрируйтесь."
                    } else if let msg, !msg.isEmpty {
                        errorText = msg
                    } else {
                        errorText = "Не удалось войти через \(provider.title) (код \(code))."
                    }
                default:
                    errorText = "Не удалось войти через \(provider.title). Возможно, аккаунт с этим сервисом ещё не привязан."
                }
            } else {
                errorText = "Не удалось войти через \(provider.title)."
            }
        }
    }
}
