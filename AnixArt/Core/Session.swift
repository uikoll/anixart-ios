// language: Swift 5.9, file: Session.swift, target: iOS 16+
import Foundation
import SwiftUI

enum Prefs {
    private static let d = UserDefaults.standard

    static var token: String {
        get { d.string(forKey: "session_token") ?? "" }
        set { d.set(newValue, forKey: "session_token") }
    }
    static var profileId: Int {
        get { d.integer(forKey: "session_profile_id") }
        set { d.set(newValue, forKey: "session_profile_id") }
    }
    static var cachedMe: JSON? {
        get {
            guard let s = d.string(forKey: "session_me_json"), let data = s.data(using: .utf8) else { return nil }
            return try? JSON.parse(data)
        }
        set {
            if let v = newValue, let data = try? JSONEncoder().encode(v), let s = String(data: data, encoding: .utf8) {
                d.set(s, forKey: "session_me_json")
            } else {
                d.removeObject(forKey: "session_me_json")
            }
        }
    }

    // Search history (newest first)
    static var searchHistory: [String] {
        get { d.stringArray(forKey: "search_history") ?? [] }
        set { d.set(newValue, forKey: "search_history") }
    }
    static func addSearchHistory(_ q: String) {
        let query = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2 else { return }
        var h = searchHistory.filter { $0.lowercased() != query.lowercased() }
        h.insert(query, at: 0)
        if h.count > 30 { h = Array(h.prefix(30)) }
        searchHistory = h
    }

    // Local watch progress: releaseId -> [sourceId, position, updatedAt]
    static func watchProgress(releaseId: Int) -> (sourceId: Int, position: Int)? {
        let arr = d.array(forKey: "watch_\(releaseId)") as? [Int] ?? []
        guard arr.count >= 2 else { return nil }
        return (arr[0], arr[1])
    }
    static func setWatchProgress(releaseId: Int, sourceId: Int, position: Int) {
        d.set([sourceId, position], forKey: "watch_\(releaseId)")
    }

    static func playerResume(releaseId: Int) -> (position: Int, seconds: Double)? {
        guard let arr = d.array(forKey: "player_resume_\(releaseId)") as? [Double], arr.count >= 2 else { return nil }
        return (Int(arr[0]), arr[1])
    }
    static func setPlayerResume(releaseId: Int, position: Int, seconds: Double) {
        d.set([Double(position), seconds], forKey: "player_resume_\(releaseId)")
    }

    static var customFilter: FilterParams {
        get {
            guard let s = d.string(forKey: "custom_filter_json"), let data = s.data(using: .utf8),
                  let j = try? JSON.parse(data) else { return FilterParams() }
            return FilterParams(json: j)
        }
        set {
            if let data = try? JSONEncoder().encode(newValue.json), let s = String(data: data, encoding: .utf8) {
                d.set(s, forKey: "custom_filter_json")
            }
        }
    }
    static var hasCustomFilter: Bool { d.string(forKey: "custom_filter_json") != nil }
    static var customFilterName: String {
        get { d.string(forKey: "custom_filter_name") ?? "Моя вкладка" }
        set { d.set(newValue, forKey: "custom_filter_name") }
    }
    static var customFilterActive: Bool {
        get { d.object(forKey: "custom_filter_active") as? Bool ?? false }
        set { d.set(newValue, forKey: "custom_filter_active") }
    }

    static func clearCache() {
        URLCache.shared.removeAllCachedResponses()
        ImageCache.shared.clear()
    }
}

extension FilterParams {
    init(json j: JSON) {
        self.init()
        sort = j.int("sort", 3)
        if let c = j.optInt("category_id") { categories = [c] }
        if let s = j.optInt("status_id") { statuses = [s] }
        genres = j.strings("genres")
        genresMode = j.int("genres_mode", 0)
        types = j.arr("types").compactMap { $0.intValue }
        startYear = j.optInt("start_year")
        endYear = j.optInt("end_year")
        episodesFrom = j.optInt("episodes_from")
        episodesTo = j.optInt("episodes_to")
        durationFrom = j.optInt("episode_duration_from")
        durationTo = j.optInt("episode_duration_to")
        season = j.optInt("season")
        studio = j.str("studio")
        country = j.str("country")
        ageRatings = j.arr("age_ratings").compactMap { $0.intValue }
        profileListExclusions = j.arr("profile_list_exclusions").compactMap { $0.intValue }
    }
}

func formatCount(_ n: Int) -> String {
    if n >= 1_000_000 { return String(format: "%.1f млн", Double(n) / 1_000_000).replacingOccurrences(of: ".0", with: "") }
    if n >= 1_000 { return String(format: "%.1f тыс.", Double(n) / 1_000).replacingOccurrences(of: ".0", with: "") }
    return "\(n)"
}

func timeAgo(_ timestamp: Int) -> String {
    let now = Int(Date().timeIntervalSince1970)
    let diff = max(0, now - timestamp)
    if diff < 60 { return "только что" }
    if diff < 3600 { return "\(diff / 60) мин назад" }
    if diff < 86400 { return "\(diff / 3600) ч назад" }
    if diff < 86400 * 30 { return "\(diff / 86400) дн назад" }
    let f = DateFormatter()
    f.locale = Locale(identifier: "ru_RU")
    f.dateFormat = "d MMM yyyy"
    return f.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
}

func formatDuration(_ seconds: Int) -> String {
    if seconds < 0 { return "0:00" }
    let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
    return String(format: "%d:%02d", m, s)
}

