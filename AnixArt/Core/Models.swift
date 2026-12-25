// language: Swift 5.9, file: Models.swift, target: iOS 16+
import Foundation

// MARK: - Small helpers

private func nonEmpty(_ s: String?) -> String? {
    guard let s, !s.isEmpty else { return nil }
    return s
}

private func httpURL(_ s: String?, poster: String? = nil, folder: String = "posters") -> String {
    if let s = nonEmpty(s) {
        if s.lowercased().hasPrefix("http") { return s }
        if s.contains("/") && (s.hasSuffix(".jpg") || s.hasSuffix(".png") || s.hasSuffix(".webp") || s.hasSuffix(".jpeg")) {
            return "https://s.anixmirai.com/\(s)"
        }
    }
    if let p = nonEmpty(poster) {
        if p.lowercased().hasPrefix("http") { return p }
        let ext = (p as NSString).pathExtension.isEmpty ? "jpg" : (p as NSString).pathExtension
        let name = (p as NSString).deletingPathExtension
        return "https://s.anixmirai.com/\(folder)/\(name).\(ext)"
    }
    return ""
}

// MARK: - Release

struct Release: Identifiable, Hashable {
    let id: Int
    let titleRu: String
    let titleOriginal: String
    let titleAlt: String
    let image: String
    let year: String
    let genres: [String]
    let country: String
    let director: String
    let author: String
    let translators: String
    let studio: String
    let description: String
    let note: String?
    let categoryId: Int
    let categoryName: String
    let statusId: Int
    let statusName: String
    let grade: Double
    let rating: Int
    let voteCount: Int
    let yourVote: Int
    let vote1: Int, vote2: Int, vote3: Int, vote4: Int, vote5: Int
    let episodesReleased: Int
    let episodesTotal: Int
    let duration: Int
    let season: Int
    let isFavorite: Bool
    let isViewed: Bool
    let profileListStatus: Int
    let isAdult: Bool
    let ageRating: Int
    let isPlayDisabled: Bool
    let isViewBlocked: Bool
    let commentCount: Int
    let favoritesCount: Int
    let watchingCount: Int
    let planCount: Int
    let completedCount: Int
    let holdOnCount: Int
    let droppedCount: Int
    let collectionCount: Int
    let relatedCount: Int
    let releaseDate: String
    let relatedId: Int
    let relatedName: String
    let screenshots: [String]
    let lastViewEpisodeName: String
    let lastViewEpisodePosition: Int
    let lastViewTimestamp: Int
    let lastUpdateDate: Int
    let creationDate: Int
    let episodesLastUpdate: Int
    let canTorlookSearch: Bool
    let relatedReleasesRaw: [JSON]
    let recommendedReleasesRaw: [JSON]
    let raw: JSON

    var title: String {
        if !titleRu.isEmpty { return titleRu }
        if !titleOriginal.isEmpty { return titleOriginal }
        return titleAlt
    }

    var hasImage: Bool { !image.isEmpty }

    var genresText: String { genres.joined(separator: ", ") }

    var episodesLabel: String {
        if episodesTotal > 0 {
            return episodesReleased > 0 ? "\(episodesReleased) / \(episodesTotal)" : "\(episodesTotal)"
        }
        return episodesReleased > 0 ? "\(episodesReleased)" : ""
    }

    var relatedReleases: [Release] { relatedReleasesRaw.map { Release($0) } }
    var recommendedReleases: [Release] { recommendedReleasesRaw.map { Release($0) } }

