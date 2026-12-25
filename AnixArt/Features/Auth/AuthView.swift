// language: Swift 5.9, file: AuthView.swift, target: iOS 16+
import SwiftUI

struct AuthView: View {
    enum Mode: String, CaseIterable { case signIn = "Вход", signUp = "Регистрация", restore = "Восстановление" }

    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: Session
    @State private var mode: Mode = .signIn

    // sign in
    @State private var login = ""
    @State private var password = ""
    // sign up
    @State private var regLogin = ""
    @State private var regEmail = ""
    @State private var regPassword = ""
    @State private var consent = false
    @State private var verifyStep = false
    @State private var verifyCode = ""
    @State private var regHash = ""
    @State private var suggestedLogins: [String] = []
    @State private var codeTimeLeft: Int = 0
    // restore
    @State private var restoreData = ""
    @State private var restoreStep = false
    @State private var restoreCode = ""
    @State private var restoreNewPassword = ""
    @State private var restoreHash = ""

    @State private var busy = false
    @State private var errorText: String?
    @State private var infoText: String?
    @State private var legalSheet: LegalLink?

    struct LegalLink: Identifiable { let id: String }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header
                    if let reason = session.authReason, !reason.isEmpty {
                        ErrorBanner(message: reason)
                    }
                    Picker("", selection: $mode) {
                        ForEach(Mode.allCases, id: \.self) { m in Text(m.rawValue).tag(m) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: mode) { _ in resetErrors() }

                    if let errorText { ErrorBanner(message: errorText) }
                    if let infoText {
                        Text(infoText)
                            .font(.system(size: 13))
                            .foregroundColor(p.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 12))
                    }

