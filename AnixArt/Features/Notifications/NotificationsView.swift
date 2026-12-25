// language: Swift 5.9, file: NotificationsView.swift, target: iOS 16+
import SwiftUI

extension AppNotification {
    var normalizedType: String {
        type.replacingOccurrences(of: "_", with: "").lowercased()
    }

    var actor: ProfileCompact? {
        for key in ["by_profile", "profile", "friend", "actor", "comment.profile", "release_comment.profile"] {
            var v: JSON = raw
            for part in key.split(separator: ".") { v = v[String(part)] }
            if v.objectValue != nil, v.int("id") != 0 { return ProfileCompact(v) }
        }
        return nil
    }

    var titleText: String {
        let login = actor?.login ?? ""
        let who = login.isEmpty ? "Пользователь" : login
        let relTitle = release?.title ?? ""
        switch normalizedType {
        case "friend":
            return login.isEmpty ? "Заявка в друзья" : "\(who) хочет добавить вас в друзья"
        case "episode":
            return relTitle.isEmpty ? "Новая серия" : "Новая серия · \(relTitle)"
        case "releasecomment":
            return "\(who) прокомментировал(а) релиз" + (relTitle.isEmpty ? "" : " «\(relTitle)»")
        case "collectioncomment":
            let cTitle = raw["collection"].str("title")
            return "\(who) прокомментировал(а) коллекцию" + (cTitle.isEmpty ? "" : " «\(cTitle)»")
        case "mycollectioncomment":
            return "\(who) ответил(а) на ваш комментарий к коллекции"
        case "articlenotification", "article":
            return "Новая запись" + (article?.titleText.isEmpty == false ? ": \(article!.titleText)" : "")
        case "articlecomment":
            return "\(who) прокомментировал(а) запись"
        case "myarticlecomment":
            return "\(who) ответил(а) на ваш комментарий к записи"
        case "relatedrelease":
            return relTitle.isEmpty ? "Новый связанный релиз" : "Связанный релиз · \(relTitle)"
        default:
            return fallbackText
        }
    }

    var iconName: String {
        switch normalizedType {
        case "friend": return "person.badge.plus"
        case "episode": return "play.rectangle.fill"
        case "releasecomment", "myreleasecomment": return "bubble.left.fill"
        case "collectioncomment", "mycollectioncomment": return "rectangle.stack.fill"
        case "articlenotification", "article": return "doc.text.fill"
        case "articlecomment", "myarticlecomment": return "text.bubble.fill"
        case "relatedrelease": return "link"
        default: return "bell.fill"
        }
    }

    var iconColor: Color {
        switch normalizedType {
        case "friend": return Color(hex: 0x9C27B0)
        case "episode": return Color(hex: 0x2196F3)
        case "releasecomment", "myreleasecomment": return Color(hex: 0x4CAF50)
        case "collectioncomment", "mycollectioncomment": return Color(hex: 0x9C27B0)
        case "articlenotification", "article": return Color(hex: 0xFF6B35)
        case "articlecomment", "myarticlecomment": return Color(hex: 0xFF9800)
        default: return Color(hex: 0xFF9800)
        }
    }

    var imageURL: String {
        if let r = release, !r.image.isEmpty { return r.image }
        if let a = article, !a.previewImage.isEmpty { return a.previewImage }
        let c = raw["collection"]
        if c.objectValue != nil, !c.str("image").isEmpty { return c.str("image") }
        if let p = actor, !p.avatar.isEmpty { return p.avatar }
        return ""
    }

    var commentPreview: String {
        for key in ["comment.message", "release_comment.message", "article_comment.message", "message", "comment"] {
            var v: JSON = raw
            for part in key.split(separator: ".") { v = v[String(part)] }
            if let s = v.stringValue, !s.isEmpty { return s }
        }
        return ""
    }

    var targetRoute: Route? {
        if let art = article, art.id != 0 { return .article(art.id) }
        if let rid = targetReleaseId { return .release(rid) }
        if let pid = targetProfileId { return .profile(pid) }
        return nil
    }
}

