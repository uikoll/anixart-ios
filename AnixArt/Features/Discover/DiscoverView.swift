// language: Swift 5.9, file: DiscoverView.swift, target: iOS 16+
import SwiftUI

// MARK: - Payload models

struct DiscoverBanner: Identifiable, Hashable {
    let id: Int
    let title: String
    let description: String
    let image: String
    let type: Int
    let action: String

    init(_ j: JSON) {
        id = j.int("id")
        title = j.str("title")
        description = j.str("description")
        image = j.str("image")
        type = j.int("type")
        action = j.str("action")
    }
}

struct DiscoverHub {
    let banners: [DiscoverBanner]
    let recommendations: [Release]
    let watching: [Release]
    let discussing: [Release]
    let collections: [Collection]
    let comments: [Comment]
    let collectionsPage: Int

    init(_ j: JSON) {
        banners = j.arr("interesting").map { DiscoverBanner($0) }.filter { !$0.image.isEmpty }
        recommendations = j.arr("recommendations").map { Release($0) }
        watching = j.arr("watching").map { Release($0) }
        discussing = j.arr("discussing").map { Release($0) }
        collections = j.arr("collections").filter { $0.int("id") != 0 }.map { Collection($0) }
        comments = j.arr("comments").filter { $0.int("id") != 0 }.map { Comment($0) }
        collectionsPage = j.int("collections_page")
    }
}

// MARK: - Discover screen

