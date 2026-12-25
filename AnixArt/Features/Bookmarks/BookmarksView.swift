// language: Swift 5.9, file: BookmarksView.swift, target: iOS 16+
import SwiftUI

enum BookmarkTab: Int, CaseIterable, Identifiable {
    case collections = 0, history, favorites, watching, planned, completed, holdOn, dropped

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .collections: return "Коллекции"
        case .history: return "История"
        case .favorites: return "Избранное"
        case .watching: return "Смотрю"
        case .planned: return "В планах"
        case .completed: return "Просмотрено"
        case .holdOn: return "Отложено"
        case .dropped: return "Брошено"
        }
    }

    var listStatus: Int? {
        switch self {
        case .watching: return 1
        case .planned: return 2
        case .completed: return 3
        case .holdOn: return 4
        case .dropped: return 5
        default: return nil
        }
    }

    var emptyMessage: String {
        switch self {
        case .collections: return "Создавайте коллекции и добавляйте в них любимые релизы"
        case .history: return "Начни что-нибудь смотреть и это обязательно здесь сохранится"
        case .favorites: return "Добавляй понравившиеся аниме в избранное, чтобы не потерять"
        case .watching: return "Добавляй аниме, которые ты сейчас смотришь, в категорию «Смотрю»"
        case .planned: return "Планируй просмотр заранее — добавь релиз в «В планах»"
        case .completed: return "Здесь появятся релизы, которые ты посмотрел"
        case .holdOn: return "Отложенные релизы ждут своего часа"
        case .dropped: return "Брошенные релизы не пропадут"
        }
    }
}

enum BookmarkSort: Int, CaseIterable, Identifiable {
    case addedDesc = 1, addedAsc = 2, yearDesc = 3, yearAsc = 4, titleAZ = 5, titleZA = 6, ratingDesc = 7, ratingAsc = 8
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .addedDesc: return "По добавлению: от новых к старым"
        case .addedAsc: return "По добавлению: от старых к новым"
        case .yearDesc: return "По году: от новых к старым"
        case .yearAsc: return "По году: от старых к новым"
        case .titleAZ: return "По алфавиту: от А до Я"
        case .titleZA: return "По алфавиту: от Я до А"
        case .ratingDesc: return "По рейтингу: по убыванию"
        case .ratingAsc: return "По рейтингу: по возрастанию"
        }
    }
}