struct NotificationsView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @StateObject private var feed = PagedFeed<AppNotification>(source: { page in
        try await APIClient.shared.notifications(page: page)
    })
    @State private var showClearConfirm = false

    var body: some View {
        Group {
            if !session.isAuthorized {
                NeedAuthPane(title: "Уведомления", message: "Войдите, чтобы видеть уведомления о новых сериях, комментариях и заявках в друзья.")
            } else {
                ScrollView {
                    if feed.isLoading && feed.items.isEmpty {
                        LoadingView(text: "Загружаем уведомления...").frame(minHeight: 360)
                    } else if let err = feed.error, feed.items.isEmpty {
                        ErrorRetryView(message: err) { Task { await feed.reload() } }.frame(minHeight: 360)
                    } else if feed.items.isEmpty && feed.loadedOnce {
                        EmptyStateView(icon: "bell.slash", title: "Нет уведомлений", message: "Здесь появятся новые серии, комментарии и другие события").frame(minHeight: 360)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(feed.items) { n in
                                NotificationRow(notification: n)
                                    .onAppear { Task { await feed.loadMoreIfNeeded(current: n) } }
                                Divider().background(p.separator).padding(.leading, 76)
                            }
                        }
                        LoadingMoreRow(isLoading: feed.isLoadingMore)
                        Color.clear.frame(height: 1).onAppear { Task { await feed.loadMore() } }
                    }
                }
                .refreshable { await feed.reload() }
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Уведомления")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    NavigationLink(value: Route.notificationPrefs) {
                        Label("Настройки уведомлений", systemImage: "gearshape")
                    }
                    Button {
                        showClearConfirm = true
                    } label: {
                        Label("Очистить уведомления", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold)).foregroundColor(p.textPrimary)
                }
            }
        }
        .task {
            guard session.isAuthorized else { return }
            await feed.loadFirstIfNeeded()
            if session.unreadCount > 0 {
                _ = try? await APIClient.shared.notificationsRead()
                session.unreadCount = 0
            }
        }
        .confirmationDialog("Очистить все уведомления?", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("Очистить", role: .destructive) {
                Task {
                    _ = try? await APIClient.shared.notificationsDeleteAll()
                    await feed.reload()
                    session.unreadCount = 0
                }
            }
            Button("Отмена", role: .cancel) {}
        }
    }
}

struct NotificationRow: View {
    let notification: AppNotification
    @Environment(\.palette) private var p

    var body: some View {
        if let route = notification.targetRoute {
            NavigationLink(value: route) { row }.buttonStyle(.plain)
        } else {
            row
        }
    }

