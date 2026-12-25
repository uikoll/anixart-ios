// language: Swift 5.9, file: CommentVotesView.swift, target: iOS 16+
import SwiftUI

/// List of users who rated a comment: sort 0 — all, 1 — negative, 2 — positive.
struct CommentVotesView: View {
    let kind: CommentKind
    let commentId: Int

    @Environment(\.palette) private var p
    @State private var sort = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("Оценки", selection: $sort) {
                Text("Все").tag(0)
                Text("Негативные").tag(1)
                Text("Позитивные").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            VotesFeed(kind: kind, commentId: commentId, sort: sort)
                .id("\(kind.rawValue)-\(commentId)-\(sort)")
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Оценившие комментарий")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct VotesFeed: View {
    @StateObject private var feed: PagedFeed<ProfileFull>

    init(kind: CommentKind, commentId: Int, sort: Int) {
        _feed = StateObject(wrappedValue: PagedFeed<ProfileFull>(source: { page in
            try await APIClient.shared.commentVotes(kind: kind, commentId: commentId, page: page, sort: sort)
        }))
    }

    var body: some View {
        PagedProfilesView(feed: feed, emptyTitle: "Оценок пока нет", emptyMessage: "Этот комментарий ещё никто не оценивал")
    }
}
