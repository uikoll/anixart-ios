// language: Swift 5.9, file: AnixartAPI.swift, target: iOS 16+
import Foundation

/// Thin typed layer over APIClient. Every method maps 1:1 to a Retrofit endpoint of the Android app.
struct PageResult<T> {
    let items: [T]
    var hasMore: Bool = false
}

enum CommentKind: String {
    case release = "release"
    case collection = "collection"
    case article = "article"

    var segment: String { "\(rawValue)/comment" }
}

extension APIClient {

    private func hasMore(_ json: JSON, count: Int) -> Bool {
        let last = json.int("total_page_count")
        let current = json.int("current_page")
        if last > 0 { return current < last || count >= 25 }
        return count >= 25
    }

    private func pageReleases(_ json: JSON, key: String = "content") -> PageResult<Release> {
        let items = json.arr(key).filter { $0.int("id") != 0 }.map { Release($0) }
        return PageResult(items: items, hasMore: hasMore(json, count: items.count))
    }

    private func pageComments(_ json: JSON) -> PageResult<Comment> {
        let items = json.arr("content").filter { $0.int("id") != 0 }.map { Comment($0) }
        return PageResult(items: items, hasMore: hasMore(json, count: items.count))
    }

    private func pageProfiles(_ json: JSON) -> PageResult<ProfileFull> {
        let items = json.arr("content").filter { $0.objectValue != nil && $0.int("id") != 0 }.map { ProfileFull($0) }
        return PageResult(items: items, hasMore: hasMore(json, count: items.count))
    }

    private func pageCollections(_ json: JSON) -> PageResult<Collection> {
        let items = json.arr("content").filter { $0.int("id") != 0 }.map { Collection($0) }
        return PageResult(items: items, hasMore: hasMore(json, count: items.count))
    }

    private func pageArticles(_ json: JSON) -> PageResult<Article> {
        let items = json.arr("content").filter { $0.int("id") != 0 }.map { Article($0) }
        return PageResult(items: items, hasMore: hasMore(json, count: items.count))
    }

    // MARK: - Social sign-in & QR

    func signInWithVk(accessToken: String) async throws -> JSON {
        try check(try await postForm("auth/vk", fields: ["vkAccessToken": accessToken]))
    }

    func signInWithTelegram(idToken: String) async throws -> JSON {
        try check(try await postForm("auth/telegram", fields: ["telegramIdToken": idToken]))
    }

    func signInWithYandex(accessToken: String) async throws -> JSON {
        try check(try await postForm("auth/yandex", fields: ["yandexAccessToken": accessToken]))
    }

    func qrCreate(device: String) async throws -> JSON {
        try check(try await postForm("auth/qr/create", fields: ["device": device]))
    }

    func qrStatus(key: String, secret: String) async throws -> JSON {
        try check(try await postForm("auth/qr/status", fields: ["key": key, "secret": secret]))
    }

    func qrOpen(key: String) async throws -> JSON {
        try check(try await postForm("auth/qr/open", fields: ["key": key]))
    }

    func qrConfirm(key: String, pin: String) async throws -> JSON {
        try check(try await postForm("auth/qr/confirm", fields: ["key": key, "pin": pin]))
    }

    func qrDecline(key: String) async throws -> JSON {
        try check(try await postForm("auth/qr/decline", fields: ["key": key]))
    }

    // MARK: - Config

    func fetchConfigURLs() async -> [String] {
        if let j = try? await get("config/urls", query: ["version_code":"26122510", "is_beta":"false"], token: ""),
           let urls = j["api_urls"].arrayValue?.compactMap({ $0.stringValue }), !urls.isEmpty {
            return urls.map { $0.hasSuffix("/") ? $0 : $0 + "/" }
        }
        return []
    }

    func fetchToggles() async -> JSON {
        (try? await get("config/toggles", query: ["version_code": "26122510", "is_beta": "false", "is_api_alt": "false"])) ?? .null
    }

    // MARK: - Auth

    func checkLogin(_ login: String) async throws -> JSON {
        try check(try await postForm("auth/checkLogin", fields: ["login": login]))
    }

    func signIn(login: String, password: String) async throws -> JSON {
        try check(try await postForm("auth/signIn", fields: ["login": login, "password": password]))
    }