    init(_ j: JSON) {
        id = j.int("id")
        titleRu = j.str("title_ru")
        titleOriginal = j.str("title_original")
        titleAlt = j.str("title_alt")
        image = httpURL(j.optStr("image"), poster: j.optStr("poster"))
        year = j.str("year")
        if let arr = j["genres"].arrayValue {
            genres = arr.compactMap { $0.objectValue?["name"]?.stringValue ?? $0.stringValue }
        } else {
            genres = j.str("genres").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        country = j.str("country")
        director = j.str("director")
        author = j.str("author")
        translators = j.str("translators")
        studio = j.str("studio")
        description = j.str("description")
        note = j.optStr("note")
        categoryId = j["category"].int("id")
        categoryName = j["category"].str("name")
        statusId = j["status"].int("id", j.int("status_id"))
        statusName = j["status"].str("name")
        grade = j.dbl("grade")
        rating = j.int("rating")
        voteCount = j.int("vote_count")
        yourVote = j.optInt("your_vote") ?? j.int("my_vote")
        vote1 = j.int("vote_1_count")
        vote2 = j.int("vote_2_count")
        vote3 = j.int("vote_3_count")
        vote4 = j.int("vote_4_count")
        vote5 = j.int("vote_5_count")
        episodesReleased = j.int("episodes_released")
        episodesTotal = j.int("episodes_total")
        duration = j.int("duration")
        season = j.int("season")
        isFavorite = j.bool("is_favorite")
        isViewed = j.bool("is_viewed")
        profileListStatus = j.int("profile_list_status")
        isAdult = j.bool("is_adult")
        ageRating = j.int("age_rating")
        isPlayDisabled = j.bool("is_play_disabled")
        isViewBlocked = j.bool("is_view_blocked")
        commentCount = j.int("comment_count")
        favoritesCount = j.int("favorites_count")
        watchingCount = j.int("watching_count")
        planCount = j.int("plan_count")
        completedCount = j.int("completed_count")
        holdOnCount = j.int("hold_on_count")
        droppedCount = j.int("dropped_count")
        collectionCount = j.int("collection_count")
        relatedCount = j.int("related_count")
        releaseDate = j.str("release_date")
        relatedId = j["related"].int("id")
        relatedName = j["related"].str("name")
        var shots = j.strings("screenshot_images")
        if shots.isEmpty {
            shots = j.arr("screenshots").compactMap { item in
                if let s = item.stringValue { return s }
                return item.optStr("url") ?? item.optStr("image") ?? item.optStr("image_url")
            }
        }
        screenshots = shots.map { s in s.lowercased().hasPrefix("http") ? s : "https://s.anixmirai.com/screenshots/\(s)" }
        lastViewEpisodeName = j.str("last_view_episode_name")
        lastViewEpisodePosition = j["last_view_episode"].int("position")
        lastViewTimestamp = j.int("last_view_timestamp")
        lastUpdateDate = j.int("last_update_date")
        creationDate = j.int("creation_date")
        episodesLastUpdate = j["episode_last_update"].int("timestamp")
        canTorlookSearch = j.bool("can_torlook_search")
        relatedReleasesRaw = j.arr("related_releases")
        recommendedReleasesRaw = j.arr("recommended_releases")
        raw = j
    }
}

// MARK: - Profile

struct ProfileCompact: Identifiable, Hashable {
    let id: Int
    let login: String
    let avatar: String
    let banExpires: Int
    let banReason: String?
    let privilegeLevel: Int
    let badgeId: Int?
    let badgeName: String?
    let badgeUrl: String?
    let isBanned: Bool
    let isSponsor: Bool
    let isVerified: Bool
    let raw: JSON

    init(_ j: JSON) {
        id = j.int("id")
        login = j.str("login")
        avatar = httpURL(j.optStr("avatar"), folder: "avatars")
        banExpires = j.int("ban_expires")
        banReason = j.optStr("ban_reason")
        privilegeLevel = j.int("privilege_level")
        badgeId = j.optInt("badge_id")
        badgeName = j.optStr("badge_name")
        badgeUrl = j.optStr("badge_url")
        isBanned = j.bool("is_banned")
        isSponsor = j.bool("is_sponsor")
        isVerified = j.bool("is_verified")
        raw = j
    }
}

struct RoleItem: Hashable, Identifiable {
    let id: Int
    let name: String
    init(_ j: JSON) {
        id = j.int("id")
        name = j.optStr("name") ?? j.optStr("title") ?? j.str("role")
    }
}

struct ProfileFull: Identifiable, Hashable {
    let id: Int
    let login: String
    let avatar: String
    let status: String
    let banExpires: Int
    let banReason: String?
    let privilegeLevel: Int
    let badgeId: Int?
    let badgeName: String?
    let badgeUrl: String?
    let isBanned: Bool
    let isPermBanned: Bool
    let isSponsor: Bool
    let isVerified: Bool
    let isOnline: Bool
    let isBlocked: Bool
    let isMeBlocked: Bool
    let isDeleted: Bool
    let friendStatusRaw: JSON
    let isFriendRequestsDisallowed: Bool
    let isSocial: Bool
    let isSocialHidden: Bool
    let isCountsHidden: Bool
    let isStatsHidden: Bool
    let isCommentNotificationsEnabled: Bool
    let isEpisodeNotificationsEnabled: Bool
    let isIncognito: Bool
    let friendCount: Int
    let favoriteCount: Int
    let commentCount: Int
    let watchingCount: Int
    let planCount: Int
    let completedCount: Int
    let holdOnCount: Int
    let droppedCount: Int
    let collectionCount: Int
    let videoCount: Int
    let watchedEpisodeCount: Int
    let watchedTime: Int
    let ratingScore: Int
    let watchDynamics: [Int]
    let registerDate: Int
    let lastActivityTime: Int
    let vkPage: String
    let tgPage: String
    let discordPage: String
    let instPage: String
    let ttPage: String
    let roles: [RoleItem]
    let preferredGenres: [String]
    let raw: JSON