struct BookmarksView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @AppStorage("bookmarks_selected") private var selectedRaw = 2
    @State private var sort: Int = 1
    @State private var filterAnnounce: Int = 0
    @State private var token = UUID()
    @State private var showCreate = false
    @State private var randomId: Int?
    @State private var randomInit: Release?
    @State private var goRandom = false

    private var selected: BookmarkTab { BookmarkTab(rawValue: selectedRaw) ?? .favorites }

    var body: some View {
        VStack(spacing: 0) {
            MainHeader()
            tabStrip
            Divider().background(p.separator)
            controls
            content
        }
        .background(p.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .navigationDestination(isPresented: $goRandom) {
            if let randomId {
                ReleaseView(releaseId: randomId, initial: randomInit, randomMode: true)
            }
        }
        .sheet(isPresented: $showCreate) {
            CollectionEditorView(existing: nil, presetReleases: []) { _ in token = UUID() }
        }
    }

    private var tabStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(BookmarkTab.allCases) { t in
                        let active = selectedRaw == t.rawValue
                        Button {
                            selectedRaw = t.rawValue
                        } label: {
                            Text(t.title)
                                .font(.system(size: 14, weight: active ? .semibold : .medium))
                                .foregroundColor(active ? p.textPrimary : p.textSecondary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(active ? p.navActivePill : Color.clear))
                        }
                        .buttonStyle(.plain)
                        .id(t.rawValue)
                    }
                }
                .padding(.horizontal, 12)
            }
            .onChange(of: selectedRaw) { v in
                withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(v, anchor: .center) }
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var controls: some View {
        if selected == .collections {
            HStack(spacing: 10) {
                Button {
                    if session.requireAuth(reason: "Войдите, чтобы создавать коллекции") { showCreate = true }
                } label: {
                    Label("Создать", systemImage: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(p.onAccent)
                        .padding(.horizontal, 14).frame(height: 36)
                        .background(Capsule().fill(p.accent))
                }
                .buttonStyle(.plain)
                NavigationLink(value: Route.collectionsHub) {
                    Label("Все коллекции", systemImage: "rectangle.stack")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(p.textPrimary)
                        .padding(.horizontal, 14).frame(height: 36)
                        .background(Capsule().fill(p.secondaryBg))
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        } else if selected != .history && session.isAuthorized {
            HStack(spacing: 8) {
                Menu {
                    ForEach(BookmarkSort.allCases) { s in
                        Button(s.title) { sort = s.rawValue; token = UUID() }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.arrow.down").font(.system(size: 12, weight: .medium))
                        Text(BookmarkSort(rawValue: sort)?.title ?? "Сортировка").font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundColor(p.textPrimary)
                    .padding(.horizontal, 12).frame(height: 36)
                    .background(Capsule().fill(p.secondaryBg))
                }
                Menu {
                    Button("Неважно") { filterAnnounce = 0; token = UUID() }
                    Button("Только анонсы") { filterAnnounce = 1; token = UUID() }
                    Button("Исключить анонсы") { filterAnnounce = 2; token = UUID() }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "line.3.horizontal.decrease").font(.system(size: 12, weight: .medium))
                        Text(filterTitle).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundColor(p.textPrimary)
                    .padding(.horizontal, 12).frame(height: 36)
                    .background(Capsule().fill(filterAnnounce == 0 ? p.secondaryBg : p.accentSoft))
                }
                Spacer()
                Button { Task { await openRandom() } } label: {
                    Image(systemName: "shuffle")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(p.textPrimary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(p.secondaryBg))
                }
                .buttonStyle(PressableStyle())
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }

    private var filterTitle: String {
        switch filterAnnounce {
        case 1: return "Только анонсы"
        case 2: return "Исключить анонсы"
        default: return "Неважно"
        }
    }

    @ViewBuilder
    private var content: some View {
        if !session.isAuthorized {
            NeedAuthPane(title: "Закладки — только для своих", message: "Войдите, чтобы видеть избранное, историю просмотра, коллекции и списки релизов.")
        } else if selected == .collections {
            BookmarkFeedPane(tab: selected, sort: sort, filterAnnounce: filterAnnounce)
                .id(token)
        } else {
            BookmarkFeedPane(tab: selected, sort: sort, filterAnnounce: filterAnnounce)
                .id("\(selected.rawValue)-\(sort)-\(filterAnnounce)-\(token.uuidString)")
        }
    }

    private func openRandom() async {
        do {
            let r = try await APIClient.shared.randomRelease()
            randomId = r.id
            randomInit = r
            goRandom = true
        } catch { session.handleError(error) }
    }
}

struct BookmarkFeedPane: View {
    let tab: BookmarkTab
    let sort: Int
    let filterAnnounce: Int

    var body: some View {
        if tab == .collections {
            CollectionsPane()
        } else {
            ReleasesPane(tab: tab, sort: sort, filterAnnounce: filterAnnounce)
        }
    }
}

private struct ReleasesPane: View {
    @StateObject private var feed: PagedFeed<Release>
    let tab: BookmarkTab

    init(tab: BookmarkTab, sort: Int, filterAnnounce: Int) {
        self.tab = tab
        let source: (Int) async throws -> PageResult<Release> = { page in
            switch tab {
            case .history:
                return try await APIClient.shared.history(page: page)
            case .favorites:
                return try await APIClient.shared.favorites(page: page, sort: sort, filterAnnounce: filterAnnounce)
            default:
                return try await APIClient.shared.profileList(status: tab.listStatus ?? 1, page: page, sort: sort, filterAnnounce: filterAnnounce)
            }
        }
        _feed = StateObject(wrappedValue: PagedFeed<Release>(source: source))
    }

    var body: some View {
        PagedReleasesView(feed: feed, emptyTitle: "Ой, а тут ничего нет!", emptyMessage: tab.emptyMessage)
    }
}

private struct CollectionsPane: View {
    @StateObject private var feed = PagedFeed<Collection>(source: { page in
        try await APIClient.shared.favoriteCollections(page: page)
    })

    var body: some View {
        PagedCollectionsView(feed: feed, emptyTitle: "Ой, а тут ничего нет!", emptyMessage: "Добавляйте понравившиеся коллекции в избранное, чтобы они появились здесь")
    }
}