    func signUp(login: String, email: String, password: String) async throws -> JSON {
        try check(try await postForm("auth/signUp", fields: ["login": login, "email": email, "password": password], headers: ["X-Long-Code": "1"]))
    }

    func verifyRegistration(login: String, email: String, password: String, code: String, hash: String = "") async throws -> JSON {
        var fields = ["login": login, "email": email, "password": password, "code": code, "hash": hash]
        fields["vkAccessToken"] = ""
        fields["googleIdToken"] = ""
        fields["telegramIdToken"] = ""
        fields["yandexAccessToken"] = ""
        return try check(try await postForm("auth/verify", fields: fields))
    }

    func resendCode(login: String, email: String, password: String, hash: String = "") async throws -> JSON {
        let fields = ["login": login, "email": email, "password": password, "hash": hash,
                      "vkAccessToken": "", "googleIdToken": "", "telegramIdToken": "", "yandexAccessToken": ""]
        return try check(try await postForm("auth/resend", fields: fields, headers: ["X-Long-Code": "1"]))
    }

    func restore(data: String) async throws -> JSON {
        let j = try await postForm("auth/restore", fields: ["data": data], headers: ["X-Long-Code": "1"])
        let code = j["code"].intValue ?? 0
        // 3 = the code was already sent recently; the response still carries hash/code_length
        if code == 0 || code == 3 { return j }
        if code == 401 { throw APIError.unauthorized }
        if code == 403 { throw APIError.banned(permanent: true) }
        if code == 402 { throw APIError.banned(permanent: false) }
        throw APIError.server(code: code, message: j.optStr("message"))
    }

    func restoreResend(data: String, password: String, hash: String) async throws -> JSON {
        try check(try await postForm("auth/restore/resend", fields: ["data": data, "password": password, "hash": hash], headers: ["X-Long-Code": "1"]))
    }

    func restoreVerify(data: String, password: String, hash: String, code: String) async throws -> JSON {
        try check(try await postForm("auth/restore/verify", fields: ["data": data, "password": password, "hash": hash, "code": code]))
    }

    // MARK: - Home / catalog / search

    func filter(page: Int, params: FilterParams, extended: Bool = true) async throws -> PageResult<Release> {
        let j = try await postOK("filter/\(page)", query: ["extended_mode": extended ? "true" : "false"], body: params.json)
        return pageReleases(j)
    }

    func searchReleases(page: Int, query: String, searchBy: Int = 0) async throws -> PageResult<Release> {
        let j = try await postOK("search/releases/\(page)", body: ["query": .string(query), "searchBy": .num(searchBy)], headers: ["API-Version": "v2"])
        let releases = j["releases"].arrayValue ?? j["content"].arrayValue ?? []
        let items = releases.filter { $0.int("id") != 0 }.map { Release($0) }
        return PageResult(items: items, hasMore: items.count >= 25)
    }

    func searchCollections(page: Int, query: String) async throws -> PageResult<Collection> {
        let j = try await postOK("search/collections/\(page)", body: ["query": .string(query), "searchBy": .num(0)])
        return pageCollections(j)
    }

    func searchProfiles(page: Int, query: String) async throws -> PageResult<ProfileFull> {
        let j = try await postOK("search/profiles/\(page)", body: ["query": .string(query), "searchBy": .num(0)])
        return pageProfiles(j)
    }

    func searchChannels(page: Int, query: String, isBlog: Bool? = nil, isSubscribed: Bool? = nil, permission: Int? = nil) async throws -> PageResult<Channel> {
        var body: [String: JSON] = ["query": .string(query)]
        if let isBlog { body["is_blog"] = .bool(isBlog) }
        if let isSubscribed { body["is_subscribed"] = .bool(isSubscribed) }
        if let permission { body["permission"] = .num(permission) }
        let j = try await postOK("search/channels/\(page)", body: .object(body))
        let items = j.arr("content").filter { $0.int("id") != 0 }.map { Channel($0) }
        return PageResult(items: items, hasMore: hasMore(j, count: items.count))
    }

    func searchArticles(page: Int, query: String, channelId: Int? = nil) async throws -> PageResult<Article> {
        var body: [String: JSON] = ["query": .string(query)]
        if let channelId { body["channel_id"] = .num(channelId) }
        let j = try await postOK("search/articles/\(page)", body: .object(body))
        let items = (j["articles"].arrayValue ?? j["content"].arrayValue ?? []).filter { $0.int("id") != 0 }.map { Article($0) }
        return PageResult(items: items, hasMore: hasMore(j, count: items.count))
    }

