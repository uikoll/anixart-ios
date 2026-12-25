// language: Swift 5.9, file: Components.swift, target: iOS 16+
import SwiftUI
import UIKit

// MARK: - Image loading

final class ImageCache {
    static let shared = ImageCache()
    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession
    var bytes: Int {
        guard let cache = session.configuration.urlCache else { return 0 }
        return cache.currentMemoryUsage + cache.currentDiskUsage
    }

    private init() {
        memory.countLimit = 400
        memory.totalCostLimit = 96 * 1024 * 1024
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.urlCache = URLCache(memoryCapacity: 32 * 1024 * 1024, diskCapacity: 200 * 1024 * 1024)
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        session = URLSession(configuration: cfg)
    }

    func memoryImage(_ url: String) -> UIImage? {
        guard !url.isEmpty else { return nil }
        return memory.object(forKey: url as NSString)
    }

    func load(_ urlString: String) async -> UIImage? {
        guard !urlString.isEmpty, let url = URL(string: urlString) else { return nil }
        if let c = memory.object(forKey: urlString as NSString) { return c }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        req.setValue("image/webp,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
        do {
            let (data, _) = try await session.data(for: req)
            guard let img = UIImage(data: data) else { return nil }
            let cost = img.cgImage.map { $0.bytesPerRow * $0.height } ?? data.count
            memory.setObject(img, forKey: urlString as NSString, cost: cost)
            return img
        } catch {
            return nil
        }
    }

    func clear() {
        memory.removeAllObjects()
        session.configuration.urlCache?.removeAllCachedResponses()
    }
}

struct RemoteImage: View {
    let url: String
    var contentMode: ContentMode = .fill
    @Environment(\.palette) private var p
    @State private var image: UIImage?
    @State private var loaded = false

    init(url: String, contentMode: ContentMode = .fill) {
        self.url = url
        self.contentMode = contentMode
    }

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                p.imagePlaceholder
                if loaded && url.isEmpty {
                    Image(systemName: "photo")
                        .font(.system(size: 20))
                        .foregroundColor(p.textQuaternary)
                }
            }
        }
        .task(id: url) {
            image = ImageCache.shared.memoryImage(url)
            if image != nil { loaded = true; return }
            let loadedImage = await ImageCache.shared.load(url)
            guard !Task.isCancelled else { return }
            image = loadedImage
            loaded = true
        }
    }
}

struct AvatarView: View {
    let url: String
    var size: CGFloat = 32
    @Environment(\.palette) private var p

    var body: some View {
        RemoteImage(url: url)
            .frame(width: size, height: size)
            .clipShape(Circle())
            .background(p.secondaryBg)
            .overlay(Circle().stroke(p.separator, lineWidth: 0.5))
            .overlay(alignment: .bottom) {
                Image(systemName: "person.fill")
                    .font(.system(size: size * 0.45))
                    .foregroundColor(p.textTertiary)
                    .opacity(url.isEmpty ? 1 : 0)
            }
    }
}

// MARK: - Basic helpers

