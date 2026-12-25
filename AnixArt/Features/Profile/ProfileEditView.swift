// language: Swift 5.9, file: ProfileEditView.swift, target: iOS 16+
import SwiftUI
import PhotosUI
import UIKit

struct ProfileEditView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    @State private var loaded = false
    @State private var status = ""
    @State private var vk = ""
    @State private var tg = ""
    @State private var inst = ""
    @State private var tt = ""
    @State private var discord = ""
    @State private var badgeName = ""

    @State private var avatarItem: PhotosPickerItem?
    @State private var avatarBusy = false
    @State private var statusBusy = false
    @State private var socialBusy = false
    @State private var newLogin = ""
    @State private var loginBusy = false
    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var passBusy = false

    @State private var showLogoutConfirm = false
    @State private var showDeletion = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                avatarSection
                statusSection
                socialSection
                loginSection
                passwordSection
                accountSection
            }
            .padding(16)
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Редактировать профиль")
        .navigationBarTitleDisplayMode(.inline)
        .task { if !loaded { await load() } }
        .onChange(of: avatarItem) { item in
            guard let item else { return }
            Task { await uploadAvatar(item) }
        }
        .confirmationDialog("Выйти из аккаунта?", isPresented: $showLogoutConfirm, titleVisibility: .visible) {
            Button("Выйти", role: .destructive) {
                session.signOut()
                dismiss()
            }
            Button("Отмена", role: .cancel) {}
        }
        .sheet(isPresented: $showDeletion) {
            AccountDeletionSheet()
        }
    }

    // MARK: sections

    private var avatarSection: some View {
        HStack(spacing: 14) {
            ZStack {
                AvatarView(url: session.me?.avatar ?? "", size: 68)
                if avatarBusy {
                    Circle().fill(Color.black.opacity(0.45)).frame(width: 68, height: 68)
                    ProgressView().tint(.white)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(session.me?.login ?? "")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(p.textPrimary)
                if let b = session.me?.badgeName, !b.isEmpty {
                    Text(b).font(.system(size: 12)).foregroundColor(p.textSecondary)
                }
                HStack(spacing: 8) {
                    PhotosPicker(selection: $avatarItem, matching: .images) {
                        Text("Сменить аватар")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(p.accent)
                            .padding(.horizontal, 12).frame(height: 34)
                            .background(Capsule().fill(p.accentSoft))
                    }
                    if !(session.me?.avatar.isEmpty ?? true) {
                        Button {
                            Task { await deleteAvatar() }
                        } label: {
                            Text("Удалить")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(p.danger)
                                .padding(.horizontal, 12).frame(height: 34)
                                .background(Capsule().fill(p.dangerBg))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Статус").font(.system(size: 15, weight: .semibold)).foregroundColor(p.textPrimary)
            TextField("Ваш статус (до 80 символов)", text: $status, axis: .vertical)
                .lineLimit(2...4)
                .textFieldStyle(AnixTextFieldStyle())
                .onChange(of: status) { v in if v.count > 80 { status = String(v.prefix(80)) } }
            Button {
                Task { await saveStatus() }
            } label: {
                if statusBusy { ProgressView().tint(p.onAccent) } else { Text("Сохранить статус") }
            }
            .buttonStyle(PrimaryButtonStyle(height: 44))
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(14)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var socialSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Социальные сети").font(.system(size: 15, weight: .semibold)).foregroundColor(p.textPrimary)
            socialField("VK", text: $vk, prompt: "vk.com/username")
            socialField("Telegram", text: $tg, prompt: "t.me/username")
            socialField("Instagram", text: $inst, prompt: "instagram.com/username")
            socialField("TikTok", text: $tt, prompt: "tiktok.com/@username")
            socialField("Discord", text: $discord, prompt: "discord.gg/invite")
            Button {
                Task { await saveSocials() }
            } label: {
                if socialBusy { ProgressView().tint(p.onAccent) } else { Text("Сохранить соцсети") }
            }
            .buttonStyle(PrimaryButtonStyle(height: 44))
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(14)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func socialField(_ title: String, text: Binding<String>, prompt: String) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 13, weight: .medium)).foregroundColor(p.textSecondary).frame(width: 82, alignment: .leading)
            TextField(prompt, text: text)
                .font(.system(size: 14))
                .foregroundColor(p.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .padding(.horizontal, 12).frame(height: 40)
                .background(p.tertiaryBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private var loginSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Никнейм").font(.system(size: 15, weight: .semibold)).foregroundColor(p.textPrimary)
            Text("От 3 до 20 символов. Логин можно менять ограниченное число раз.")
                .font(.system(size: 11)).foregroundColor(p.textTertiary)
            TextField("Новый логин", text: $newLogin)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(AnixTextFieldStyle())
            Button {
                Task { await changeLogin() }
            } label: {
                if loginBusy { ProgressView().tint(p.onAccent) } else { Text("Изменить никнейм") }
            }
            .buttonStyle(PrimaryButtonStyle(height: 44))
            .disabled(newLogin.trimmingCharacters(in: .whitespaces).count < 3 || loginBusy)
            .opacity(newLogin.trimmingCharacters(in: .whitespaces).count < 3 ? 0.55 : 1)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(14)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var passwordSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Пароль").font(.system(size: 15, weight: .semibold)).foregroundColor(p.textPrimary)
            SecureField("Текущий пароль", text: $currentPassword)
                .textFieldStyle(AnixTextFieldStyle())
            SecureField("Новый пароль (от 6 до 32 символов)", text: $newPassword)
                .textFieldStyle(AnixTextFieldStyle())
            Button {
                Task { await changePassword() }
            } label: {
                if passBusy { ProgressView().tint(p.onAccent) } else { Text("Сменить пароль") }
            }
            .buttonStyle(PrimaryButtonStyle(height: 44))
            .disabled(passBusy || currentPassword.isEmpty || newPassword.count < 6)
            .opacity((passBusy || currentPassword.isEmpty || newPassword.count < 6) ? 0.55 : 1)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(14)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var accountSection: some View {
        VStack(spacing: 8) {
            NavigationLink(value: Route.blockList) {
                HStack {
                    Image(systemName: "hand.raised").foregroundColor(p.textSecondary)
                    Text("Блоклист").font(.system(size: 15, weight: .medium)).foregroundColor(p.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(p.textTertiary)
                }
                .padding(14)
                .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                showDeletion = true
            } label: {
                HStack {
                    Image(systemName: "trash").foregroundColor(p.danger)
                    Text("Удаление аккаунта").font(.system(size: 15, weight: .medium)).foregroundColor(p.danger)
                    Spacer()
                }
                .padding(14)
                .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                showLogoutConfirm = true
            } label: {
                HStack {
                    Image(systemName: "rectangle.portrait.and.arrow.right").foregroundColor(p.danger)
                    Text("Выйти из аккаунта").font(.system(size: 15, weight: .medium)).foregroundColor(p.danger)
                    Spacer()
                }
                .padding(14)
                .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: actions

    private func load() async {
        await session.refreshFullProfile()
        if let me = session.me {
            await MainActor.run {
                status = me.status
                vk = me.vkPage
                tg = me.tgPage
                inst = me.instPage
                tt = me.ttPage
                discord = me.discordPage
                newLogin = me.login
                loaded = true
            }
        } else {
            loaded = true
        }
    }

    private func uploadAvatar(_ item: PhotosPickerItem) async {
        await MainActor.run { avatarBusy = true }
        defer { Task { await MainActor.run { avatarBusy = false; avatarItem = nil } } }
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            await MainActor.run { session.showToast("Не удалось прочитать изображение") }
            return
        }
        // Downscale to 1024px JPEG to keep the upload small
        let jpeg = Self.prepareImageData(data)
        do {
            _ = try await APIClient.shared.uploadAvatar(jpeg)
            await session.refreshFullProfile()
            await MainActor.run { session.showToast("Аватар обновлён") }
        } catch {
            await MainActor.run { session.handleError(error) }
        }
    }

    static func prepareImageData(_ data: Data) -> Data {
        guard let img = UIImage(data: data) else { return data }
        let maxSide: CGFloat = 1024
        let size = img.size
        let scale = min(1, maxSide / max(size.width, size.height))
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resized = renderer.image { _ in img.draw(in: CGRect(origin: .zero, size: newSize)) }
        return resized.jpegData(compressionQuality: 0.85) ?? data
    }

    private func deleteAvatar() async {
        do {
            _ = try await APIClient.shared.deleteAvatar()
            await session.refreshFullProfile()
            session.showToast("Аватар удалён")
        } catch { session.handleError(error) }
    }

    private func saveStatus() async {
        statusBusy = true
        do {
            _ = try await APIClient.shared.editStatus(status.trimmingCharacters(in: .whitespacesAndNewlines))
            await session.refreshFullProfile()
            session.showToast("Статус сохранён")
        } catch { session.handleError(error) }
        statusBusy = false
    }

    private func saveSocials() async {
        socialBusy = true
        func norm(_ v: String, _ prefix: String) -> String {
            let s = v.trimmingCharacters(in: .whitespacesAndNewlines)
            if s.isEmpty { return "" }
            if s.lowercased().hasPrefix("http") { return s }
            return prefix + s
        }
        let payload = (
            vk: norm(vk, "https://vk.com/"),
            tg: norm(tg, "https://t.me/"),
            inst: norm(inst, "https://instagram.com/"),
            tt: norm(tt, "https://tiktok.com/@"),
            dc: norm(discord, "https://discord.gg/")
        )
        do {
            let j = try await APIClient.shared.editSocials(vk: payload.vk, tg: payload.tg, inst: payload.inst, tt: payload.tt, discord: payload.dc)
            _ = j
            await session.refreshFullProfile()
            session.showToast("Соцсети сохранены")
        } catch {
            if let api = error as? APIError, case .server(let code, _) = api {
                let map = [2: "Некорректная ссылка VK", 3: "Некорректная ссылка Telegram", 4: "Некорректная ссылка Instagram", 5: "Некорректная ссылка TikTok", 6: "Некорректная ссылка Discord"]
                session.showToast(map[code] ?? "Не удалось сохранить соцсети")
            } else { session.handleError(error) }
        }
        socialBusy = false
    }

    private func changeLogin() async {
        loginBusy = true
        do {
            _ = try await APIClient.shared.changeLogin(newLogin.trimmingCharacters(in: .whitespaces))
            await session.refreshFullProfile()
            session.showToast("Никнейм изменён")
        } catch {
            if let api = error as? APIError, case .server(let code, _) = api {
                switch code {
                case 2: session.showToast("Недопустимый логин")
                case 3: session.showToast("Логин уже занят")
                case 4: session.showToast("Логин пока нельзя изменить")
                default: session.handleError(error)
                }
            } else { session.handleError(error) }
        }
        loginBusy = false
    }

    private func changePassword() async {
        passBusy = true
        do {
            let j = try await APIClient.shared.changePassword(current: currentPassword, new: newPassword)
            if let t = j.optStr("token"), !t.isEmpty { session.replaceToken(t) }
            currentPassword = ""
            newPassword = ""
            session.showToast("Пароль изменён")
        } catch {
            if let api = error as? APIError, case .server(let code, _) = api {
                switch code {
                case 2: session.showToast("Новый пароль не подходит (от 6 до 32 символов)")
                case 3: session.showToast("Неверный текущий пароль")
                default: session.handleError(error)
                }
            } else { session.handleError(error) }
        }
        passBusy = false
    }
}

// MARK: - Account deletion

struct AccountDeletionSheet: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var status: JSON?
    @State private var password = ""
    @State private var busy = false
    @State private var errorText: String?
    @State private var loading = true

    private var requestedAt: Int { status?.int("requested_at") ?? 0 }
    private var deleteAt: Int { status?.int("delete_at") ?? 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if loading {
                        LoadingView().frame(height: 160)
                    } else if requestedAt > 0 {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Удаление запрошено", systemImage: "hourglass").font(.system(size: 16, weight: .semibold)).foregroundColor(p.textPrimary)
                            Text("Аккаунт будет удалён \(deleteAt > 0 ? formatDate(deleteAt, "d MMMM yyyy, HH:mm") : "после истечения срока ожидания"). До этого момента запрос можно отменить.")
                                .font(.system(size: 13)).foregroundColor(p.textSecondary)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        Button("Отменить удаление") { Task { await cancel() } }
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(busy)
                    } else {
                        Text("Запросив удаление, вы сможете отменить его в течение срока ожидания. После окончания срока аккаунт и связанные с ним данные будут удалены.")
                            .font(.system(size: 13)).foregroundColor(p.textSecondary)
                        if let errorText { ErrorBanner(message: errorText) }
                        SecureField("Пароль от аккаунта", text: $password)
                            .textFieldStyle(AnixTextFieldStyle())
                        Button {
                            Task { await request() }
                        } label: {
                            if busy { ProgressView().tint(p.onAccent) } else { Text("Запросить удаление аккаунта") }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(password.isEmpty || busy)
                        .opacity(password.isEmpty ? 0.55 : 1)
                    }
                }
                .padding(16)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Удаление аккаунта")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Закрыть") { dismiss() }.foregroundColor(p.textSecondary)
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        loading = true
        if let j = try? await APIClient.shared.deletionStatus() { status = j }
        loading = false
    }

    private func request() async {
        busy = true
        errorText = nil
        do {
            _ = try await APIClient.shared.deletionRequest(password: password)
            await load()
            session.showToast("Запрос на удаление отправлен")
        } catch {
            if let api = error as? APIError, case .server(let code, _) = api, code == 6 {
                errorText = "Неверный пароль"
            } else if let api = error as? APIError, case .server(let code, _) = api, code == 2 {
                await load()
            } else {
                errorText = errorMessage(error)
            }
        }
        busy = false
    }

    private func cancel() async {
        busy = true
        do {
            _ = try await APIClient.shared.deletionCancel()
            await load()
            session.showToast("Удаление отменено")
        } catch { session.handleError(error) }
        busy = false
    }
}

// MARK: - Block list

struct BlockListView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @StateObject private var feed = PagedFeed<ProfileFull>(source: { page in
        try await APIClient.shared.blockList(page: page)
    })
    @State private var busyIds: Set<Int> = []

    var body: some View {
        ScrollView {
            if feed.isLoading && feed.items.isEmpty {
                LoadingView(text: "Загружаем блоклист...").frame(minHeight: 360)
            } else if let err = feed.error, feed.items.isEmpty {
                ErrorRetryView(message: err) { Task { await feed.reload() } }.frame(minHeight: 360)
            } else if feed.items.isEmpty && feed.loadedOnce {
                EmptyStateView(icon: "hand.raised", title: "В блоклисте пусто", message: "Заблокированные пользователи не смогут видеть ваш профиль и писать вам").frame(minHeight: 360)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(feed.items) { prof in
                        HStack(spacing: 10) {
                            NavigationLink(value: Route.profile(prof.id)) {
                                ProfileRowView(profile: prof)
                            }
                            .buttonStyle(.plain)
                            Button {
                                Task { await unblock(prof.id) }
                            } label: {
                                if busyIds.contains(prof.id) {
                                    ProgressView().tint(p.accent)
                                } else {
                                    Text("Разблокировать")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(p.accent)
                                        .padding(.horizontal, 10).frame(height: 32)
                                        .background(Capsule().fill(p.accentSoft))
                                }
                            }
                            .buttonStyle(.plain)
                            .padding(.trailing, 16)
                        }
                        .onAppear {
                            if prof.id == feed.items.last?.id { Task { await feed.loadMore() } }
                        }
                        Divider().background(p.separator).padding(.leading, 72)
                    }
                }
                LoadingMoreRow(isLoading: feed.isLoadingMore)
            }
        }
        .refreshable { await feed.reload() }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Блоклист")
        .navigationBarTitleDisplayMode(.inline)
        .task { await feed.loadFirstIfNeeded() }
    }

    private func unblock(_ id: Int) async {
        busyIds.insert(id)
        do {
            _ = try await APIClient.shared.blockRemove(id: id)
            await feed.reload()
            session.showToast("Пользователь разблокирован")
        } catch { session.handleError(error) }
        busyIds.remove(id)
    }
}