    func searchFavorites(page: Int, query: String) async throws -> PageResult<Release> {
        let j = try await postOK("search/favorites/\(page)", body: ["query": .string(query), "searchBy": .num(0)])
        return pageReleases(j)
    }

    func searchHistory(page: Int, query: String) async throws -> PageResult<Release> {
        let j = try await postOK("search/history/\(page)", body: ["query": .string(query), "searchBy": .num(0)])
        return pageReleases(j)
    }

    func searchProfileList(page: Int, query: String, status: Int) async throws -> PageResult<Release> {
        let j = try await postOK("search/profile/list/\(status)/\(page)", body: ["query": .string(query), "searchBy": .num(0)])
        return pageReleases(j)
    }

    func searchFavoriteCollections(page: Int, query: String) async throws -> PageResult<Collection> {
        let j = try await postOK("search/favoriteCollections/\(page)", body: ["query": .string(query), "searchBy": .num(0)])
        return pageCollections(j)
    }

    // MARK: - Discover

    func discoverHub(recommendationsPage: Int = -1, collectionsPage: Int = -1) async throws -> JSON {
        try await getOK("discover/hub", query: [
            "recommendations_previous_page": "\(recommendationsPage)",
            "collections_previous_page": "\(collectionsPage)"
        ])
    }

    func discoverRecommendations(page: Int, previousPage: Int = 0) async throws -> PageResult<Release> {
        let j = try await postOK("discover/recommendations/\(page)", query: ["previous_page": "\(previousPage)"])
        return pageReleases(j)
    }

    func discoverWatching(page: Int) async throws -> PageResult<Release> {
        let j = try await postOK("discover/watching/\(page)")
        return pageReleases(j)
    }

    // MARK: - Release

    func release(id: Int, extended: Bool = true) async throws -> Release {
        let j = try await getOK("release/\(id)", query: ["extended_mode": extended ? "true" : "false"])
        return Release(j["release"])
    }

    func randomRelease() async throws -> Release {
        let j = try await getOK("release/random", query: ["extended_mode": "true"])
        return Release(j["release"])
    }

    func releaseWithoutDetails(id: Int) async throws -> Release {
        let j = try await getOK("release/\(id)?details=false")
        return Release(j["release"])
    }

    func voteRelease(id: Int, vote: Int) async throws -> JSON {
        try await getOK("release/vote/add/\(id)/\(vote)")
    }

    func deleteVoteRelease(id: Int) async throws -> JSON {
        try await getOK("release/vote/delete/\(id)")
    }

    func favoriteAdd(id: Int) async throws -> JSON {
        try await getOK("favorite/add/\(id)")
    }

    func favoriteDelete(id: Int) async throws -> JSON {
        try await getOK("favorite/delete/\(id)")
    }

    func favorites(page: Int, sort: Int = 1, filterAnnounce: Int = 0) async throws -> PageResult<Release> {
        let j = try await getOK("favorite/all/\(page)", query: ["sort": "\(sort)", "filter_announce": "\(filterAnnounce)"])
        return pageReleases(j)
    }

    func profileListAdd(status: Int, releaseId: Int) async throws -> JSON {
        try await getOK("profile/list/add/\(status)/\(releaseId)")
    }

    func profileListDelete(status: Int, releaseId: Int) async throws -> JSON {
        try await getOK("profile/list/delete/\(status)/\(releaseId)")
    }

    func profileList(status: Int, page: Int, sort: Int = 1, filterAnnounce: Int = 0) async throws -> PageResult<Release> {
        let j = try await getOK("profile/list/all/\(status)/\(page)", query: ["sort": "\(sort)", "filter_announce": "\(filterAnnounce)"])
        return pageReleases(j)
    }

    func profileListByProfile(profileId: Int, status: Int, page: Int, sort: Int = 1, filterAnnounce: Int = 0) async throws -> PageResult<Release> {
        let j = try await getOK("profile/list/all/\(profileId)/\(status)/\(page)", query: ["sort": "\(sort)", "filter_announce": "\(filterAnnounce)"])
        return pageReleases(j)
    }

