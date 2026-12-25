// language: Swift 5.9, file: RootView.swift, target: iOS 16+
import SwiftUI

struct RootView: View {
    @StateObject private var session = Session.shared
    @AppStorage("theme_mode") private var themeMode = 2 // 0 light, 1 dark, 2 system

    var body: some View {
        ThemedShell()
            .preferredColorScheme(preferred)
            .environmentObject(session)
            .onAppear { session.bootstrap(); _ = DownloadStore.shared }
            .sheet(isPresented: $session.authPresented) {
                AuthSheetHost().environmentObject(session)
            }
    }

    private var preferred: ColorScheme? {
        switch themeMode {
        case 0: return .light
        case 1: return .dark
        default: return nil
        }
    }
}

struct AuthSheetHost: View {
    @Environment(\.colorScheme) private var scheme
    @AppStorage("deep_black") private var deepBlack = false

    var body: some View {
        AuthView().palette(Palette(scheme, deepBlack: deepBlack))
    }
}

struct ThemedShell: View {
    @EnvironmentObject private var session: Session
    @Environment(\.colorScheme) private var scheme
    @AppStorage("deep_black") private var deepBlack = false

    var body: some View {
        let pal = Palette(scheme, deepBlack: deepBlack)
        MainShell()
            .palette(pal)
            .background(pal.bg.ignoresSafeArea())
            .overlay(alignment: .bottom) {
                if let msg = session.toastMessage {
                    ToastView(text: msg)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: session.toastMessage)
    }
}

enum AppTab: Int, CaseIterable, Identifiable {
    case home, discover, bookmarks, feed
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .home: return "Главная"
        case .discover: return "Обзор"
        case .bookmarks: return "Закладки"
        case .feed: return "Лента"
        }
    }
    var icon: String {
        switch self {
        case .home: return "house"
        case .discover: return "safari"
        case .bookmarks: return "bookmark"
        case .feed: return "list.bullet.rectangle"
        }
    }
    var iconActive: String {
        switch self {
        case .home: return "house.fill"
        case .discover: return "safari.fill"
        case .bookmarks: return "bookmark.fill"
        case .feed: return "list.bullet.rectangle.fill"
        }
    }
}

struct MainShell: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var tab: AppTab = .home
    @State private var showSearch = false

    @State private var path: [Route] = []

    private func consumeLink() {
        guard let route = session.pendingDeepLink else { return }
        showSearch = false
        session.pendingDeepLink = nil
        path = [route]
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                switch tab {
                case .home: HomeView()
                case .discover: DiscoverView()
                case .bookmarks: BookmarksView()
                case .feed: FeedView()
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FloatingTabBar(tab: $tab) { showSearch = true }
            }
            .withAppRoutes()
        }
        .onAppear { consumeLink() }
        .onChange(of: session.pendingDeepLink) { _ in consumeLink() }
        .background(p.bg.ignoresSafeArea())
        .fullScreenCover(isPresented: $showSearch) {
            NavigationStack { SearchView().withAppRoutes() }.environmentObject(session)
        }
    }
}

struct FloatingTabBar: View {
    @Binding var tab: AppTab
    var onSearch: () -> Void
    @Environment(\.palette) private var p
    @AppStorage("compact_nav") private var compact = false

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(AppTab.allCases) { t in
                    let active = tab == t
                    Button {
                        tab = t
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: active ? t.iconActive : t.icon)
                                .font(.system(size: compact ? 16 : 18, weight: .medium))
                            Text(t.title)
                                .font(.system(size: compact ? 9 : 10, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundColor(active ? p.navActive : p.navInactive)
                        .frame(maxWidth: .infinity)
                        .frame(height: compact ? 48 : 54)
                        .background(
                            Group {
                                if active {
                                    Capsule().fill(p.navActivePill)
                                }
                            }
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .background(Capsule().fill(p.navBg.opacity(0.97)))
            .overlay(Capsule().stroke(p.separator, lineWidth: 0.6))
            .shadow(color: .black.opacity(0.28), radius: 12, y: 4)

            Button(action: onSearch) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(p.textPrimary)
                    .frame(width: compact ? 50 : 58, height: compact ? 50 : 58)
                    .background(Circle().fill(p.navBg.opacity(0.97)))
                    .overlay(Circle().stroke(p.separator, lineWidth: 0.6))
                    .shadow(color: .black.opacity(0.28), radius: 12, y: 4)
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }
}

struct MainHeader: View {
    @AppStorage("continue_watching_enabled") private var showContinue = true
    @AppStorage("last_release_id") private var lastId = 0
    @AppStorage("last_release_title") private var lastTitle = ""
    @AppStorage("last_episode_name") private var episode = ""
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    var body: some View {
        VStack(spacing: 0) {
        HStack(spacing: 0) {
            HStack(spacing: 5) {
                Image(p.isDark ? "MarkDark" : "MarkLight")
                    .resizable().scaledToFit().frame(width: 26, height: 26).accessibilityHidden(true)
                Text("anixart")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundColor(p.brandPink)
                    .kerning(-0.5).lineLimit(1).minimumScaleFactor(0.65)
            }
            Spacer(minLength: 8)
            NavigationLink(value: Route.notifications) {
                bellLabel
            }
            .buttonStyle(PressableStyle())
            NavigationLink(value: Route.settings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundColor(p.textPrimary)
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(PressableStyle())
            profileButton
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(height: 52)
        if showContinue, lastId > 0 {
            NavigationLink(value: Route.release(lastId)) {
                HStack(spacing: 10) {
                    Image(systemName: "play.circle.fill").font(.title2).foregroundColor(p.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Продолжить просмотр").font(.caption).foregroundColor(p.textSecondary)
                        Text([lastTitle, episode].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.subheadline.weight(.medium)).lineLimit(1).foregroundColor(p.textPrimary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundColor(p.textSecondary)
                }.padding(10).background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14))
            }.buttonStyle(.plain).padding(.horizontal, 16).padding(.bottom, 8)
        }
        }
    }

    private var bellLabel: some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: "bell")
                .font(.system(size: 19, weight: .medium))
                .foregroundColor(p.textPrimary)
                .frame(width: 42, height: 42)
            if session.unreadCount > 0 {
                Text(session.unreadCount > 99 ? "99+" : "\(session.unreadCount)")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 4)
                    .frame(minWidth: 16, minHeight: 16)
                    .background(Capsule().fill(Color(hex: 0xF04E5C)))
                    .offset(x: -4, y: 4)
            }
        }
    }

    @ViewBuilder
    private var profileButton: some View {
        if session.isAuthorized, session.profileId != 0 {
            NavigationLink(value: Route.profile(session.profileId)) {
                AvatarView(url: session.me?.avatar ?? "", size: 32)
                    .padding(5)
            }
            .buttonStyle(PressableStyle())
        } else {
            Button {
                session.authReason = nil
                session.authPresented = true
            } label: {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundColor(p.textSecondary)
                    .padding(5)
            }
            .buttonStyle(PressableStyle())
        }
    }
}
