// language: Swift 5.9, file: ReleaseMedia.swift, target: iOS 16+
import SwiftUI

struct VideoCategory: Identifiable, Hashable {
    let id: Int
    let name: String
    init(_ j: JSON) {
        id = j.int("id")
        name = j.str("name")
    }
}

// MARK: - Release page section: banners, videos, streaming platforms

struct ReleaseMedia: View {
    let release: Release
    @Environment(\.palette) private var p
    @EnvironmentObject private var session: Session
    @State private var loaded = false
    @State private var categories: [(category: VideoCategory, videos: [VideoItem])] = []
    @State private var lastVideos: [VideoItem] = []
    @State private var platforms: [StreamingPlatform] = []
    @State private var webBox: WebBox?

    struct WebBox: Identifiable {
        let url: URL
        var id: String { url.absoluteString }
    }

    private var banners: [VideoBanner] {
        release.raw.arr("video_banners").compactMap { $0.objectValue != nil ? VideoBanner($0) : nil }
            .filter { !$0.image.isEmpty || !$0.name.isEmpty }
    }

    private var hasContent: Bool {
        !banners.isEmpty || !categories.isEmpty || !lastVideos.isEmpty || !platforms.isEmpty
    }

    var body: some View {
        Group {
            if hasContent {
                VStack(alignment: .leading, spacing: 16) {
                    if !banners.isEmpty { bannersSection }
                    ForEach(Array(categories.enumerated()), id: \.offset) { _, block in
                        videoSection(block.category, block.videos)
                    }
                    if categories.isEmpty && !lastVideos.isEmpty {
                        videoSection(VideoCategory(.object(["id": 0, "name": "Видео"])), lastVideos)
                    }
                    if !platforms.isEmpty { streamingSection }
                }
            }
        }
        .task(id: release.id) { await load() }
        .sheet(item: $webBox) { box in WebSheet(url: box.url) }
    }

    private var bannersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Видео-анонсы")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(p.textPrimary)
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(banners) { b in
                        bannerCard(b)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    @ViewBuilder
    private func bannerCard(_ b: VideoBanner) -> some View {
        let card = ZStack(alignment: .bottomLeading) {
            RemoteImage(url: b.image)
                .frame(width: 230, height: 130)
            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 3) {
                if b.isNew {
                    Text("Новое")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(p.brandPink))
                }
                Text(b.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(2)
            }
            .padding(10)
        }
        .frame(width: 230, height: 130)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

        if b.actionId == 0, let catId = Int(b.value) {
            NavigationLink(value: Route.videos(release.id, catId == 0 ? nil : catId)) { card }
                .buttonStyle(.plain)
        } else if let url = b.targetURL {
            Button { webBox = WebBox(url: url) } label: { card }
                .buttonStyle(.plain)
        } else {
            card
        }
    }