    private var row: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                RemoteImage(url: notification.imageURL)
                    .frame(width: 48, height: 48)
                    .clipShape(Circle())
                    .background(p.secondaryBg)
                Image(systemName: notification.iconName)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(notification.iconColor))
                    .overlay(Circle().stroke(p.bg, lineWidth: 2))
                    .offset(x: 4, y: 4)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(notification.titleText)
                    .font(.system(size: 14, weight: notification.isNew ? .semibold : .medium))
                    .foregroundColor(p.textPrimary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                if !notification.commentPreview.isEmpty {
                    Text(notification.commentPreview)
                        .font(.system(size: 13))
                        .foregroundColor(p.textSecondary)
                        .lineLimit(2)
                }
                Text(timeAgo(notification.timestamp))
                    .font(.system(size: 11))
                    .foregroundColor(p.textTertiary)
            }
            Spacer(minLength: 4)
            if notification.isNew {
                Circle().fill(p.brandPink).frame(width: 8, height: 8).padding(.top, 6)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

// MARK: - Notification preferences

struct NotificationPrefsView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var prefs: JSON?
    @State private var loading = true
    @State private var statuses: Set<Int> = []
    @State private var busy: Set<String> = []

    private let toggles: [(field: String, key: String, title: String, subtitle: String)] = [
        ("is_episode_notifications_enabled", "episode", "Уведомления о сериях", "Получать уведомления о выходе новых серий"),
        ("is_first_episode_notification_enabled", "episode/first", "Только первая серия", "Получать только одно уведомление о первой серии"),
        ("is_comment_notifications_enabled", "comment", "Уведомления о комментариях", "Ответы на ваши комментарии"),
        ("is_my_article_comment_notifications_enabled", "my/article/comment", "Ответы на записи", "Ответы на комментарии к вашим записям"),
        ("is_my_collection_comment_notifications_enabled", "my/collection/comment", "Ответы на коллекции", "Ответы на комментарии к вашим коллекциям"),
        ("is_article_notifications_enabled", "article", "Уведомления о новых записях", "Новые записи в подписанных каналах и блогах"),
        ("is_related_release_notifications_enabled", "related/release", "Связанные релизы", "Уведомления о новых связанных релизах"),
        ("is_report_process_notifications_enabled", "report/process", "Результаты жалоб", "Push о результате рассмотрения жалоб"),
        ("is_release_type_notifications_enabled", "selected/releases", "Уведомления из списков", "Уведомления от озвучек по отдельным релизам")
    ]

    private let statusItems: [(id: Int, name: String, title: String)] = [
        (0, "FAVORITE_STATUS", "Избранное"),
        (1, "STATUS_WATCHING", "Смотрю"),
        (2, "STATUS_PLAN", "В планах"),
        (3, "STATUS_COMPLETED", "Просмотрено"),
        (4, "STATUS_HOLD_ON", "Отложено"),
        (5, "STATUS_DROPPED", "Брошено")
    ]

    var body: some View {
        ScrollView {
            if loading && prefs == nil {
                LoadingView(text: "Загружаем настройки...").frame(minHeight: 360)
            } else if !session.isAuthorized {
                NeedAuthPane(title: "Настройки уведомлений", message: "Войдите, чтобы настроить уведомления.")
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    sectionTitle("Уведомления")
                    VStack(spacing: 0) {
                        ForEach(Array(toggles.enumerated()), id: \.offset) { idx, item in
                            toggleRow(item)
                            if idx < toggles.count - 1 {
                                Divider().background(p.separator).padding(.leading, 14)
                            }
                        }
                    }
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    sectionTitle("Уведомления из списков")
                    Text("Выберите списки, о новых сериях из которых вы хотите получать уведомления.")
                        .font(.system(size: 12)).foregroundColor(p.textTertiary)
                    FlowLayout(spacing: 8) {
                        ForEach(statusItems, id: \.id) { item in
                            let active = statuses.contains(item.id)
                            Button {
                                statuses = Set([item.id])
                                Task { await saveStatuses() }
                            } label: {
                                ChipLabel(text: item.title, filled: active, color: p.accent, textColor: active ? p.onAccent : nil)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Можно выбрать только один список за раз. Нажмите ещё раз, чтобы выключить.")
                        .font(.system(size: 11)).foregroundColor(p.textTertiary)
                }
                .padding(16)
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Настройки уведомлений")
        .navigationBarTitleDisplayMode(.inline)
        .task { if prefs == nil { await load() } }
    }

    private func sectionTitle(_ s: String) -> some View {
        Text(s).font(.system(size: 15, weight: .bold)).foregroundColor(p.textPrimary)
    }

    private func toggleRow(_ item: (field: String, key: String, title: String, subtitle: String)) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                Text(item.subtitle).font(.system(size: 11)).foregroundColor(p.textTertiary)
            }
            Spacer()
            if busy.contains(item.key) {
                ProgressView().tint(p.accent)
            } else {
                Toggle("", isOn: Binding(
                    get: { prefs?.bool(item.field) ?? false },
                    set: { _ in Task { await toggle(item) } }
                ))
                .labelsHidden()
                .tint(p.accent)
            }
        }
        .padding(14)
    }

    private func load() async {
        do {
            let j = try await APIClient.shared.notificationPreferences()
            await MainActor.run {
                prefs = j
                let names = j.arr("profileStatusNotificationPreferences").compactMap { $0.optStr("status") ?? $0.stringValue }
                var set = Set<Int>()
                for n in names {
                    if let item = statusItems.first(where: { $0.name == n }) { set.insert(item.id) }
                }
                statuses = set
                loading = false
            }
        } catch {
            await MainActor.run {
                loading = false
                session.handleError(error)
            }
        }
    }

    private func toggle(_ item: (field: String, key: String, title: String, subtitle: String)) async {
        guard !busy.contains(item.key) else { return }
        busy.insert(item.key)
        do {
            _ = try await APIClient.shared.toggleNotificationPreference(item.key)
            await load()
        } catch { session.handleError(error) }
        busy.remove(item.key)
    }

    private func saveStatuses() async {
        do {
            _ = try await APIClient.shared.editNotificationStatuses(Array(statuses).sorted())
            await load()
        } catch {
            session.handleError(error)
            await load()
        }
    }
}