    var compact: ProfileCompact {
        ProfileCompact(raw)
    }

    var friendStatus: Int { friendStatusRaw.intValue ?? 0 }

    init(_ j: JSON) {
        id = j.int("id")
        login = j.str("login")
        avatar = httpURL(j.optStr("avatar"), folder: "avatars")
        status = j.str("status")
        banExpires = j.int("ban_expires")
        banReason = j.optStr("ban_reason")
        privilegeLevel = j.int("privilege_level")
        badgeId = j.optInt("badge_id")
        badgeName = j.optStr("badge_name")
        badgeUrl = j.optStr("badge_url")
        isBanned = j.bool("is_banned")
        isPermBanned = j.bool("is_perm_banned")
        isSponsor = j.bool("is_sponsor")
        isVerified = j.bool("is_verified")
        isOnline = j.bool("is_online")
        isBlocked = j.bool("is_blocked")
        isMeBlocked = j.bool("is_me_blocked")
        isDeleted = j.bool("is_deleted")
        friendStatusRaw = j["friend_status"]
        isFriendRequestsDisallowed = j.bool("is_friend_requests_disallowed")
        isSocial = j.bool("is_social")
        isSocialHidden = j.bool("is_social_hidden")
        isCountsHidden = j.bool("is_counts_hidden")
        isStatsHidden = j.bool("is_stats_hidden")
        isCommentNotificationsEnabled = j.bool("is_comment_notifications_enabled")
        isEpisodeNotificationsEnabled = j.bool("is_episode_notifications_enabled")
        isIncognito = j.bool("is_incognito")
        friendCount = j.int("friend_count")
        favoriteCount = j.int("favorite_count")
        commentCount = j.int("comment_count")
        watchingCount = j.int("watching_count")
        planCount = j.int("plan_count")
        completedCount = j.int("completed_count")
        holdOnCount = j.int("hold_on_count")
        droppedCount = j.int("dropped_count")
        collectionCount = j.int("collection_count")
        videoCount = j.int("video_count")
        watchedEpisodeCount = j.int("watched_episode_count")
        watchedTime = j.int("watched_time")
        ratingScore = j.int("rating_score")
        watchDynamics = j.arr("watch_dynamics").compactMap { $0.intValue }
        registerDate = j.int("register_date")
        lastActivityTime = j.int("last_activity_time")
        vkPage = j.str("vk_page")
        tgPage = j.str("tg_page")
        discordPage = j.str("discord_page")
        instPage = j.str("inst_page")
        ttPage = j.str("tt_page")
        roles = j.arr("roles").map { RoleItem($0) }
        preferredGenres = j.arr("preferred_genres").compactMap { $0.optStr("name") ?? $0.stringValue }
        raw = j
    }
}

// MARK: - Episodes

struct EpisodeTypeInfo: Identifiable, Hashable {
    let id: Int
    let name: String
    let icon: String
    let isSub: Bool
    let channelId: Int?
    let episodesCount: Int
    let viewCount: Int
    let pinned: Bool
    let quality: Int
    let raw: JSON

    init(_ j: JSON) {
        id = j.int("id")
        name = j.str("name")
        icon = httpURL(j.optStr("icon"), folder: "voiceovers")
        isSub = j.bool("is_sub")
        channelId = j.optInt("channel_id")
        episodesCount = j.int("episodes_count")
        viewCount = j.int("view_count")
        pinned = j.bool("pinned")
        quality = j.int("quality")
        raw = j
    }
}

struct EpisodeSource: Identifiable, Hashable {
    let id: Int
    let name: String
    let type: EpisodeTypeInfo?
    let episodesCount: Int
    let quality: Int
    let isDownloadDisabled: Bool
    let raw: JSON

