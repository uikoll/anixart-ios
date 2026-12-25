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
struct ChannelsBrowseView: View {
    var body: some View { PlaceholderScreen(title: "Каналы") }
}
struct FeedView: View {
    var body: some View { PlaceholderScreen(title: "Лента") }
}
struct SearchView: View {
    var body: some View { PlaceholderScreen(title: "Поиск") }
}
