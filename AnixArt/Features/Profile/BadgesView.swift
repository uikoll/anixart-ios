// language: Swift 5.9, file: BadgesView.swift, target: iOS 16+
import SwiftUI

struct BadgesView: View {
    let profileId: Int

    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    private struct Section: Identifiable, Hashable {
        let id: Int
        let title: String
        let count: Int
    }

    @State private var loading = true
    @State private var loadError: String?
    @State private var recent: [Badge] = []
    @State private var showcased: [Badge] = []
    @State private var sections: [Section] = []

    @State private var selectedSection: Int?
    @State private var sectionBadges: [Badge] = []
    @State private var sectionPage = 0
    @State private var sectionHasMore = false
    @State private var sectionLoading = false
    @State private var sectionError: String?
    @State private var sectionToken = UUID()
    @State private var sectionShownFor: Int?
    @State private var detail: Badge?

    private var isOwn: Bool { session.isAuthorized && session.profileId == profileId }

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        ScrollView {
            if loading && recent.isEmpty && showcased.isEmpty && sections.isEmpty {
                LoadingView(text: "Загружаем значки...").frame(minHeight: 380)
            } else if let loadError, recent.isEmpty && showcased.isEmpty && sections.isEmpty {
                ErrorRetryView(message: loadError) { Task { await load() } }.frame(minHeight: 380)
            } else if recent.isEmpty && showcased.isEmpty && sections.isEmpty {
                EmptyStateView(icon: "rosette", title: "Значков пока нет", message: "Пользователь ещё не получал значки").frame(minHeight: 380)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    if !showcased.isEmpty {
                        block(title: "На витрине", badges: showcased)
                    }
                    if selectedSection == nil && !recent.isEmpty {
                        block(title: "Недавние", badges: recent)
                    }
                    if !sections.isEmpty {
                        sectionPicker
                        sectionContent
                    }
                }
                .padding(.vertical, 10)
            }
        }
        .refreshable { await load() }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Значки")
        .navigationBarTitleDisplayMode(.inline)
        .task { if recent.isEmpty && sections.isEmpty && showcased.isEmpty { await load() } }
        .sheet(item: $detail) { badge in
            BadgeDetailSheet(badge: badge, isOwn: isOwn) {
                Task {
                    await load()
                    if selectedSection != nil { await loadSection(reset: true) }
                }
            }
        }
    }

    private func block(title: String, badges: [Badge]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(p.textPrimary)
                .padding(.horizontal, 16)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(badges) { badge in
                    Button { detail = badge } label: { BadgeTile(badge: badge) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var sectionPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                sectionChip(title: "Недавние", active: selectedSection == nil) {
                    sectionToken = UUID()
                    selectedSection = nil
                    sectionBadges = []
                    sectionError = nil
                    sectionLoading = false
                    sectionHasMore = false
                    sectionShownFor = nil
                }
                ForEach(sections) { s in
                    sectionChip(title: "\(s.title) · \(s.count)", active: selectedSection == s.id) {
                        selectedSection = s.id
                        sectionBadges = []
                        sectionError = nil
                        sectionPage = 0
                        sectionHasMore = false
                        sectionShownFor = nil
                        Task { await loadSection(reset: true) }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func sectionChip(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: active ? .semibold : .medium))
                .foregroundColor(active ? p.textPrimary : p.textSecondary)
                .padding(.horizontal, 13).frame(height: 36)
                .background(Capsule().fill(active ? p.navActivePill : p.secondaryBg))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var sectionContent: some View {
        if let selectedSection {
            VStack(alignment: .leading, spacing: 10) {
                if sectionLoading && sectionBadges.isEmpty {
                    LoadingView().frame(height: 160)
                } else if let sectionError, sectionBadges.isEmpty {
                    ErrorRetryView(message: sectionError) { Task { await loadSection(reset: true) } }.frame(height: 220)
                } else if sectionBadges.isEmpty {
                    Text("В этом разделе пока нет значков")
                        .font(.system(size: 13))
                        .foregroundColor(p.textSecondary)
                        .padding(.horizontal, 16)
                } else {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(sectionBadges) { badge in
                            Button { detail = badge } label: { BadgeTile(badge: badge) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    if sectionHasMore {
                        Button {
                            Task { await loadSection(reset: false) }
                        } label: {
                            if sectionLoading {
                                ProgressView().tint(p.accent)
                            } else {
                                Text("Показать ещё").font(.system(size: 14, weight: .semibold)).foregroundColor(p.accent)
                            }
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                }
            }
            .id(selectedSection)
        }
    }

    // MARK: loading

    private func load() async {
        loading = true
        loadError = nil
        do {
            let j = try await APIClient.shared.profileBadges(profileId: profileId)
            let r = j.arr("recent").map { Badge($0) }
            let sh = j.arr("showcased").map { Badge($0) }
            let secs: [Section] = j.arr("sections").compactMap { item in
                let id = item.int("id")
                let count = item.int("count")
                // id 0 is the uncategorized bucket ("Прочие"); it is only reachable through badge/list/0/{page}.
                guard id != 0 || count > 0 else { return nil }
                let rawTitle = item.str("title")
                let title = rawTitle.isEmpty ? (id == 0 ? "Прочие" : "Раздел") : rawTitle
                return Section(id: id, title: title, count: count)
            }
            await MainActor.run {
                recent = r
                showcased = sh
                sections = secs
                loading = false
                if let sel = selectedSection, !secs.contains(where: { $0.id == sel }) {
                    sectionToken = UUID()
                    selectedSection = nil
                    sectionBadges = []
                    sectionLoading = false
                    sectionHasMore = false
                    sectionShownFor = nil
                }
            }
        } catch {
            await MainActor.run {
                loading = false
                loadError = errorMessage(error)
            }
        }
    }

    private func loadSection(reset: Bool) async {
        guard let requested = selectedSection else { return }
        // A reset always supersedes an in-flight request; a "load more" waits for the current page.
        if !reset, sectionLoading || sectionShownFor != requested { return }
        let token: UUID
        if reset {
            token = UUID()
            sectionToken = token
            sectionLoading = true
            sectionError = nil
            sectionBadges = []
            sectionPage = 0
        } else {
            token = sectionToken
            sectionLoading = true
        }
        let nextPage = reset ? 0 : sectionPage + 1
        do {
            let j = try await APIClient.shared.profileBadgeSection(profileId: profileId, categoryId: requested, page: nextPage)
            let items = j.arr("content").map { Badge($0) }
            let last = j.int("total_page_count")
            let cur = j.int("current_page")
            let more = items.count >= 25 || (last > 0 && cur < last)
            await MainActor.run {
                // Drop stale responses if the user switched to another section while this one loaded.
                guard token == sectionToken, selectedSection == requested else { return }
                if reset { sectionBadges = items } else { sectionBadges.append(contentsOf: items) }
                sectionPage = nextPage
                sectionShownFor = requested
                sectionHasMore = more && !items.isEmpty
                sectionLoading = false
            }
        } catch {
            await MainActor.run {
                guard token == sectionToken, selectedSection == requested else { return }
                sectionLoading = false
                sectionError = errorMessage(error)
            }
        }
    }
}

struct BadgeTile: View {
    let badge: Badge
    @Environment(\.palette) private var p

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                RemoteImage(url: badge.imageMedium.isEmpty ? badge.imageUrl : badge.imageMedium, contentMode: .fit)
                    .frame(width: 72, height: 72)
                if badge.isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundColor(p.accent)
                        .background(Circle().fill(p.bg))
                        .offset(x: 3, y: -3)
                }
            }
            .frame(height: 76)
            Text(badge.name)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(p.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(badge.rarityTitle)
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(Color(hex: UInt32(badge.rarityColor, radix: 16) ?? 0x6B6B6B))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(badge.isSelected ? p.accent.opacity(0.55) : p.separator, lineWidth: badge.isSelected ? 1.2 : 0.6)
        )
        .contentShape(Rectangle())
    }
}

struct BadgeDetailSheet: View {
    let badge: Badge
    let isOwn: Bool
    let onChanged: () -> Void

    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    RemoteImage(url: badge.imageMedium.isEmpty ? badge.imageUrl : badge.imageMedium, contentMode: .fit)
                        .frame(width: 140, height: 140)
                    Text(badge.name)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(p.textPrimary)
                        .multilineTextAlignment(.center)
                    HStack(spacing: 8) {
                        Text(badge.rarityTitle)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Capsule().fill(Color(hex: UInt32(badge.rarityColor, radix: 16) ?? 0x6B6B6B)))
                        if badge.ownership > 0 {
                            Text(String(format: "У %.1f%% пользователей", badge.ownership))
                                .font(.system(size: 12))
                                .foregroundColor(p.textSecondary)
                        }
                    }
                    if !badge.description.isEmpty {
                        Text(badge.description)
                            .font(.system(size: 14))
                            .foregroundColor(p.textPrimary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 8)
                    }
                    if !badge.awardText.isEmpty {
                        infoRow("Награда", badge.awardText)
                    }
                    if badge.timestamp > 0 {
                        infoRow("Получен", formatDate(badge.timestamp, "d MMMM yyyy"))
                    }
                    if let errorText {
                        ErrorBanner(message: errorText)
                    }
                    if isOwn {
                        VStack(spacing: 8) {
                            Button {
                                Task { await toggleSelected() }
                            } label: {
                                Text(badge.isSelected ? "Снять отображаемый значок" : "Установить значок")
                            }
                            .buttonStyle(SoftButtonStyle())
                            .disabled(busy)

                            Button {
                                Task { await toggleShowcase() }
                            } label: {
                                Text(badge.isShowcased ? "Убрать с витрины" : "Закрепить на витрине")
                            }
                            .buttonStyle(SoftButtonStyle())
                            .disabled(busy || (!badge.isOwned && !badge.isShowcased))
                        }
                        .padding(.top, 4)
                        Text("На витрине можно закрепить не больше трёх значков.")
                            .font(.system(size: 11))
                            .foregroundColor(p.textTertiary)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Значок")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Закрыть") { dismiss() }.foregroundColor(p.textSecondary)
                }
            }
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 13)).foregroundColor(p.textSecondary)
            Spacer()
            Text(value).font(.system(size: 13, weight: .medium)).foregroundColor(p.textPrimary)
        }
        .padding(12)
        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func toggleSelected() async {
        guard !busy else { return }
        busy = true
        errorText = nil
        do {
            if badge.isSelected {
                _ = try await APIClient.shared.badgeRemove()
                session.showToast("Значок снят")
            } else {
                _ = try await APIClient.shared.badgeEdit(id: badge.id)
                session.showToast("Значок установлен")
            }
            onChanged()
            dismiss()
        } catch {
            if let api = error as? APIError, case .server(let code, _) = api {
                errorText = code == 2 ? "Этот значок недоступен" : (code == 3 ? "Значок ещё не получен" : errorMessage(error))
            } else { errorText = errorMessage(error) }
        }
        busy = false
    }

    private func toggleShowcase() async {
        guard !busy else { return }
        busy = true
        errorText = nil
        do {
            if badge.isShowcased {
                _ = try await APIClient.shared.badgeUnpin(id: badge.id)
                session.showToast("Значок убран с витрины")
            } else {
                _ = try await APIClient.shared.badgePin(id: badge.id)
                session.showToast("Значок закреплён на витрине")
            }
            onChanged()
            dismiss()
        } catch {
            if let api = error as? APIError, case .server(let code, _) = api {
                switch code {
                case 2: errorText = "Этот значок нельзя закрепить"
                case 3: errorText = "На витрине уже три значка — снимите один"
                default: errorText = errorMessage(error)
                }
            } else { errorText = errorMessage(error) }
        }
        busy = false
    }
}
