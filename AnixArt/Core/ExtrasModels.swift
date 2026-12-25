// language: Swift 5.9, file: ExtrasModels.swift, target: iOS 16+
import Foundation

func extraURL(_ s: String?, folder: String = "") -> String {
    guard let s, !s.isEmpty else { return "" }
    if s.lowercased().hasPrefix("http") { return s }
    if let f = Optional(folder), !f.isEmpty { return "https://s.anixmirai.com/\(f)/\(s)" }
    return s
}

/// Extras for the AnixArt port: badges, videos, streaming platforms, enforcements.

struct Badge: Identifiable, Hashable {
    let id: Int
    let name: String
    let description: String
    let rarity: String
    let type: Int
    let timestamp: Int
    let categoryId: Int
    let categoryTitle: String
    let imageUrl: String
    let imageMedium: String
    let imageSmall: String
    let isAvailable: Bool
    let isOwned: Bool
    let isSelected: Bool
    let isShowcased: Bool
    let ownership: Double
    let awardText: String
    let raw: JSON

    init(_ j: JSON) {
        id = j.int("id")
        name = j.str("name")
        description = j.str("description")
        rarity = j.str("rarity")
        type = j.int("type")
        timestamp = j.int("timestamp")
        categoryId = j["category"].int("id")
        categoryTitle = j["category"].optStr("title") ?? j["category"].str("name")
        imageUrl = extraURL(j.optStr("image_url") ?? j.optStr("image_medium_url") ?? j.optStr("image_small_url"), folder: "badges/images")
        imageMedium = extraURL(j.optStr("image_medium_url") ?? j.optStr("image_url"), folder: "badges/images")
        imageSmall = extraURL(j.optStr("image_small_url") ?? j.optStr("image_url"), folder: "badges/images")
        isAvailable = j.bool("is_available", true)
        isOwned = j.bool("is_owned")
        isSelected = j.bool("is_selected")
        isShowcased = j.bool("is_showcased")
        ownership = j.dbl("ownership_percentage")
        let award = j["award"]
        awardText = award.optStr("title") ?? award.str("name")
        raw = j
    }

    var rarityTitle: String {
        switch rarity.lowercased() {
        case "common": return "Обычный"
        case "uncommon": return "Необычный"
        case "rare": return "Редкий"
        case "epic": return "Эпический"
        case "legendary": return "Легендарный"
        default: return rarity.isEmpty ? "Значок" : rarity
        }
    }

    var rarityColor: String {
        switch rarity.lowercased() {
        case "common": return "6B6B6B"
        case "uncommon": return "27734B"
        case "rare": return "3869B1"
        case "epic": return "8549AC"
        case "legendary": return "8B621D"
        default: return "6B6B6B"
        }
    }
}

struct VideoItem: Identifiable, Hashable {
    let id: Int
    let title: String
    let image: String
    let url: String
    let playerUrl: String
    let categoryId: Int
    let categoryName: String
    let hostingName: String
    let hostingIcon: String
    let timestamp: Int
    let favoritesCount: Int
    let isFavorite: Bool
    let raw: JSON

    init(_ j: JSON) {
        id = j.int("id")
        title = j.str("title")
        image = extraURL(j.optStr("image"), folder: "videos")
        url = j.str("url")
        playerUrl = j.str("player_url")
        categoryId = j["category"].int("id")
        categoryName = j["category"].str("name")
        hostingName = j["hosting"].str("name")
        hostingIcon = extraURL(j["hosting"].optStr("icon"), folder: "hostings")
        timestamp = j.int("timestamp")
        favoritesCount = j.optInt("favorites_count") ?? j.int("favorite_count")
        isFavorite = j.bool("is_favorite")
        raw = j
    }

    var link: String { !playerUrl.isEmpty ? playerUrl : url }
    var webLink: URL? {
        let s = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.hasPrefix("//") { return URL(string: "https:" + s) }
        if s.lowercased().hasPrefix("http") { return URL(string: s) }
        return URL(string: "https://" + s)
    }
}

struct VideoBanner: Identifiable, Hashable {
    // The API sends no id for banners; derive a stable one from the payload.
    let name: String
    let image: String
    let value: String
    let actionId: Int
    let isNew: Bool

    var id: String { "\(actionId)|\(value)|\(name)|\(image)" }

    init(_ j: JSON) {
        name = j.str("name")
        image = extraURL(j.optStr("image"), folder: "banners")
        value = j.str("value")
        actionId = j.int("action_id")
        isNew = j.bool("is_new")
    }

    var targetURL: URL? {
        guard actionId == 1 else { return nil }
        let s = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lowercased().hasPrefix("http") { return URL(string: s) }
        return nil
    }
}

struct StreamingPlatform: Identifiable, Hashable {
    let id: Int
    let name: String
    let icon: String
    let url: String

    init(_ j: JSON) {
        id = j.int("id")
        name = j.str("name")
        icon = extraURL(j.optStr("icon"), folder: "streaming")
        url = j.str("url")
    }

    var link: URL? {
        let s = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        return URL(string: s.lowercased().hasPrefix("http") ? s : "https://" + s)
    }
}

struct Enforcement: Identifiable, Hashable {
    let id: Int
    let reason: String
    let creation: Int
    let isRevoked: Bool
    let revocation: Int
    let appealStatus: String
    let appealType: String
    let appealProcessMessage: String
    let appealExpires: Int
    let appealSubmit: Int
    let raw: JSON

    init(_ j: JSON) {
        id = j.int("id")
        reason = j.str("reason")
        creation = j.int("creation_timestamp")
        isRevoked = j.bool("is_revoked")
        revocation = j.int("revocation_timestamp")
        let st = j["appeal_status"]
        appealStatus = st.stringValue ?? (st.objectValue?["name"]?.stringValue ?? "")
        let tp = j["appeal_type"]
        appealType = (tp.stringValue ?? (tp.objectValue?["name"]?.stringValue ?? "")).uppercased()
        appealProcessMessage = j.str("appeal_process_message")
        appealExpires = j.int("appeal_expires_timestamp")
        appealSubmit = j.int("appeal_submit_timestamp")
        raw = j
    }

    var statusTitle: String {
        if isRevoked { return "Снято" }
        switch appealStatus.uppercased() {
        case "PENDING", "SUBMITTED", "ON_REVIEW": return "Обжалование на рассмотрении"
        case "APPROVED", "ACCEPTED": return "Обжалование одобрено"
        case "REJECTED", "DECLINED": return "Обжалование отклонено"
        default: return "Активно"
        }
    }
}

struct LoginChange: Identifiable, Hashable {
    let id: Int
    let newLogin: String
    let timestamp: Int
    let raw: JSON

    init(_ j: JSON) {
        id = j.int("id")
        newLogin = j.optStr("new_login") ?? j.str("newLogin")
        timestamp = j.int("timestamp")
        raw = j
    }
}
