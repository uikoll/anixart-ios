// language: Swift 5.9, file: FilterView.swift, target: iOS 16+
import SwiftUI

enum FilterData {
    static let sorts: [(Int, String)] = [
        (0, "По дате добавления ▼"), (4, "По дате добавления ▲"),
        (1, "По рейтингу ▼"), (5, "По рейтингу ▲"),
        (2, "По годам ▼"), (6, "По годам ▲"),
        (3, "По популярности ▼"), (7, "По популярности ▲")
    ]
    static let categories: [(Int, String)] = [(1, "Сериал"), (2, "Полнометражный фильм"), (3, "OVA"), (4, "Дорама")]
    static let statuses: [(Int, String)] = [(1, "Вышел"), (2, "Выходит"), (3, "Анонс")]
    static let countries = ["Япония", "Китай", "Южная Корея"]
    static let seasons: [(Int, String)] = [(1, "Зима"), (2, "Весна"), (3, "Лето"), (4, "Осень")]
    static let ageRatings: [(Int, String)] = [(1, "0+"), (2, "6+"), (3, "12+"), (4, "16+"), (5, "18+")]
    static let episodesRanges: [(String, Int?, Int?)] = [
        ("От 1 до 12", 1, 12), ("От 13 до 25", 13, 25), ("От 26 до 100", 26, 100), ("Больше 100", 101, nil)
    ]
    static let durationRanges: [(String, Int?, Int?)] = [
        ("До 10 минут", nil, 10), ("До 30 минут", nil, 30), ("Более 30 минут", 31, nil)
    ]
    static let genres: [String] = [
        "авангард", "гурман", "драма", "комедия", "повседневность", "приключения", "романтика", "сверхъестественное",
        "спорт", "тайна", "триллер", "ужасы", "фантастика", "фэнтези", "экшен", "эротика", "этти",
        "@Аудитория", "детское", "дзёсей", "сэйнэн", "сёдзё", "сёдзё-ай", "сёнен", "сёнен-ай",
        "@Тематика", "CGDCT", "антропоморфизм", "боевые искусства", "вампиры", "взрослые персонажи", "видеоигры",
        "военное", "выживание", "гарем", "гонки", "городское фэнтези", "гэг-юмор", "детектив", "жестокость",
        "забота о детях", "злодейка", "игра с высокими ставками", "идолы (жен.)", "идолы (муж.)",
        "изобразительное искусство", "исполнительское искусство", "исторический", "исэкай", "иясикэй",
        "командный спорт", "космос", "кроссдрессинг", "культура отаку", "любовный многоугольник",
        "магическая смена пола", "махо-сёдзё", "медицина", "меха", "мифология", "музыка", "образовательное",
        "организованная преступность", "пародия", "питомцы", "психологическое", "путешествие во времени",
        "работа", "реверс-гарем", "реинкарнация", "романтический подтекст", "самураи", "спортивные единоборства",
        "стратегические игры", "супер сила", "удостоено наград", "хулиганы", "школа", "шоу-бизнес"
    ]
    static let years: [Int] = Array((1960...2027).reversed())

    static func sortTitle(_ v: Int) -> String { sorts.first { $0.0 == v }?.1 ?? "По популярности ▼" }
    static func categoryTitle(_ v: Int?) -> String { v.flatMap { id in categories.first { $0.0 == id }?.1 } ?? "Неважно" }
    static func statusTitle(_ v: Int?) -> String { v.flatMap { id in statuses.first { $0.0 == id }?.1 } ?? "Неважно" }
    static func seasonTitle(_ v: Int?) -> String { v.flatMap { id in seasons.first { $0.0 == id }?.1 } ?? "Неважно" }
}

struct FilterFeedPane: View {
    let params: FilterParams
    @StateObject private var feed: PagedFeed<Release>

    init(params: FilterParams) {
        self.params = params
        _feed = StateObject(wrappedValue: PagedFeed<Release>(source: { page in
            try await APIClient.shared.filter(page: page, params: params)
        }))
    }

    var body: some View {
        PagedReleasesView(feed: feed, emptyTitle: "Ой, а тут ничего нет!", emptyMessage: "Попробуйте изменить параметры фильтра")
    }
}

// MARK: - Filtered results screen

