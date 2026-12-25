// language: Swift 5.9, file: ProfileView.swift, target: iOS 16+
import SwiftUI

enum ProfileSection: Int, CaseIterable, Identifiable {
    case stats, lists, votes, collections, comments
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .stats: return "Статистика"
        case .lists: return "Списки"
        case .votes: return "Оценки"
        case .collections: return "Коллекции"
        case .comments: return "Комментарии"
        }
    }
    var icon: String {
        switch self {
        case .stats: return "chart.bar.fill"
        case .lists: return "list.bullet"
        case .votes: return "star.fill"
        case .collections: return "rectangle.stack.fill"
        case .comments: return "bubble.right.fill"
        }
    }
}

struct ProfileView: View {
    let profileId: Int
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    @State private var profile: ProfileFull?
    @State private var isMy = false
    @State private var loading = true
    @State private var error: String?
    @State private var section: ProfileSection = .stats
    @State private var collections: [Collection] = []
    @State private var comments: [Comment] = []
    @State private var extrasLoaded = false
    @State private var friendBusy = false
    @State private var blockBusy = false
    @State private var shareItem: ShareSheetItem?
    @State private var showBlockConfirm = false

    private var targetId: Int { profileId == 0 ? session.profileId : profileId }

    var body: some View {
        ScrollView {
            if targetId == 0 {
                NeedAuthPane(title: "Профиль", message: "Войдите, чтобы открыть свой профиль.")
                    .frame(minHeight: 500)
            } else if loading && profile == nil {
                LoadingView(text: "Загружаем профиль...").frame(minHeight: 500)
            } else if let error, profile == nil {
                ErrorRetryView(message: error) { Task { await load() } }.frame(minHeight: 500)
            } else if let prof = profile {
                content(prof)
            }
        }
        .refreshable { await load() }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(isMy ? "Мой профиль" : (profile?.login ?? "Профиль"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isMy {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Route.profileEdit) {
                        Image(systemName: "pencil").font(.system(size: 15, weight: .semibold)).foregroundColor(p.accent)
                    }
                }
            }
        }
        .task(id: targetId) { await load() }
        .onChange(of: section) { _ in Task { await loadExtras(force: false) } }
        .sheet(item: $shareItem) { item in ShareSheet(items: item.items) }
        .confirmationDialog("Заблокировать пользователя?", isPresented: $showBlockConfirm, titleVisibility: .visible) {
            Button("Заблокировать", role: .destructive) { Task { await block(true) } }
            Button("Отмена", role: .cancel) {}
        }
    }

    // MARK: content

    private func content(_ prof: ProfileFull) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            header(prof)
            sectionChips
            sectionContent(prof)
        }
        .padding(.bottom, 28)
    }

    private func header(_ prof: ProfileFull) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: [p.brandPink.opacity(0.65), p.navActivePill.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(height: 104)
                HStack(alignment: .bottom, spacing: 12) {
                    AvatarView(url: prof.avatar, size: 88)
                        .overlay(Circle().stroke(p.bg, lineWidth: 3))
                        .offset(y: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(prof.login)
                                .font(.system(size: 19, weight: .bold))
                                .foregroundColor(p.textPrimary)
                                .lineLimit(1)
                            if prof.isVerified {
                                Image(systemName: "checkmark.seal.fill").font(.system(size: 14)).foregroundColor(p.link)
                            }
                            if prof.isSponsor {
                                Image(systemName: "crown.fill").font(.system(size: 12)).foregroundColor(Color(hex: 0xFFC93C))
                            }
                        }
                        HStack(spacing: 5) {
                            if prof.isOnline {
                                Circle().fill(Color(hex: 0x4CAF50)).frame(width: 7, height: 7)
                            }
                            Text(prof.isOnline ? "в сети" : "был(а) \(timeAgo(prof.lastActivityTime))")
                                .font(.system(size: 11)).foregroundColor(p.textSecondary)
                            if let badge = prof.badgeName, !badge.isEmpty {
                                Text("· \(badge)").font(.system(size: 11)).foregroundColor(p.textSecondary).lineLimit(1)
                            }
                        }
                    }
                    .padding(.bottom, 6)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 104)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal, 16)

            VStack(alignment: .leading, spacing: 10) {
                if !prof.status.isEmpty {
                    Text(prof.status)
                        .font(.system(size: 14))
                        .foregroundColor(p.textPrimary)
                }
                if !prof.roles.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(prof.roles) { role in
                            ChipLabel(text: role.name, filled: true, color: p.brandPink, textColor: .white)
                        }
                    }
                }
                Text("На проекте с \(formatDate(prof.registerDate, "d MMM yyyy")) · Рейтинг \(prof.ratingScore)")
                    .font(.system(size: 12))
                    .foregroundColor(p.textSecondary)

                if prof.isBanned {
                    ErrorBanner(message: prof.banReason?.isEmpty == false ? "Аккаунт заблокирован: \(prof.banReason!)" : "Аккаунт заблокирован")
                }
                if prof.isDeleted {
                    notice("Профиль удалён", icon: "person.fill.xmark")
                }
                if prof.isMeBlocked {
                    notice("Пользователь внёс Вас в свой блоклист. Вы не можете просматривать информацию этого профиля.", icon: "hand.raised.fill")
                }
                if !prof.isMeBlocked && !prof.isDeleted && (prof.isStatsHidden || prof.isCountsHidden || prof.isSocialHidden) {
                    notice("У пользователя установлены настройки приватности. Некоторая информация для Вас может быть недоступна.", icon: "lock.fill")
                }

                actions(prof)
                friendsRow(prof)
                quickLinks(prof)
            }
            .padding(.horizontal, 16)
        }
    }

    private func quickLinks(_ prof: ProfileFull) -> some View {
        HStack(spacing: 8) {
            NavigationLink(value: Route.badges(prof.id)) {
                quickLinkLabel(icon: "rosette", title: "Значки")
            }
            .buttonStyle(.plain)
            NavigationLink(value: Route.profileVideos(prof.id)) {
                quickLinkLabel(icon: "video", title: "Видео")
            }
            .buttonStyle(.plain)
            if isMy {
                NavigationLink(value: Route.accountOptions) {
                    quickLinkLabel(icon: "lock.shield", title: "Приватность")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func quickLinkLabel(icon: String, title: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundColor(p.accent)
            Text(title).font(.system(size: 11, weight: .medium)).foregroundColor(p.textSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }

    private func notice(_ text: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).font(.system(size: 13)).foregroundColor(p.textSecondary)
            Text(text).font(.system(size: 12)).foregroundColor(p.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private func actions(_ prof: ProfileFull) -> some View {
        if isMy {
            HStack(spacing: 8) {
                NavigationLink(value: Route.profileEdit) {
                    HStack(spacing: 6) {
                        Image(systemName: "pencil")
                        Text("Редактировать профиль")
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(p.textPrimary)
                    .padding(.horizontal, 14).frame(height: 42)
                    .frame(maxWidth: .infinity)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                NavigationLink(value: Route.blockList) {
                    Image(systemName: "hand.raised")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(p.textPrimary)
                        .frame(width: 42, height: 42)
                        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        } else {
            HStack(spacing: 8) {
                Button {
                    Task { await friendTap(prof) }
                } label: {
                    HStack(spacing: 6) {
                        if friendBusy {
                            ProgressView().tint(p.textPrimary)
                        } else {
                            Image(systemName: friendIcon(prof))
                            Text(friendTitle(prof))
                        }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(p.textPrimary)
                    .padding(.horizontal, 14).frame(height: 42)
                    .frame(maxWidth: .infinity)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(friendBusy)

                Button {
                    shareItem = ShareSheetItem(text: prof.login, url: URL(string: "https://anixart.tv/profile/\(prof.id)"))
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(p.textPrimary)
                        .frame(width: 42, height: 42)
                        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                Menu {
                    Button("Скопировать ссылку") {
                        UIPasteboard.general.string = "https://anixart.tv/profile/\(prof.id)"
                        session.showToast("Ссылка скопирована")
                    }
                    if prof.isBlocked {
                        Button("Разблокировать") { Task { await block(false) } }
                    } else {
                        Button("Заблокировать", role: .destructive) { showBlockConfirm = true }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(p.textPrimary)
                        .frame(width: 42, height: 42)
                        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }

    private func friendTitle(_ prof: ProfileFull) -> String {
        switch friendState(prof) {
        case "FRIEND": return "Вы друзья"
        case "SENT": return "Заявка отправлена"
        case "INCOMING": return "Принять заявку"
        default: return "Добавить в друзья"
        }
    }

    private func friendIcon(_ prof: ProfileFull) -> String {
        switch friendState(prof) {
        case "FRIEND": return "checkmark"
        case "SENT": return "clock"
        case "INCOMING": return "person.badge.plus"
        default: return "person.badge.plus"
        }
    }

    private func friendState(_ prof: ProfileFull) -> String {
        let raw = prof.friendStatusRaw.stringValue?.uppercased() ?? ""
        if raw == "FRIEND" { return "FRIEND" }
        if raw == "PENDING_FIRST_SECOND" || raw == "PENDING_SECOND_FIRST" { return "SENT" }
        return "NONE"
    }

    private func friendTap(_ prof: ProfileFull) async {
        guard session.requireAuth(reason: "Войдите, чтобы добавлять в друзья") else { return }
        friendBusy = true
        do {
            if friendState(prof) == "NONE" {
                _ = try await APIClient.shared.friendRequestSend(id: prof.id)
                session.showToast("Заявка отправлена")
            } else {
                _ = try await APIClient.shared.friendRequestRemove(id: prof.id)
                session.showToast("Готово")
            }
            await load()
        } catch {
            if let api = error as? APIError, case .server(_, let msg) = api, let msg, !msg.isEmpty {
                session.showToast(msg)
            } else {
                session.handleError(error)
            }
        }
        friendBusy = false
    }

    private func block(_ block: Bool) async {
        guard session.requireAuth(reason: "Войдите, чтобы управлять блоклистом") else { return }
        guard let prof = profile else { return }
        do {
            if block { _ = try await APIClient.shared.blockAdd(id: prof.id) }
            else { _ = try await APIClient.shared.blockRemove(id: prof.id) }
            await load()
        } catch { session.handleError(error) }
    }

    private func friendsRow(_ prof: ProfileFull) -> some View {
        let previews = prof.raw.arr("friends_preview").compactMap { $0.objectValue != nil && $0.int("id") != 0 ? ProfileCompact($0) : nil }
        return NavigationLink(value: Route.friends(prof.id)) {
            HStack(spacing: 10) {
                HStack(spacing: -8) {
                    ForEach(previews.prefix(3)) { f in
                        AvatarView(url: f.avatar, size: 30)
                            .overlay(Circle().stroke(p.bg, lineWidth: 2))
                    }
                    if previews.isEmpty {
                        Image(systemName: "person.2").font(.system(size: 15)).foregroundColor(p.textSecondary)
                            .frame(width: 30, height: 30).background(Circle().fill(p.secondaryBg))
                    }
                }
                Text("Друзья").font(.system(size: 14, weight: .medium)).foregroundColor(p.textPrimary)
                Text("\(prof.friendCount)").font(.system(size: 13)).foregroundColor(p.textSecondary)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.textTertiary)
            }
            .padding(12)
            .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: sections

    private var sectionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ProfileSection.allCases) { s in
                    let active = section == s
                    Button { section = s } label: {
                        HStack(spacing: 5) {
                            Image(systemName: s.icon).font(.system(size: 12, weight: .medium))
                            Text(s.title).font(.system(size: 13, weight: active ? .semibold : .medium))
                        }
                        .foregroundColor(active ? p.textPrimary : p.textSecondary)
                        .padding(.horizontal, 13).frame(height: 36)
                        .background(Capsule().fill(active ? p.navActivePill : p.secondaryBg))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private func sectionContent(_ prof: ProfileFull) -> some View {
        switch section {
        case .stats: statsSection(prof)
        case .lists: listsSection(prof)
        case .votes: votesSection(prof)
        case .collections: collectionsSection(prof)
        case .comments: commentsSection(prof)
        }
    }

    private func statsSection(_ prof: ProfileFull) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if prof.isStatsHidden {
                Text("Пользователь скрыл статистику").font(.system(size: 13)).foregroundColor(p.textSecondary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Списки просмотра").font(.system(size: 13, weight: .semibold)).foregroundColor(p.textSecondary)
                    HStack(spacing: 8) {
                        statTile(title: "Смотрю", value: "\(prof.watchingCount)", color: p.statusColor(1))
                        statTile(title: "В планах", value: "\(prof.planCount)", color: p.statusColor(2))
                    }
                    HStack(spacing: 8) {
                        statTile(title: "Просмотрено", value: "\(prof.completedCount)", color: p.statusColor(3))
                        statTile(title: "Отложено", value: "\(prof.holdOnCount)", color: p.statusColor(4))
                    }
                    HStack(spacing: 8) {
                        statTile(title: "Брошено", value: "\(prof.droppedCount)", color: p.statusColor(5))
                        statTile(title: "В избранном", value: "\(prof.favoriteCount)", color: Color(hex: 0xFFC93C))
                    }
                }
                HStack(spacing: 8) {
                    statTile(title: "Просмотрено серий", value: formatCount(Int(prof.watchedEpisodeCount)), color: p.accent)
                    statTile(title: "Время просмотра", value: formatWatchedTime(prof.watchedTime), color: p.accent)
                }
                if !prof.watchDynamics.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Динамика просмотра").font(.system(size: 13, weight: .semibold)).foregroundColor(p.textSecondary)
                        let maxV = max(1, prof.watchDynamics.max() ?? 1)
                        HStack(alignment: .bottom, spacing: 8) {
                            ForEach(Array(prof.watchDynamics.prefix(7).enumerated()), id: \.offset) { _, v in
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(p.accent.opacity(0.85))
                                    .frame(height: max(4, CGFloat(v) / CGFloat(maxV) * 60))
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .frame(height: 60, alignment: .bottom)
                    }
                    .padding(12)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                if !prof.preferredGenres.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Любимые жанры").font(.system(size: 13, weight: .semibold)).foregroundColor(p.textSecondary)
                        FlowLayout(spacing: 6) {
                            ForEach(prof.preferredGenres, id: \.self) { g in ChipLabel(text: g) }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private func statTile(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.system(size: 19, weight: .bold)).foregroundColor(p.textPrimary)
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.system(size: 11)).foregroundColor(p.textSecondary).lineLimit(1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func formatWatchedTime(_ value: Int) -> String {
        if value >= 60 {
            let h = value / 60
            let m = value % 60
            return m == 0 ? "\(h) ч" : "\(h) ч \(m) мин"
        }
        return "\(value) мин"
    }

    private func listsSection(_ prof: ProfileFull) -> some View {
        VStack(spacing: 8) {
            ForEach(ProfileListStatus.allCases) { s in
                NavigationLink(value: Route.profileList(prof.id, s.rawValue)) {
                    HStack(spacing: 10) {
                        Circle().fill(p.statusColor(s.rawValue)).frame(width: 10, height: 10)
                        Text(s.title).font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                        Spacer()
                        Text("\(countFor(prof, s.rawValue))").font(.system(size: 14, weight: .semibold)).foregroundColor(p.textSecondary)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.textTertiary)
                    }
                    .padding(14)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
    }

    private func countFor(_ prof: ProfileFull, _ status: Int) -> Int {
        switch status {
        case 1: return prof.watchingCount
        case 2: return prof.planCount
        case 3: return prof.completedCount
        case 4: return prof.holdOnCount
        default: return prof.droppedCount
        }
    }

    private func votesSection(_ prof: ProfileFull) -> some View {
        VStack(spacing: 8) {
            NavigationLink(value: Route.profileVotes(prof.id)) {
                HStack(spacing: 10) {
                    Image(systemName: "star.fill").foregroundColor(Color(hex: 0xFFC93C))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Оценки релизов").font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                        Text("Рейтинг профиля: \(prof.ratingScore)").font(.system(size: 12)).foregroundColor(p.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.textTertiary)
                }
                .padding(14)
                .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            Text("Здесь собраны релизы, которым пользователь выставил оценку, а также неоценённые релизы из списков.")
                .font(.system(size: 12)).foregroundColor(p.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
    }

    private func collectionsSection(_ prof: ProfileFull) -> some View {
        let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return VStack(alignment: .leading, spacing: 10) {
            if collections.isEmpty {
                Text(prof.collectionCount == 0 ? "У пользователя нет коллекций в публичном доступе" : "Коллекции скрыты настройками приватности")
                    .font(.system(size: 13)).foregroundColor(p.textSecondary)
            } else {
                LazyVGrid(columns: cols, alignment: .leading, spacing: 14) {
                    ForEach(collections.prefix(4)) { c in
                        NavigationLink(value: Route.collection(c.id)) {
                            CollectionCardView(collection: c)
                        }
                        .buttonStyle(.plain)
                    }
                }
                NavigationLink(value: Route.profileCollections(prof.id)) {
                    HStack {
                        Text("Все коллекции").font(.system(size: 14, weight: .semibold)).foregroundColor(p.accent)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.accent)
                    }
                    .padding(12)
                    .background(p.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
    }

    private func commentsSection(_ prof: ProfileFull) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if comments.isEmpty {
                Text("Комментариев пока нет").font(.system(size: 13)).foregroundColor(p.textSecondary)
            } else {
                ForEach(comments.prefix(3)) { c in
                    CommentCard(comment: c, kind: .release, targetId: 0)
                    Divider().background(p.separator)
                }
                NavigationLink(value: Route.profileComments(prof.id)) {
                    HStack {
                        Text("Все комментарии").font(.system(size: 14, weight: .semibold)).foregroundColor(p.accent)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.accent)
                    }
                    .padding(12)
                    .background(p.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: loading

    private func load() async {
        guard targetId != 0 else { loading = false; return }
        if profile == nil { loading = true }
        error = nil
        do {
            let res = try await APIClient.shared.profile(id: targetId)
            await MainActor.run {
                profile = res.profile
                isMy = res.isMy || (session.isAuthorized && res.profile.id == session.profileId)
                loading = false
            }
            if isMy { session.updateMe(res.profile.raw) }
            await loadExtras(force: true)
        } catch {
            loading = false
            self.error = errorMessage(error)
        }
    }

    private func loadExtras(force: Bool) async {
        guard let prof = profile else { return }
        if section == .collections && (collections.isEmpty || force) {
            if let r = try? await APIClient.shared.profileCollections(profileId: prof.id, page: 0) {
                await MainActor.run { collections = r.items }
            }
        }
        if section == .comments && (comments.isEmpty || force) {
            if let r = try? await APIClient.shared.profileComments(kind: .release, profileId: prof.id, page: 0, sort: 1) {
                await MainActor.run { comments = r.items }
            }
        }
    }
}

// MARK: - Profile lists

struct ProfileListView: View {
    let profileId: Int
    @State private var status: Int
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    init(profileId: Int, status: Int) {
        self.profileId = profileId
        self._status = State(initialValue: status == 0 ? 1 : status)
    }

    private var isOwn: Bool { profileId == 0 || profileId == session.profileId }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ProfileListStatus.allCases) { s in
                        let active = status == s.rawValue
                        Button { status = s.rawValue } label: {
                            Text(s.title)
                                .font(.system(size: 14, weight: active ? .semibold : .medium))
                                .foregroundColor(active ? p.textPrimary : p.textSecondary)
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(Capsule().fill(active ? p.navActivePill : Color.clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
            }
            .padding(.vertical, 6)
            ProfileListFeedPane(profileId: profileId, status: status, isOwn: isOwn)
                .id(status)
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Списки")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ProfileListFeedPane: View {
    let profileId: Int
    let status: Int
    let isOwn: Bool
    @State private var sort: Int = 1
    @State private var filterAnnounce: Int = 0
    @State private var token = UUID()
    @Environment(\.palette) private var p

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(BookmarkSort.allCases) { s in
                        Button(s.title) { sort = s.rawValue; token = UUID() }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.arrow.down").font(.system(size: 12))
                        Text(BookmarkSort(rawValue: sort)?.title ?? "Сортировка").font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundColor(p.textPrimary)
                    .padding(.horizontal, 12).frame(height: 34)
                    .background(Capsule().fill(p.secondaryBg))
                }
                Menu {
                    Button("Неважно") { filterAnnounce = 0; token = UUID() }
                    Button("Только анонсы") { filterAnnounce = 1; token = UUID() }
                    Button("Исключить анонсы") { filterAnnounce = 2; token = UUID() }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "line.3.horizontal.decrease").font(.system(size: 12))
                        Text(filterAnnounce == 0 ? "Неважно" : (filterAnnounce == 1 ? "Только анонсы" : "Без анонсов")).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    }
                    .foregroundColor(p.textPrimary)
                    .padding(.horizontal, 12).frame(height: 34)
                    .background(Capsule().fill(filterAnnounce == 0 ? p.secondaryBg : p.accentSoft))
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)

            InnerFeed(profileId: profileId, status: status, sort: sort, filterAnnounce: filterAnnounce, isOwn: isOwn)
                .id(token)
        }
    }

    private struct InnerFeed: View {
        @StateObject private var feed: PagedFeed<Release>
        init(profileId: Int, status: Int, sort: Int, filterAnnounce: Int, isOwn: Bool) {
            _feed = StateObject(wrappedValue: PagedFeed<Release>(source: { page in
                if isOwn {
                    return try await APIClient.shared.profileList(status: status, page: page, sort: sort, filterAnnounce: filterAnnounce)
                } else {
                    return try await APIClient.shared.profileListByProfile(profileId: profileId, status: status, page: page, sort: sort, filterAnnounce: filterAnnounce)
                }
            }))
        }
        var body: some View {
            PagedReleasesView(feed: feed, emptyTitle: "Ой, а тут ничего нет!", emptyMessage: "Пользователь не добавлял никаких релизов в этот список")
        }
    }
}

// MARK: - Profile votes

struct ProfileVotesView: View {
    let profileId: Int
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var tab = 0

    private var targetId: Int { profileId == 0 ? session.profileId : profileId }
    private var isOwn: Bool { targetId == session.profileId }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                voteTab("Оценённые", 0, icon: "star.fill")
                if isOwn { voteTab("Неоценённые", 1, icon: "star") }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)

            if tab == 0 {
                VotedFeed(profileId: targetId).id("v-\(targetId)")
            } else {
                UnvotedFeed().id("u")
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Оценки")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func voteTab(_ title: String, _ idx: Int, icon: String) -> some View {
        let active = tab == idx
        return Button { tab = idx } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12))
                Text(title).font(.system(size: 13, weight: active ? .semibold : .medium))
            }
            .foregroundColor(active ? p.textPrimary : p.textSecondary)
            .padding(.horizontal, 14).frame(height: 36)
            .background(Capsule().fill(active ? p.navActivePill : p.secondaryBg))
        }
        .buttonStyle(.plain)
    }

    private struct VotedFeed: View {
        let profileId: Int
        @StateObject private var feed: PagedFeed<Release>
        init(profileId: Int) {
            self.profileId = profileId
            _feed = StateObject(wrappedValue: PagedFeed<Release>(source: { page in
                try await APIClient.shared.profileVotes(profileId: profileId, page: page)
            }))
        }
        var body: some View {
            PagedReleasesView(feed: feed, emptyTitle: "Оценённых релизов нет", emptyMessage: "Пользователь ещё не оценил ни одного релиза")
        }
    }

    private struct UnvotedFeed: View {
        @StateObject private var feed = PagedFeed<Release>(source: { page in
            try await APIClient.shared.profileVotesUnvoted(page: page)
        })
        var body: some View {
            PagedReleasesView(feed: feed, emptyTitle: "Все релизы оценены", emptyMessage: "В списках не осталось неоценённых релизов")
        }
    }
}

// MARK: - Profile collections

struct ProfileCollectionsView: View {
    let profileId: Int
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var feed: PagedFeed<Collection>?
    @State private var showCreate = false

    private var targetId: Int { profileId == 0 ? session.profileId : profileId }
    private var isOwn: Bool { targetId == session.profileId }

    var body: some View {
        VStack(spacing: 0) {
            if let feed {
                PagedCollectionsView(feed: feed, emptyTitle: "Коллекций пока нет", emptyMessage: "У пользователя нет коллекций в публичном доступе")
            } else {
                LoadingView()
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(isOwn ? "Мои коллекции" : "Коллекции")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.scopedSearch("profile-collections", targetId, "Поиск коллекций")) {
                    Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .semibold)).foregroundColor(p.accent)
                }
            }
            if isOwn {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showCreate = true } label: {
                        Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).foregroundColor(p.accent)
                    }
                }
            }
        }
        .onAppear {
            if feed == nil {
                feed = PagedFeed<Collection>(source: { page in
                    try await APIClient.shared.profileCollections(profileId: targetId, page: page)
                })
            }
        }
        .sheet(isPresented: $showCreate) {
            CollectionEditorView(existing: nil, presetReleases: []) { _ in
                feed = PagedFeed<Collection>(source: { page in
                    try await APIClient.shared.profileCollections(profileId: targetId, page: page)
                })
            }
        }
    }
}

// MARK: - Profile comments

struct ProfileCommentsView: View {
    let profileId: Int
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var kind: CommentKind = .release

    private var targetId: Int { profileId == 0 ? session.profileId : profileId }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                kindTab("К релизам", .release)
                kindTab("К записям", .article)
                kindTab("К коллекциям", .collection)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            CommentsFeed(profileId: targetId, kind: kind).id(kind.rawValue)
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Комментарии")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func kindTab(_ title: String, _ k: CommentKind) -> some View {
        let active = kind == k
        return Button { kind = k } label: {
            Text(title)
                .font(.system(size: 13, weight: active ? .semibold : .medium))
                .foregroundColor(active ? p.textPrimary : p.textSecondary)
                .padding(.horizontal, 13).frame(height: 36)
                .background(Capsule().fill(active ? p.navActivePill : p.secondaryBg))
        }
        .buttonStyle(.plain)
    }

    private struct CommentsFeed: View {
        let profileId: Int
        let kind: CommentKind
        @StateObject private var feed: PagedFeed<Comment>

        init(profileId: Int, kind: CommentKind) {
            self.profileId = profileId
            self.kind = kind
            _feed = StateObject(wrappedValue: PagedFeed<Comment>(source: { page in
                try await APIClient.shared.profileComments(kind: kind, profileId: profileId, page: page, sort: 1)
            }))
        }

        var body: some View {
            PagedCommentsList(feed: feed, kind: kind, targetId: 0, emptyText: "Комментариев нет")
        }
    }
}

// MARK: - Friends

struct FriendsView: View {
    let profileId: Int
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var tab = 0

    private var targetId: Int { profileId == 0 ? session.profileId : profileId }
    private var isOwn: Bool { targetId == session.profileId }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if isOwn {
                        tabButton("Мои друзья", 0)
                        tabButton("Заявки", 1)
                        tabButton("Исходящие", 2)
                        tabButton("Возможно, вы подружитесь", 3)
                    } else {
                        tabButton("Друзья", 0)
                    }
                    NavigationLink(value: Route.scopedSearch("profile-friends", targetId, "Поиск среди друзей")) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(p.accent)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(p.secondaryBg))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 8)
            FriendsFeed(targetId: targetId, tab: tab, isOwn: isOwn)
                .id(tab)
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Друзья")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tabButton(_ title: String, _ idx: Int) -> some View {
        let active = tab == idx
        return Button { tab = idx } label: {
            Text(title)
                .font(.system(size: 13, weight: active ? .semibold : .medium))
                .foregroundColor(active ? p.textPrimary : p.textSecondary)
                .padding(.horizontal, 13).frame(height: 36)
                .background(Capsule().fill(active ? p.navActivePill : p.secondaryBg))
        }
        .buttonStyle(.plain)
    }

    private struct FriendsFeed: View {
        let targetId: Int
        let tab: Int
        let isOwn: Bool
        @StateObject private var feed: PagedFeed<ProfileFull>

        init(targetId: Int, tab: Int, isOwn: Bool) {
            self.targetId = targetId
            self.tab = tab
            self.isOwn = isOwn
            _feed = StateObject(wrappedValue: PagedFeed<ProfileFull>(source: { page in
                switch (isOwn ? tab : 0) {
                case 1: return try await APIClient.shared.friendRequestsIn(page: page)
                case 2: return try await APIClient.shared.friendRequestsOut(page: page)
                case 3: return page == 0 ? try await APIClient.shared.friendRecommendations() : PageResult<ProfileFull>(items: [], hasMore: false)
                default: return try await APIClient.shared.friends(profileId: targetId, page: page)
                }
            }))
        }

        var body: some View {
            PagedProfilesView(feed: feed, emptyTitle: emptyTitle, emptyMessage: emptyMessage)
        }

        private var emptyTitle: String {
            if !isOwn { return "Друзей пока нет" }
            switch tab {
            case 1: return "Заявок нет"
            case 2: return "Исходящих заявок нет"
            case 3: return "Пока некого предложить"
            default: return "Друзей пока нет"
            }
        }

        private var emptyMessage: String? {
            isOwn && tab == 3 ? "Загляните сюда позже — мы подберём пользователей по интересам" : nil
        }
    }
}
