// language: Swift 5.9, file: AnixartAPI+Extras.swift, target: iOS 16+
import Foundation

extension APIClient {

    // MARK: - Badges

    func profileBadges(profileId: Int, recent: String = "") async throws -> JSON {
        try await getOK("profile/\(profileId)/badge/list", query: ["recent": recent])
    }

    func profileBadgeSection(profileId: Int, categoryId: Int, page: Int) async throws -> JSON {
        try await getOK("profile/\(profileId)/badge/list/\(categoryId)/\(page)")
    }

    /// Sets the displayed badge; returns the updated badge.
    func badgeEdit(id: Int) async throws -> JSON {
        try await getOK("profile/preference/badge/edit/\(id)")
    }

    func badgeRemove() async throws -> JSON {
        try await getOK("profile/preference/badge/remove")
    }

    func badgePin(id: Int) async throws -> JSON {
        try await postOK("profile/preference/badge/showcase/pin/\(id)")
    }

    func badgeUnpin(id: Int) async throws -> JSON {
        try await postOK("profile/preference/badge/showcase/unpin/\(id)")
    }

    func badgeReorder(ids: [Int]) async throws -> JSON {
        try await postOK("profile/preference/badge/showcase/reorder", body: ["ids": .array(ids.map { .num($0) })])
    }

    // MARK: - Videos & streaming

    func videoCategories() async throws -> JSON {
        try await getOK("video/release/categories")
    }

    func releaseVideoPage(releaseId: Int, page: Int) async throws -> JSON {
        try await getOK("video/release/\(releaseId)/\(page)")
    }

    func releaseVideoCategoryPage(releaseId: Int, categoryId: Int, page: Int) async throws -> JSON {
        try await getOK("video/release/\(releaseId)/category/\(categoryId)/\(page)")
    }

    func profileVideoPage(profileId: Int, page: Int) async throws -> JSON {
        try await getOK("video/profile/\(profileId)/\(page)")
    }

    // MARK: - Bookmark export / import

    func exportBookmarks(lists: [Int]) async throws -> [Release] {
        let j = try await postOK("export/bookmarks", body: ["bookmarksExportProfileLists": .array(lists.map { .num($0) })])
        return j.arr("releases").filter { $0.int("id") != 0 }.map { Release($0) }
    }

    func importBookmarks(importer: String, watching: [Int], plans: [Int], completed: [Int], holdOn: [Int], dropped: [Int]) async throws -> JSON {
        let body: JSON = [
            "selected_importer_name": .string(importer),
            "watching": .array(watching.map { .num($0) }),
            "plans": .array(plans.map { .num($0) }),
            "completed": .array(completed.map { .num($0) }),
            "holdOn": .array(holdOn.map { .num($0) }),
            "dropped": .array(dropped.map { .num($0) })
        ]
        return try await postOK("import/bookmarks", body: body)
    }

    func importStatus() async throws -> JSON {
        try await postOK("import/status")
    }

    // MARK: - Account activity

    func loginHistory(profileId: Int, page: Int) async throws -> PageResult<LoginChange> {
        let j = try await getOK("profile/login/history/all/\(profileId)/\(page)")
        let items = j.arr("content").filter { $0.int("id") != 0 }.map { LoginChange($0) }
        return PageResult(items: items, hasMore: items.count >= 25)
    }

    func deleteLoginHistory() async throws -> JSON {
        try await postOK("profile/preference/login/history/delete")
    }

    func healthStatus() async throws -> JSON {
        try await getOK("profile/health/status")
    }

    /// `profile/health/enforcement/{account|content}/all/{page}` returns a raw JSON array (no `code` wrapper).
    func enforcements(kind: String, page: Int) async throws -> [JSON] {
        let j = try await get("profile/health/enforcement/\(kind)/all/\(page)")
        if let arr = j.arrayValue { return arr }
        if let code = j["code"].intValue, code != 0 {
            if code == 401 { throw APIError.unauthorized }
            throw APIError.server(code: code, message: nil)
        }
        return j["content"].arrayValue ?? []
    }

    func appealEnforcement(id: Int, message: String) async throws -> JSON {
        try await postOK("profile/health/enforcement/\(id)/appeal", body: ["message": .string(message)])
    }

    func selectProfileTheme(id: Int) async throws -> JSON {
        try await postOK("profile/preference/themes/edit", body: ["id": .num(id)])
    }

    /// `profile/preference/email/change` — code 6 means the code was already sent recently; the hash is still returned.
    func changeEmailStart(currentEmail: String, currentPassword: String, newEmail: String) async throws -> JSON {
        let j = try await postForm(
            "profile/preference/email/change",
            fields: ["current_email": currentEmail, "current_password": currentPassword, "new_email": newEmail],
            headers: ["API-Version": "v2"]
        )
        let code = j.int("code")
        if code == 0 || code == 6 { return j }
        if code == 401 { throw APIError.unauthorized }
        if code == 403 { throw APIError.banned(permanent: true) }
        if code == 402 { throw APIError.banned(permanent: false) }
        throw APIError.server(code: code, message: j.optStr("message"))
    }

    // MARK: - Scoped search

    func profilesPage(_ j: JSON) -> PageResult<ProfileFull> {
        let items = j.arr("content").filter { $0.objectValue != nil && $0.int("id") != 0 }.map { ProfileFull($0) }
        let last = j.int("total_page_count")
        let cur = j.int("current_page")
        return PageResult(items: items, hasMore: items.count >= 25 || (last > 0 && cur < last))
    }

    func searchChannelSubscribers(channelId: Int, page: Int, query: String) async throws -> PageResult<ProfileFull> {
        let j = try await postOK("search/channel/\(channelId)/subscribers/\(page)", body: ["query": .string(query), "searchBy": .num(0)])
        return profilesPage(j)
    }

    func searchProfileFriends(profileId: Int, page: Int, query: String) async throws -> PageResult<ProfileFull> {
        let j = try await postOK("search/profile/friends/\(profileId)/\(page)", body: ["query": .string(query), "searchBy": .num(0)])
        return profilesPage(j)
    }

    func searchProfileCollections(profileId: Int, page: Int, query: String, releaseId: Int? = nil) async throws -> PageResult<Collection> {
        var q: [String: String?] = [:]
        if let releaseId { q["release_id"] = "\(releaseId)" }
        let j = try await postOK("search/profileCollections/\(profileId)/\(page)", query: q, body: ["query": .string(query), "searchBy": .num(0)])
        let items = j.arr("content").filter { $0.int("id") != 0 }.map { Collection($0) }
        return PageResult(items: items, hasMore: items.count >= 25)
    }
}