    func relatedReleases(relatedId: Int, page: Int) async throws -> PageResult<Release> {
        let j = try await getOK("related/\(relatedId)/\(page)", headers: ["API-Version": "v2"])
        return pageReleases(j)
    }

    // MARK: - Episodes

    func episodeTypes(releaseId: Int) async throws -> [EpisodeTypeInfo] {
        let j = try await getOK("episode/\(releaseId)")
        return j.arr("types").map { EpisodeTypeInfo($0) }
    }

    func episodeSources(releaseId: Int, typeId: Int) async throws -> [EpisodeSource] {
        let j = try await getOK("episode/\(releaseId)/\(typeId)")
        return j.arr("sources").map { EpisodeSource($0) }
    }

    func episodes(releaseId: Int, typeId: Int, sourceId: Int, sort: Int = 1) async throws -> [Episode] {
        let j = try await getOK("episode/\(releaseId)/\(typeId)/\(sourceId)", query: ["sort": "\(sort)"])
        return j.arr("episodes").map { Episode($0) }
    }

    func episodeTarget(releaseId: Int, sourceId: Int, position: Int) async throws -> Episode {
        let j = try await getOK("episode/target/\(releaseId)/\(sourceId)/\(position)")
        return Episode(j["episode"])
    }

    /// Download-flow variant: the server enforces download restrictions (codes 2 DOWNLOAD_RESTRICTED, 3 DOWNLOAD_SOURCE_RESTRICTED).
    func episodeDownloadTarget(releaseId: Int, sourceId: Int, position: Int) async throws -> Episode {
        let j = try await getOK("episode/target/\(releaseId)/\(sourceId)/\(position)", query: ["download": "true"])
        return Episode(j["episode"])
    }

    func episodeWatch(releaseId: Int, sourceId: Int, position: Int) async throws -> JSON {
        try await postOK("episode/watch/\(releaseId)/\(sourceId)/\(position)")
    }

    func episodeUnwatch(releaseId: Int, sourceId: Int, position: Int) async throws -> JSON {
        try await postOK("episode/unwatch/\(releaseId)/\(sourceId)/\(position)")
    }

    func episodesWatched(releaseIds: [Int]) async throws -> JSON {
        try await getOK("episode/watched", query: ["release_ids": releaseIds.map(String.init).joined(separator: ",")])
    }

    func episodeUpdates(releaseId: Int, page: Int) async throws -> JSON {
        try await getOK("episode/updates/\(releaseId)/\(page)")
    }

    // MARK: - History

    func history(page: Int) async throws -> PageResult<Release> {
        let j = try await getOK("history/\(page)")
        return pageReleases(j)
    }

    func historyAdd(releaseId: Int, sourceId: Int, position: Int) async throws -> JSON {
        try await getOK("history/add/\(releaseId)/\(sourceId)/\(position)")
    }

    func historyDelete(releaseId: Int) async throws -> JSON {
        try await getOK("history/delete/\(releaseId)")
    }

    // MARK: - Comments

    func comments(kind: CommentKind, id: Int, page: Int, sort: Int = 1) async throws -> PageResult<Comment> {
        let j = try await getOK("\(kind.segment)/all/\(id)/\(page)", query: ["sort": "\(sort)"])
        return pageComments(j)
    }

    func commentsPopular(kind: CommentKind, id: Int) async throws -> PageResult<Comment> {
        let j = try await getOK("\(kind.segment)/all/\(id)/popular")
        return pageComments(j)
    }

    /// The Android app calls `POST {prefix}/replies/{commentId}/0?sort={page}` — the page counter travels in `sort`.
    func commentReplies(kind: CommentKind, commentId: Int, page: Int, sort: Int = 0) async throws -> PageResult<Comment> {
        let j = try await postOK("\(kind.segment)/replies/\(commentId)/0", query: ["sort": "\(page)"])
        return pageComments(j)
    }

    func addComment(kind: CommentKind, id: Int, message: String, parentId: Int? = nil, replyToProfileId: Int? = nil, spoiler: Bool = false) async throws -> JSON {
        var body: [String: JSON] = ["message": .string(message), "spoiler": .bool(spoiler)]
        if let parentId { body["parentCommentId"] = .num(parentId) }
        if let replyToProfileId { body["replyToProfileId"] = .num(replyToProfileId) }
        return try await postOK("\(kind.segment)/add/\(id)", body: .object(body))
    }

