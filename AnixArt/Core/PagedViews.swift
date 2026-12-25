// language: Swift 5.9, file: PagedViews.swift, target: iOS 16+
import SwiftUI

struct PagedReleasesView: View {
    @ObservedObject var feed: PagedFeed<Release>
    var emptyTitle: String = "Ой, а тут ничего нет!"
    var emptyMessage: String? = nil
    @Environment(\.palette) private var p

    var body: some View {
        ScrollView {
            if feed.isLoading && feed.items.isEmpty {
                LoadingView(text: "Загружаем релизы...")
                    .frame(maxWidth: .infinity, minHeight: 380)
            } else if let err = feed.error, feed.items.isEmpty {
                ErrorRetryView(message: err) {
                    Task { await feed.reload() }
                }
                .frame(minHeight: 380)
            } else if feed.items.isEmpty && feed.loadedOnce {
                EmptyStateView(icon: "tray", title: emptyTitle, message: emptyMessage)
                    .frame(minHeight: 380)
            } else {
                ReleaseGrid(releases: feed.items)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                LoadingMoreRow(isLoading: feed.isLoadingMore)
                Color.clear.frame(height: 1)
                    .onAppear { Task { await feed.loadMore() } }
            }
        }
        .refreshable { await feed.reload() }
        .task { await feed.loadFirstIfNeeded() }
    }
}

struct PagedCollectionsView: View {
    @ObservedObject var feed: PagedFeed<Collection>
    var emptyTitle: String = "Здесь пока пусто"
    var emptyMessage: String? = nil
    @Environment(\.palette) private var p
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            if feed.isLoading && feed.items.isEmpty {
                LoadingView(text: "Загружаем коллекции...").frame(minHeight: 360)
            } else if let err = feed.error, feed.items.isEmpty {
                ErrorRetryView(message: err) { Task { await feed.reload() } }.frame(minHeight: 360)
            } else if feed.items.isEmpty && feed.loadedOnce {
                EmptyStateView(icon: "rectangle.stack", title: emptyTitle, message: emptyMessage).frame(minHeight: 360)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    ForEach(feed.items) { c in
                        NavigationLink(value: Route.collection(c.id)) {
                            CollectionCardView(collection: c)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                LoadingMoreRow(isLoading: feed.isLoadingMore)
                Color.clear.frame(height: 1).onAppear { Task { await feed.loadMore() } }
            }
        }
        .refreshable { await feed.reload() }
        .task { await feed.loadFirstIfNeeded() }
    }
}

struct PagedProfilesView: View {
    @ObservedObject var feed: PagedFeed<ProfileFull>
    var emptyTitle: String = "Никого не найдено"
    var emptyMessage: String? = nil
    @Environment(\.palette) private var p

    var body: some View {
        ScrollView {
            if feed.isLoading && feed.items.isEmpty {
                LoadingView(text: "Загружаем профили...").frame(minHeight: 320)
            } else if let err = feed.error, feed.items.isEmpty {
                ErrorRetryView(message: err) { Task { await feed.reload() } }.frame(minHeight: 320)
            } else if feed.items.isEmpty && feed.loadedOnce {
                EmptyStateView(icon: "person.2", title: emptyTitle, message: emptyMessage).frame(minHeight: 320)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(feed.items) { prof in
                        NavigationLink(value: Route.profile(prof.id)) {
                            ProfileRowView(profile: prof)
                        }
                        .buttonStyle(.plain)
                        Divider().background(p.separator).padding(.leading, 72)
                    }
                }
                LoadingMoreRow(isLoading: feed.isLoadingMore)
                Color.clear.frame(height: 1).onAppear { Task { await feed.loadMore() } }
            }
        }
        .refreshable { await feed.reload() }
        .task { await feed.loadFirstIfNeeded() }
    }
}

struct ProfileRowView: View {
    let profile: ProfileFull
    @Environment(\.palette) private var p
    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                AvatarView(url: profile.avatar, size: 48)
                if profile.isOnline {
                    Circle().fill(Color(hex: 0x4CAF50)).frame(width: 11, height: 11)
                        .overlay(Circle().stroke(p.bg, lineWidth: 2))
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(profile.login)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(p.textPrimary)
                        .lineLimit(1)
                    if profile.isVerified {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 12)).foregroundColor(p.link)
                    }
                    if profile.isSponsor {
                        Image(systemName: "crown.fill").font(.system(size: 11)).foregroundColor(Color(hex: 0xFFC93C))
                    }
                }
                if !profile.status.isEmpty {
                    Text(profile.status).font(.system(size: 12)).foregroundColor(p.textSecondary).lineLimit(1)
                } else if profile.isBanned {
                    Text("Заблокирован").font(.system(size: 12)).foregroundColor(p.danger)
                }
            }
            Spacer(minLength: 0)
            if !profile.isCountsHidden {
                Text("\(profile.favoriteCount + profile.watchingCount + profile.planCount + profile.completedCount) в списках")
                    .font(.system(size: 11)).foregroundColor(p.textTertiary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

struct PagedCommentsList: View {
    @ObservedObject var feed: PagedFeed<Comment>
    let kind: CommentKind
    var targetId: Int = 0
    var emptyText: String = "Комментариев пока нет"
    @Environment(\.palette) private var p

    var body: some View {
        ScrollView {
            if feed.isLoading && feed.items.isEmpty {
                LoadingView(text: "Загружаем комментарии...").frame(minHeight: 300)
            } else if let err = feed.error, feed.items.isEmpty {
                ErrorRetryView(message: err) { Task { await feed.reload() } }.frame(minHeight: 300)
            } else if feed.items.isEmpty && feed.loadedOnce {
                EmptyStateView(icon: "bubble.left.and.bubble.right", title: emptyText, message: "Будьте первым, кто оставит комментарий").frame(minHeight: 300)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(feed.items) { c in
                        CommentCard(comment: c, kind: kind, targetId: targetId, onChanged: { Task { await feed.reload() } })
                        Divider().background(p.separator)
                    }
                }
                LoadingMoreRow(isLoading: feed.isLoadingMore)
                Color.clear.frame(height: 1).onAppear { Task { await feed.loadMore() } }
            }
        }
        .refreshable { await feed.reload() }
        .task { await feed.loadFirstIfNeeded() }
    }
}
