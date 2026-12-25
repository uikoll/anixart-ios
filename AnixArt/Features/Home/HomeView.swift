// language: Swift 5.9, file: HomeView.swift, target: iOS 16+
import SwiftUI

extension Notification.Name {
    static let customFilterChanged = Notification.Name("anixart.customFilterChanged")
}

enum HomeTab: Int, CaseIterable, Identifiable {
    case custom = 0, anime, donghua, latest, ongoing, announced, completed, movies, ova

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .custom: return Prefs.customFilterName
        case .anime: return "Аниме"
        case .donghua: return "Дунхуа"
        case .latest: return "Последнее"
        case .ongoing: return "Онгоинги"
        case .announced: return "Анонсы"
        case .completed: return "Завершенные"
        case .movies: return "Фильмы"
        case .ova: return "OVA"
        }
    }

    var subtitle: String {
        switch self {
        case .custom: return "Персонально настроенный раздел"
        case .anime: return "Японская анимация"
        case .donghua: return "Китайская анимация"
        case .latest: return "Недавно добавленные и обновленные релизы"
        case .ongoing: return "Сериалы, которые выходят сейчас"
        case .announced: return "Будущие релизы и новинки"
        case .completed: return "Полностью вышедшие релизы"
        case .movies: return "Полнометражные анимационные фильмы"
        case .ova: return "Специальные и дополнительные эпизоды"
        }
    }

    func params(custom: FilterParams) -> FilterParams {
        switch self {
        case .custom:
            return custom
        case .anime:
            var f = FilterParams(); f.country = "Япония"; f.sort = 0; return f
        case .donghua:
            var f = FilterParams(); f.country = "Китай"; f.sort = 0; return f
        case .latest:
            var f = FilterParams(); f.sort = 0; return f
        case .ongoing:
            var f = FilterParams(); f.statuses = [2]; f.sort = 0; return f
        case .announced:
            var f = FilterParams(); f.statuses = [3]; f.sort = 0; return f
        case .completed:
            var f = FilterParams(); f.statuses = [1]; f.sort = 0; return f
        case .movies:
            var f = FilterParams(); f.categories = [2]; f.sort = 0; return f
        case .ova:
            var f = FilterParams(); f.categories = [3]; f.sort = 0; return f
        }
    }
}

struct HomeView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @AppStorage("home_default_tab") private var defaultTabRaw = 1
    @State private var selected: HomeTab = .anime
    @State private var didSelectInitial = false
    @State private var showTabSettings = false
    @State private var showDefaultPicker = false
    @State private var showRename = false
    @State private var renameText = ""
    @State private var goCustomFilter = false
    @State private var customFilter = FilterParams()
    @State private var customActive = false
    @State private var customName = Prefs.customFilterName
    @State private var refreshToken = UUID()

    var body: some View {
        VStack(spacing: 0) {
            MainHeader()
            tabStrip
            Divider().background(p.separator)
            content
        }
        .background(p.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .confirmationDialog("Настройки вкладки", isPresented: $showTabSettings, titleVisibility: .visible) {
            Button("Настроить мою вкладку") {
                customFilter = Prefs.customFilter
                customActive = Prefs.customFilterActive
                goCustomFilter = true
            }
            Button("Изменить вкладку по умолчанию") { showDefaultPicker = true }
            Button("Отмена", role: .cancel) {}
        }
        .confirmationDialog("Вкладка по умолчанию", isPresented: $showDefaultPicker, titleVisibility: .visible) {
            ForEach(HomeTab.allCases) { t in
                Button(t.title) { defaultTabRaw = t.rawValue }
            }
            Button("Отмена", role: .cancel) {}
        }
        .alert("Название вкладки", isPresented: $showRename) {
            TextField("Название", text: $renameText)
            Button("Сохранить") {
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty {
                    Prefs.customFilterName = name
                    customName = name
                }
            }
            Button("Отмена", role: .cancel) {}
        }
        .navigationDestination(isPresented: $goCustomFilter) {
            FilteredView(params: Prefs.customFilter, title: "Моя вкладка", isCustomTab: true)
        }
        .onAppear {
            customFilter = Prefs.customFilter
            customActive = Prefs.customFilterActive
            customName = Prefs.customFilterName
            if !didSelectInitial {
                didSelectInitial = true
                selected = HomeTab(rawValue: defaultTabRaw) ?? .anime
                customFilter = Prefs.customFilter
                customActive = Prefs.customFilterActive
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .customFilterChanged)) { _ in
            customFilter = Prefs.customFilter
            customActive = Prefs.customFilterActive
            customName = Prefs.customFilterName
            refreshToken = UUID()
        }
    }

    private var tabStrip: some View {
        HStack(spacing: 6) {
            Button {
                showTabSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(p.textSecondary)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(p.secondaryBg))
            }
            .buttonStyle(PressableStyle())

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(HomeTab.allCases) { t in
                            tabButton(t)
                                .id(t.rawValue)
                        }
                    }
                    .padding(.trailing, 12)
                }
                .onChange(of: selected) { newValue in
                    withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(newValue.rawValue, anchor: .center) }
                }
            }
        }
        .padding(.leading, 12)
        .padding(.vertical, 4)
    }

    private func tabButton(_ t: HomeTab) -> some View {
        let active = selected == t
        return Button {
            selected = t
        } label: {
            Text(t.title)
                .font(.system(size: 14, weight: active ? .semibold : .medium))
                .foregroundColor(active ? p.textPrimary : p.textSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Capsule().fill(active ? p.navActivePill : Color.clear))
        }
        .buttonStyle(.plain)
        .onLongPressGesture {
            if t == .custom {
                renameText = Prefs.customFilterName
                showRename = true
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if selected == .custom && !customActive {
            customEmpty
        } else {
            HomeFeedPane(tab: selected, params: selected.params(custom: customFilter))
                .id("\(selected.rawValue)-\(customActive)-\(refreshToken.uuidString)")
        }
    }

    private var customEmpty: some View {
        VStack(spacing: 14) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 42))
                .foregroundColor(p.textTertiary)
            Text("Ваша вкладка позволяет выбрать то, что Вы хотите видеть на главной странице приложения")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(p.textPrimary)
                .multilineTextAlignment(.center)
            Text("Выберите с помощью фильтров то, что хотите видеть на своей вкладке. Изменения будут доступны только на этом устройстве.")
                .font(.system(size: 13))
                .foregroundColor(p.textSecondary)
                .multilineTextAlignment(.center)
            Button("Настроить вкладку") {
                customFilter = Prefs.customFilter
                customActive = Prefs.customFilterActive
                goCustomFilter = true
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.top, 6)
            Text("Долгое нажатие на вкладку — переименовать")
                .font(.system(size: 12))
                .foregroundColor(p.textTertiary)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct HomeFeedPane: View {
    let tab: HomeTab
    let params: FilterParams
    @StateObject private var feed: PagedFeed<Release>

    init(tab: HomeTab, params: FilterParams) {
        self.tab = tab
        self.params = params
        _feed = StateObject(wrappedValue: PagedFeed<Release>(source: { page in
            try await APIClient.shared.filter(page: page, params: params)
        }))
    }

    var body: some View {
        PagedReleasesView(feed: feed)
            .id(tab.rawValue)
    }
}
