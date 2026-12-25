// language: Swift 5.9, file: ReleaseView.swift, target: iOS 16+
import SwiftUI

struct ReleaseView: View {
    let randomMode: Bool
    @State private var currentId: Int
    @State private var initial: Release?
    @State private var release: Release?
    @State private var loading = true
    @State private var error: String?

    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @AppStorage("adult_confirmed") private var adultConfirmed = false

    // episodes
    @State private var types: [EpisodeTypeInfo] = []
    @State private var sources: [EpisodeSource] = []
    @State private var selectedTypeId: Int?
    @State private var selectedSourceId: Int?
    @State private var episodes: [Episode] = []
    @State private var episodesLoading = false
    @State private var episodesError: String?
    @State private var episodesDescending = false
    @State private var showAllEpisodes = false

    // extra sections
    @State private var commentsPreview: [Comment] = []
    @State private var collections: [Collection] = []
    @State private var relatedList: [Release] = []

    // sheets and dialogs
    @State private var showListPicker = false
    @State private var showCollectionPicker = false
    @State private var showVoteConfirm = false
    @State private var pendingVote = 0
    @State private var shareItem: ShareSheetItem?
    @State private var playerRequest: PlayerRequest?
    @State private var lightbox: LightboxBox?
    @State private var randomLoading = false

    struct LightboxBox: Identifiable {
        let id = UUID()
        let url: String
    }

    init(releaseId: Int, initial: Release? = nil, randomMode: Bool = false) {
        self._currentId = State(initialValue: releaseId)
        self._initial = State(initialValue: initial)
        self._release = State(initialValue: initial)
        self.randomMode = randomMode
    }