    init(_ j: JSON) {
        id = j.int("id")
        name = j.str("name")
        type = j["type"].objectValue != nil ? EpisodeTypeInfo(j["type"]) : nil
        episodesCount = j.int("episodes_count")
        quality = j.int("quality")
        isDownloadDisabled = j.bool("is_download_disabled")
        raw = j
    }
}

struct EpisodeSegment: Hashable {
    let title: String
    let start: Int
    let end: Int
    let isSkippable: Bool
    init(_ j: JSON) {
        title = j.str("title")
        start = j.int("start")
        end = j.int("end")
        isSkippable = j.bool("is_skippable")
    }
}

struct Episode: Identifiable, Hashable {
    let releaseId: Int
    let sourceId: Int
    let position: Int
    let name: String
    let url: String
    let iframe: Bool
    let addedDate: Int
    let quality: Int
    let isFiller: Bool
    let isWatched: Bool
    let playbackDuration: Int
    let playbackPosition: Int
    let segments: [String: EpisodeSegment]
    let release: Release?
    let source: EpisodeSource?
    let raw: JSON

    var id: String { "\(releaseId)-\(sourceId)-\(position)" }

    var isDirectVideo: Bool {
        let lower = url.lowercased()
        return lower.hasSuffix(".m3u8") || lower.hasSuffix(".mp4") || lower.contains(".m3u8?") || lower.contains(".mp4?")
    }

    init(_ j: JSON) {
        releaseId = j.int("releaseId")
        sourceId = j.int("sourceId")
        position = j.int("position")
        name = j.str("name")
        url = j.str("url")
        iframe = j.bool("iframe")
        addedDate = j.int("addedDate")
        quality = j.int("quality")
        isFiller = j.bool("is_filler")
        isWatched = j.bool("is_watched")
        playbackDuration = j.int("playbackDuration")
        playbackPosition = j.int("playbackPosition")
        var segs: [String: EpisodeSegment] = [:]
        if let obj = j["segments"].objectValue {
            for (k, v) in obj where v.objectValue != nil { segs[k] = EpisodeSegment(v) }
        }
        segments = segs
        release = j["release"].objectValue != nil ? Release(j["release"]) : nil
        source = j["source"].objectValue != nil ? EpisodeSource(j["source"]) : nil
        raw = j
    }
}

// MARK: - Comments

struct Comment: Identifiable, Hashable {
    let id: Int
    let profile: ProfileCompact?
    let message: String
    let timestamp: Int
    let type: Int
    let vote: Int
    let voteCount: Int
    let likesCount: Int
    let isSpoiler: Bool
    let isEdited: Bool
    let isDeleted: Bool
    let isReply: Bool
    let replyCount: Int
    let parentCommentId: Int?
    let canLike: Bool
    let postedAtEpisode: Int?
    let releaseRaw: JSON
    let raw: JSON

    init(_ j: JSON) {
        id = j.int("id")
        profile = j["profile"].objectValue != nil ? ProfileCompact(j["profile"]) : nil
        message = j.str("message")
        timestamp = j.int("timestamp")
        type = j.int("type")
        vote = j.int("vote")
        voteCount = j.optInt("vote_count") ?? j.int("likes_count")
        likesCount = j.int("likes_count")
        isSpoiler = j.bool("is_spoiler")
        isEdited = j.bool("is_edited")
        isDeleted = j.bool("is_deleted")
        isReply = j.bool("is_reply")
        replyCount = j.int("reply_count")
        parentCommentId = j.optInt("parent_comment_id")
        canLike = j.bool("can_like", true)
        postedAtEpisode = j.optInt("posted_at_episode")
        releaseRaw = j["release"]
        raw = j
    }
}

// MARK: - Collections

struct Collection: Identifiable, Hashable {
    let id: Int
    let title: String
    let description: String
    let image: String
    let creator: ProfileCompact?
    let releaseCount: Int
    let releasesPreview: [Release]
    let favoritesCount: Int
    let commentCount: Int
    let isPrivate: Bool
    let isFavorite: Bool
    let hasRelease: Bool?
    let creationDate: Int
    let lastUpdateDate: Int
    let watchedCount: Int
    let raw: JSON