struct FilteredView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var params: FilterParams
    let titleText: String
    let isCustomTab: Bool
    @State private var editorShown = false
    @State private var token = UUID()

    init(params: FilterParams, title: String, isCustomTab: Bool) {
        self._params = State(initialValue: params)
        self.titleText = title
        self.isCustomTab = isCustomTab
    }

    var body: some View {
        VStack(spacing: 0) {
            if isCustomTab {
                Button {
                    editorShown = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "slider.horizontal.3")
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Настроить мою вкладку").font(.system(size: 14, weight: .semibold))
                            Text("Изменения будут доступны только на этом устройстве").font(.system(size: 11)).foregroundColor(p.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.textTertiary)
                    }
                    .foregroundColor(p.textPrimary)
                    .padding(12)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.top, 6)
            }
            FilterFeedPane(params: params)
                .id(token)
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(titleText)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Изменить") { editorShown = true }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(p.accent)
            }
        }
        .sheet(isPresented: $editorShown) {
            FilterEditorSheet(params: params) { newParams in
                params = newParams
                token = UUID()
                if isCustomTab {
                    Prefs.customFilter = newParams
                    Prefs.customFilterActive = true
                    NotificationCenter.default.post(name: .customFilterChanged, object: nil)
                    session.showToast("Вкладка сохранена")
                }
            }
        }
    }
}

// MARK: - Filter editor

struct FilterEditorSheet: View {
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var params: FilterParams
    let onApply: (FilterParams) -> Void
    @State private var genrePickerShown = false