    func deleteComment(kind: CommentKind, commentId: Int) async throws -> JSON {
        try await getOK("\(kind.segment)/delete/\(commentId)")
    }

    func editComment(kind: CommentKind, commentId: Int, message: String, spoiler: Bool = false) async throws -> JSON {
        try await postOK("\(kind.segment)/edit/\(commentId)", body: ["message": .string(message), "spoiler": .bool(spoiler)])
    }

    func voteComment(kind: CommentKind, commentId: Int, vote: Int) async throws -> JSON {
        try await getOK("\(kind.segment)/vote/\(commentId)/\(vote)")
    }

    func commentVotes(kind: CommentKind, commentId: Int, page: Int, sort: Int? = nil) async throws -> PageResult<ProfileFull> {
        var q: [String: String?] = [:]
        if let sort { q["sort"] = "\(sort)" }
        let j: JSON
        if kind == .article {
            j = try await postOK("\(kind.segment)/votes/\(commentId)/\(page)", query: q)
        } else {
            j = try await getOK("\(kind.segment)/votes/\(commentId)/\(page)", query: q)
        }
        return pageProfiles(j)
    }

    // MARK: - Profile

    func myProfileInfo() async throws -> JSON {
        try await getOK("profile/info")
    }

    func profile(id: Int) async throws -> (profile: ProfileFull, isMy: Bool) {
        let j = try await getOK("profile/\(id)")
        return (ProfileFull(j["profile"]), j.bool("is_my_profile"))
    }

    func profileSocial(id: Int) async throws -> JSON {
        try await getOK("profile/social/\(id)")
    }

    func profilePreferenceMy() async throws -> JSON {
        try await getOK("profile/preference/my")
    }

    func notificationPreferences() async throws -> JSON {
        try await getOK("profile/preference/notification/my")
    }

    func editStatus(_ status: String) async throws -> JSON {
        try await postOK("profile/preference/status/edit", body: ["status": .string(status)])
    }

    func editSocials(vk: String, tg: String, inst: String, tt: String, discord: String) async throws -> JSON {
        try await postOK("profile/preference/social/edit", body: [
            "vkPage": .string(vk), "tgPage": .string(tg), "instPage": .string(inst),
            "ttPage": .string(tt), "discordPage": .string(discord)
        ])
    }

    func uploadAvatar(_ data: Data) async throws -> JSON {
        try check(try await upload("profile/preference/avatar/edit", fileField: "image", filename: "avatar.jpg", mime: "image/jpeg", data: data, fields: ["name": ""]))
    }

    func deleteAvatar() async throws -> JSON {
        try await getOK("profile/preference/avatar/delete")
    }

    func changeLogin(_ login: String) async throws -> JSON {
        try await postOK("profile/preference/login/change", query: ["login": login])
    }

    func changePassword(current: String, new: String) async throws -> JSON {
        try await formOK("profile/preference/password/change", fields: ["current": current, "new": new])
    }

    func friends(profileId: Int, page: Int) async throws -> PageResult<ProfileFull> {
        pageProfiles(try await getOK("profile/friend/all/\(profileId)/\(page)"))
    }

    func friendRecommendations() async throws -> PageResult<ProfileFull> {
        pageProfiles(try await getOK("profile/friend/recommendations"))
    }

    func friendRequestsIn(page: Int) async throws -> PageResult<ProfileFull> {
        pageProfiles(try await getOK("profile/friend/requests/in/\(page)"))
    }

    func friendRequestsOut(page: Int) async throws -> PageResult<ProfileFull> {
        pageProfiles(try await getOK("profile/friend/requests/out/\(page)"))
    }

    func friendRequestSend(id: Int) async throws -> JSON {
        try await getOK("profile/friend/request/send/\(id)")
    }

    func friendRequestRemove(id: Int) async throws -> JSON {
        try await getOK("profile/friend/request/remove/\(id)")
    }

    func blockList(page: Int) async throws -> PageResult<ProfileFull> {
        pageProfiles(try await getOK("profile/blocklist/all/\(page)"))
    }

    func blockAdd(id: Int) async throws -> JSON {
        try await getOK("profile/blocklist/add/\(id)")
    }

    func blockRemove(id: Int) async throws -> JSON {
        try await getOK("profile/blocklist/remove/\(id)")
    }

