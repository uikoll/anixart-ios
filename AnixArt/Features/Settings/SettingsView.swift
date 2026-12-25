// language: Swift 5.9, file: SettingsView.swift, target: iOS 16+
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    @AppStorage("theme_mode") private var themeMode = 2       // 0 light, 1 dark, 2 system
    @AppStorage("deep_black") private var deepBlack = false
    @AppStorage("view_type") private var viewType = 1         // 0 list, 1 grid
    @AppStorage("continue_watching_enabled") private var continueWatching = true
    @AppStorage("compact_nav") private var compactNav = false
    @AppStorage("home_default_tab") private var homeDefaultTab = 1
    @AppStorage("bookmarks_selected") private var bookmarksDefault = 2
    @AppStorage("player_autoplay") private var playerAutoplay = true
    @AppStorage("player_resume") private var playerResume = true
    @AppStorage("player_landscape") private var playerLandscape = false

    @AppStorage("alternate_icon") private var iconName = ""
    private let icons = ["", "AppIconClassic", "AppIconDream", "AppIconRime"]
    private let iconTitles = ["Основная", "Классика", "Мечта", "Иней"]
    @State private var cacheText = ""
    @State private var externalURL: URLBox?
    @State private var showLogoutConfirm = false

    struct URLBox: Identifiable {
        let url: URL
        var id: String { url.absoluteString }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                appearanceSection
                contentSection
                playbackSection
                if session.isAuthorized { accountSection }
                dataSection
                aboutSection
            }
            .padding(16)
            .padding(.bottom, 20)
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Настройки")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { refreshCacheInfo(); iconName = UIApplication.shared.alternateIconName ?? "" }
        .sheet(item: $externalURL) { box in WebSheet(url: box.url) }
        .confirmationDialog("Выйти из аккаунта?", isPresented: $showLogoutConfirm, titleVisibility: .visible) {
            Button("Выйти", role: .destructive) { session.signOut() }
            Button("Отмена", role: .cancel) {}
        }
    }

    // MARK: sections

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Внешний вид")
            card {
                menuRow("Тёмная тема", themeTitle, icon: "moon.fill") {
                    Button("Выключена") { themeMode = 0 }
                    Button("Включена") { themeMode = 1 }
                    Button("По умолчанию") { themeMode = 2 }
                }
                if UIApplication.shared.supportsAlternateIcons {
                    divider
                    menuRow("Иконка приложения", iconTitles[icons.firstIndex(of: iconName) ?? 0], icon: "app.fill") {
                        ForEach(icons.indices, id: \.self) { i in
                            Button {
                                let key = icons[i]
                                UIApplication.shared.setAlternateIconName(key.isEmpty ? nil : key) { error in
                                    DispatchQueue.main.async {
                                        if error == nil { iconName = key }
                                        else { session.showToast("Не получилось сменить иконку") }
                                    }
                                }
                            } label: {
                                if iconName == icons[i] { Label(iconTitles[i], systemImage: "checkmark") }
                                else { Text(iconTitles[i]) }
                            }
                        }
                    }
                }
                if isDarkActive {
                    divider
                    HStack(spacing: 10) {
                        iconBox("circle.lefthalf.filled")
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Глубокий чёрный").font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                            Text("Чёрный фон вместо тёмно-серого").font(.system(size: 11)).foregroundColor(p.textTertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $deepBlack).labelsHidden().tint(p.accent)
                    }
                    .padding(.horizontal, 12).frame(minHeight: 52)
                }
                divider
                menuRow("Вид отображения релизов", viewType == 0 ? "Список" : "Карточки", icon: "square.grid.2x2.fill") {
                    Button("Список") { viewType = 0 }
                    Button("Карточки") { viewType = 1 }
                }
                divider
                menuRow("Вкладка на главной по умолчанию", HomeTab(rawValue: homeDefaultTab)?.title ?? "Аниме", icon: "house.fill") {
                    ForEach(HomeTab.allCases) { t in
                        Button(t.title) { homeDefaultTab = t.rawValue }
                    }
                }
                divider
                menuRow("Вкладка закладок по умолчанию", BookmarkTab(rawValue: bookmarksDefault)?.title ?? "Избранное", icon: "bookmark.fill") {
                    ForEach(BookmarkTab.allCases) { t in
                        Button(t.title) { bookmarksDefault = t.rawValue }
                    }
                }
                divider
                toggleRow("Продолжить просмотр", "Показывать блок продолжения в шапке", icon: "play.circle.fill", isOn: $continueWatching)
                divider
                toggleRow("Компактный вид меню", "Уменьшить размер нижнего меню", icon: "rectangle.bottomthird.inset.filled", isOn: $compactNav)
            }
        }
    }

    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Уведомления")
            card {
                NavigationLink(value: Route.notificationPrefs) {
                    linkRow("Настройки уведомлений", "Новые серии, записи, комментарии", icon: "bell.fill")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var playbackSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Воспроизведение")
            card {
                toggleRow("Автовоспроизведение", "Запускать следующую серию автоматически", icon: "play.fill", isOn: $playerAutoplay)
                divider
                toggleRow("Продолжать с прошлого просмотра", "Запоминать позицию в серии", icon: "clock.arrow.circlepath", isOn: $playerResume)
                divider
                toggleRow("Горизонтальное положение", "Ориентация плеера", icon: "rectangle.landscape.rotate", isOn: $playerLandscape)
            }
            Text("Прямые ссылки HLS и MP4 можно открыть в VLC. Загрузка доступна, когда её разрешает источник. Остальные серии открываются в плеере сайта.")
                .font(.system(size: 11)).foregroundColor(p.textTertiary)
                .padding(.horizontal, 4)
        }
    }

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Аккаунт")
            card {
                NavigationLink(value: Route.profile(session.profileId)) {
                    linkRow("Мой профиль", session.me?.login ?? "", icon: "person.fill")
                }
                .buttonStyle(.plain)
                divider
                NavigationLink(value: Route.profileEdit) {
                    linkRow("Редактировать профиль", "Статус, аватар, соцсети, пароль", icon: "pencil")
                }
                .buttonStyle(.plain)
                divider
                NavigationLink(value: Route.qrLogin(nil)) {
                    linkRow("Сканировать QR-код", "Войти на другом устройстве", icon: "qrcode.viewfinder")
                }.buttonStyle(.plain)
                divider
                NavigationLink(value: Route.accountOptions) {
                    linkRow("Приватность и аккаунт", "Видимость, почта, оформление и ограничения", icon: "lock.shield")
                }.buttonStyle(.plain)
                divider
                NavigationLink(value: Route.blockList) {
                    linkRow("Блоклист", "Заблокированные пользователи", icon: "hand.raised.fill")
                }
                .buttonStyle(.plain)
                divider
                Button {
                    showLogoutConfirm = true
                } label: {
                    HStack(spacing: 10) {
                        iconBox("rectangle.portrait.and.arrow.right")
                        Text("Выйти из аккаунта").font(.system(size: 15, weight: .medium)).foregroundColor(p.danger)
                        Spacer()
                    }
                    .padding(.horizontal, 12).frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Данные и память")
            card {
                NavigationLink(value: Route.downloads) {
                    linkRow("Загрузки", "Очередь и серии без интернета", icon: "arrow.down.circle.fill")
                }.buttonStyle(.plain)
                divider
                if session.isAuthorized {
                    NavigationLink(value: Route.bookmarkFiles) {
                        linkRow("Импорт и экспорт закладок", "Импорт Shikimori и сохранение списков", icon: "doc.badge.arrow.up")
                    }.buttonStyle(.plain)
                    divider
                }
                HStack(spacing: 10) {
                    iconBox("photo.on.rectangle")
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Кэш изображений").font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                        Text(cacheText).font(.system(size: 11)).foregroundColor(p.textTertiary)
                    }
                    Spacer()
                    Button("Очистить") {
                        Prefs.clearCache()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            refreshCacheInfo()
                            session.showToast("Кэш очищен")
                        }
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(p.accent)
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12).frame(minHeight: 52)
                divider
                Button {
                    Prefs.searchHistory = []
                    session.showToast("История поиска очищена")
                } label: {
                    HStack(spacing: 10) {
                        iconBox("clock.arrow.circlepath")
                        Text("Очистить историю поиска").font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                        Spacer()
                    }
                    .padding(.horizontal, 12).frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("О приложении")
            card {
                linkRow("ВКонтакте", "vk.com/anixart", icon: "person.2.fill", url: "https://vk.com/anixart", externalURL: $externalURL)
                divider
                linkRow("Telegram", "t.me/anixart", icon: "paperplane.fill", url: "https://t.me/anixart", externalURL: $externalURL)
                divider
                linkRow("Условия использования", "anixart-app.com/terms", icon: "doc.text", url: "https://anixart-app.com/terms/", externalURL: $externalURL)
                divider
                linkRow("Правила сообщества", "anixart-app.com/rules", icon: "list.bullet.rectangle", url: "https://anixart-app.com/rules/", externalURL: $externalURL)
            }
            Text("Anixart для iOS · версия 11.2 (сборка 26122510)")
                .font(.system(size: 12)).foregroundColor(p.textTertiary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 6)
            Text("Портировано с Android-версии com.swiftsoft.anixartd")
                .font(.system(size: 11)).foregroundColor(p.textQuaternary)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    // MARK: building blocks

    private var isDarkActive: Bool {
        themeMode == 1 || (themeMode == 2 && p.isDark)
    }

    private var themeTitle: String {
        if themeMode == 0 { return "Выключена" }
        if themeMode == 1 { return "Включена" }
        return "По умолчанию"
    }

    private func sectionTitle(_ s: String) -> some View {
        Text(s).font(.system(size: 13, weight: .bold)).foregroundColor(p.textSecondary).padding(.leading, 4)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var divider: some View {
        Divider().background(p.separator).padding(.leading, 54)
    }

    private func iconBox(_ icon: String) -> some View {
        Image(systemName: icon)
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(p.accent)
            .frame(width: 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(p.accentSoft))
    }

    private func menuRow<Content: View>(_ title: String, _ value: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        Menu {
            content()
        } label: {
            HStack(spacing: 10) {
                iconBox(icon)
                Text(title).font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                Spacer()
                Text(value).font(.system(size: 13)).foregroundColor(p.textSecondary).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold)).foregroundColor(p.textTertiary)
            }
            .padding(.horizontal, 12).frame(minHeight: 52)
            .contentShape(Rectangle())
        }
    }

    private func toggleRow(_ title: String, _ subtitle: String, icon: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            iconBox(icon)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                Text(subtitle).font(.system(size: 11)).foregroundColor(p.textTertiary)
            }
            Spacer()
            Toggle("", isOn: isOn).labelsHidden().tint(p.accent)
        }
        .padding(.horizontal, 12).frame(minHeight: 52)
    }

    private func linkRow(_ title: String, _ subtitle: String, icon: String) -> some View {
        HStack(spacing: 10) {
            iconBox(icon)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.system(size: 11)).foregroundColor(p.textTertiary).lineLimit(1)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.textTertiary)
        }
        .padding(.horizontal, 12).frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    private func linkRow(_ title: String, _ subtitle: String, icon: String, url: String, externalURL: Binding<URLBox?>) -> some View {
        Button {
            if let u = URL(string: url) { externalURL.wrappedValue = URLBox(url: u) }
        } label: {
            HStack(spacing: 10) {
                iconBox(icon)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                    Text(subtitle).font(.system(size: 11)).foregroundColor(p.textTertiary)
                }
                Spacer()
                Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.textTertiary)
            }
            .padding(.horizontal, 12).frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func refreshCacheInfo() {
        let bytes = ImageCache.shared.bytes
        let mb = Double(bytes) / (1024 * 1024)
        cacheText = mb < 0.1 ? "Кэш пуст" : String(format: "Занято %.1f МБ", mb)
    }
}
