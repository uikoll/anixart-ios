// language: Swift 5.9, file: Placeholders.swift, target: iOS 16+
import SwiftUI

struct PlaceholderScreen: View {
    let title: String
    var body: some View {
        Text(title).foregroundColor(.secondary)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct ProfileView: View {
    let profileId: Int
    var body: some View { PlaceholderScreen(title: "Профиль") }
}
struct ArticleView: View {
    let articleId: Int
    var body: some View { PlaceholderScreen(title: "Запись") }
}
struct ChannelView: View {
    let channelId: Int
    var body: some View { PlaceholderScreen(title: "Канал") }
}
struct NotificationsView: View {
    var body: some View { PlaceholderScreen(title: "Уведомления") }
}
struct SettingsView: View {
    var body: some View { PlaceholderScreen(title: "Настройки") }
}
struct NotificationPrefsView: View {
    var body: some View { PlaceholderScreen(title: "Настройки уведомлений") }
}
struct FriendsView: View {
    let profileId: Int
    var body: some View { PlaceholderScreen(title: "Друзья") }
}
struct ProfileListView: View {
    let profileId: Int
    let status: Int
    var body: some View { PlaceholderScreen(title: "Списки") }
}
struct ProfileVotesView: View {
    let profileId: Int
    var body: some View { PlaceholderScreen(title: "Оценки") }
}
struct ProfileCollectionsView: View {
    let profileId: Int
    var body: some View { PlaceholderScreen(title: "Коллекции") }
}
struct ProfileCommentsView: View {
    let profileId: Int
    var body: some View { PlaceholderScreen(title: "Комментарии") }
}
struct BlockListView: View {
    var body: some View { PlaceholderScreen(title: "Блоклист") }
}
struct ProfileEditView: View {
    var body: some View { PlaceholderScreen(title: "Редактировать профиль") }
}
struct ChannelsBrowseView: View {
    var body: some View { PlaceholderScreen(title: "Каналы") }
}
struct FeedView: View {
    var body: some View { PlaceholderScreen(title: "Лента") }
}
struct SearchView: View {
    var body: some View { PlaceholderScreen(title: "Поиск") }
}