    func profileCollections(profileId: Int, page: Int, sort: Int? = nil, releaseId: Int? = nil) async throws -> PageResult<Collection> {
        var q: [String: String?] = [:]
        if let sort { q["sort"] = "\(sort)" }
        if let releaseId { q["release_id"] = "\(releaseId)" }
        return pageCollections(try await getOK("collection/all/profile/\(profileId)/\(page)", query: q))
    }

    func profileComments(kind: CommentKind, profileId: Int, page: Int, sort: Int = 0) async throws -> PageResult<Comment> {
        pageComments(try await getOK("\(kind.segment)/all/profile/\(profileId)/\(page)", query: ["sort": "\(sort)"]))
    }

    func profileVotes(profileId: Int, page: Int, sort: Int? = nil) async throws -> PageResult<Release> {
        var q: [String: String?] = [:]
        if let sort { q["sort"] = "\(sort)" }
        return pageReleases(try await getOK("profile/vote/release/voted/\(profileId)/\(page)", query: q))
    }

    // MARK: - Collections

    func collectionHub() async throws -> JSON {
        try await getOK("collection/hub")
    }

    func collections(page: Int, previousPage: Int = 0, where whereId: Int = 0, sort: Int = 0) async throws -> PageResult<Collection> {
        pageCollections(try await getOK("collection/all/\(page)", query: ["previous_page": "\(previousPage)", "where": "\(whereId)", "sort": "\(sort)"]))
    }

    func collection(id: Int) async throws -> JSON {
        let response = try await get("collection/\(id)")
        switch response.int("code") {
        case 2, 3, 4:
            throw APIError.server(code: response.int("code"), message: "Коллекция закрыта или удалена автором")
        default: return try check(response)
        }
    }

    func collectionReleases(id: Int, page: Int) async throws -> PageResult<Release> {
        pageReleases(try await getOK("collection/\(id)/releases/\(page)"))
    }

    func collectionFavoriteAdd(id: Int) async throws -> JSON {
        try await getOK("collectionFavorite/add/\(id)")
    }

    func collectionFavoriteDelete(id: Int) async throws -> JSON {
        try await getOK("collectionFavorite/delete/\(id)")
    }

    func favoriteCollections(page: Int) async throws -> PageResult<Collection> {
        pageCollections(try await getOK("collectionFavorite/all/\(page)"))
    }

    func collectionMyReleases(collectionId: Int) async throws -> [Release] {
        let j = try await getOK("collectionMy/\(collectionId)/releases")
        return j.arr("content").map { Release($0) }
    }

    func collectionMyReleaseAdd(collectionId: Int, releaseId: Int) async throws -> JSON {
        try await getOK("collectionMy/release/add/\(collectionId)", query: ["release_id": "\(releaseId)"])
    }

    func collectionMyReleaseRemove(collectionId: Int, releaseId: Int) async throws -> JSON {
        try await getOK("collectionMy/release/remove/\(collectionId)", query: ["release_id": "\(releaseId)"])
    }

    func collectionMyForRelease(releaseId: Int, page: Int = 0) async throws -> PageResult<Collection> {
        pageCollections(try await getOK("collectionMy/all/release/\(releaseId)/\(page)"))
    }

    func collectionReleaseCollections(releaseId: Int, page: Int, friends: Bool? = nil) async throws -> PageResult<Collection> {
        var q: [String: String?] = ["sort": "0"]
        if let friends { q["friends"] = friends ? "true" : "false" }
        return pageCollections(try await getOK("collection/all/release/\(releaseId)/\(page)", query: q))
    }

    func createCollection(title: String, description: String, isPrivate: Bool, releaseIds: [Int] = []) async throws -> JSON {
        let body: JSON = [
            "title": .string(title), "description": .string(description), "is_private": .bool(isPrivate),
            "releases": .array(releaseIds.map { .num($0) })
        ]
        return try await postOK("collectionMy/create", body: body)
    }

    func editCollection(id: Int, title: String, description: String, isPrivate: Bool, releaseIds: [Int]? = nil) async throws -> JSON {
        var body: [String: JSON] = ["title": .string(title), "description": .string(description), "is_private": .bool(isPrivate)]
        if let releaseIds { body["releases"] = .array(releaseIds.map { .num($0) }) }
        return try await postOK("collectionMy/edit/\(id)", body: .object(body))
    }