                    switch mode {
                    case .signIn:
                        signInForm
                    case .signUp:
                        if verifyStep { verifyForm } else { signUpForm }
                    case .restore:
                        if restoreStep { restoreVerifyForm } else { restoreForm }
                    }
                }
                .padding(20)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть") { dismiss() }
                        .foregroundColor(p.textSecondary)
                }
            }
            .sheet(item: $legalSheet) { key in
                WebSheet(url: URL(string: "https://anixart-app.com/\(key.id)/")!)
            }
        }
        .preferredColorScheme(nil)
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "cat.fill")
                .font(.system(size: 44))
                .foregroundColor(p.brandPink)
            Text("Anixart")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundColor(p.textPrimary)
            Text("Войдите, чтобы списки, коллекции и история были с вами")
                .font(.system(size: 13))
                .foregroundColor(p.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    // MARK: Sign in

    private var signInForm: some View {
        VStack(spacing: 12) {
            TextField("Логин или email", text: $login)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.username)
                .textFieldStyle(AnixTextFieldStyle())
            SecureField("Пароль", text: $password)
                .textContentType(.password)
                .textFieldStyle(AnixTextFieldStyle())
                .onSubmit { submitSignIn() }
            Button(action: submitSignIn) {
                if busy { ProgressView().tint(p.onAccent) } else { Text("Войти") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy || login.isEmpty || password.isEmpty)
            .opacity((busy || login.isEmpty || password.isEmpty) ? 0.6 : 1)
            .padding(.top, 4)

            Button("Забыли пароль?") {
                restoreData = login
                mode = .restore
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(p.accent)
        }
    }

    private func submitSignIn() {
        guard !busy else { return }
        resetErrors()
        busy = true
        Task {
            do {
                try await session.signIn(login: login.trimmingCharacters(in: .whitespaces), password: password)
                await MainActor.run {
                    busy = false
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    busy = false
                    errorText = signInErrorText(error)
                }
            }
        }
    }

    private func signInErrorText(_ error: Error) -> String {
        if let api = error as? APIError {
            switch api {
            case .network: return "Нет соединения с сервером. Проверьте интернет и попробуйте снова."
            case .banned(true): return "Аккаунт заблокирован навсегда."
            case .banned(false): return "Аккаунт заблокирован."
            case .server(let code, let message):
                if let message, !message.isEmpty { return message }
                switch code {
                case 2: return "Неверный логин."
                case 3: return "Неверный пароль."
                case 402: return "Аккаунт заблокирован."
                case 403: return "Аккаунт заблокирован навсегда."
                default: return "Не удалось войти (код \(code)). Попробуйте ещё раз."
                }
            default: return api.errorDescription ?? "Ошибка"
            }
        }
        return "Не удалось войти. Попробуйте ещё раз."
    }

    // MARK: Sign up

    private var signUpForm: some View {
        VStack(spacing: 12) {
            TextField("Логин (от 3 до 20 символов)", text: $regLogin)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(AnixTextFieldStyle())
            TextField("Email", text: $regEmail)
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
                .autocorrectionDisabled()
                .textFieldStyle(AnixTextFieldStyle())
            SecureField("Пароль (от 6 символов)", text: $regPassword)
                .textFieldStyle(AnixTextFieldStyle())

            if !suggestedLogins.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Логин занят. Свободные варианты:")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(p.textSecondary)
                    FlowLayout(spacing: 6) {
                        ForEach(suggestedLogins, id: \.self) { s in
                            Button(s) { regLogin = s }
                                .buttonStyle(.plain)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(p.accent)
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(Capsule().fill(p.accentSoft))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                consent.toggle()
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: consent ? "checkmark.square.fill" : "square")
                        .foregroundColor(consent ? p.accent : p.textSecondary)
                    Text("Я принимаю условия использования и правила сообщества Anixart")
                        .font(.system(size: 13))
                        .foregroundColor(p.textSecondary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 14) {
                Button("Условия") { legalSheet = LegalLink(id: "terms") }
                Button("Правила") { legalSheet = LegalLink(id: "rules") }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(p.accent)

            Button(action: submitSignUp) {
                if busy { ProgressView().tint(p.onAccent) } else { Text("Создать аккаунт") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy || regLogin.count < 3 || regEmail.isEmpty || regPassword.isEmpty || !consent)
            .opacity((busy || regLogin.count < 3 || regEmail.isEmpty || regPassword.isEmpty || !consent) ? 0.6 : 1)
            .padding(.top, 4)
        }
    }

    private var verifyForm: some View {
        VStack(spacing: 12) {
            Text("Код подтверждения отправлен на \(regEmail)")
                .font(.system(size: 14))
                .foregroundColor(p.textSecondary)
                .multilineTextAlignment(.center)
            TextField("Код из письма", text: $verifyCode)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .textFieldStyle(AnixTextFieldStyle())
                .multilineTextAlignment(.center)
                .font(.system(size: 22, weight: .semibold))
            Button(action: submitVerify) {
                if busy { ProgressView().tint(p.onAccent) } else { Text("Подтвердить") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy || verifyCode.count < 4)
            .opacity((busy || verifyCode.count < 4) ? 0.6 : 1)

            HStack(spacing: 16) {
                Button("Отправить код ещё раз") { resendCode() }
                    .foregroundColor(p.accent)
                Button("Изменить данные") {
                    verifyStep = false
                    resetErrors()
                }
                .foregroundColor(p.textSecondary)
            }
            .font(.system(size: 13, weight: .medium))
        }
    }

    private func submitSignUp() {
        guard !busy else { return }
        resetErrors()
        busy = true
        let login = regLogin.trimmingCharacters(in: .whitespaces)
        let email = regEmail.trimmingCharacters(in: .whitespaces)
        Task {
            do {
                let j = try await APIClient.shared.signUp(login: login, email: email, password: regPassword)
                await MainActor.run {
                    busy = false
                    suggestedLogins = []
                    verifyStep = true
                    regHash = j.str("hash")
                    if let s = j["suggested_logins"].arrayValue?.compactMap({ $0.stringValue }) { suggestedLogins = s }
                    infoText = "Мы отправили код на \(email). Введите его, чтобы завершить регистрацию."
                }
            } catch {
                await MainActor.run {
                    busy = false
                    if let api = error as? APIError, case .server(_, let msg) = api, let msg, !msg.isEmpty {
                        errorText = msg
                    } else {
                        errorText = "Не удалось создать аккаунт. Проверьте данные и попробуйте снова."
                    }
                }
            }
        }
    }

    private func submitVerify() {
        guard !busy else { return }
        resetErrors()
        busy = true
        let login = regLogin.trimmingCharacters(in: .whitespaces)
        let email = regEmail.trimmingCharacters(in: .whitespaces)
        Task {
            do {
                try await session.verifyRegistration(login: login, email: email, password: regPassword, code: verifyCode.trimmingCharacters(in: .whitespaces), hash: regHash)
                await MainActor.run {
                    busy = false
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    busy = false
                    if let api = error as? APIError, case .server(let code, let msg) = api {
                        if let msg, !msg.isEmpty { errorText = msg }
                        else {
                            switch code {
                            case 7: errorText = "Неверный код подтверждения."
                            case 8: errorText = "Срок действия кода истёк. Запросите новый."
                            case 9: errorText = "Ошибка проверки. Начните регистрацию заново."
                            case 10: errorText = "Почтовый сервис временно недоступен."
                            case 11: errorText = "Слишком много попыток регистрации. Попробуйте позже."
                            default: errorText = "Неверный код или срок его действия истёк."
                            }
                        }
                    } else {
                        errorText = "Неверный код или срок его действия истёк."
                    }
                }
            }
        }
    }

    private func resendCode() {
        guard !busy else { return }
        resetErrors()
        busy = true
        let login = regLogin.trimmingCharacters(in: .whitespaces)
        Task {
            do {
                _ = try await APIClient.shared.resendCode(login: login, email: regEmail.trimmingCharacters(in: .whitespaces), password: regPassword, hash: regHash)
                await MainActor.run {
                    busy = false
                    infoText = "Код отправлен повторно."
                }
            } catch {
                await MainActor.run {
                    busy = false
                    errorText = "Не удалось отправить код. Попробуйте позже."
                }
            }
        }
    }

    // MARK: Restore

    private var restoreForm: some View {
        VStack(spacing: 12) {
            Text("Укажите email или логин, привязанный к аккаунту — мы отправим код для смены пароля.")
                .font(.system(size: 13))
                .foregroundColor(p.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            TextField("Email или логин", text: $restoreData)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(AnixTextFieldStyle())
            Button(action: submitRestore) {
                if busy { ProgressView().tint(p.onAccent) } else { Text("Получить код") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy || restoreData.isEmpty)
            .opacity((busy || restoreData.isEmpty) ? 0.6 : 1)
        }
    }

    private var restoreVerifyForm: some View {
        VStack(spacing: 12) {
            TextField("Код из письма", text: $restoreCode)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .textFieldStyle(AnixTextFieldStyle())
            SecureField("Новый пароль", text: $restoreNewPassword)
                .textFieldStyle(AnixTextFieldStyle())
            Button(action: submitRestoreVerify) {
                if busy { ProgressView().tint(p.onAccent) } else { Text("Сменить пароль и войти") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy || restoreCode.isEmpty || restoreNewPassword.count < 6)
            .opacity((busy || restoreCode.isEmpty || restoreNewPassword.count < 6) ? 0.6 : 1)
        }
    }

    private func submitRestore() {
        guard !busy else { return }
        resetErrors()
        busy = true
        let data = restoreData.trimmingCharacters(in: .whitespaces)
        Task {
            do {
                let j = try await APIClient.shared.restore(data: data)
                await MainActor.run {
                    busy = false
                    restoreHash = j.str("hash")
                    restoreStep = true
                    infoText = "Код отправлен на привязанную почту."
                }
            } catch {
                await MainActor.run {
                    busy = false
                    errorText = "Не удалось найти аккаунт или отправить код."
                }
            }
        }
    }

    private func submitRestoreVerify() {
        guard !busy else { return }
        resetErrors()
        busy = true
        let data = restoreData.trimmingCharacters(in: .whitespaces)
        Task {
            do {
                try await session.restoreVerify(data: data, password: restoreNewPassword, hash: restoreHash, code: restoreCode.trimmingCharacters(in: .whitespaces))
                await MainActor.run {
                    busy = false
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    busy = false
                    if let api = error as? APIError, case .server(let code, let msg) = api {
                        if let msg, !msg.isEmpty { errorText = msg }
                        else if code == 4 { errorText = "Неверный код." }
                        else if code == 5 { errorText = "Срок действия кода истёк." }
                        else if code == 6 { errorText = "Ошибка проверки. Запросите код заново." }
                        else { errorText = "Неверный код или пароль слишком простой." }
                    } else { errorText = "Неверный код или пароль слишком простой." }
                }
            }
        }
    }

    private func resetErrors() {
        errorText = nil
        infoText = nil
    }
}