    private func videoSection(_ category: VideoCategory, _ videos: [VideoItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(category.name.isEmpty ? "Видео" : category.name)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(p.textPrimary)
                Spacer()
                NavigationLink(value: Route.videos(release.id, category.id == 0 ? nil : category.id)) {
                    HStack(spacing: 2) {
                        Text("Все").font(.system(size: 13, weight: .medium))
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(p.accent)
                }
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(videos) { v in
                        Button {
                            if let url = v.webLink { webBox = WebBox(url: url) }
                        } label: {
                            VideoCardSmall(video: v)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var streamingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Онлайн просмотр")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(p.textPrimary)
            FlowLayout(spacing: 8) {
                ForEach(platforms) { item in
                    Button {
                        if let url = item.link { webBox = WebBox(url: url) }
                    } label: {
                        HStack(spacing: 6) {
                            if !item.icon.isEmpty {
                                RemoteImage(url: item.icon)
                                    .frame(width: 20, height: 20)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            }
                            Text(item.name).font(.system(size: 13, weight: .medium)).foregroundColor(p.textPrimary)
                            Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold)).foregroundColor(p.textTertiary)
                        }
                        .padding(.horizontal, 12).frame(height: 38)
                        .background(p.secondaryBg, in: Capsule())
                        .overlay(Capsule().stroke(p.separator, lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private func load() async {
        guard !loaded else { return }
        loaded = true
        if let j = try? await APIClient.shared.releaseVideosMain(releaseId: release.id) {
            let blocks: [(category: VideoCategory, videos: [VideoItem])] = j.arr("blocks").compactMap { block in
                let cat = VideoCategory(block["category"])
                let videos = block.arr("videos").filter { $0.int("id") != 0 }.map { VideoItem($0) }
                return videos.isEmpty ? nil : (cat, videos)
            }
            let last = j.arr("last_videos").filter { $0.int("id") != 0 }.map { VideoItem($0) }
            let plats = j.arr("streaming_platforms").compactMap { item -> StreamingPlatform? in
                let s = StreamingPlatform(item)
                return s.id != 0 || !s.name.isEmpty ? s : nil
            }
            await MainActor.run {
                if !blocks.isEmpty { categories = blocks }
                if !last.isEmpty { lastVideos = last }
                if !plats.isEmpty { platforms = plats }
            }
        }
        if platforms.isEmpty, let pl = try? await APIClient.shared.streamingPlatforms(releaseId: release.id) {
            let arr = pl["content"].arrayValue ?? []
            let list = arr.compactMap { item -> StreamingPlatform? in
                let s = StreamingPlatform(item)
                return s.id != 0 || !s.name.isEmpty ? s : nil
            }
            await MainActor.run { if !list.isEmpty { platforms = list } }
        }
    }
}

// MARK: - Video cards & full library

struct VideoCardSmall: View {
    let video: VideoItem
    var fixedWidth: CGFloat? = 210
    @Environment(\.palette) private var p

    var body: some View {
        if let fixedWidth {
            card.frame(width: fixedWidth, alignment: .leading)
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    RemoteImage(url: video.image)
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 30))
                        .foregroundColor(.white.opacity(0.92))
                        .shadow(color: .black.opacity(0.4), radius: 4)
                }
                .modifier(VideoThumbFrame(width: fixedWidth))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                if video.favoritesCount > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "star.fill").font(.system(size: 9))
                        Text("\(video.favoritesCount)").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                    .padding(6)
                }
            }
            Text(video.title.isEmpty ? "Видео" : video.title)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(p.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if !video.hostingName.isEmpty {
                Text(video.hostingName)
                    .font(.system(size: 11))
                    .foregroundColor(p.textTertiary)
            }
        }
        .frame(maxWidth: fixedWidth == nil ? .infinity : nil, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct VideoThumbFrame: ViewModifier {
    let width: CGFloat?
    @ViewBuilder
    func body(content: Content) -> some View {
        if let width {
            content.frame(width: width, height: width * 9 / 16)
        } else {
            content.aspectRatio(16.0 / 9.0, contentMode: .fit).frame(maxWidth: .infinity)
        }
    }
}

struct VideoLibrary: View {
    let releaseId: Int
    let categoryId: Int?
    let profileId: Int

    @Environment(\.palette) private var p
    @State private var categories: [VideoCategory] = []
    @State private var category: Int?
    @State private var initialized = false
    @State private var linkBox: WebBox?

    struct WebBox: Identifiable {
        let url: URL
        var id: String { url.absoluteString }
    }

    init(releaseId: Int, categoryId: Int?, profileId: Int = 0) {
        self.releaseId = releaseId
        self.categoryId = categoryId
        self.profileId = profileId
        self._category = State(initialValue: (categoryId ?? 0) == 0 ? nil : categoryId)
    }

    var body: some View {
        VStack(spacing: 0) {
            if profileId == 0 && releaseId > 0 && !categories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip("Все", active: category == nil) { category = nil }
                        ForEach(categories) { c in
                            chip(c.name, active: category == c.id) { category = c.id }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 8)
            }
            VideoPageGrid(releaseId: releaseId, category: category, profileId: profileId) { url in
                linkBox = WebBox(url: url)
            }
            .id("\(category ?? -1)")
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(categoryName)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard !initialized else { return }
            initialized = true
            if releaseId > 0, profileId == 0, let j = try? await APIClient.shared.releaseVideosMain(releaseId: releaseId) {
                let cats: [VideoCategory] = j.arr("blocks").compactMap { block in
                    let c = VideoCategory(block["category"])
                    return c.id != 0 ? c : nil
                }
                await MainActor.run { categories = cats }
            }
        }
        .sheet(item: $linkBox) { box in WebSheet(url: box.url) }
    }

    private var categoryName: String {
        guard let category else { return profileId > 0 ? "Видео пользователя" : "Видео" }
        return categories.first { $0.id == category }?.name ?? "Видео"
    }

    private func chip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: active ? .semibold : .medium))
                .foregroundColor(active ? p.textPrimary : p.textSecondary)
                .padding(.horizontal, 13).frame(height: 34)
                .background(Capsule().fill(active ? p.navActivePill : p.secondaryBg))
        }
        .buttonStyle(.plain)
    }
}

private struct VideoPageGrid: View {
    let releaseId: Int
    let category: Int?
    let profileId: Int
    let onOpen: (URL) -> Void
    @StateObject private var feed: PagedFeed<VideoItem>
    @Environment(\.palette) private var p
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    init(releaseId: Int, category: Int?, profileId: Int, onOpen: @escaping (URL) -> Void) {
        self.releaseId = releaseId
        self.category = category
        self.profileId = profileId
        self.onOpen = onOpen
        _feed = StateObject(wrappedValue: PagedFeed<VideoItem>(source: { page in
            let j: JSON
            if profileId > 0 {
                j = try await APIClient.shared.profileVideoPage(profileId: profileId, page: page)
            } else if let category {
                j = try await APIClient.shared.releaseVideoCategoryPage(releaseId: releaseId, categoryId: category, page: page)
            } else {
                j = try await APIClient.shared.releaseVideoPage(releaseId: releaseId, page: page)
            }
            return Self.videoPage(j)
        }))
    }

    static func videoPage(_ j: JSON) -> PageResult<VideoItem> {
        let items = j.arr("content").filter { $0.int("id") != 0 }.map { VideoItem($0) }
        let last = j.int("total_page_count")
        let cur = j.int("current_page")
        return PageResult(items: items, hasMore: items.count >= 25 || (last > 0 && cur < last))
    }

    var body: some View {
        ScrollView {
            if feed.isLoading && feed.items.isEmpty {
                LoadingView(text: "Загружаем видео...").frame(minHeight: 320)
            } else if let err = feed.error, feed.items.isEmpty {
                ErrorRetryView(message: err) { Task { await feed.reload() } }.frame(minHeight: 320)
            } else if feed.items.isEmpty && feed.loadedOnce {
                EmptyStateView(icon: "video", title: "Видео пока нет", message: "Здесь появятся видео, связанные с релизом")
                    .frame(minHeight: 320)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    ForEach(feed.items) { v in
                        Button {
                            if let url = v.webLink { onOpen(url) }
                        } label: {
                            VideoCardSmall(video: v, fixedWidth: nil)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                PageFooter(feed: feed)
            }
        }
        .refreshable { await feed.reload() }
        .task { await feed.loadFirstIfNeeded() }
    }
}
