// language: Swift 5.9, file: ScopedSearch.swift, target: iOS 16+
import SwiftUI

/// Contextual search inside a channel or a profile.
/// Supported scopes: "channel-subscribers", "profile-friends", "profile-collections".
struct ScopedSearch: View {
    let scope: String
    let target: Int
    let title: String

    @Environment(\.palette) private var p
    @State private var input = ""
    @State private var query = ""

    private var prompt: String {
        switch scope {
        case "channel-subscribers": return "Логин подписчика"
        case "profile-friends": return "Логин друга"
        case "profile-collections": return "Название коллекции"
        default: return "Введите запрос"
        }
    }

    private var hint: String {
        switch scope {
        case "channel-subscribers": return "Поиск среди подписчиков канала"
        case "profile-friends": return "Поиск среди друзей пользователя"
        case "profile-collections": return "Поиск среди коллекций пользователя"
        default: return "Введите запрос для поиска"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15))
                    .foregroundColor(p.textSecondary)
                TextField(prompt, text: $input)
                    .font(.system(size: 16))
                    .foregroundColor(p.textPrimary)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if !input.isEmpty {
                    Button {
                        input = ""
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 15)).foregroundColor(p.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(p.secondaryBg, in: Capsule())
            .overlay(Capsule().stroke(p.separator, lineWidth: 0.6))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            if query.isEmpty {
                EmptyStateView(icon: "magnifyingglass", title: "Поиск", message: hint)
                    .frame(maxHeight: .infinity)
            } else {
                results
                    .id("\(scope)|\(target)|\(query)")
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: input) {
            let q = input.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.isEmpty {
                query = ""
                return
            }
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            query = q
        }
    }

    @ViewBuilder
    private var results: some View {
        switch scope {
        case "profile-collections":
            ScopedCollectionsPane(target: target, query: query)
        default:
            ScopedProfilesPane(scope: scope, target: target, query: query)
        }
    }
}

private struct ScopedProfilesPane: View {
    @StateObject private var feed: PagedFeed<ProfileFull>
    private let emptyTitle: String

    init(scope: String, target: Int, query: String) {
        emptyTitle = scope == "channel-subscribers" ? "Подписчики не найдены" : "Друзья не найдены"
        _feed = StateObject(wrappedValue: PagedFeed<ProfileFull>(source: { page in
            switch scope {
            case "channel-subscribers":
                return try await APIClient.shared.searchChannelSubscribers(channelId: target, page: page, query: query)
            default:
                return try await APIClient.shared.searchProfileFriends(profileId: target, page: page, query: query)
            }
        }))
    }

    var body: some View {
        PagedProfilesView(feed: feed, emptyTitle: emptyTitle)
    }
}

private struct ScopedCollectionsPane: View {
    @StateObject private var feed: PagedFeed<Collection>

    init(target: Int, query: String) {
        _feed = StateObject(wrappedValue: PagedFeed<Collection>(source: { page in
            try await APIClient.shared.searchProfileCollections(profileId: target, page: page, query: query)
        }))
    }

    var body: some View {
        PagedCollectionsView(feed: feed, emptyTitle: "Коллекции не найдены")
    }
}
