// language: Swift 5.9, file: AccountOptionsView.swift, target: iOS 16+
import SwiftUI

struct AccountOptionsView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    @State private var pref: JSON?
    @State private var loading = true
    @State private var loadError: String?
    @State private var busyKey: String?
    @State private var showDeletion = false
    @State private var showEmail = false

    private let privacyValues = ["Все пользователи", "Только друзья", "Только я"]
    private let requestValues = ["Все пользователи", "Никто"]
    private let pinnedTitles = ["Статистика", "Оценки релизов", "Коллекции", "Комментарии", "Видео", "Значки"]

    var body: some View {
        Group {
            if loading && pref == nil {
                LoadingView(text: "Загружаем настройки...")
            } else if let loadError, pref == nil {
                ErrorRetryView(message: loadError) { Task { await load() } }
            } else {
                form
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Приватность и аккаунт")
        .navigationBarTitleDisplayMode(.inline)
        .task { if pref == nil { await load() } }
        .sheet(isPresented: $showDeletion) {
            AccountDeletionSheet()
        }
        .sheet(isPresented: $showEmail) {
            EmailChangeSheet(emailHint: pref?.str("email_hint") ?? "") {
                Task { await load() }
            }
        }
    }

    private var form: some View {
        List {
            Section {
                privacyMenu("Счётчики", prefKey: "privacy_counts", kind: "counts", options: privacyValues)
                privacyMenu("Соцсети", prefKey: "privacy_social", kind: "social", options: privacyValues)
                privacyMenu("Статистика", prefKey: "privacy_stats", kind: "stats", options: privacyValues)
                privacyMenu("Заявки в друзья", prefKey: "privacy_friend_requests", kind: "friendRequests", options: requestValues)
                Toggle("Режим инкогнито", isOn: Binding(
                    get: { pref?.bool("is_incognito") ?? false },
                    set: { _ in Task { await toggleIncognito() } }
                ))
                .disabled(busyKey != nil)
            } header: {
                Text("Приватность")
            } footer: {
                Text("Настройки определяют, кто видит счётчики, соцсети и статистику вашего профиля. Инкогнито скрывает ваш визит.")
            }
            .listRowBackground(p.secondaryBg)

            Section {
                Menu {
                    ForEach(Array(pinnedTitles.enumerated()), id: \.offset) { idx, title in
                        Button(title) { Task { await setPinned(idx) } }
                    }
                } label: {
                    menuLabel("Закреплённая секция", value: pinnedTitle)
                }
                Menu {
                    Button("Авто (по вкусу)") { Task { await setTheme(1) } }
                    Button("Без темы") { Task { await setTheme(2) } }
                    ForEach(themes, id: \.id) { theme in
                        Button(theme.name) { Task { await setTheme(theme.id) } }
                    }
                } label: {
                    menuLabel("Тема профиля", value: themeTitle)
                }
            } header: {
                Text("Оформление профиля")
            } footer: {
                Text("Закреплённая секция открывается первой при входе в профиль. Тема профиля зависит от вкусовых предпочтений.")
            }
            .listRowBackground(p.secondaryBg)

            Section {
                HStack {
                    Text("Почта").foregroundColor(p.textPrimary)
                    Spacer()
                    Text(pref?.optStr("email_hint") ?? "не указана").foregroundColor(p.textSecondary)
                }
                Button("Изменить email") { showEmail = true }
            } header: {
                Text("Почта")
            }
            .listRowBackground(p.secondaryBg)

            Section {
                NavigationLink(value: Route.accountActivity("login", session.profileId)) {
                    Label("История никнейма", systemImage: "clock.arrow.circlepath")
                }
                NavigationLink(value: Route.accountActivity("health", session.profileId)) {
                    Label("Здоровье аккаунта", systemImage: "heart.text.square")
                }
                Button(role: .destructive) { showDeletion = true } label: {
                    Label("Удаление аккаунта", systemImage: "trash")
                }
            } header: {
                Text("Активность")
            }
            .listRowBackground(p.secondaryBg)

            Section {
                serviceRow("ВКонтакте", bound: pref?.bool("is_vk_bound") ?? false)
                serviceRow("Google", bound: pref?.bool("is_google_bound") ?? false)
                serviceRow("Telegram", bound: pref?.bool("is_telegram_bound") ?? false)
                serviceRow("Яндекс", bound: pref?.bool("is_yandex_bound") ?? false)
            } header: {
                Text("Привязанные сервисы")
            } footer: {
                Text("Привязка выполняется при входе через сервис. Отвязать сервис можно сменой пароля или в поддержке.")
            }
            .listRowBackground(p.secondaryBg)
        }
        .scrollContentBackground(.hidden)
        .background(p.bg)
    }

    private var pinnedTitle: String {
        guard let id = pref?.optInt("pinned_section_id"), pinnedTitles.indices.contains(id) else { return "Статистика" }
        return pinnedTitles[id]
    }

    private var themes: [(id: Int, name: String)] {
        (pref?.arr("available_themes") ?? []).compactMap { item in
            let id = item.int("id")
            let name = item.str("name")
            return id != 0 && !name.isEmpty ? (id, name) : nil
        }
    }

    private var themeTitle: String {
        let id = pref?.int("selected_theme_id") ?? 2
        if id == 1 { return "Авто (по вкусу)" }
        if id == 2 || id == 0 { return "Без темы" }
        return themes.first { $0.id == id }?.name ?? "Тема №\(id)"
    }

    private func menuLabel(_ title: String, value: String) -> some View {
        HStack {
            Text(title).foregroundColor(p.textPrimary)
            Spacer()
            Text(value).foregroundColor(p.textSecondary).lineLimit(1)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold)).foregroundColor(p.textTertiary)
        }
        .contentShape(Rectangle())
    }

    private func privacyMenu(_ title: String, prefKey: String, kind: String, options: [String]) -> some View {
        let cur = pref?.int(prefKey) ?? 0
        let value = options[min(max(cur, 0), options.count - 1)]
        return Menu {
            ForEach(Array(options.enumerated()), id: \.offset) { idx, option in
                Button(option) { Task { await setPrivacy(kind: kind, value: idx) } }
            }
        } label: {
            menuLabel(title, value: value)
        }
        .disabled(busyKey != nil)
    }

    private func serviceRow(_ title: String, bound: Bool) -> some View {
        HStack {
            Text(title).foregroundColor(p.textPrimary)
            Spacer()
            Text(bound ? "Привязан" : "Не привязан")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(bound ? p.accent : p.textTertiary)
        }
    }

    // MARK: actions

    private func load() async {
        loading = true
        loadError = nil
        do {
            let j = try await APIClient.shared.profilePreferenceMy()
            await MainActor.run {
                pref = j
                loading = false
            }
        } catch {
            await MainActor.run {
                loading = false
                loadError = errorMessage(error)
            }
        }
    }

    private func run(_ key: String, _ action: @escaping () async throws -> Void) async {
        guard busyKey == nil else { return }
        busyKey = key
        do {
            try await action()
            await load()
            session.showToast("Сохранено")
        } catch {
            session.handleError(error)
            await load()
        }
        busyKey = nil
    }

    private func setPrivacy(kind: String, value: Int) async {
        await run("privacy-\(kind)") {
            _ = try await APIClient.shared.privacyEdit(kind: kind, permission: value)
        }
    }

    private func toggleIncognito() async {
        await run("incognito") {
            _ = try await APIClient.shared.incognitoToggle()
        }
    }

    private func setPinned(_ index: Int) async {
        await run("pinned") {
            _ = try await APIClient.shared.editPinnedSection(index)
        }
    }

    private func setTheme(_ id: Int) async {
        await run("theme") {
            _ = try await APIClient.shared.selectProfileTheme(id: id)
        }
    }
}