struct DiscoverView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var hub: DiscoverHub?
    @State private var loading = true
    @State private var error: String?
    @State private var bannerIndex = 0
    @State private var randomId: Int?
    @State private var randomInit: Release?
    @State private var goRandom = false
    @State private var externalURL: URL?

    var body: some View {
        VStack(spacing: 0) {
            MainHeader()
            ScrollView {
                if loading && hub == nil {
                    LoadingView(text: "Загружаем раздел...").frame(minHeight: 420)
                } else if let error, hub == nil {
                    ErrorRetryView(message: error) { Task { await load() } }.frame(minHeight: 420)
                } else if let hub {
                    content(hub)
                }
            }
            .refreshable { await load() }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .task { if hub == nil { await load() } }
        .navigationDestination(isPresented: $goRandom) {
            if let randomId {
                ReleaseView(releaseId: randomId, initial: randomInit, randomMode: true)
            }
        }
        .sheet(item: Binding(get: { externalURL.map { URLBox(url: $0) } }, set: { externalURL = $0?.url })) { box in
            WebSheet(url: box.url)
        }
    }

    private struct URLBox: Identifiable {
        let url: URL
        var id: String { url.absoluteString }
    }

    private func load() async {
        if hub == nil { loading = true }
        error = nil
        do {
            let j = try await APIClient.shared.discoverHub()
            hub = DiscoverHub(j)
            loading = false
        } catch {
            loading = false
            self.error = errorMessage(error)
        }
    }

    @ViewBuilder
    private func content(_ hub: DiscoverHub) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            if !hub.banners.isEmpty {
                bannersSection(hub.banners)
            }
            superMenu

            if session.isAuthorized {
                recommendationsSection(hub.recommendations)
            }
            if !hub.watching.isEmpty {
                carouselSection(title: "Смотрят сейчас", releases: hub.watching, seeAll: AnyView(WatchingNowView()))
            }
            if !hub.discussing.isEmpty {
                carouselSection(title: "Обсуждаемое сегодня", releases: hub.discussing, seeAll: nil)
            }
            if !hub.collections.isEmpty {
                collectionsSection(hub.collections)
            }
            if !hub.comments.isEmpty {
                commentsSection(hub.comments)
            }
            footer
        }
        .padding(.top, 4)
    }

    // MARK: banners

    private func bannersSection(_ banners: [DiscoverBanner]) -> some View {
        VStack(spacing: 8) {
            TabView(selection: $bannerIndex) {
                ForEach(Array(banners.enumerated()), id: \.element.id) { idx, b in
                    bannerPage(b).tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 190)
            .padding(.horizontal, 16)

            if banners.count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<banners.count, id: \.self) { i in
                        Capsule()
                            .fill(i == bannerIndex ? p.accent : p.textQuaternary)
                            .frame(width: i == bannerIndex ? 18 : 6, height: 6)
                            .animation(.easeInOut(duration: 0.2), value: bannerIndex)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func bannerPage(_ b: DiscoverBanner) -> some View {
        if b.type == 1, let rid = Int(b.action) {
            NavigationLink(value: Route.release(rid)) {
                bannerCard(b)
            }
            .buttonStyle(.plain)
        } else if b.type == 3, let cid = Int(b.action) {
            NavigationLink(value: Route.collection(cid)) {
                bannerCard(b)
            }
            .buttonStyle(.plain)
        } else if let url = URL(string: b.action) {
            Button { externalURL = url } label: { bannerCard(b) }
                .buttonStyle(.plain)
        } else {
            bannerCard(b)
        }
    }

    private func bannerCard(_ b: DiscoverBanner) -> some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(url: b.image)
                .frame(maxWidth: .infinity)
                .frame(height: 190)
            LinearGradient(colors: [.black.opacity(0.0), .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Text(b.title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                if !b.description.isEmpty {
                    Text(b.description)
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.82))
                        .lineLimit(2)
                }
            }
            .padding(14)
        }
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: super menu

    private var superMenu: some View {
        HStack(alignment: .top, spacing: 0) {
            menuTile(icon: "flame.fill", color: Color(hex: 0xFF9800), title: "Популярное") {
                AnyView(NavigationLink(value: Route.top) { menuTileLabel(icon: "flame.fill", color: Color(hex: 0xFF9800), title: "Популярное") })
            }
            menuTile(icon: "calendar", color: Color(hex: 0x2196F3), title: "Расписание") {
                AnyView(NavigationLink(value: Route.schedule) { menuTileLabel(icon: "calendar", color: Color(hex: 0x2196F3), title: "Расписание") })
            }
            menuTile(icon: "rectangle.stack.fill", color: Color(hex: 0x9C27B0), title: "Коллекции") {
                AnyView(NavigationLink(value: Route.collectionsHub) { menuTileLabel(icon: "rectangle.stack.fill", color: Color(hex: 0x9C27B0), title: "Коллекции") })
            }
            menuTile(icon: "line.3.horizontal.decrease.circle.fill", color: Color(hex: 0x4CAF50), title: "Фильтр") {
                AnyView(NavigationLink(value: Route.filtered(FilterParams(), "Фильтр", false)) { menuTileLabel(icon: "line.3.horizontal.decrease.circle.fill", color: Color(hex: 0x4CAF50), title: "Фильтр") })
            }
            VStack(spacing: 6) {
                Button {
                    Task { await openRandom() }
                } label: {
                    menuTileLabel(icon: "shuffle", color: Color(hex: 0xF04E5C), title: "Рандом")
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
    }

    private func menuTile<Content: View>(icon: String, color: Color, title: String, @ViewBuilder content: () -> Content) -> some View {
        content().frame(maxWidth: .infinity)
    }

    private func menuTileLabel(icon: String, color: Color, title: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 21, weight: .medium))
                .foregroundColor(color)
                .frame(width: 52, height: 52)
                .background(Circle().fill(p.secondaryBg))
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(p.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func openRandom() async {
        do {
            let r = try await APIClient.shared.randomRelease()
            randomId = r.id
            randomInit = r
            goRandom = true
        } catch {
            session.handleError(error)
        }
    }

    // MARK: sections

    private func carouselSection(title: String, releases: [Release], seeAll: AnyView?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary)
                Spacer()
                if let seeAll {
                    NavigationLink { seeAll } label: {
                        HStack(spacing: 2) {
                            Text("Показать все").font(.system(size: 13, weight: .medium))
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundColor(p.accent)
                    }
                }
            }
            .padding(.horizontal, 16)
            ReleaseCarousel(releases: releases)
        }
    }

    private func recommendationsSection(_ releases: [Release]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Рекомендации").font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary)
                Spacer()
                NavigationLink(value: Route.recommendations) {
                    HStack(spacing: 2) {
                        Text("Показать все").font(.system(size: 13, weight: .medium))
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(p.accent)
                }
            }
            .padding(.horizontal, 16)
            if releases.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles").foregroundColor(p.accent)
                    Text("Продолжайте смотреть и оценивать аниме. Чем честнее выставлены оценки, тем точнее будут подобраны рекомендации.")
                        .font(.system(size: 13))
                        .foregroundColor(p.textSecondary)
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 16)
            } else {
                ReleaseCarousel(releases: releases)
            }
        }
    }

    private func collectionsSection(_ collections: [Collection]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Коллекции недели").font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary)
                Spacer()
                NavigationLink(value: Route.collectionsList(title: "Коллекции недели", whereId: 0, sort: 0)) {
                    HStack(spacing: 2) {
                        Text("Показать все").font(.system(size: 13, weight: .medium))
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(p.accent)
                }
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(collections) { c in
                        NavigationLink(value: Route.collection(c.id)) {
                            CollectionCardView(collection: c).frame(width: 190)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func commentsSection(_ comments: [Comment]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Комментарии недели").font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary).padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(comments) { c in
                        commentCard(c).frame(width: 250)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    @ViewBuilder
    private func commentCard(_ c: Comment) -> some View {
        let rel = c.releaseRaw
        let target: AnyView = rel.int("id") != 0
            ? AnyView(NavigationLink(value: Route.release(rel.int("id"))) { commentCardBody(c, rel: rel) }.buttonStyle(.plain))
            : AnyView(commentCardBody(c, rel: rel))
        target
    }

    private func commentCardBody(_ c: Comment, rel: JSON) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                AvatarView(url: c.profile?.avatar ?? "", size: 28)
                VStack(alignment: .leading, spacing: 0) {
                    Text(c.profile?.login ?? "Пользователь").font(.system(size: 13, weight: .semibold)).foregroundColor(p.textPrimary).lineLimit(1)
                    Text(timeAgo(c.timestamp)).font(.system(size: 10)).foregroundColor(p.textTertiary)
                }
                Spacer(minLength: 0)
                if c.voteCount != 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "hand.thumbsup.fill").font(.system(size: 10))
                        Text("\(c.voteCount)").font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(p.textSecondary)
                }
            }
            Text(c.message)
                .font(.system(size: 13))
                .foregroundColor(p.textPrimary)
                .lineLimit(4)
                .multilineTextAlignment(.leading)
            if !rel.str("title_ru").isEmpty {
                Text(rel.str("title_ru"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(p.accent)
                    .lineLimit(1)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Divider().background(p.separator)
            linkRow(icon: "heart.fill", color: Color(hex: 0xF04E5C), title: "Добровольное пожертвование", url: "https://anixart-app.com/")
            linkRow(icon: "crown.fill", color: Color(hex: 0xFFC93C), title: "Бонусы в благодарность за поддержку", url: "https://anixart-app.com/")
            linkRow(icon: "person.2.fill", color: Color(hex: 0x0077FF), title: "Мы ВКонтакте", url: "https://vk.com/anixart")
            linkRow(icon: "paperplane.fill", color: Color(hex: 0x0088CC), title: "Мы в Telegram", url: "https://t.me/anixart")
        }
        .padding(.top, 4)
        .padding(.bottom, 16)
    }

    @ViewBuilder
    private func linkRow(icon: String, color: Color, title: String, url: String) -> some View {
        if let u = URL(string: url) {
            Button { externalURL = u } label: {
                HStack(spacing: 12) {
                    Image(systemName: icon).font(.system(size: 15)).foregroundColor(color).frame(width: 26)
                    Text(title).font(.system(size: 14, weight: .medium)).foregroundColor(p.textPrimary)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold)).foregroundColor(p.textTertiary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
        }
    }
}

struct ReleaseCarousel: View {
    let releases: [Release]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(releases) { r in
                    NavigationLink(value: Route.release(r.id)) {
                        ReleaseCard(release: r).frame(width: 130)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - Recommendations / Watching

struct RecommendationsView: View {
    @Environment(\.palette) private var p
    @StateObject private var feed = PagedFeed<Release>(source: { page in
        try await APIClient.shared.discoverRecommendations(page: page, previousPage: page - 1)
    })

    var body: some View {
        PagedReleasesView(feed: feed, emptyTitle: "Рекомендаций пока нет", emptyMessage: "Оценивайте просмотренные релизы, чтобы мы могли подобрать что-то по вкусу.")
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Рекомендации")
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct WatchingNowView: View {
    @Environment(\.palette) private var p
    @StateObject private var feed = PagedFeed<Release>(source: { page in
        try await APIClient.shared.discoverWatching(page: page)
    })

    var body: some View {
        PagedReleasesView(feed: feed, emptyTitle: "Пока пусто")
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Смотрят сейчас")
            .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Top (Популярное)

struct TopView: View {
    enum Tab: Int, CaseIterable, Identifiable {
        case ongoing, completed, movies, ova
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .ongoing: return "Онгоинги"
            case .completed: return "Завершенные"
            case .movies: return "Фильмы"
            case .ova: return "OVA"
            }
        }
        var params: FilterParams {
            var f = FilterParams()
            f.sort = 3
            switch self {
            case .ongoing: f.statuses = [2]
            case .completed: f.statuses = [1]
            case .movies: f.categories = [2]
            case .ova: f.categories = [3]
            }
            return f
        }
    }

    @Environment(\.palette) private var p
    @State private var tab: Tab = .ongoing

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Tab.allCases) { t in
                        Button { tab = t } label: {
                            Text(t.title)
                                .font(.system(size: 14, weight: tab == t ? .semibold : .medium))
                                .foregroundColor(tab == t ? p.textPrimary : p.textSecondary)
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(Capsule().fill(tab == t ? p.navActivePill : Color.clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 6)

            HomeFeedPane(tab: .ongoing, params: tab.params)
                .id(tab.rawValue)
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Популярное")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Schedule

struct ScheduleView: View {
    @Environment(\.palette) private var p
    @State private var days: [(title: String, releases: [Release])] = []
    @State private var loading = true
    @State private var error: String?

    private let dayKeys = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
    private let dayTitles = ["Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота", "Воскресенье"]

    var body: some View {
        ScrollView {
            if loading {
                LoadingView(text: "Загружаем расписание...").frame(minHeight: 400)
            } else if let error {
                ErrorRetryView(message: error) { Task { await load() } }.frame(minHeight: 400)
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    Text("В расписании указаны дни недели, в которые выходят новые серии представленных релизов в Японии и Китае. Уже переведённые серии в озвучке и субтитрах появляются позже.")
                        .font(.system(size: 12))
                        .foregroundColor(p.textSecondary)
                        .padding(.horizontal, 16)
                    ForEach(Array(days.enumerated()), id: \.offset) { idx, day in
                        if !day.releases.isEmpty {
                            daySection(title: day.title, releases: day.releases, isToday: idx == todayIndex)
                        }
                    }
                }
                .padding(.vertical, 10)
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Расписание")
        .navigationBarTitleDisplayMode(.inline)
        .task { if days.isEmpty { await load() } }
    }

    private var todayIndex: Int {
        let wd = Calendar(identifier: .gregorian).component(.weekday, from: Date())
        // Sunday = 1 → index 6; Monday = 2 → index 0
        return (wd + 5) % 7
    }

    private func daySection(title: String, releases: [Release], isToday: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(title.uppercased())
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(p.textSecondary)
                    .kerning(0.5)
                if isToday {
                    Text("сегодня")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(p.onAccent)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(p.accent))
                }
            }
            .padding(.horizontal, 16)
            ReleaseCarousel(releases: releases)
        }
    }

    private func load() async {
        loading = true
        error = nil
        do {
            let j = try await APIClient.shared.schedule()
            days = zip(dayTitles, dayKeys).map { (title, key) in
                (title, j.arr(key).map { Release($0) })
            }
            loading = false
        } catch {
            loading = false
            self.error = errorMessage(error)
        }
    }
}
