// language: Swift 5.9, file: CommentsView.swift, target: iOS 16+
import SwiftUI

struct CommentCard: View {
    let comment: Comment
    let kind: CommentKind
    var targetId: Int = 0
    var onChanged: (() -> Void)? = nil

    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var spoilerRevealed = false
    @State private var replySheet = false
    @State private var showDeleteConfirm = false
    @State private var busyVote = false

    private var isMine: Bool {
        session.isAuthorized && comment.profile?.id == session.profileId
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                if let prof = comment.profile, prof.id != 0 {
                    NavigationLink(value: Route.profile(prof.id)) {
                        AvatarView(url: prof.avatar, size: 34)
                    }
                    .buttonStyle(.plain)
                } else {
                    AvatarView(url: "", size: 34)
                }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        if let prof = comment.profile {
                            NavigationLink(value: Route.profile(prof.id)) {
                                Text(prof.login)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(p.textPrimary)
                                    .lineLimit(1)
                            }
                            .buttonStyle(.plain)
                            if prof.isVerified {
                                Image(systemName: "checkmark.seal.fill").font(.system(size: 11)).foregroundColor(p.link)
                            }
                            if prof.isSponsor {
                                Image(systemName: "crown.fill").font(.system(size: 10)).foregroundColor(Color(hex: 0xFFC93C))
                            }
                        }
                    }
                    HStack(spacing: 5) {
                        Text(timeAgo(comment.timestamp)).font(.system(size: 11)).foregroundColor(p.textTertiary)
                        if comment.isEdited {
                            Text("· изменён").font(.system(size: 11)).foregroundColor(p.textTertiary)
                        }
                        if let ep = comment.postedAtEpisode, ep > 0 {
                            Text("· серия \(ep)").font(.system(size: 11)).foregroundColor(p.textTertiary)
                        }
                    }
                }
                Spacer(minLength: 0)
                if session.isAuthorized {
                    Menu {
                        if isMine {
                            Button("Удалить", role: .destructive) { showDeleteConfirm = true }
                        } else {
                            NavigationLink(value: Route.report("comment_\(kind.rawValue)", comment.id)) {
                                Label("Пожаловаться", systemImage: "flag")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis").font(.system(size: 14, weight: .semibold)).foregroundColor(p.textTertiary).frame(width: 30, height: 30)
                    }
                }
            }

            if comment.isDeleted {
                Text("Комментарий удалён").font(.system(size: 13)).italic().foregroundColor(p.textTertiary)
            } else if comment.isSpoiler && !spoilerRevealed {
                Button {
                    spoilerRevealed = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "eye.slash").font(.system(size: 12))
                        Text("Спойлер. Нажмите, чтобы прочитать").font(.system(size: 13, weight: .medium))
                    }
                    .foregroundColor(p.textSecondary)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                Text(comment.message)
                    .font(.system(size: 14))
                    .foregroundColor(p.textPrimary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !comment.isDeleted {
                HStack(spacing: 6) {
                    Button {
                        vote(1)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: comment.vote == 1 ? "hand.thumbsup.fill" : "hand.thumbsup")
                                .font(.system(size: 12))
                            Text("\(comment.voteCount)").font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(comment.vote == 1 ? p.accent : p.textSecondary)
                        .padding(.horizontal, 10).frame(height: 30)
                        .background(Capsule().fill(comment.vote == 1 ? p.accentSoft : p.secondaryBg))
                    }
                    .buttonStyle(.plain)
                    .disabled(busyVote)

                    Button {
                        vote(2)
                    } label: {
                        Image(systemName: comment.vote == 2 ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                            .font(.system(size: 12))
                            .foregroundColor(comment.vote == 2 ? p.accent : p.textSecondary)
                            .frame(width: 34, height: 30)
                            .background(Capsule().fill(comment.vote == 2 ? p.accentSoft : p.secondaryBg))
                    }
                    .buttonStyle(.plain)
                    .disabled(busyVote)

                    if comment.replyCount > 0 {
                        NavigationLink(value: Route.replies(kind, comment.id, targetId)) {
                            HStack(spacing: 4) {
                                Image(systemName: "arrowshape.turn.up.left").font(.system(size: 11))
                                Text("Ответы \(comment.replyCount)").font(.system(size: 12, weight: .medium))
                            }
                            .foregroundColor(p.accent)
                            .padding(.horizontal, 10).frame(height: 30)
                            .background(Capsule().fill(p.accentSoft))
                        }
                        .buttonStyle(.plain)
                    }

                    if comment.voteCount != 0 {
                        NavigationLink(value: Route.commentVotes(kind, comment.id)) {
                            Text("Оценили")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(p.textSecondary)
                                .padding(.horizontal, 10).frame(height: 30)
                                .background(Capsule().fill(p.secondaryBg))
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer(minLength: 0)

                    if targetId != 0 {
                        Button {
                            if session.requireAuth(reason: "Войдите, чтобы отвечать на комментарии") {
                                replySheet = true
                            }
                        } label: {
                            Text("Ответить").font(.system(size: 12, weight: .medium)).foregroundColor(p.textSecondary)
                                .padding(.horizontal, 10).frame(height: 30)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .sheet(isPresented: $replySheet) {
            CommentComposerSheet(kind: kind, targetId: targetId, parentId: comment.id, replyToProfileId: comment.profile?.id, replyToLogin: comment.profile?.login ?? "") {
                onChanged?()
            }
        }
        .confirmationDialog("Удалить комментарий?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { deleteComment() }
            Button("Отмена", role: .cancel) {}
        }
    }

    private func vote(_ newVote: Int) {
        guard session.requireAuth(reason: "Войдите, чтобы оценивать комментарии") else { return }
        busyVote = true
        Task {
            do {
                _ = try await APIClient.shared.voteComment(kind: kind, commentId: comment.id, vote: newVote)
                onChanged?()
            } catch { session.handleError(error) }
            busyVote = false
        }
    }

    private func deleteComment() {
        Task {
            do {
                _ = try await APIClient.shared.deleteComment(kind: kind, commentId: comment.id)
                session.showToast("Комментарий удалён")
                onChanged?()
            } catch { session.handleError(error) }
        }
    }
}

/// Composer used both for new comments and replies.
struct CommentComposerSheet: View {
    let kind: CommentKind
    let targetId: Int
    var parentId: Int? = nil
    var replyToProfileId: Int? = nil
    var replyToLogin: String = ""
    var onPosted: () -> Void

    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var spoiler = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if let error { ErrorBanner(message: error) }
                if replyToProfileId != nil && !replyToLogin.isEmpty {
                    Text("Ответ пользователю \(replyToLogin)").font(.system(size: 13)).foregroundColor(p.textSecondary)
                }
                TextEditor(text: $text)
                    .font(.system(size: 15))
                    .foregroundColor(p.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(minHeight: 150)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("Ваш комментарий").font(.system(size: 15)).foregroundColor(p.textTertiary).padding(.horizontal, 15).padding(.vertical, 18).allowsHitTesting(false)
                        }
                    }
                Toggle(isOn: $spoiler) {
                    Text("Содержит спойлер").font(.system(size: 14)).foregroundColor(p.textPrimary)
                }
                .tint(p.accent)
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(p.bg.ignoresSafeArea())
            .navigationTitle(parentId == nil ? "Комментарий" : "Ответ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Отмена") { dismiss() }.foregroundColor(p.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        send()
                    } label: {
                        if busy { ProgressView().tint(p.accent) } else { Text("Отправить").font(.system(size: 15, weight: .semibold)).foregroundColor(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? p.textTertiary : p.accent) }
                    }
                    .disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func send() {
        let msg = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !msg.isEmpty, !busy else { return }
        busy = true
        error = nil
        Task {
            do {
                _ = try await APIClient.shared.addComment(kind: kind, id: targetId, message: msg, parentId: parentId, replyToProfileId: replyToProfileId, spoiler: spoiler)
                await MainActor.run {
                    busy = false
                    onPosted()
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    busy = false
                    self.error = errorMessage(error)
                }
            }
        }
    }
}

// MARK: - Comments screen

struct CommentsView: View {
    let kind: CommentKind
    let targetId: Int
    let title: String

    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @StateObject private var feed: PagedFeed<Comment>
    @State private var composerShown = false

    init(kind: CommentKind, targetId: Int, title: String) {
        self.kind = kind
        self.targetId = targetId
        self.title = title
        _feed = StateObject(wrappedValue: PagedFeed<Comment>(source: { page in
            try await APIClient.shared.comments(kind: kind, id: targetId, page: page, sort: 1)
        }))
    }

    var body: some View {
        VStack(spacing: 0) {
            PagedCommentsList(feed: feed, kind: kind, targetId: targetId)
            bottomBar
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $composerShown) {
            CommentComposerSheet(kind: kind, targetId: targetId) {
                Task { await feed.reload() }
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 10) {
            if session.isAuthorized {
                Button {
                    composerShown = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.pencil")
                        Text("Написать комментарий").font(.system(size: 14, weight: .medium))
                        Spacer()
                    }
                    .foregroundColor(p.textSecondary)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .frame(maxWidth: .infinity)
                    .background(p.secondaryBg, in: Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Button("Войти, чтобы написать комментарий") {
                    session.authReason = "Войдите, чтобы оставлять комментарии"
                    session.authPresented = true
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(p.accent)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(p.bg)
        .overlay(alignment: .top) { Rectangle().fill(p.separator).frame(height: 0.5) }
    }
}

struct RepliesView: View {
    let kind: CommentKind
    let commentId: Int
    let targetId: Int
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @StateObject private var feed: PagedFeed<Comment>
    @State private var composerShown = false

    init(kind: CommentKind, commentId: Int, targetId: Int) {
        self.kind = kind
        self.commentId = commentId
        self.targetId = targetId
        _feed = StateObject(wrappedValue: PagedFeed<Comment>(source: { page in
            try await APIClient.shared.commentReplies(kind: kind, commentId: commentId, page: page, sort: 0)
        }))
    }

    var body: some View {
        VStack(spacing: 0) {
            PagedCommentsList(feed: feed, kind: kind, targetId: targetId, emptyText: "Ответов пока нет")
            HStack {
                if session.isAuthorized {
                    Button {
                        composerShown = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.pencil")
                            Text("Ответить").font(.system(size: 14, weight: .medium))
                            Spacer()
                        }
                        .foregroundColor(p.textSecondary)
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .frame(maxWidth: .infinity)
                        .background(p.secondaryBg, in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button("Войти, чтобы ответить") { session.authPresented = true }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(p.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(p.bg)
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Ответы")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $composerShown) {
            CommentComposerSheet(kind: kind, targetId: targetId, parentId: commentId, replyToProfileId: nil, replyToLogin: "") {
                Task { await feed.reload() }
            }
        }
    }
}