func formatDate(_ timestamp: Int, _ format: String = "d MMMM yyyy") -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "ru_RU")
    f.dateFormat = format
    return f.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
}

@MainActor
final class Session: ObservableObject {
    static let shared = Session()

    @Published private(set) var token: String
    @Published private(set) var profileId: Int
    @Published var me: ProfileFull?
    @Published var unreadCount: Int = 0
    @Published var toastMessage: String?
    @Published var authPresented = false
    @Published var authReason: String?
    @Published var pendingDeepLink: Route?

    var isAuthorized: Bool { !token.isEmpty }
    var isDeepBlackEnabled: Bool {
        UserDefaults.standard.bool(forKey: "deep_black")
    }

    private var toastTask: Task<Void, Never>?

    private init() {
        token = Prefs.token
        profileId = Prefs.profileId
        APIClient.shared.token = token
        if let cached = Prefs.cachedMe, cached.int("id") != 0 {
            me = ProfileFull(cached)
        }
    }

    func bootstrap() {
        if let urls = UserDefaults.standard.stringArray(forKey: "api_urls"), !urls.isEmpty {
            APIClient.shared.updateBaseURLs(urls)
        }
        Task {
            let urls = await APIClient.shared.fetchConfigURLs()
            if !urls.isEmpty {
                APIClient.shared.updateBaseURLs(urls)
                UserDefaults.standard.set(urls, forKey: "api_urls")
            }
        }
        if isAuthorized {
            Task {
                await refreshMe()
                await refreshUnread()
            }
        }
    }

    // MARK: auth persistence

    func saveAuth(profileJSON: JSON, token newToken: String) {
        token = newToken
        APIClient.shared.token = newToken
        Prefs.token = newToken
        let pid = profileJSON.int("id")
        if pid != 0 {
            profileId = pid
            Prefs.profileId = pid
            let full = ProfileFull(profileJSON)
            me = full
            Prefs.cachedMe = profileJSON
        }
        authPresented = false
        authReason = nil
    }

    func updateMe(_ profileJSON: JSON) {
        let pid = profileJSON.int("id")
        guard pid != 0, pid == profileId || profileId == 0 else { return }
        me = ProfileFull(profileJSON)
        Prefs.cachedMe = profileJSON
        if profileId == 0 { profileId = pid; Prefs.profileId = pid }
    }

    func replaceToken(_ newToken: String) {
        guard !newToken.isEmpty else { return }
        token = newToken
        APIClient.shared.token = newToken
        Prefs.token = newToken
    }

    func signOut() {
        token = ""
        profileId = 0
        me = nil
        unreadCount = 0
        APIClient.shared.token = ""
        Prefs.token = ""
        Prefs.profileId = 0
        Prefs.cachedMe = nil
        for key in ["last_release_id", "last_release_title", "last_episode_name"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    func requireAuth(reason: String? = nil) -> Bool {
        if isAuthorized { return true }
        authReason = reason
        authPresented = true
        return false
    }

    func handleError(_ error: Error) {
        if let api = error as? APIError {
            switch api {
            case .unauthorized:
                signOut()
                authReason = "Сессия истекла. Войдите снова."
                authPresented = true
                return
            default:
                showToast(api.errorDescription ?? "Произошла ошибка")
                return
            }
        }
        showToast("Произошла ошибка")
    }

    func showToast(_ message: String) {
        toastMessage = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.toastMessage = nil }
        }
    }

    // MARK: network refresh

    func refreshMe() async {
        guard isAuthorized else { return }
        await refreshFullProfile()
    }

    func refreshFullProfile() async {
        guard isAuthorized, profileId != 0 else { return }
        if let (p, _) = try? await APIClient.shared.profile(id: profileId), p.id == profileId, isAuthorized {
            me = p
            Prefs.cachedMe = p.raw
        }
    }

    func refreshUnread() async {
        guard isAuthorized else { return }
        let expected = profileId
        if let c = try? await APIClient.shared.notificationsCount(), expected == profileId {
            unreadCount = c
        }
    }

    // MARK: auth actions

    func signIn(login: String, password: String) async throws {
        let j = try await APIClient.shared.signIn(login: login, password: password)
        let tok = j["profileToken"].str("token")
        guard !tok.isEmpty, j["profile"].int("id") > 0 else { throw APIError.badResponse }
        saveAuth(profileJSON: j["profile"], token: tok)
        await refreshMe()
        await refreshUnread()
    }

    func verifyRegistration(login: String, email: String, password: String, code: String, hash: String = "") async throws {
        let j = try await APIClient.shared.verifyRegistration(login: login, email: email, password: password, code: code, hash: hash)
        let tok = j["profileToken"].str("token")
        guard !tok.isEmpty, j["profile"].int("id") > 0 else { throw APIError.badResponse }
        saveAuth(profileJSON: j["profile"], token: tok)
        await refreshMe()
    }

    func restoreVerify(data: String, password: String, hash: String, code: String) async throws {
        let j = try await APIClient.shared.restoreVerify(data: data, password: password, hash: hash, code: code)
        let tok = j["profileToken"].str("token")
        guard !tok.isEmpty, j["profile"].int("id") > 0 else { throw APIError.badResponse }
        saveAuth(profileJSON: j["profile"], token: tok)
        await refreshMe()
    }
}

extension APIClient {
    func updateBaseURLs(_ urls: [String]) {
        let normalized = urls.map { $0.hasSuffix("/") ? $0 : $0 + "/" }
        guard !normalized.isEmpty else { return }
        setBaseURLs(normalized)
    }
}
