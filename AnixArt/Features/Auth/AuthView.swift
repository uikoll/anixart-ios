// language: Swift 5.9, file: AuthView.swift, target: iOS 16+
import SwiftUI

@MainActor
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
    @State private var loginTaken = false
    @State private var registrationLength = 4
    @State private var registrationExpiry = Date.distantPast
    @State private var restoreLength = 4
    @State private var restoreExpiry = Date.distantPast
    @State private var regRepeat = ""
    @State private var restoreRepeat = ""
    @State private var credential: SocialCredential?
    @State private var providers: [SocialProvider] = []
    @StateObject private var oauth = SocialAuthSession()
    @State private var action: Task<Void, Never>?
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
                    .onChange(of: mode) { next in
                        resetErrors()
                        if next != .signUp && credential != nil {
                            credential = nil
                            verifyStep = false
                            resetRegistration()
                        }
                        if next != .restore { resetRestore() }
                    }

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
                .disabled(busy)
                .padding(20)
            }
            .background(p.bg.ignoresSafeArea())
            .task { providers = await SocialProvider.available() }
            .onDisappear {
                action?.cancel()
                oauth.cancel()
                busy = false
            }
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
            .disabled(busy || login.isEmpty || password.isEmpty || password.count > 32)
            .opacity((busy || login.isEmpty || password.isEmpty || password.count > 32) ? 0.6 : 1)
            .padding(.top, 4)

            NavigationLink {
                QRSignInView()
            } label: {
                Label("Войти по QR-коду", systemImage: "qrcode")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SoftButtonStyle())

            ForEach(providers) { provider in
                Button { startOAuth(provider) } label: {
                    Text("Войти через \(provider.title)").frame(maxWidth: .infinity)
                }
                .buttonStyle(SoftButtonStyle())
            }

            Button("Забыли пароль?") {
                resetRestore()
                restoreData = login
                mode = .restore
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(p.accent)
        }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        resetErrors()
        action = Task { @MainActor in
            defer { if !Task.isCancelled { busy = false } }
            do { try await work() }
            catch {
                guard !Task.isCancelled else { return }
                if case APIError.server(_, let message) = error {
                    errorText = message ?? "Не удалось выполнить запрос. Проверьте данные и повторите попытку."
                } else { errorText = errorMessage(error) }
            }
        }
    }

    private func submitSignIn() {
        let name = login.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, (1...32).contains(password.count) else { return }
        run {
            do {
                let j = try await APIClient.shared.signIn(login: name, password: password)
                try session.completeLogin(j)
            } catch {
                if !Task.isCancelled { errorText = signInErrorText(error) }
            }
        }
    }

    private func startOAuth(_ provider: SocialProvider) {
        guard !busy else { return }
        resetErrors()
        busy = true
        oauth.begin(provider) { result in
            busy = false
            switch result {
            case .success(let identity):
                run {
                    let j = try await APIClient.shared.postForm("auth/" + provider.id, fields: identity.fields, token: "")
                    try Task.checkCancellation()
                    if j.int("code") == 3 {
                        resetRegistration()
                        credential = identity
                        regEmail = j.str("email")
                        mode = .signUp
                    } else if j.int("code") == 2 {
                        errorText = "Anixart не принял авторизацию через \(provider.title). Войдите по логину."
                    } else {
                        try session.completeLogin(APIClient.shared.check(j))
                    }
                }
            case .failure(let error):
                if !(error is CancellationError) {
                    errorText = "Не удалось войти через \(provider.title). Повторите попытку или введите логин и пароль."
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
            if let credential {
                Text("Аккаунт \(credential.provider.title) ещё не связан с Anixart. Укажите логин и почту для регистрации.")
                    .foregroundColor(p.textSecondary)
                Button("Регистрация с паролем") { self.credential = nil }
                    .foregroundColor(p.accent)
            }
            TextField("Логин (от 3 до 20 символов)", text: $regLogin)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(AnixTextFieldStyle())
                .task(id: regLogin) {
                    let current = regLogin.trimmingCharacters(in: .whitespaces)
                    suggestedLogins = []
                    loginTaken = false
                    guard (3...20).contains(current.count) else { return }
                    do {
                        try await Task.sleep(nanoseconds: 450_000_000)
                        let j = try await APIClient.shared.checkLogin(credential == nil ? current : current.lowercased())
                        try Task.checkCancellation()
                        loginTaken = j["available"].boolValue == false
                        suggestedLogins = loginTaken ? j.strings("suggested_logins") : []
                    } catch { }
                }
            if loginTaken && suggestedLogins.isEmpty {
                Text("Логин занят").font(.footnote).foregroundColor(p.danger)
            }
            TextField("Email", text: $regEmail)
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
                .autocorrectionDisabled()
                .textFieldStyle(AnixTextFieldStyle())
            if credential == nil {
                SecureField("Пароль (6–32 символа)", text: $regPassword)
                    .textContentType(.newPassword)
                    .textFieldStyle(AnixTextFieldStyle())
                SecureField("Повторите пароль", text: $regRepeat)
                    .textContentType(.newPassword)
                    .textFieldStyle(AnixTextFieldStyle())
                if !regRepeat.isEmpty && regRepeat != regPassword {
                    Text("Пароли не совпадают").font(.footnote).foregroundColor(p.danger)
                }
            }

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
            .disabled(busy || !canRegister)
            .opacity((busy || !canRegister) ? 0.6 : 1)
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
                .onChange(of: verifyCode) { value in
                    verifyCode = String(value.filter { $0.isASCII && $0.isNumber }.prefix(registrationLength))
                }
                .multilineTextAlignment(.center)
                .font(.system(size: 22, weight: .semibold))
            Button(action: submitVerify) {
                if busy { ProgressView().tint(p.onAccent) } else { Text("Подтвердить") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy || verifyCode.count != registrationLength)
            .opacity((busy || verifyCode.count != registrationLength) ? 0.6 : 1)

            HStack(spacing: 16) {
                resendButton(until: registrationExpiry, restore: false)
                Button("Изменить данные") {
                    verifyStep = false
                    resetErrors()
                }
                .foregroundColor(p.textSecondary)
            }
            .font(.system(size: 13, weight: .medium))
        }
    }

    private var canRegister: Bool {
        (3...20).contains(regLogin.trimmingCharacters(in: .whitespaces).count) && consent &&
        !regEmail.trimmingCharacters(in: .whitespaces).isEmpty &&
        (credential != nil || ((6...32).contains(regPassword.count) && regPassword == regRepeat))
    }

    private func resetRegistration() {
        regPassword = ""
        regRepeat = ""
        regHash = ""
        verifyStep = false
        verifyCode = ""
        consent = false
        suggestedLogins = []
    }

    private var registrationFields: [String: String] {
        var fields = credential?.fields ?? ["password": regPassword]
        fields["login"] = regLogin
        fields["email"] = regEmail
        return fields
    }

    private func submitSignUp() {
        guard canRegister else { return }
        regLogin = regLogin.trimmingCharacters(in: .whitespaces)
        if credential != nil { regLogin = regLogin.lowercased() }
        regEmail = regEmail.trimmingCharacters(in: .whitespaces)
        let path = "auth/" + (credential?.provider.id ?? "signUp")
        run {
            let j = try await APIClient.shared.postForm(path, fields: registrationFields, token: "", headers: ["X-Long-Code": "1"])
            try Task.checkCancellation()
            let code = j.int("code", -1)
            let alreadySent = code == (credential == nil ? 7 : 8)
            guard code == 0 || alreadySent else {
                suggestedLogins = j.strings("suggested_logins")
                if credential == nil {
                    errorText = [2: "Проверьте логин.", 3: "Проверьте адрес почты.", 4: "Проверьте пароль.",
                                 5: "Логин уже занят.", 6: "Эта почта уже используется.", 8: "Не удалось отправить код.",
                                 9: "Почтовый сервис не поддерживается.", 10: "Слишком много регистраций. Попробуйте позже."][code]
                } else {
                    errorText = [2: "Повторите вход через выбранный сервис.", 4: "Проверьте логин.",
                                 5: "Проверьте адрес почты.", 6: "Логин уже занят.", 7: "Эта почта уже используется.",
                                 9: "Почтовый сервис не поддерживается.", 10: "Слишком много регистраций. Попробуйте позже."][code]
                }
                if errorText == nil { errorText = "Регистрация не удалась. Проверьте данные." }
                return
            }
            if code == 0 && j["profile"].int("id") > 0 {
                try session.completeLogin(j)
                return
            }
            suggestedLogins = []
            verifyStep = true
            verifyCode = ""
            regHash = j.str("hash")
            updateCode(j, restore: false)
            if alreadySent { infoText = "Код уже отправлен. Проверьте почту." }
        }
    }

    private func submitVerify() {
        guard verifyCode.count == registrationLength else { return }
        var fields = registrationFields
        fields["hash"] = regHash
        fields["code"] = verifyCode.trimmingCharacters(in: .whitespaces)
        run {
            let j = try await APIClient.shared.postForm("auth/verify", fields: fields, token: "")
            try Task.checkCancellation()
            switch j.int("code", -1) {
            case 0: try session.completeLogin(j)
            case 5, 6:
                verifyStep = false
                suggestedLogins = j.strings("suggested_logins")
                errorText = j.int("code") == 5 ? "Логин уже занят." : "Эта почта уже используется."
            case 7: errorText = "Неверный код подтверждения."
            case 8: errorText = "Срок действия кода истёк. Запросите новый."
            case 9: errorText = "Ошибка проверки. Начните регистрацию заново."
            case 10: errorText = "Почтовый сервис не поддерживается."
            case 11: errorText = "Слишком много попыток регистрации. Попробуйте позже."
            default: errorText = "Проверьте код и данные регистрации."
            }
        }
    }

    private func updateCode(_ j: JSON, restore: Bool) {
        let length = j.int("code_length", restore ? restoreLength : registrationLength) == 5 ? 5 : 4
        let now = Date()
        let deadline = j.optInt("code_time_left").map { now.addingTimeInterval(Double($0)) }
            ?? Date(timeIntervalSince1970: j.dbl("codeTimestampExpires", j.dbl("timestampExpires")))
        if restore {
            restoreLength = length
            restoreExpiry = deadline
        } else {
            registrationLength = length
            registrationExpiry = deadline
        }
    }

    private func resendButton(until deadline: Date, restore: Bool) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if context.date < deadline {
                Text("Повтор через \(formatDuration(Int(ceil(deadline.timeIntervalSince(context.date)))))")
                    .foregroundColor(p.textSecondary)
            } else {
                Button("Отправить код ещё раз") { resendCode(restore: restore) }
                    .foregroundColor(p.accent)
                    .disabled(restore && !(6...32).contains(restoreNewPassword.count))
            }
        }
    }

    private func resendCode(restore: Bool) {
        guard Date() >= (restore ? restoreExpiry : registrationExpiry) else { return }
        run {
            let j: JSON
            if restore {
                j = try await APIClient.shared.postForm("auth/restore/resend", fields: [
                    "data": restoreData, "password": restoreNewPassword, "hash": restoreHash
                ], headers: ["X-Long-Code": "1"])
                let code = j.int("code", -1)
                if code != 0 {
                    switch code {
                    case 2: errorText = "Аккаунт не найден."
                    case 3:
                        // INVALID_HASH: this verification is stale; return to the data form to start over.
                        resetRestore()
                        errorText = "Проверка устарела. Запросите код заново."
                    case 4: errorText = "Не удалось отправить код. Попробуйте позже."
                    default: errorText = errorMessage(APIError.server(code: code, message: nil))
                    }
                    return
                }
                restoreHash = j.str("hash", restoreHash)
                restoreCode = ""
            } else {
                var fields = registrationFields
                fields["hash"] = regHash
                j = try await APIClient.shared.formOK("auth/resend", fields: fields, token: "", headers: ["X-Long-Code": "1"])
                regHash = j.str("hash", regHash)
                verifyCode = ""
            }
            updateCode(j, restore: restore)
            infoText = "Код отправлен повторно."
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
                .onChange(of: restoreCode) { value in
                    restoreCode = String(value.filter { $0.isASCII && $0.isNumber }.prefix(restoreLength))
                }
            SecureField("Новый пароль (6–32 символа)", text: $restoreNewPassword)
                .textFieldStyle(AnixTextFieldStyle())
            SecureField("Повторите пароль", text: $restoreRepeat)
                .textContentType(.newPassword)
                .textFieldStyle(AnixTextFieldStyle())
            if !restoreRepeat.isEmpty && restoreRepeat != restoreNewPassword {
                Text("Пароли не совпадают").font(.footnote).foregroundColor(p.danger)
            }
            Button(action: submitRestoreVerify) {
                if busy { ProgressView().tint(p.onAccent) } else { Text("Сменить пароль и войти") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy || !canRestore)
            .opacity((busy || !canRestore) ? 0.6 : 1)
            resendButton(until: restoreExpiry, restore: true)
            Button("Изменить данные") { restoreStep = false; resetErrors() }
                .foregroundColor(p.accent)
        }
    }

    private var canRestore: Bool {
        restoreCode.count == restoreLength && (6...32).contains(restoreNewPassword.count)
        && restoreRepeat == restoreNewPassword
    }

    private func submitRestore() {
        restoreData = restoreData.trimmingCharacters(in: .whitespaces)
        guard !restoreData.isEmpty else { return }
        run {
            let j: JSON
            do {
                j = try await APIClient.shared.restore(data: restoreData)
            } catch APIError.server(let code, _) {
                errorText = code == 2 ? "Аккаунт не найден." : "Не удалось отправить код. Попробуйте позже."
                return
            }
            try Task.checkCancellation()
            restoreHash = j.str("hash")
            restoreCode = ""
            restoreNewPassword = ""
            restoreRepeat = ""
            restoreStep = true
            updateCode(j, restore: true)
            infoText = j.int("code") == 3 ? "Код уже отправлен. Проверьте почту." : "Код отправлен на привязанную почту."
        }
    }

    private func submitRestoreVerify() {
        guard canRestore else { return }
        run {
            let j = try await APIClient.shared.postForm("auth/restore/verify", fields: [
                "data": restoreData, "password": restoreNewPassword, "hash": restoreHash,
                "code": restoreCode.trimmingCharacters(in: .whitespaces)
            ])
            switch j.int("code", -1) {
            case 0:
                try session.completeLogin(j)
            case 2:
                errorText = "Аккаунт не найден."
            case 3:
                errorText = "Проверьте новый пароль: он не подходит по требованиям (6–32 символа)."
            case 4:
                restoreCode = ""
                if let left = j.optInt("attempts_left") {
                    errorText = left > 0 ? "Неверный код. Осталось попыток: \(left)." : "Попытки исчерпаны. Запросите новый код."
                } else {
                    errorText = "Неверный код."
                }
            case 5:
                errorText = "Срок действия кода истёк. Запросите новый."
            case 6:
                errorText = "Ошибка проверки. Запросите код заново."
            default:
                errorText = "Не удалось изменить пароль."
            }
        }
    }

    private func resetRestore() {
        restoreStep = false
        restoreCode = ""
        restoreNewPassword = ""
        restoreRepeat = ""
        restoreHash = ""
        restoreLength = 4
        restoreExpiry = .distantPast
    }

    private func resetErrors() {
        errorText = nil
        infoText = nil
    }
}