    init(_ j: JSON) {
        id = j.int("id")
        title = j.str("title")
        description = j.str("description")
        image = httpURL(j.optStr("image") ?? j.optStr("cover"), folder: "collections")
        let c = j["creator"]
        creator = c.objectValue != nil ? ProfileCompact(c) : nil
        releaseCount = j.optInt("release_count") ?? j.int("releases_count")
        releasesPreview = j.arr("releases_preview").compactMap { item in
            if item.objectValue != nil {
                if item["release"].objectValue != nil { return Release(item["release"]) }
                if item["id"].intValue != nil { return Release(item) }
            }
            return nil
        }
        favoritesCount = j.int("favorites_count")
        commentCount = j.int("comment_count")
        isPrivate = j.bool("is_private")
        isFavorite = j.bool("is_favorite")
        hasRelease = j["has_release"].boolValue
        creationDate = j.int("creation_date")
        lastUpdateDate = j.int("last_update_date")
        watchedCount = j.int("watched_count")
        raw = j
    }
}

// MARK: - Channels & articles

struct Channel: Identifiable, Hashable {
    let id: Int
    let title: String
    let description: String
    let avatar: String
    let cover: String
    let subscriberCount: Int
    let articleCount: Int
    let isSubscribed: Bool
    let isMuted: Bool
    let isBlog: Bool
    let isVerified: Bool
    let blogProfileId: Int?
    let permission: Int
    let isBlocked: Bool
    let isPermBlocked: Bool
    let isCreator: Bool
    let isAdminOrHigher: Bool
    let isCommentingEnabled: Bool
    let isSuggestionEnabled: Bool
    let badgeName: String?
    let badgeUrl: String?
    let raw: JSON

    init(_ j: JSON) {
        id = j.int("id")
        title = j.str("title")
        description = j.str("description")
        avatar = httpURL(j.optStr("avatar"), folder: "avatars")
        cover = httpURL(j.optStr("cover"), folder: "channels")
        subscriberCount = j.optInt("subscriber_count") ?? j.int("subscribers_count")
        articleCount = j.int("article_count")
        isSubscribed = j.bool("is_subscribed")
        isMuted = j.bool("is_muted")
        isBlog = j.bool("is_blog")
        isVerified = j.bool("is_verified")
        blogProfileId = j.optInt("blog_profile_id")
        permission = j.int("permission")
        isBlocked = j.bool("is_blocked")
        isPermBlocked = j.bool("is_perm_blocked")
        isCreator = j.bool("is_creator")
        isAdminOrHigher = j.bool("is_administrator_or_higher")
        isCommentingEnabled = j.bool("is_commenting_enabled", true)
        isSuggestionEnabled = j.bool("is_article_suggestion_enabled")
        badgeName = j.optStr("channel_badge_name")
        badgeUrl = j.optStr("channel_badge_url")
        raw = j
    }
}

struct ArticleBlock: Identifiable, Hashable {
    let id: String
    let type: String
    let text: String
    let items: [String]
    let url: String
    let image: String
    let raw: JSON

    init(_ j: JSON) {
        id = j.str("id")
        type = j.str("type", j.str("name"))
        let data = j["data"]
        var t = data.str("text")
        if t.isEmpty { t = data.str("content") }
        if t.isEmpty { t = j.str("text") }
        text = t
        var list: [String] = []
        if let arr = data["items"].arrayValue {
            list = arr.compactMap { it in
                if let s = it.stringValue { return s }
                return it.optStr("text") ?? it.optStr("value")
            }
        } else if let arr = data["rows"].arrayValue {
            list = arr.compactMap { $0.stringValue ?? $0.optStr("text") }
        }
        items = list
        var u = data.str("url")
        if u.isEmpty { u = data.str("src") }
        if u.isEmpty { u = data.str("href") }
        url = u
        var img = data.str("image")
        if img.isEmpty, type == "media" || type == "image" { img = data["items"][0].str("url", data.str("url")) }
        if img.isEmpty, let arr = data["images"].arrayValue, let first = arr.first {
            img = first.stringValue ?? first.optStr("url") ?? first.optStr("image") ?? ""
        }
        image = img
        raw = j
    }
}

struct Article: Identifiable, Hashable {
    let id: Int
    let channel: Channel?
    let author: ProfileCompact?
    let blocks: [ArticleBlock]
    let vote: Int
    let voteCount: Int
    let commentCount: Int
    let repostCount: Int
    let creationDate: Int
    let lastUpdateDate: Int
    let isPinned: Bool
    let isMuted: Bool
    let isSigned: Bool
    let isDeleted: Bool
    let repostArticleRaw: JSON
    let raw: JSON