    func deleteCollection(id: Int) async throws -> JSON {
        try await getOK("collectionMy/delete/\(id)")
    }

    // MARK: - Types / schedule / misc

    func types() async throws -> (types: [EpisodeTypeInfo], popular: [Int]) {
        let j = try await getOK("type/all")
        return (j.arr("types").map { EpisodeTypeInfo($0) }, j.arr("popular_type_ids").compactMap { $0.intValue })
    }

    func schedule() async throws -> JSON {
        try await getOK("schedule")
    }

    func releaseVideosMain(releaseId: Int) async throws -> JSON {
        try await getOK("video/release/\(releaseId)")
    }

    func releaseVideos(releaseId: Int, page: Int) async throws -> JSON {
        try await getOK("video/release/\(releaseId)/\(page)")
    }

    func streamingPlatforms(releaseId: Int) async throws -> JSON {
        try await getOK("release/streaming/platform/\(releaseId)")
    }

    // MARK: - Notifications

    func notificationsCount() async throws -> Int {
        let j = try await getOK("notification/count")
        return j.int("count")
    }

    func notifications(page: Int) async throws -> PageResult<AppNotification> {
        let j = try await getOK("notification/all/\(page)")
        let items = j.arr("content").filter { $0.objectValue != nil }.map { AppNotification($0) }
        return PageResult(items: items, hasMore: hasMore(j, count: items.count))
    }

    func notificationsRead() async throws -> JSON {
        try await getOK("notification/read")
    }

    func notificationsDeleteAll() async throws -> JSON {
        try await getOK("notification/delete/all")
    }

    // MARK: - Feed / channels / articles

    func feed(page: Int, channelId: Int? = nil, date: Int = 0) async throws -> PageResult<Article> {
        var q: [String: String?] = ["date": "\(date)"]
        if let channelId { q["channel_id"] = "\(channelId)" }
        return pageArticles(try await getOK("feed/all/\(page)", query: q))
    }

    func feedLatest() async throws -> JSON {
        try await getOK("feed/latest")
    }

    func feedLatestAll(page: Int) async throws -> PageResult<Article> {
        pageArticles(try await getOK("feed/latest/all/\(page)"))
    }

    func article(id: Int) async throws -> Article {
        let j = try await get("article/\(id)")
        if j.int("code") == 2 { throw APIError.server(code: 2, message: "Запись удалена или недоступна") }
        try check(j)
        return Article(j["article"])
    }

    func articleVote(id: Int, vote: Int) async throws -> JSON {
        try await getOK("article/vote/\(id)/\(vote)")
    }

    func articleMute(id: Int, muted: Bool) async throws -> JSON {
        try await getOK(muted ? "article/mute/\(id)" : "article/unmute/\(id)")
    }

    func articleReposts(id: Int, page: Int, sort: Int = 0) async throws -> PageResult<Article> {
        pageArticles(try await getOK("article/reposts/\(id)/\(page)", query: ["sort": "\(sort)"]))
    }

    func articleVotes(id: Int, page: Int, sort: Int? = nil) async throws -> PageResult<ProfileFull> {
        var q: [String: String?] = [:]
        if let sort { q["sort"] = "\(sort)" }
        return pageProfiles(try await postOK("article/votes/\(id)/\(page)", query: q))
    }

    /// View/read events for the recommendation feed. `type`: VIEW|OPEN|READ; `entryPoint`: UNKNOWN|ARTICLE|CHANNEL|FEED|LATEST|SEARCH.
    func articleEvent(ids: [Int], type: String, entryPoint: String) async throws -> JSON {
        try await postOK("article/event", body: [
            "type": .string(type),
            "entry_point": .string(entryPoint),
            "articles": .array(ids.map { .num($0) })
        ])
    }

    func channels(page: Int, isBlog: Bool? = nil, isSubscribed: Bool? = nil, permission: Int? = nil, sort: Int? = 1) async throws -> PageResult<Channel> {
        var body: [String: JSON] = [:]
        if let isBlog { body["is_blog"] = .bool(isBlog) }
        if let isSubscribed { body["is_subscribed"] = .bool(isSubscribed) }
        if let permission { body["permission"] = .num(permission) }
        if let sort { body["sort"] = .num(sort) }
        let j = try await postOK("channel/all/\(page)", body: .object(body))
        let items = j.arr("content").filter { $0.int("id") != 0 }.map { Channel($0) }
        return PageResult(items: items, hasMore: hasMore(j, count: items.count))
    }