// MARK: - Email change

struct EmailChangeSheet: View {
    let emailHint: String
    let onDone: () -> Void

    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    @State private var step = 1
    @State private var currentEmail = ""
    @State private var currentPassword = ""
    @State private var newEmail = ""
    @State private var code = ""
    @State private var hash = ""
    @State private var busy = false
    @State private var errorText: String?
    @State private var infoText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if step == 1 {
                        if !emailHint.isEmpty {
                            Text("Текущая почта: \(emailHint)")
                                .font(.system(size: 13)).foregroundColor(p.textSecondary)
                        }
                        TextField("Текущий email", text: $currentEmail)
                            .textInputAutocapitalization(.never).keyboardType(.emailAddress).autocorrectionDisabled()
                            .textFieldStyle(AnixTextFieldStyle())
                        SecureField("Пароль от аккаунта", text: $currentPassword)
                            .textFieldStyle(AnixTextFieldStyle())
                        TextField("Новый email", text: $newEmail)
                            .textInputAutocapitalization(.never).keyboardType(.emailAddress).autocorrectionDisabled()
                            .textFieldStyle(AnixTextFieldStyle())
                        if let errorText { ErrorBanner(message: errorText) }
                        Button {
                            Task { await requestCode() }
                        } label: {
                            if busy { ProgressView().tint(p.onAccent) } else { Text("Получить код") }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(busy || currentEmail.isEmpty || currentPassword.isEmpty || newEmail.isEmpty)
                        .opacity((busy || currentEmail.isEmpty || currentPassword.isEmpty || newEmail.isEmpty) ? 0.55 : 1)
                        .frame(maxWidth: .infinity)
                    } else {
                        if let infoText {
                            Text(infoText).font(.system(size: 13)).foregroundColor(p.textSecondary)
                        }
                        TextField("Код из письма", text: $code)
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                            .textFieldStyle(AnixTextFieldStyle())
                            .multilineTextAlignment(.center)
                            .font(.system(size: 20, weight: .semibold))
                        if let errorText { ErrorBanner(message: errorText) }
                        Button {
                            Task { await verify() }
                        } label: {
                            if busy { ProgressView().tint(p.onAccent) } else { Text("Подтвердить почту") }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(busy || Int(code.trimmingCharacters(in: .whitespaces)) == nil)
                        .frame(maxWidth: .infinity)
                        Button("Изменить данные") {
                            step = 1
                            errorText = nil
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(p.textSecondary)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(16)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Изменение email")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Закрыть") { dismiss() }.foregroundColor(p.textSecondary)
                }
            }
        }
    }

    private func requestCode() async {
        guard !busy else { return }
        busy = true
        errorText = nil
        do {
            let j = try await APIClient.shared.changeEmailStart(
                currentEmail: currentEmail.trimmingCharacters(in: .whitespaces),
                currentPassword: currentPassword,
                newEmail: newEmail.trimmingCharacters(in: .whitespaces)
            )
            await MainActor.run {
                hash = j.str("hash")
                infoText = "Мы отправили код подтверждения на \(newEmail.trimmingCharacters(in: .whitespaces)). Введите его ниже."
                step = 2
                busy = false
            }
        } catch {
            await MainActor.run {
                busy = false
                if let api = error as? APIError, case .server(let code, _) = api {
                    switch code {
                    case 2: errorText = "Неверный пароль"
                    case 3: errorText = "Текущий email указан неверно"
                    case 4: errorText = "Некорректный новый email"
                    case 5: errorText = "Этот email уже занят"
                    case 7: errorText = "Не удалось отправить код. Попробуйте позже"
                    default: errorText = errorMessage(error)
                    }
                } else { errorText = errorMessage(error) }
            }
        }
    }

    private func verify() async {
        guard !busy, let codeInt = Int(code.trimmingCharacters(in: .whitespaces)) else { return }
        busy = true
        errorText = nil
        do {
            _ = try await APIClient.shared.changeEmailVerify(newEmail: newEmail.trimmingCharacters(in: .whitespaces), code: codeInt, hash: hash)
            await MainActor.run {
                busy = false
                session.showToast("Почта изменена")
                onDone()
                dismiss()
            }
        } catch {
            await MainActor.run {
                busy = false
                if let api = error as? APIError, case .server(let code, _) = api {
                    switch code {
                    case 2: errorText = "Некорректный email"
                    case 3: errorText = "Неверный код"
                    case 4: errorText = "Срок действия кода истёк"
                    case 5: errorText = "Ошибка проверки — запросите код заново"
                    case 6: errorText = "Этот email уже занят"
                    default: errorText = errorMessage(error)
                    }
                } else { errorText = errorMessage(error) }
            }
        }
    }
}