    var titleText: String {
        if let h = blocks.first(where: { $0.type == "header" || $0.type == "title" }), !h.text.isEmpty { return h.text }
        if let p = blocks.first(where: { $0.type == "paragraph" }), !p.text.isEmpty { return p.text }
        return blocks.first?.text ?? ""
    }

    var previewImage: String {
        if let m = blocks.first(where: { !$0.image.isEmpty }) {
            let s = m.image
            return s.hasPrefix("http") ? s : "https://s.anixmirai.com/articles/\(s)"
        }
        return ""
    }

    var plainText: String {
        blocks.filter { $0.type == "paragraph" || $0.type == "quote" || $0.type == "header" }.map { $0.text }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    init(_ j: JSON) {
        id = j.int("id")
        channel = j["channel"].objectValue != nil ? Channel(j["channel"]) : nil
        author = j["author"].objectValue != nil ? ProfileCompact(j["author"]) : nil
        let payload = j["payload"]
        let decoded = payload.stringValue.flatMap { try? JSON.parse(Data($0.utf8)) } ?? payload
        blocks = decoded.arr("blocks").map { ArticleBlock($0) }
        vote = j.int("vote")
        voteCount = j.int("vote_count")
        commentCount = j.int("comment_count")
        repostCount = j.int("repost_count")
        creationDate = j.int("creation_date")
        lastUpdateDate = j.int("last_update_date")
        isPinned = j.bool("is_pinned")
        isMuted = j.bool("is_muted")
        isSigned = j.bool("is_signed")
        isDeleted = j.bool("is_deleted")
        repostArticleRaw = j["repost_article"]
        raw = j
    }
}

// MARK: - Notifications

struct AppNotification: Identifiable, Hashable {
    let id: Int
    let type: String
    let timestamp: Int
    let isNew: Bool
    let raw: JSON

    init(_ j: JSON) {
        id = j.int("id")
        type = j.str("type")
        timestamp = j.int("timestamp")
        isNew = j.bool("is_new")
        raw = j
    }

    var primaryProfile: ProfileCompact? {
        for key in ["by_profile", "profile", "friend", "author", "comment.profile", "watcher"] {
            var v: JSON = raw
            for part in key.split(separator: ".") { v = v[String(part)] }
            if v.objectValue != nil, v.intValue == nil, v.int("id") != 0 { return ProfileCompact(v) }
        }
        return raw["profile"].objectValue != nil ? ProfileCompact(raw["profile"]) : nil
    }

    var release: Release? {
        for key in ["release", "episode.release", "comment.release", "related_release"] {
            var v: JSON = raw
            for part in key.split(separator: ".") { v = v[String(part)] }
            if v.int("id") != 0, v["title_ru"].exists || v["title_original"].exists { return Release(v) }
        }
        return nil
    }

    var commentText: String {
        for key in ["comment.message", "message", "release_comment.message", "article_comment.message"] {
            var v: JSON = raw
            for part in key.split(separator: ".") { v = v[String(part)] }
            if let s = v.stringValue, !s.isEmpty { return s }
        }
        return ""
    }

    var article: Article? {
        let a = raw["article"]
        return a.int("id") != 0 ? Article(a) : nil
    }

    /// Human readable fallback line for the notification row.
    var fallbackText: String {
        let t = type.replacingOccurrences(of: "_", with: "").lowercased()
        switch t {
        case "friend": return "Заявка в друзья"
        case "episode": return "Новая серия"
        case "releasecomment": return "Новый комментарий к релизу"
        case "collectioncomment": return "Новый комментарий к коллекции"
        case "mycollectioncomment", "mycollection": return "Ответ на ваш комментарий к коллекции"
        case "article": return "Новая статья"
        case "articlecomment": return "Новый комментарий к статье"
        case "myarticlecomment", "myarticle": return "Ответ на ваш комментарий к статье"
        case "relatedrelease": return "Связанный релиз"
        default: return "Уведомление"
        }
    }

