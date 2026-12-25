// language: Swift 5.9, file: Feeds.swift, target: iOS 16+
import Foundation
import SwiftUI

func errorMessage(_ error: Error) -> String {
    if let api = error as? APIError { return api.errorDescription ?? "Произошла ошибка" }
    return "Произошла ошибка"
}

/// Generic paginated loader. The API does not return reliable page counters,
/// so "has more" is derived from a full-size page and an empty next page stops the list.
@MainActor
final class PagedFeed<Item: Identifiable & Hashable>: ObservableObject {
    @Published private(set) var items: [Item] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var error: String?
    @Published private(set) var hasMore = true
    @Published private(set) var loadedOnce = false

    private var page = 0
    private var generation = 0
    let source: (Int) async throws -> PageResult<Item>

    init(source: @escaping (Int) async throws -> PageResult<Item>) {
        self.source = source
    }

    func loadFirstIfNeeded() async {
        guard !loadedOnce, !isLoading else { return }
        await reload()
    }

    func reload() async {
        generation += 1
        let gen = generation
        isLoadingMore = false
        isLoading = true
        error = nil
        do {
            let r = try await source(0)
            guard gen == generation else { return }
            var ids = Set<Item.ID>()
            items = r.items.filter { ids.insert($0.id).inserted }
            page = 0
            hasMore = r.hasMore && !r.items.isEmpty
            loadedOnce = true
            isLoading = false
        } catch let err {
            guard gen == generation else { return }
            isLoading = false
            guard !Task.isCancelled else { return }
            loadedOnce = true
            if case APIError.unauthorized = err {
                error = "Требуется авторизация"
            } else {
                error = errorMessage(err)
            }
        }
    }

    func loadMoreIfNeeded(current: Item) async {
        guard let last = items.last, last.id == current.id else { return }
        await loadMore()
    }

    func loadMore() async {
        guard hasMore, !isLoading, !isLoadingMore, !items.isEmpty else { return }
        isLoadingMore = true
        let next = page + 1
        let gen = generation
        do {
            let r = try await source(next)
            guard gen == generation else { return }
            var existing = Set(items.map { $0.id })
            let fresh = r.items.filter { existing.insert($0.id).inserted }
            items.append(contentsOf: fresh)
            page = next
            hasMore = r.hasMore && !fresh.isEmpty
            error = nil
            isLoadingMore = false
        } catch let err {
            guard gen == generation else { return }
            isLoadingMore = false
            if !Task.isCancelled { error = errorMessage(err) }
        }
    }

    func replace(_ newItems: [Item]) {
        items = newItems
    }

    func remove(where predicate: (Item) -> Bool) {
        items.removeAll(where: predicate)
    }

    func update(_ item: Item) {
        if let i = items.firstIndex(where: { $0.id == item.id }) {
            items[i] = item
        }
    }
}

/// Reusable infinite-scroll footer indicator.
struct LoadingMoreRow: View {
    let isLoading: Bool
    @Environment(\.palette) private var p

    var body: some View {
        Group {
            if isLoading {
                HStack(spacing: 8) {
                    ProgressView().tint(p.accent)
                    Text("Загрузка...").font(.system(size: 13)).foregroundColor(p.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            } else {
                Color.clear.frame(height: 8)
            }
        }
    }
}