struct LoadingView: View {
    var text: String? = nil
    @Environment(\.palette) private var p
    var body: some View {
        VStack(spacing: 12) {
            ProgressView().tint(p.accent)
            if let text {
                Text(text).font(.system(size: 13)).foregroundColor(p.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }
}

struct ErrorRetryView: View {
    let message: String
    var retry: () -> Void
    @Environment(\.palette) private var p
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 34))
                .foregroundColor(p.textTertiary)
            Text(message)
                .font(.system(size: 15))
                .foregroundColor(p.textPrimary)
                .multilineTextAlignment(.center)
            Button("Повторить", action: retry)
                .buttonStyle(PrimaryButtonStyle(height: 44))
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct EmptyStateView: View {
    var icon: String = "tray"
    let title: String
    var message: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    @Environment(\.palette) private var p
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 38))
                .foregroundColor(p.textTertiary)
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(p.textPrimary)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(.system(size: 14))
                    .foregroundColor(p.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PrimaryButtonStyle(height: 44))
                    .padding(.top, 4)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    @Environment(\.palette) private var p
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(p.textPrimary)
            Spacer(minLength: 4)
            if let actionTitle, let action {
                Button(action: action) {
                    HStack(spacing: 2) {
                        Text(actionTitle).font(.system(size: 13, weight: .medium))
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(p.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct ChipLabel: View {
    let text: String
    var filled: Bool = false
    var color: Color? = nil
    var textColor: Color? = nil
    @Environment(\.palette) private var p

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(textColor ?? (filled ? .white : p.textSecondary))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(filled ? (color ?? p.accent) : p.secondaryBg)
            )
            .overlay(
                Capsule().stroke(filled ? Color.clear : p.separator, lineWidth: 0.7)
            )
    }
}

struct StatusChip: View {
    let status: Int
    var text: String? = nil
    @Environment(\.palette) private var p
    var body: some View {
        if status >= 1 && status <= 5 {
            Text(text ?? ProfileListStatus(rawValue: status)?.title ?? "")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(p.statusTextColor(status))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(p.statusColor(status)))
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for sv in subviews {
            let size = sv.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = bounds.width
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for sv in subviews {
            let size = sv.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            sv.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

struct ExpandableText: View {
    let text: String
    var collapsedLines: Int = 5
    @Environment(\.palette) private var p
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
                .font(.system(size: 14))
                .foregroundColor(p.textPrimary)
                .lineSpacing(3)
                .lineLimit(expanded ? nil : collapsedLines)
                .fixedSize(horizontal: false, vertical: true)
            if text.count > 180 {
                Button(expanded ? "Свернуть" : "Читать далее") {
                    withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(p.accent)
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Release cards

struct ReleaseCard: View {
    let release: Release
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                Color.clear
                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                    .overlay(RemoteImage(url: release.image))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                if release.profileListStatus != 0 {
                    StatusChip(status: release.profileListStatus)
                        .padding(6)
                } else if release.episodesLabel.isEmpty && release.statusId == 3 {
                    Text("Анонс")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Color(hex: 0x8E3B9A)))
                        .padding(6)
                }
                if release.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Color(hex: 0xFFD468))
                        .padding(6)
                        .background(Circle().fill(Color.black.opacity(0.45)))
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .allowsHitTesting(false)
                }
            }
            Text(release.title)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(p.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            HStack(spacing: 4) {
                Image(systemName: "star.fill")
                    .font(.system(size: 9))
                    .foregroundColor(Color(hex: 0xFFC93C))
                Text(String(format: "%.2f", release.grade))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(p.textSecondary)
                if !release.episodesLabel.isEmpty {
                    Text("· \(release.episodesLabel) эп.")
                        .font(.system(size: 11))
                        .foregroundColor(p.textTertiary)
                        .lineLimit(1)
                }
            }
        }
        .contentShape(Rectangle())
    }
}

struct ReleaseRow: View {
    let release: Release
    @Environment(\.palette) private var p

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack(alignment: .topLeading) {
                RemoteImage(url: release.image)
                    .frame(width: 92, height: 138)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                if release.profileListStatus != 0 {
                    StatusChip(status: release.profileListStatus).padding(5)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(release.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(p.textPrimary)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Image(systemName: "star.fill").font(.system(size: 10)).foregroundColor(Color(hex: 0xFFC93C))
                    Text(String(format: "%.2f", release.grade)).font(.system(size: 12, weight: .semibold)).foregroundColor(p.textSecondary)
                    if !release.categoryName.isEmpty {
                        Text("· \(release.categoryName)").font(.system(size: 12)).foregroundColor(p.textTertiary).lineLimit(1)
                    }
                    if !release.year.isEmpty {
                        Text("· \(release.year)").font(.system(size: 12)).foregroundColor(p.textTertiary)
                    }
                }
                if !release.episodesLabel.isEmpty {
                    Text("\(release.episodesLabel) эп.").font(.system(size: 12)).foregroundColor(p.textSecondary)
                }
                if !release.genresText.isEmpty {
                    Text(release.genresText)
                        .font(.system(size: 12))
                        .foregroundColor(p.textTertiary)
                        .lineLimit(2)
                }
                if let note = release.note, !note.isEmpty {
                    Text(note).font(.system(size: 11, weight: .medium)).foregroundColor(p.brandPink).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

struct ReleaseGrid: View {
    let releases: [Release]
    @Environment(\.palette) private var p
    @AppStorage("view_type") private var viewType = 1 // 0 list, 1 grid
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        if viewType == 0 {
            LazyVStack(spacing: 2) {
                ForEach(releases) { r in
                    NavigationLink(value: Route.release(r.id)) {
                        ReleaseRow(release: r)
                    }
                    .buttonStyle(.plain)
                    Divider().background(p.separator)
                }
            }
        } else {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                ForEach(releases) { r in
                    NavigationLink(value: Route.release(r.id)) {
                        ReleaseCard(release: r)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Toast, share, misc

struct ToastView: View {
    let text: String
    @Environment(\.palette) private var p
    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(p.textPrimary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(p.secondaryBg, in: Capsule())
            .overlay(Capsule().stroke(p.separator, lineWidth: 0.6))
            .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
            .padding(.horizontal, 24)
            .padding(.bottom, 96)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

struct ErrorBanner: View {
    let message: String
    @Environment(\.palette) private var p
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill")
            Text(message).font(.system(size: 13))
            Spacer(minLength: 0)
        }
        .foregroundColor(p.danger)
        .padding(12)
        .background(p.dangerBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct ShareSheetItem: Identifiable {
    let id = UUID()
    let text: String
    let url: URL?
    var items: [Any] {
        var result: [Any] = []
        if !text.isEmpty { result.append(text) }
        if let url { result.append(url) }
        return result
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct WebSheet: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    var body: some View {
        NavigationStack {
            SafariView(url: url).ignoresSafeArea()
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Закрыть") { dismiss() }
                    }
                }
                .toolbarBackground(p.bg, for: .navigationBar)
        }
    }
}

import SafariServices

struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.preferredControlTintColor = UIColor(Color(hex: 0xF04E5C))
        return vc
    }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

struct DividerLine: View {
    var body: some View {
        Rectangle().fill(Color.white.opacity(0.08)).frame(height: 8)
    }
}

struct CollectionCardView: View {
    let collection: Collection
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                RemoteImage(url: collection.image)
                    .frame(maxWidth: .infinity)
                    .frame(height: 112)
                    .background(p.secondaryBg)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(p.separator, lineWidth: 0.6)
                    )
                VStack(alignment: .trailing, spacing: 4) {
                    if collection.isPrivate {
                        Label("Приватная", systemImage: "lock.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.55)))
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        if collection.favoritesCount > 0 {
                            Label("\(collection.favoritesCount)", systemImage: "heart.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(Color(hex: 0xFFD468))
                        }
                        if collection.commentCount > 0 {
                            Label("\(collection.commentCount)", systemImage: "bubble.right.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(.white)
                        }
                    }
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                }
                .padding(6)
            }
            Text(collection.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(p.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            HStack(spacing: 5) {
                AvatarView(url: collection.creator?.avatar ?? "", size: 16)
                Text(collection.creator?.login ?? "")
                    .font(.system(size: 11))
                    .foregroundColor(p.textSecondary)
                    .lineLimit(1)
            }
            Text("\(collection.releaseCount) релизов")
                .font(.system(size: 11))
                .foregroundColor(p.textTertiary)
        }
        .contentShape(Rectangle())
    }
}

struct NeedAuthPane: View {
    var title: String = "Нужна авторизация"
    var message: String = "Войдите или зарегистрируйтесь, чтобы открыть этот раздел."
    var buttonTitle: String = "Войти"
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.circle")
                .font(.system(size: 46))
                .foregroundColor(p.textTertiary)
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(p.textPrimary)
            Text(message)
                .font(.system(size: 14))
                .foregroundColor(p.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            Button(buttonTitle) {
                session.authReason = nil
                session.authPresented = true
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Standardized icon button used in headers.
struct IconButton: View {
    let systemName: String
    var size: CGFloat = 20
    var badge: Int = 0
    var action: () -> Void
    @Environment(\.palette) private var p

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: systemName)
                    .font(.system(size: size, weight: .medium))
                    .foregroundColor(p.textPrimary)
                    .frame(width: 40, height: 40)
                if badge > 0 {
                    Text(badge > 99 ? "99+" : "\(badge)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(Capsule().fill(Color(hex: 0xF04E5C)))
                        .offset(x: 2, y: -1)
                }
            }
        }
        .buttonStyle(PressableStyle())
    }
}