    var targetReleaseId: Int? {
        if let r = release, r.id != 0 { return r.id }
        for key in ["episode.release_id", "release_id", "related_release.id", "release.id"] {
            var v: JSON = raw
            for part in key.split(separator: ".") { v = v[String(part)] }
            if let i = v.intValue, i != 0 { return i }
        }
        return nil
    }

    var targetProfileId: Int? {
        for key in ["by_profile.id", "profile.id", "friend.id", "friend.profile.id"] {
            var v: JSON = raw
            for part in key.split(separator: ".") { v = v[String(part)] }
            if let i = v.intValue, i != 0 { return i }
        }
        return nil
    }
}

// MARK: - Filter

struct FilterParams: Hashable {
    var sort: Int = 0                 // 0 = date added desc (server default), 3 = popular desc
    var categories: Set<Int> = []     // category ids (single-select in UI)
    var statuses: Set<Int> = []       // status ids
    var genres: [String] = []
    var genresMode: Int = 0           // 0 all, 1 any, 2 exclude
    var types: [Int] = []
    var startYear: Int? = nil
    var endYear: Int? = nil
    var episodesFrom: Int? = nil
    var episodesTo: Int? = nil
    var durationFrom: Int? = nil
    var durationTo: Int? = nil
    var season: Int? = nil
    var studio: String = ""
    var country: String = ""
    var ageRatings: [Int] = []
    var profileListExclusions: [Int] = []

    var json: JSON {
        var o: [String: JSON] = [:]
        o["sort"] = .num(sort)
        if let c = categories.first { o["category_id"] = .num(c) }
        if let s = statuses.first { o["status_id"] = .num(s) }
        o["genres"] = .array(genres.map { .string($0) })
        o["genres_mode"] = .num(genresMode)
        o["types"] = .array(types.map { .num($0) })
        o["age_ratings"] = .array(ageRatings.map { .num($0) })
        o["profile_list_exclusions"] = .array(profileListExclusions.map { .num($0) })
        if let v = startYear { o["start_year"] = .num(v) }
        if let v = endYear { o["end_year"] = .num(v) }
        if let v = episodesFrom { o["episodes_from"] = .num(v) }
        if let v = episodesTo { o["episodes_to"] = .num(v) }
        if let v = durationFrom { o["episode_duration_from"] = .num(v) }
        if let v = durationTo { o["episode_duration_to"] = .num(v) }
        if let v = season { o["season"] = .num(v) }
        if !studio.isEmpty { o["studio"] = .string(studio) }
        if !country.isEmpty { o["country"] = .string(country) }
        return .object(o)
    }

    var activeCount: Int {
        var n = 0
        if !categories.isEmpty { n += 1 }
        if !statuses.isEmpty { n += 1 }
        if !genres.isEmpty { n += 1 }
        if !types.isEmpty { n += 1 }
        if startYear != nil || endYear != nil { n += 1 }
        if episodesFrom != nil || episodesTo != nil { n += 1 }
        if durationFrom != nil || durationTo != nil { n += 1 }
        if season != nil { n += 1 }
        if !studio.isEmpty { n += 1 }
        if !country.isEmpty { n += 1 }
        if !ageRatings.isEmpty { n += 1 }
        return n
    }
}

struct NamedValue: Identifiable, Hashable {
    let id: Int
    let name: String
}

enum ReleaseSort: Int, CaseIterable, Identifiable {
    case popularDesc = 3
    case popularAsc = 7
    case gradeDesc = 1
    case gradeAsc = 5
    case yearDesc = 2
    case yearAsc = 6
    case updatedDesc = 0
    case updatedAsc = 4
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .popularDesc: return "По популярности"
        case .popularAsc: return "По популярности (возр.)"
        case .gradeDesc: return "По оценке"
        case .gradeAsc: return "По оценке (возр.)"
        case .yearDesc: return "По году (новые)"
        case .yearAsc: return "По году (старые)"
        case .updatedDesc: return "По обновлению"
        case .updatedAsc: return "По обновлению (старые)"
        }
    }
}

enum ProfileListStatus: Int, CaseIterable, Identifiable {
    case watching = 1
    case planned = 2
    case completed = 3
    case holdOn = 4
    case dropped = 5
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .watching: return "Смотрю"
        case .planned: return "В планах"
        case .completed: return "Просмотрено"
        case .holdOn: return "Отложено"
        case .dropped: return "Брошено"
        }
    }
}