    func managedChannels(page: Int, isSubscribed: Bool? = nil) async throws -> PageResult<Channel> {
        try await channels(page: page, isBlog: false, isSubscribed: isSubscribed, permission: 1, sort: 1)
    }

    func channel(id: Int) async throws -> Channel {
        let j = try await getOK("channel/\(id)")
        return Channel(j["channel"])
    }

    func subscribeChannel(id: Int, subscribe: Bool) async throws -> JSON {
        try await postOK(subscribe ? "channel/subscribe/\(id)" : "channel/unsubscribe/\(id)")
    }

    func channelSubscriptions(page: Int, sort: Int = 0) async throws -> PageResult<Channel> {
        let j = try await getOK("channel/subscription/all/\(page)", query: ["sort": "\(sort)"])
        let items = j.arr("content").filter { $0.int("id") != 0 }.map { Channel($0) }
        return PageResult(items: items, hasMore: hasMore(j, count: items.count))
    }

    func channelArticles(channelId: Int, page: Int) async throws -> PageResult<Article> {
        pageArticles(try await postOK("channel/\(channelId)/article/all/\(page)"))
    }

    func channelMute(id: Int, muted: Bool) async throws -> JSON {
        try await postOK(muted ? "channel/mute/\(id)" : "channel/unmute/\(id)")
    }

    // MARK: - Account actions

    func profileVotesUnvoted(page: Int) async throws -> PageResult<Release> {
        pageReleases(try await getOK("profile/vote/release/unvoted/\(page)"))
    }

    func deletionStatus() async throws -> JSON {
        try await getOK("profile/deletion/status")
    }

    func deletionRequest(password: String) async throws -> JSON {
        try await formOK("profile/deletion/request", fields: ["password": password])
    }

    func deletionCancel() async throws -> JSON {
        try await postOK("profile/deletion/cancel")
    }

    func toggleNotificationPreference(_ key: String) async throws -> JSON {
        try await getOK("profile/preference/notification/\(key)/edit")
    }

    func editNotificationStatuses(_ statuses: [Int]) async throws -> JSON {
        try await postOK("profile/preference/notification/status/edit", body: ["profileStatusNotificationPreferences": .array(statuses.map { .num($0) })])
    }

    func editNotificationTypes(_ typeIds: [Int]) async throws -> JSON {
        try await postOK("profile/preference/notification/type/edit", body: ["profileTypeNotificationPreferences": .array(typeIds.map { .num($0) })])
    }

    func editPinnedSection(_ id: Int) async throws -> JSON {
        try await postOK("profile/preference/section/edit", body: ["id": .num(id)])
    }

    func privacyEdit(kind: String, permission: Int) async throws -> JSON {
        try await postOK("profile/preference/privacy/\(kind)/edit", body: ["permission": .num(permission)])
    }

    func incognitoToggle() async throws -> JSON {
        try await getOK("profile/preference/privacy/incognito/edit")
    }

    func changeEmail(currentEmail: String, currentPassword: String, newEmail: String) async throws -> JSON {
        try await formOK("profile/preference/email/change", fields: ["current_email": currentEmail, "current_password": currentPassword, "new_email": newEmail], headers: ["API-Version": "v2"])
    }

    func changeEmailVerify(newEmail: String, code: Int, hash: String) async throws -> JSON {
        try await getOK("profile/preference/email/verify", query: ["new_email": newEmail, "code": "\(code)", "hash": hash])
    }

    // MARK: - Reports

    func reportReasons(kind: String) async throws -> [JSON] {
        let j = try await getOK("report/\(kind)/reasons")
        if let arr = j.arrayValue { return arr }
        return j["reasons"].arrayValue ?? j["content"].arrayValue ?? []
    }

    func report(kind: String, target: Int, reasonId: Int?, message: String?) async throws -> JSON {
        guard let reasonId else { throw APIError.badResponse }
        let body: [String: JSON] = ["entity_id": .num(target), "reason": .num(reasonId), "message": .string(message ?? "")]
        return try await postOK("report/\(kind)", body: .object(body))
    }
}
