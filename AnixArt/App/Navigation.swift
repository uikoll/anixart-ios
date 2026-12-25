// language: Swift 5.9, file: Navigation.swift, target: iOS 16+
import SwiftUI

enum Route: Hashable {
    case release(Int)
    case profile(Int)
    case collection(Int)
    case article(Int)
    case channel(Int)
    case comments(CommentKind, Int, String)
    case replies(CommentKind, Int)
    case notifications
    case settings
    case notificationPrefs
    case schedule
    case top
    case collectionsHub
    case collectionsList(title: String, whereId: Int, sort: Int)
    case filtered(FilterParams, String, Bool)
    case recommendations
    case friends(Int)
    case profileList(Int, Int)
    case profileVotes(Int)
    case profileCollections(Int)
    case profileComments(Int)
    case blockList
    case profileEdit
    case channelsBrowse
}

struct RouteView: View {
    let route: Route

    var body: some View {
        switch route {
        case .release(let id):
            ReleaseView(releaseId: id)
        case .profile(let id):
            ProfileView(profileId: id)
        case .collection(let id):
            CollectionView(collectionId: id)
        case .article(let id):
            ArticleView(articleId: id)
        case .channel(let id):
            ChannelView(channelId: id)
        case .comments(let kind, let targetId, let title):
            CommentsView(kind: kind, targetId: targetId, title: title)
        case .replies(let kind, let commentId):
            RepliesView(kind: kind, commentId: commentId)
        case .notifications:
            NotificationsView()
        case .settings:
            SettingsView()
        case .notificationPrefs:
            NotificationPrefsView()
        case .schedule:
            ScheduleView()
        case .top:
            TopView()
        case .collectionsHub:
            CollectionsHubView()
        case .collectionsList(let title, let whereId, let sort):
            CollectionsListView(title: title, whereId: whereId, sort: sort)
        case .filtered(let params, let title, let isCustom):
            FilteredView(params: params, title: title, isCustomTab: isCustom)
        case .recommendations:
            RecommendationsView()
        case .friends(let profileId):
            FriendsView(profileId: profileId)
        case .profileList(let profileId, let status):
            ProfileListView(profileId: profileId, status: status)
        case .profileVotes(let profileId):
            ProfileVotesView(profileId: profileId)
        case .profileCollections(let profileId):
            ProfileCollectionsView(profileId: profileId)
        case .profileComments(let profileId):
            ProfileCommentsView(profileId: profileId)
        case .blockList:
            BlockListView()
        case .profileEdit:
            ProfileEditView()
        case .channelsBrowse:
            ChannelsBrowseView()
        }
    }
}

extension View {
    func withAppRoutes() -> some View {
        navigationDestination(for: Route.self) { route in
            RouteView(route: route)
        }
    }
}