    var body: some View {
        Group {
            if let r = release {
                if r.isAdult && !adultConfirmed {
                    adultGate(r)
                } else {
                    content(r)
                }
            } else if loading {
                LoadingView(text: "Загружаем релиз...")
            } else {
                ErrorRetryView(message: error ?? "Не удалось загрузить релиз") {
                    Task { await loadAll() }
                }
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            if session.isAuthorized {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        NavigationLink(value: Route.report("release", currentId)) { Label("Пожаловаться", systemImage: "flag") }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
        }
        .task(id: currentId) { await loadAll() }
        .fullScreenCover(item: $playerRequest) { req in
            PlayerView(request: req).environmentObject(session)
        }
        .fullScreenCover(item: $lightbox) { box in
            ZStack {
                Color.black.ignoresSafeArea()
                RemoteImage(url: box.url, contentMode: .fit).ignoresSafeArea()
                VStack {
                    HStack {
                        Spacer()
                        Button { lightbox = nil } label: {
                            Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                                .frame(width: 40, height: 40).background(Circle().fill(Color.black.opacity(0.5)))
                        }
                    }
                    Spacer()
                }
                .padding(16)
            }
        }
        .sheet(isPresented: $showCollectionPicker) {
            CollectionPickerSheet(releaseId: currentId)
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: item.items)
        }
        .confirmationDialog("Изменить список", isPresented: $showListPicker, titleVisibility: .visible) {
            ForEach(ProfileListStatus.allCases) { s in
                Button(s.title) { setListStatus(s.rawValue) }
            }
            if (release?.profileListStatus ?? 0) != 0 {
                Button("Убрать из списков", role: .destructive) { setListStatus(0) }
            }
            Button("Отмена", role: .cancel) {}
        }
        .confirmationDialog(pendingVote > 0 ? "Оценить на \(pendingVote)?" : "Оценка", isPresented: $showVoteConfirm, titleVisibility: .visible) {
            if pendingVote > 0 {
                Button("Отправить оценку") { submitVote(pendingVote) }
            }
            if (release?.yourVote ?? 0) > 0 {
                Button("Удалить оценку", role: .destructive) { deleteVote() }
            }
            Button("Отмена", role: .cancel) {}
        }
    }

    // MARK: - Adult gate

    private func adultGate(_ r: Release) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.shield")
                .font(.system(size: 46))
                .foregroundColor(p.danger)
            Text("Возрастное ограничение")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(p.textPrimary)
            Text("Релиз «\(r.title)» содержит материалы, предназначенные для лиц старше 18 лет.")
                .font(.system(size: 14))
                .foregroundColor(p.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
            Button("Да, мне есть 18") {
                adultConfirmed = true
            }
            .buttonStyle(PrimaryButtonStyle())
            Button("Назад") { dismiss() }
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(p.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Main content

    private func content(_ r: Release) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    hero(r)
                    if !r.description.isEmpty {
                        ExpandableText(text: r.description, collapsedLines: 6)
                            .padding(.horizontal, 16)
                    }
                    if randomMode {
                        Button {
                            Task { await openRandom() }
                        } label: {
                            HStack {
                                if randomLoading { ProgressView().tint(p.onAccent) } else { Image(systemName: "shuffle") }
                                Text("Ещё случайный")
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .padding(.horizontal, 16)
                    }
                    if !relatedSectionReleases(r).isEmpty && r.relatedId != 0 {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Франшиза").font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary).padding(.horizontal, 16)
                            ReleaseCarousel(releases: relatedSectionReleases(r))
                        }
                    }
                    if !r.recommendedReleases.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Рекомендуем также").font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary).padding(.horizontal, 16)
                            ReleaseCarousel(releases: r.recommendedReleases)
                        }
                    }
                    if !r.screenshots.isEmpty {
                        screenshotsSection(r)
                    }
                    ReleaseMedia(release: r).id(r.id)
                    detailsSection(r)
                    ratingSection(r)
                    if !collections.isEmpty || session.isAuthorized {
                        collectionsSection
                    }
                    episodesSection(r).id("episodes")
                    commentsSection(r)
                }
                .padding(.bottom, 30)
            }
        }
    }

    // MARK: Hero

    private func hero(_ r: Release) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 14) {
                RemoteImage(url: r.image)
                    .frame(width: 116, height: 174)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                VStack(alignment: .leading, spacing: 5) {
                    Text(r.title)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(p.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !r.titleOriginal.isEmpty {
                        Text(r.titleOriginal)
                            .font(.system(size: 12))
                            .foregroundColor(p.textSecondary)
                            .lineLimit(2)
                    }
                    HStack(spacing: 4) {
                        Image(systemName: "star.fill").font(.system(size: 11)).foregroundColor(Color(hex: 0xFFC93C))
                        Text(String(format: "%.2f", r.grade)).font(.system(size: 13, weight: .semibold)).foregroundColor(p.textPrimary)
                        Text("· \(formatCount(r.voteCount)) оценок").font(.system(size: 12)).foregroundColor(p.textSecondary)
                    }
                    Text(factsLine(r))
                        .font(.system(size: 12))
                        .foregroundColor(p.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)

            Button {
                watchTap()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: resumePosition(r) > 0 ? "play.circle.fill" : "play.fill").font(.system(size: 18))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(watchTitle(r)).font(.system(size: 16, weight: .semibold))
                        if let sub = watchSubtitle(r) {
                            Text(sub).font(.system(size: 11)).opacity(0.7)
                        }
                    }
                    Spacer()
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, 16)

            tilesRow(r)
        }
    }

    private func factsLine(_ r: Release) -> String {
        var parts: [String] = []
        if !r.categoryName.isEmpty { parts.append(r.categoryName) }
        if !r.year.isEmpty { parts.append(r.year) }
        if !r.episodesLabel.isEmpty { parts.append("\(r.episodesLabel) эп.") }
        if r.season > 0 { parts.append("сезон \(r.season)") }
        if r.duration > 0 { parts.append("\(r.duration) мин") }
        if !r.statusName.isEmpty { parts.append(r.statusName) }
        if r.ageRating > 0 && r.ageRating <= FilterData.ageRatings.count { parts.append(FilterData.ageRatings[r.ageRating - 1].1) }
        return parts.joined(separator: " · ")
    }

    private func resumePosition(_ r: Release) -> Int {
        if let progress = Prefs.watchProgress(releaseId: r.id) { return progress.position }
        if let pr = Prefs.playerResume(releaseId: r.id) { return pr.position }
        return r.lastViewEpisodePosition
    }

    private func watchTitle(_ r: Release) -> String {
        if resumePosition(r) > 0 { return "Продолжить" }
        if r.statusId == 3 && r.episodesReleased == 0 { return "Анонс" }
        return "Смотреть"
    }

    private func watchSubtitle(_ r: Release) -> String? {
        let pos = resumePosition(r)
        if pos > 0 { return "Просмотрено до серии \(pos)" }
        if r.isPlayDisabled { return "Недоступно" }
        if !r.lastViewEpisodeName.isEmpty { return r.lastViewEpisodeName }
        return nil
    }

    private func watchTap() {
        guard let r = release else { return }
        if r.isPlayDisabled {
            session.showToast("Просмотр недоступен")
            return
        }
        if episodes.isEmpty {
            if episodesLoading { return }
            session.showToast("Доступных серий не найдено")
            return
        }
        let target = resumePosition(r)
        if target > 0, let idx = episodes.firstIndex(where: { $0.position == target }) {
            playEpisode(idx)
        } else if let idx = episodes.indices.first {
            playEpisode(idx)
        }
    }

    private func tilesRow(_ r: Release) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { showListPicker = true } label: {
                    tile(icon: listIcon(r.profileListStatus), title: "В список", value: listValue(r.profileListStatus), active: r.profileListStatus != 0)
                }
                .buttonStyle(.plain)

                Button {
                    toggleFavorite(r)
                } label: {
                    tile(icon: r.isFavorite ? "heart.fill" : "heart", title: "Избранное", value: "\(r.favoritesCount)", active: r.isFavorite, activeTint: Color(hex: 0xFFD468))
                }
                .buttonStyle(.plain)

                NavigationLink(value: Route.comments(.release, r.id, "Комментарии")) {
                    tile(icon: "bubble.right", title: "Комментарии", value: "\(r.commentCount)", active: false)
                }
                .buttonStyle(.plain)

                Button {
                    if session.requireAuth(reason: "Войдите, чтобы добавлять релизы в коллекции") { showCollectionPicker = true }
                } label: {
                    tile(icon: "rectangle.stack.badge.plus", title: "В коллекцию", value: nil, active: false)
                }
                .buttonStyle(.plain)

                Button {
                    share(r)
                } label: {
                    tile(icon: "square.and.arrow.up", title: "Поделиться", value: nil, active: false)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
        }
    }

    private func tile(icon: String, title: String, value: String?, active: Bool, activeTint: Color? = nil) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 13, weight: .medium))
            Text(title).font(.system(size: 12, weight: .medium))
            if let value {
                Text(value).font(.system(size: 12, weight: .semibold)).opacity(0.8)
            }
        }
        .foregroundColor(active ? (activeTint ?? p.accent) : p.textPrimary)
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(p.secondaryBg, in: Capsule())
        .overlay(Capsule().stroke(active ? (activeTint ?? p.accent).opacity(0.5) : p.separator, lineWidth: 0.8))
    }

    private func listIcon(_ status: Int) -> String {
        switch status {
        case 1: return "eye"
        case 2: return "calendar"
        case 3: return "checkmark.circle"
        case 4: return "pause.circle"
        case 5: return "xmark.circle"
        default: return "plus.circle"
        }
    }

    private func listValue(_ status: Int) -> String? {
        status == 0 ? nil : ProfileListStatus(rawValue: status)?.title
    }

    // MARK: Sections

    private func screenshotsSection(_ r: Release) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Кадры").font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary).padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(r.screenshots.enumerated()), id: \.offset) { _, url in
                        Button {
                            lightbox = LightboxBox(url: url)
                        } label: {
                            RemoteImage(url: url)
                                .frame(width: 220, height: 124)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func detailsSection(_ r: Release) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Подробности").font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary)
            VStack(spacing: 9) {
                if !r.country.isEmpty { detailRow("Страна", r.country) }
                if r.season > 0 && r.season <= FilterData.seasons.count { detailRow("Сезон", FilterData.seasons[r.season - 1].1) }
                if !r.episodesLabel.isEmpty { detailRow("Эпизоды", "\(r.episodesLabel) эп.") }
                if !r.releaseDate.isEmpty { detailRow("Выход", r.releaseDate) }
                if !r.genresText.isEmpty { detailRow("Жанры", r.genresText) }
                if !r.studio.isEmpty { detailRow("Студия", r.studio) }
                if !r.director.isEmpty { detailRow("Режиссёр", r.director) }
                if !r.author.isEmpty { detailRow("Автор оригинала", r.author) }
                if !r.raw.str("source").isEmpty { detailRow("Первоисточник", r.raw.str("source")) }
                if r.grade > 0 { detailRow("Оценка", String(format: "%.2f из 5 · %@ оценок", r.grade, formatCount(r.voteCount))) }
            }
            .padding(14)
            .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 16)
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title).font(.system(size: 13)).foregroundColor(p.textSecondary).frame(width: 118, alignment: .leading)
            Text(value).font(.system(size: 13, weight: .medium)).foregroundColor(p.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func ratingSection(_ r: Release) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Оценки и списки").font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary)
            HStack(alignment: .center, spacing: 14) {
                VStack(spacing: 2) {
                    Text(String(format: "%.1f", r.grade)).font(.system(size: 30, weight: .heavy)).foregroundColor(p.textPrimary)
                    Text("\(formatCount(r.voteCount)) оценок").font(.system(size: 11)).foregroundColor(p.textSecondary)
                }
                .frame(width: 86)
                VStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { i in
                        let star = 5 - i
                        let count = starCount(r, star)
                        let fraction = r.voteCount > 0 ? Double(count) / Double(max(1, r.voteCount)) : 0
                        HStack(spacing: 6) {
                            Text("\(star)").font(.system(size: 11, weight: .medium)).foregroundColor(p.textSecondary).frame(width: 10)
                            Image(systemName: "star.fill").font(.system(size: 9)).foregroundColor(Color(hex: 0xFFC93C))
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(p.tertiaryBg)
                                    Capsule().fill(p.accent.opacity(0.85)).frame(width: max(2, geo.size.width * fraction))
                                }
                            }
                            .frame(height: 6)
                            Text("\(count)").font(.system(size: 10)).foregroundColor(p.textTertiary).frame(width: 34, alignment: .trailing)
                        }
                        .frame(height: 12)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(r.yourVote > 0 ? "Ваша оценка: \(r.yourVote)" : "Ваша оценка")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(p.textSecondary)
                HStack(spacing: 10) {
                    ForEach(1...5, id: \.self) { star in
                        Button {
                            if session.requireAuth(reason: "Войдите, чтобы оценивать релизы") {
                                pendingVote = star
                                showVoteConfirm = true
                            }
                        } label: {
                            Image(systemName: star <= r.yourVote ? "star.fill" : "star")
                                .font(.system(size: 26))
                                .foregroundColor(star <= r.yourVote ? Color(hex: 0xFFC93C) : p.textTertiary)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
            FlowLayout(spacing: 8) {
                ChipLabel(text: "Смотрят \(formatCount(r.watchingCount))")
                ChipLabel(text: "В планах \(formatCount(r.planCount))")
                ChipLabel(text: "Просмотрено \(formatCount(r.completedCount))")
                ChipLabel(text: "Отложено \(formatCount(r.holdOnCount))")
                ChipLabel(text: "Брошено \(formatCount(r.droppedCount))")
                ChipLabel(text: "В избранном \(formatCount(r.favoritesCount))")
            }
        }
        .padding(14)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 16)
    }

    private func starCount(_ r: Release, _ star: Int) -> Int {
        switch star {
        case 1: return r.vote1
        case 2: return r.vote2
        case 3: return r.vote3
        case 4: return r.vote4
        default: return r.vote5
        }
    }

    private var collectionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Коллекции с релизом").font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary)
                Spacer()
                Button {
                    if session.requireAuth(reason: "Войдите, чтобы добавлять релизы в коллекции") { showCollectionPicker = true }
                } label: {
                    Label("Добавить", systemImage: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(p.accent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            if collections.isEmpty {
                Text("Добавьте релиз в коллекцию — она появится здесь")
                    .font(.system(size: 13))
                    .foregroundColor(p.textTertiary)
                    .padding(.horizontal, 16)
            } else {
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
    }

    // MARK: Episodes

    private func episodesSection(_ r: Release) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Эпизоды").font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary)
                Spacer()
                if episodes.count > 1 {
                    Button {
                        episodesDescending.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: episodesDescending ? "arrow.down" : "arrow.up").font(.system(size: 11, weight: .semibold))
                            Text(episodesDescending ? "По убыванию" : "По возрастанию").font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(p.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)

            if !types.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(types) { t in
                            let active = t.id == selectedTypeId
                            Button {
                                selectType(t)
                            } label: {
                                HStack(spacing: 6) {
                                    if !t.icon.isEmpty {
                                        RemoteImage(url: t.icon).frame(width: 22, height: 22).clipShape(Circle())
                                    }
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(t.name).font(.system(size: 13, weight: active ? .semibold : .medium))
                                        Text(t.isSub ? "Субтитры" : "Озвучка").font(.system(size: 10)).opacity(0.7)
                                    }
                                }
                                .foregroundColor(active ? p.textPrimary : p.textSecondary)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Capsule().fill(active ? p.navActivePill : p.secondaryBg))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }

            if !sources.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sources) { s in
                            let active = s.id == selectedSourceId
                            Button {
                                selectSource(s)
                            } label: {
                                Text(s.name)
                                    .font(.system(size: 12, weight: active ? .semibold : .medium))
                                    .foregroundColor(active ? p.textPrimary : p.textSecondary)
                                    .padding(.horizontal, 12).frame(height: 32)
                                    .background(Capsule().fill(active ? p.accentSoft20 : p.secondaryBg))
                                    .overlay(Capsule().stroke(active ? p.accent.opacity(0.5) : p.separator, lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }

            if episodesLoading {
                HStack(spacing: 8) {
                    ProgressView().tint(p.accent)
                    Text("Загружаем серии...").font(.system(size: 13)).foregroundColor(p.textSecondary)
                }
                .padding(.horizontal, 16)
            } else if let episodesError {
                Text(episodesError).font(.system(size: 13)).foregroundColor(p.textSecondary).padding(.horizontal, 16)
            } else if episodes.isEmpty {
                Text(types.isEmpty ? "Доступных вариантов просмотра не найдено." : "Доступных серий не найдено.")
                    .font(.system(size: 13))
                    .foregroundColor(p.textSecondary)
                    .padding(.horizontal, 16)
            } else {
                let ordered = episodesDescending ? Array(episodes.reversed()) : episodes
                let shown = showAllEpisodes ? ordered : Array(ordered.prefix(18))
                VStack(spacing: 6) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { idx, ep in
                        Button {
                            if let realIndex = episodes.firstIndex(where: { $0.id == ep.id }) {
                                playEpisode(realIndex)
                            }
                        } label: {
                            episodeRow(ep, r: r)
                        }
                        .buttonStyle(.plain)
                    }
                    if ordered.count > 18 {
                        Button(showAllEpisodes ? "Свернуть" : "Показать все (\(ordered.count))") {
                            showAllEpisodes.toggle()
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(p.accent)
                        .padding(.vertical, 8)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func episodeRow(_ ep: Episode, r: Release) -> some View {
        let watched = ep.isWatched || Prefs.watchProgress(releaseId: r.id)?.position == ep.position
        return HStack(spacing: 10) {
            ZStack {
                Circle().fill(p.accentSoft).frame(width: 34, height: 34)
                Image(systemName: watched ? "checkmark" : "play.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(p.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(ep.name.isEmpty ? "Серия \(ep.position)" : ep.name)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(p.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if ep.isFiller {
                        Text("филлер").font(.system(size: 10, weight: .semibold)).foregroundColor(p.textSecondary)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(p.tertiaryBg))
                    }
                    if watched {
                        Text("Просмотрено").font(.system(size: 11)).foregroundColor(p.textTertiary)
                    }
                }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.textTertiary)
        }
        .padding(10)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
    }

    // MARK: Comments preview

    private func commentsSection(_ r: Release) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Комментарии").font(.system(size: 18, weight: .bold)).foregroundColor(p.textPrimary)
                Text("\(r.commentCount)").font(.system(size: 13, weight: .medium)).foregroundColor(p.textSecondary)
                Spacer()
                NavigationLink(value: Route.comments(.release, r.id, "Комментарии")) {
                    HStack(spacing: 2) {
                        Text("Все").font(.system(size: 13, weight: .medium))
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(p.accent)
                }
            }
            .padding(.horizontal, 16)
            if commentsPreview.isEmpty {
                Text("Комментариев пока нет. Будьте первым!")
                    .font(.system(size: 13))
                    .foregroundColor(p.textTertiary)
                    .padding(.horizontal, 16)
            } else {
                VStack(spacing: 0) {
                    ForEach(commentsPreview.prefix(3)) { c in
                        CommentCard(comment: c, kind: .release, targetId: r.id) {
                            Task { await reloadComments(r.id) }
                        }
                        Divider().background(p.separator)
                    }
                }
            }
        }
    }

    // MARK: Loading

    private func loadAll() async {
        if release == nil || release?.id != currentId { loading = true }
        error = nil
        do {
            let r = try await APIClient.shared.release(id: currentId, extended: true)
            guard !Task.isCancelled, r.id == currentId else { return }
            await MainActor.run {
                release = r
                loading = false
                resetEpisodeState()
                commentsPreview = []
                collections = []
                relatedList = []
            }
            if !r.isAdult || adultConfirmed {
                await loadEpisodes(r)
            }
            async let commentsTask: Void = reloadComments(r.id)
            async let collectionsTask: Void = loadCollections(r)
            async let relatedTask: Void = loadRelated(r)
            _ = await (commentsTask, collectionsTask, relatedTask)
        } catch {
            await MainActor.run {
                loading = false
                if release == nil { self.error = errorMessage(error) } else { session.handleToast(error) }
            }
        }
    }

    private func resetEpisodeState() {
        types = []; sources = []; episodes = []; selectedTypeId = nil; selectedSourceId = nil
        episodesError = nil; episodesLoading = false; showAllEpisodes = false; episodesDescending = false
    }

    private func loadEpisodes(_ r: Release) async {
        await MainActor.run { episodesLoading = true; episodesError = nil }
        do {
            let t = try await APIClient.shared.episodeTypes(releaseId: r.id)
            let sorted = t.sorted { ($0.pinned ? 0 : 1, -$0.episodesCount) < ($1.pinned ? 0 : 1, -$1.episodesCount) }
            guard currentId == r.id, !Task.isCancelled else { return }
            let saved = UserDefaults.standard.integer(forKey: "watch_type_\(r.id)")
            let chosen = sorted.first { $0.id == saved } ?? sorted.first
            types = sorted
            selectedTypeId = chosen?.id
            guard let firstType = chosen else {
                await MainActor.run { episodesLoading = false; episodes = [] }
                return
            }
            await loadSources(typeId: firstType.id)
        } catch {
            await MainActor.run { episodesLoading = false; episodesError = "Не удалось загрузить список серий" }
        }
    }

    private func selectType(_ t: EpisodeTypeInfo) {
        guard selectedTypeId != t.id else { return }
        selectedTypeId = t.id
        selectedSourceId = nil
        sources = []
        episodes = []
        Task { await loadSources(typeId: t.id) }
    }

    private func loadSources(typeId: Int) async {
        await MainActor.run { episodesLoading = true; episodesError = nil }
        do {
            let s = try await APIClient.shared.episodeSources(releaseId: currentId, typeId: typeId)
            guard typeId == selectedTypeId, !Task.isCancelled else { return }
            let saved = Prefs.watchProgress(releaseId: currentId)?.sourceId
            let chosen = s.first { $0.id == saved } ?? s.first
            await MainActor.run {
                sources = s
                selectedSourceId = chosen?.id
                if s.isEmpty { episodesLoading = false; episodes = [] }
            }
            if let first = chosen {
                await loadEpisodesList(sourceId: first.id)
            }
        } catch {
            await MainActor.run { episodesLoading = false; episodesError = "Источники не найдены" }
        }
    }

    private func selectSource(_ s: EpisodeSource) {
        guard selectedSourceId != s.id else { return }
        selectedSourceId = s.id
        episodes = []
        Task { await loadEpisodesList(sourceId: s.id) }
    }

    private func loadEpisodesList(sourceId: Int) async {
        await MainActor.run { episodesLoading = true; episodesError = nil }
        do {
            let e = try await APIClient.shared.episodes(releaseId: currentId, typeId: selectedTypeId ?? 0, sourceId: sourceId, sort: 1)
            guard sourceId == selectedSourceId, !Task.isCancelled else { return }
            await MainActor.run {
                episodes = e
                episodesLoading = false
            }
        } catch {
            await MainActor.run {
                episodesLoading = false
                episodesError = "Не удалось загрузить серии"
            }
        }
    }

    private func playEpisode(_ index: Int) {
        guard index >= 0, index < episodes.count, let sourceId = selectedSourceId else { return }
        playerRequest = PlayerRequest(releaseId: currentId, sourceId: sourceId, typeId: selectedTypeId ?? 0, episodes: episodes, startIndex: index, startPosition: 0, release: release, downloadsAllowed: sources.first(where: { $0.id == sourceId })?.isDownloadDisabled != true)
    }

    private func reloadComments(_ id: Int) async {
        if let res = try? await APIClient.shared.comments(kind: .release, id: id, page: 0, sort: 1) {
            await MainActor.run {
                if id == currentId { commentsPreview = res.items }
            }
        }
    }

    private func loadCollections(_ r: Release) async {
        var list: [Collection] = []
        if session.isAuthorized, let mine = try? await APIClient.shared.collectionReleaseCollections(releaseId: r.id, page: 0, friends: nil) {
            list = mine.items
        }
        if list.isEmpty, let pubs = try? await APIClient.shared.collectionReleaseCollections(releaseId: r.id, page: 0, friends: false) {
            list = pubs.items
        }
        await MainActor.run { if r.id == currentId { collections = list } }
    }

    private func loadRelated(_ r: Release) async {
        var list: [Release] = []
        if r.relatedId != 0, let res = try? await APIClient.shared.relatedReleases(relatedId: r.relatedId, page: 0) {
            list = res.items.filter { $0.id != r.id }
        }
        if list.isEmpty { list = r.relatedReleases }
        await MainActor.run { if r.id == currentId { relatedList = list } }
    }

    private func relatedSectionReleases(_ r: Release) -> [Release] {
        relatedList.isEmpty ? r.relatedReleases : relatedList
    }

    // MARK: Actions

    private func toggleFavorite(_ r: Release) {
        guard session.requireAuth(reason: "Войдите, чтобы добавлять релизы в избранное") else { return }
        Task {
            do {
                if r.isFavorite {
                    _ = try await APIClient.shared.favoriteDelete(id: r.id)
                } else {
                    _ = try await APIClient.shared.favoriteAdd(id: r.id)
                }
                await reloadRelease()
            } catch {
                session.handleError(error)
                session.showToast("Не удалось изменить Избранное, попробуйте ещё раз")
            }
        }
    }

    private func setListStatus(_ status: Int) {
        guard let r = release else { return }
        guard session.requireAuth(reason: "Войдите, чтобы добавлять релизы в списки") else { return }
        let old = r.profileListStatus
        Task {
            do {
                if status == 0 {
                    if old != 0 { _ = try await APIClient.shared.profileListDelete(status: old, releaseId: r.id) }
                } else {
                    // the server moves the release between lists on a single add call
                    _ = try await APIClient.shared.profileListAdd(status: status, releaseId: r.id)
                }
                await reloadRelease()
            } catch {
                session.handleError(error)
                session.showToast("Не удалось изменить список, попробуйте ещё раз")
            }
        }
    }

    private func submitVote(_ vote: Int) {
        guard let r = release else { return }
        guard session.requireAuth(reason: "Войдите, чтобы оценивать релизы") else { return }
        Task {
            do {
                _ = try await APIClient.shared.voteRelease(id: r.id, vote: vote)
                session.showToast("Оценка принята")
                await reloadRelease()
            } catch {
                session.handleError(error)
            }
        }
    }

    private func deleteVote() {
        guard let r = release else { return }
        Task {
            do {
                _ = try await APIClient.shared.deleteVoteRelease(id: r.id)
                session.showToast("Оценка удалена")
                await reloadRelease()
            } catch { session.handleError(error) }
        }
    }

    private func reloadRelease() async {
        if let updated = try? await APIClient.shared.release(id: currentId, extended: true) {
            await MainActor.run {
                if updated.id == currentId { release = updated }
            }
        }
    }

    private func openRandom() async {
        randomLoading = true
        do {
            let r = try await APIClient.shared.randomRelease()
            await MainActor.run {
                randomLoading = false
                release = r
                currentId = r.id
            }
        } catch {
            randomLoading = false
            session.handleError(error)
        }
    }

    private func share(_ r: Release) {
        let url = URL(string: "https://anixart.tv/release/\(r.id)")
        shareItem = ShareSheetItem(text: r.title, url: url)
    }
}

extension Session {
    func handleToast(_ error: Error) {
        handleError(error)
    }
}