    init(params: FilterParams, onApply: @escaping (FilterParams) -> Void) {
        self._params = State(initialValue: params)
        self.onApply = onApply
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    hintCard
                    sectionGroup {
                        menuRow("Сортировка", FilterData.sortTitle(params.sort)) {
                            ForEach(FilterData.sorts, id: \.0) { item in
                                Button(item.1) { params.sort = item.0 }
                            }
                        }
                        menuRow("Страна", params.country.isEmpty ? "Неважно" : params.country) {
                            Button("Неважно") { params.country = "" }
                            ForEach(FilterData.countries, id: \.self) { c in
                                Button(c) { params.country = c }
                            }
                        }
                        menuRow("Категория", FilterData.categoryTitle(params.categories.first)) {
                            Button("Неважно") { params.categories = [] }
                            ForEach(FilterData.categories, id: \.0) { c in
                                Button(c.1) { params.categories = [c.0] }
                            }
                        }
                        menuRow("Статус", FilterData.statusTitle(params.statuses.first)) {
                            Button("Неважно") { params.statuses = [] }
                            ForEach(FilterData.statuses, id: \.0) { s in
                                Button(s.1) { params.statuses = [s.0] }
                            }
                        }
                    }
                    sectionGroup {
                        Button {
                            genrePickerShown = true
                        } label: {
                            rowLabel("Жанры", params.genres.isEmpty ? "Неважно" : "\(params.genres.count) выбрано")
                        }
                        .buttonStyle(.plain)
                        if !params.genres.isEmpty {
                            Picker("Режим жанров", selection: $params.genresMode) {
                                Text("Все").tag(0)
                                Text("Хотя бы один").tag(1)
                                Text("Исключить").tag(2)
                            }
                            .pickerStyle(.segmented)
                            .padding(.horizontal, 4)
                            Text(params.genresMode == 0 ? "Покажем релизы со всеми выбранными жанрами." : (params.genresMode == 1 ? "Покажем релизы хотя бы с одним выбранным жанром." : "Исключим релизы с выбранными жанрами."))
                                .font(.system(size: 11))
                                .foregroundColor(p.textTertiary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 6)
                        }
                    }
                    sectionGroup {
                        menuRow("Года: от", params.startYear.map(String.init) ?? "Неважно") {
                            Button("Неважно") { params.startYear = nil }
                            ForEach(FilterData.years, id: \.self) { y in
                                Button("\(y)") { params.startYear = y }
                            }
                        }
                        menuRow("Года: до", params.endYear.map(String.init) ?? "Неважно") {
                            Button("Неважно") { params.endYear = nil }
                            ForEach(FilterData.years, id: \.self) { y in
                                Button("\(y)") { params.endYear = y }
                            }
                        }
                        menuRow("Сезон", FilterData.seasonTitle(params.season)) {
                            Button("Неважно") { params.season = nil }
                            ForEach(FilterData.seasons, id: \.0) { s in
                                Button(s.1) { params.season = s.0 }
                            }
                        }
                        menuRow("Эпизодов", episodesTitle) {
                            Button("Неважно") { params.episodesFrom = nil; params.episodesTo = nil }
                            ForEach(Array(FilterData.episodesRanges.enumerated()), id: \.offset) { _, r in
                                Button(r.0) { params.episodesFrom = r.1; params.episodesTo = r.2 }
                            }
                        }
                        menuRow("Длительность эпизода", durationTitle) {
                            Button("Неважно") { params.durationFrom = nil; params.durationTo = nil }
                            ForEach(Array(FilterData.durationRanges.enumerated()), id: \.offset) { _, r in
                                Button(r.0) { params.durationFrom = r.1; params.durationTo = r.2 }
                            }
                        }
                    }
                    sectionGroup {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Возрастное ограничение").font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                            FlowLayout(spacing: 8) {
                                ForEach(FilterData.ageRatings, id: \.0) { a in
                                    Button {
                                        toggle(&params.ageRatings, a.0)
                                    } label: {
                                        ChipLabel(text: a.1, filled: params.ageRatings.contains(a.0), color: p.accent, textColor: params.ageRatings.contains(a.0) ? p.onAccent : nil)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Исключить закладки").font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                            Text("Не показывать релизы из выбранных списков").font(.system(size: 11)).foregroundColor(p.textTertiary)
                            FlowLayout(spacing: 8) {
                                ForEach(ProfileListStatus.allCases) { s in
                                    Button {
                                        toggle(&params.profileListExclusions, s.rawValue)
                                    } label: {
                                        ChipLabel(text: s.title, filled: params.profileListExclusions.contains(s.rawValue), color: p.accent, textColor: params.profileListExclusions.contains(s.rawValue) ? p.onAccent : nil)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                        HStack {
                            Text("Студия").font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                            Spacer()
                            TextField("Любая", text: $params.studio)
                                .multilineTextAlignment(.trailing)
                                .font(.system(size: 14))
                                .foregroundColor(p.textSecondary)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        .padding(12)
                        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .padding(16)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Фильтр")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Закрыть") { dismiss() }.foregroundColor(p.textSecondary)
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button("Сбросить") { params = FilterParams() }
                        .buttonStyle(SoftButtonStyle())
                    Button("Применить") {
                        onApply(params)
                        dismiss()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(p.bg.opacity(0.97))
            }
            .sheet(isPresented: $genrePickerShown) {
                GenrePickerSheet(selected: $params.genres)
            }
        }
    }

    private var episodesTitle: String {
        if let f = params.episodesFrom, let t = params.episodesTo { return "От \(f) до \(t)" }
        if let f = params.episodesFrom { return "Больше \(f - 1)" }
        return "Неважно"
    }
    private var durationTitle: String {
        if let f = params.durationFrom { return "Более \(f - 1) минут" }
        if let t = params.durationTo { return "До \(t) минут" }
        return "Неважно"
    }

    private var hintCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "info.circle").foregroundColor(p.accent)
            Text("Выберите параметры, чтобы найти релизы по вкусу. Пустые поля не учитываются.")
                .font(.system(size: 12))
                .foregroundColor(p.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(p.accentSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func sectionGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 8) { content() }
    }

    private func rowLabel(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
            Spacer()
            Text(value).font(.system(size: 14)).foregroundColor(p.textSecondary).lineLimit(1)
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.textTertiary)
        }
        .padding(12)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }

    private func menuRow<Content: View>(_ title: String, _ value: String, @ViewBuilder content: () -> Content) -> some View {
        Menu {
            content()
        } label: {
            rowLabel(title, value)
        }
    }

    private func toggle(_ arr: inout [Int], _ value: Int) {
        if let i = arr.firstIndex(of: value) { arr.remove(at: i) } else { arr.append(value) }
    }
}

struct GenrePickerSheet: View {
    @Binding var selected: [String]
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TextField("Поиск жанра", text: $query)
                    .textFieldStyle(AnixTextFieldStyle())
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(filteredGenres, id: \.self) { g in
                            if g.hasPrefix("@") {
                                Text(g.replacingOccurrences(of: "@", with: "").uppercased())
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(p.textTertiary)
                                    .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 4)
                            } else {
                                Button {
                                    if let i = selected.firstIndex(of: g) { selected.remove(at: i) } else { selected.append(g) }
                                } label: {
                                    HStack {
                                        Text(g).font(.system(size: 15)).foregroundColor(p.textPrimary)
                                        Spacer()
                                        if selected.contains(g) {
                                            Image(systemName: "checkmark").foregroundColor(p.accent).font(.system(size: 14, weight: .semibold))
                                        }
                                    }
                                    .padding(.horizontal, 16).padding(.vertical, 11)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Жанры")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Очистить") { selected = [] }.foregroundColor(p.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }.font(.system(size: 15, weight: .semibold)).foregroundColor(p.accent)
                }
            }
        }
    }

    private var filteredGenres: [String] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return FilterData.genres }
        return FilterData.genres.filter { $0.lowercased().contains(q) }
    }
}
