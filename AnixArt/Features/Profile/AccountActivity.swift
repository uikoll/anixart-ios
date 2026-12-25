// language: Swift 5.9, file: AccountActivity.swift, target: iOS 16+
import SwiftUI

/// Account activity screens: "login" — nickname change history, "health" — violations and appeals.
struct AccountActivity: View {
    let kind: String
    let profileId: Int

    var body: some View {
        switch kind {
        case "login":
            LoginHistoryView(profileId: profileId)
        case "health":
            HealthView()
        default:
            Text("Раздел недоступен")
                .foregroundColor(.secondary)
                .navigationTitle("Активность")
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Nickname change history

struct LoginHistoryView: View {
    let profileId: Int

    @Environment(\.palette) private var p
    @EnvironmentObject private var session: Session
    @StateObject private var feed: PagedFeed<LoginChange>
    @State private var confirmClear = false
    @State private var clearing = false

    init(profileId: Int) {
        self.profileId = profileId
        _feed = StateObject(wrappedValue: PagedFeed<LoginChange>(source: { page in
            try await APIClient.shared.loginHistory(profileId: profileId, page: page)
        }))
    }

    var body: some View {
        ScrollView {
            if feed.isLoading && feed.items.isEmpty {
                LoadingView(text: "Загружаем историю...").frame(minHeight: 360)
            } else if let err = feed.error, feed.items.isEmpty {
                ErrorRetryView(message: err) { Task { await feed.reload() } }.frame(minHeight: 360)
            } else if feed.items.isEmpty && feed.loadedOnce {
                EmptyStateView(icon: "clock.arrow.circlepath", title: "История пуста", message: "Смены никнейма появятся здесь").frame(minHeight: 360)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(feed.items) { change in
                        HStack(spacing: 12) {
                            Image(systemName: "pencil.circle.fill")
                                .font(.system(size: 22))
                                .foregroundColor(p.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(change.newLogin.isEmpty ? "Никнейм изменён" : "Новый никнейм: \(change.newLogin)")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(p.textPrimary)
                                Text(formatDate(change.timestamp, "d MMMM yyyy, HH:mm"))
                                    .font(.system(size: 12))
                                    .foregroundColor(p.textSecondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        Divider().background(p.separator).padding(.leading, 50)
                    }
                }
                PageFooter(feed: feed)
            }
        }
        .refreshable { await feed.reload() }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("История никнейма")
        .navigationBarTitleDisplayMode(.inline)
        .task { await feed.loadFirstIfNeeded() }
        .toolbar {
            if !feed.items.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Очистить") { confirmClear = true }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(p.danger)
                        .disabled(clearing)
                }
            }
        }
        .confirmationDialog("Очистить историю никнейма?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Очистить", role: .destructive) { Task { await clear() } }
            Button("Отмена", role: .cancel) {}
        }
    }

    private func clear() async {
        guard !clearing else { return }
        clearing = true
        do {
            _ = try await APIClient.shared.deleteLoginHistory()
            await feed.reload()
            session.showToast("История очищена")
        } catch { session.handleError(error) }
        clearing = false
    }
}

// MARK: - Account health

struct HealthView: View {
    @Environment(\.palette) private var p
    @EnvironmentObject private var session: Session

    @State private var loading = true
    @State private var loadError: String?
    @State private var status: JSON?
    @State private var account: [Enforcement] = []
    @State private var content: [Enforcement] = []
    @State private var appealTarget: Enforcement?

    var body: some View {
        ScrollView {
            if loading && status == nil {
                LoadingView(text: "Проверяем состояние аккаунта...").frame(minHeight: 360)
            } else if let loadError, status == nil {
                ErrorRetryView(message: loadError) { Task { await load() } }.frame(minHeight: 360)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    statusCard
                    section(title: "Нарушения аккаунта", items: account, empty: "Нарушений на аккаунте нет")
                    section(title: "Нарушения контента", items: content, empty: "Нарушений контента нет")
                }
                .padding(.vertical, 10)
            }
        }
        .refreshable { await load() }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Здоровье аккаунта")
        .navigationBarTitleDisplayMode(.inline)
        .task { if status == nil { await load() } }
        .sheet(item: $appealTarget) { item in
            AppealSheet(enforcement: item) {
                Task { await load() }
            }
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: hasIssues ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                    .font(.system(size: 22))
                    .foregroundColor(hasIssues ? p.danger : p.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hasIssues ? "Есть ограничения" : "Всё в порядке")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(p.textPrimary)
                    Text("Нарушений за всё время: \(status?.int("ban_count") ?? 0) · за 3 месяца: \(status?.int("ban_for_3_month_count") ?? 0)")
                        .font(.system(size: 12))
                        .foregroundColor(p.textSecondary)
                }
                Spacer(minLength: 0)
            }
            if let s = status {
                let lastBan = s.int("last_ban_timestamp")
                let mute = s.int("blog_mute_expires")
                let suspension = s.int("blog_suspension_expires")
                let now = Int(Date().timeIntervalSince1970)
                if lastBan > 0 {
                    statusRow("Последнее нарушение", formatDate(lastBan, "d MMMM yyyy"))
                }
                if mute > now {
                    statusRow("Мут блога до", formatDate(mute, "d MMMM yyyy, HH:mm"))
                }
                if suspension > now {
                    statusRow("Приостановка блога до", formatDate(suspension, "d MMMM yyyy, HH:mm"))
                }
            }
        }
        .padding(14)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 16)
    }

    private var hasIssues: Bool {
        guard let s = status else { return false }
        let now = Int(Date().timeIntervalSince1970)
        return s.int("last_ban_expires") > now || s.int("blog_mute_expires") > now || s.int("blog_suspension_expires") > now
    }

    private func statusRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 13)).foregroundColor(p.textSecondary)
            Spacer()
            Text(value).font(.system(size: 13, weight: .medium)).foregroundColor(p.textPrimary)
        }
    }

    private func section(title: String, items: [Enforcement], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(p.textPrimary)
                .padding(.horizontal, 16)
            if items.isEmpty {
                Text(empty)
                    .font(.system(size: 13))
                    .foregroundColor(p.textSecondary)
                    .padding(.horizontal, 16)
            } else {
                VStack(spacing: 8) {
                    ForEach(items) { item in
                        enforcementCard(item)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func enforcementCard(_ item: Enforcement) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.reason.isEmpty ? "Нарушение правил" : item.reason)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(p.textPrimary)
                    if item.creation > 0 {
                        Text(formatDate(item.creation, "d MMMM yyyy, HH:mm"))
                            .font(.system(size: 11))
                            .foregroundColor(p.textTertiary)
                    }
                }
                Spacer(minLength: 0)
                Text(item.statusTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(item.isRevoked ? p.accent : p.danger)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().fill((item.isRevoked ? p.accent : p.danger).opacity(0.12)))
            }
            if !item.appealProcessMessage.isEmpty {
                Text(item.appealProcessMessage)
                    .font(.system(size: 12))
                    .foregroundColor(p.textSecondary)
            }
            if canAppeal(item) {
                Button {
                    appealTarget = item
                } label: {
                    Text("Обжаловать")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(p.accent)
                        .padding(.horizontal, 12).frame(height: 34)
                        .background(Capsule().fill(p.accentSoft))
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func canAppeal(_ item: Enforcement) -> Bool {
        if item.isRevoked { return false }
        if item.appealType == "NOT_AVAILABLE" { return false }
        if item.appealSubmit > 0 || !item.appealProcessMessage.isEmpty { return false }
        let st = item.appealStatus.uppercased()
        if st.isEmpty || st == "NOT_SUBMITTED" {
            return !(item.appealExpires > 0 && item.appealExpires < Int(Date().timeIntervalSince1970))
        }
        if st.contains("REJECT") || st.contains("DECLIN") {
            return !(item.appealExpires > 0 && item.appealExpires < Int(Date().timeIntervalSince1970))
        }
        return false
    }

    private func load() async {
        if status == nil { loading = true }
        loadError = nil
        do {
            async let st = APIClient.shared.healthStatus()
            async let acc = APIClient.shared.enforcements(kind: "account", page: 0)
            async let cnt = APIClient.shared.enforcements(kind: "content", page: 0)
            let (s, a, c) = try await (st, acc, cnt)
            await MainActor.run {
                status = s
                account = a.map { Enforcement($0) }
                content = c.map { Enforcement($0) }
                loading = false
            }
        } catch {
            await MainActor.run {
                loading = false
                loadError = errorMessage(error)
            }
        }
    }
}

private struct AppealSheet: View {
    let enforcement: Enforcement
    let onDone: () -> Void

    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: Session
    @State private var message = ""
    @State private var busy = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if !enforcement.reason.isEmpty {
                    Text(enforcement.reason)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(p.textPrimary)
                }
                Text("Опишите, почему ограничение было применено ошибочно. Решение по жалобе придёт в уведомлениях.")
                    .font(.system(size: 13))
                    .foregroundColor(p.textSecondary)
                TextEditor(text: $message)
                    .font(.system(size: 15))
                    .foregroundColor(p.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(minHeight: 140)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        if message.isEmpty {
                            Text("Ваше сообщение")
                                .font(.system(size: 15)).foregroundColor(p.textTertiary)
                                .padding(.horizontal, 15).padding(.vertical, 18)
                                .allowsHitTesting(false)
                        }
                    }
                if let errorText { ErrorBanner(message: errorText) }
                Button {
                    Task { await send() }
                } label: {
                    if busy { ProgressView().tint(p.onAccent) } else { Text("Отправить обжалование") }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(busy || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.55 : 1)
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Обжалование")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Закрыть") { dismiss() }.foregroundColor(p.textSecondary)
                }
            }
        }
    }

    private func send() async {
        guard !busy else { return }
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        busy = true
        errorText = nil
        do {
            _ = try await APIClient.shared.appealEnforcement(id: enforcement.id, message: text)
            await MainActor.run {
                busy = false
                session.showToast("Обжалование отправлено")
                onDone()
                dismiss()
            }
        } catch {
            await MainActor.run {
                busy = false
                errorText = errorMessage(error)
            }
        }
    }
}
