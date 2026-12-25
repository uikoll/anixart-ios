import SwiftUI
import PhotosUI

extension APIClient {
    func editorResponse(_ json: JSON, messages: [Int: String]) throws -> JSON {
        let code = json.int("code")
        if let message = messages[code] { throw APIError.server(code: code, message: message) }
        return try check(json)
    }
}

func editorJPEG(_ item: PhotosPickerItem) async throws -> Data {
    guard let data = try await item.loadTransferable(type: Data.self),
          let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else {
        throw APIError.server(code: -1, message: "Не удалось открыть изображение")
    }
    let factor = min(1, 2048 / max(image.size.width, image.size.height))
    let size = CGSize(width: image.size.width * factor, height: image.size.height * factor)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let normalized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
        image.draw(in: CGRect(origin: .zero, size: size))
    }
    guard let jpeg = normalized.jpegData(compressionQuality: 0.88) else { throw APIError.badResponse }
    return jpeg
}

struct ChannelEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @EnvironmentObject private var session: Session
    @State private var channel: Channel?
    @State private var title: String
    @State private var details: String
    @State private var comments: Bool
    @State private var suggestions: Bool
    @State private var widget: Bool
    @State private var sort: Int
    @State private var period: Int
    @State private var count: Int
    @State private var avatar: PhotosPickerItem?
    @State private var cover: PhotosPickerItem?
    @State private var removeCover = false
    @State private var busy = false
    @State private var error: String?
    @State private var confirmDelete = false
    let onChange: (Channel?) -> Void

    init(channel: Channel? = nil, onChange: @escaping (Channel?) -> Void) {
        self.onChange = onChange
        _channel = State(initialValue: channel)
        _title = State(initialValue: channel?.title ?? "")
        _details = State(initialValue: channel?.description ?? "")
        _comments = State(initialValue: channel?.isCommentingEnabled ?? true)
        _suggestions = State(initialValue: channel?.isSuggestionEnabled ?? false)
        _widget = State(initialValue: channel?.raw.bool("is_episode_channel_widget_enabled") ?? false)
        _sort = State(initialValue: channel?.raw.int("episode_channel_widget_sort") ?? 0)
        _period = State(initialValue: channel?.raw.int("episode_channel_widget_popularity_period", 2) ?? 2)
        _count = State(initialValue: channel?.raw.int("episode_channel_widget_article_count", 4) ?? 4)
    }

    private var name: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { (5...60).contains(name.count) && details.count <= 1000 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название", text: $title)
                    TextField("Описание", text: $details, axis: .vertical).lineLimit(3...10)
                } footer: {
                    Text("Название от 5 до 60 символов · Описание \(details.count)/1000")
                }
                if channel == nil || channel?.isCreator == true {
                    Section {
                        PhotosPicker(selection: $avatar, matching: .images) {
                            Label(avatar == nil ? "Выбрать аватар" : "Аватар выбран", systemImage: "person.crop.circle")
                        }
                        PhotosPicker(selection: $cover, matching: .images) {
                            Label(cover == nil ? "Выбрать обложку" : "Обложка выбрана", systemImage: "photo")
                        }
                        .onChange(of: cover) { if $0 != nil { removeCover = false } }
                        if !(channel?.cover.isEmpty ?? true) {
                            Toggle("Удалить обложку", isOn: $removeCover)
                                .onChange(of: removeCover) { if $0 { cover = nil } }
                        }
                    }
                }
                Section {
                    Toggle("Комментарии", isOn: $comments)
                    Toggle("Предложения от читателей", isOn: $suggestions)
                }
                if channel?.raw.bool("is_linked_to_type") == true {
                    Section("Виджет в озвучке") {
                        Toggle("Показывать записи", isOn: $widget)
                        if widget {
                            Picker("Порядок", selection: $sort) {
                                Text("По времени").tag(0)
                                Text("По популярности").tag(1)
                            }
                            if sort == 1 {
                                Picker("Период", selection: $period) {
                                    Text("Сутки").tag(0)
                                    Text("3 дня").tag(1)
                                    Text("Неделя").tag(2)
                                }
                            }
                            Stepper("Записей · \(count)", value: $count, in: 2...4)
                        }
                    }
                }
                if let error { Text(error).foregroundColor(p.danger) }
                if let channel, channel.isCreator && !channel.isBlog {
                    Button("Удалить канал", role: .destructive) { confirmDelete = true }
                        .alert("Удалить «\(channel.title)» навсегда?", isPresented: $confirmDelete) {
                            Button("Удалить навсегда", role: .destructive) { Task { await delete(channel.id) } }
                            Button("Отмена", role: .cancel) {}
                        } message: { Text("Восстановить канал и записи после удаления не получится.") }
                }
            }
            .scrollContentBackground(.hidden).background(p.bg)
            .disabled(busy)
            .navigationTitle(channel == nil ? "Новый канал" : "Изменить канал")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() }
                    else { Button("Сохранить") { Task { await save() } }.disabled(!valid) }
                }
            }
        }
        .interactiveDismissDisabled(busy)
    }

    @MainActor private func save() async {
        guard !busy, valid, session.isAuthorized else { return }
        busy = true
        defer { busy = false }
        let api = APIClient.shared
        var body: [String: JSON] = [
            "title": .string(name), "description": .string(details),
            "is_commenting_enabled": .bool(comments), "is_article_suggestion_enabled": .bool(suggestions)
        ]
        if channel?.raw.bool("is_linked_to_type") == true {
            body["is_episode_channel_widget_enabled"] = .bool(widget)
            body["episode_channel_widget_sort"] = .num(sort)
            body["episode_channel_widget_popularity_period"] = .num(period)
            body["episode_channel_widget_article_count"] = .num(count)
        }
        var saved = false
        do {
            let path = channel.map { "channel/edit/\($0.id)" } ?? "channel/create"
            let result = try await api.post(path, body: .object(body))
            let response = try api.editorResponse(result, messages: [
                2: "Проверьте название", 3: "Проверьте описание", 4: "Достигнут лимит каналов",
                5: "Канал не найден", 6: "Нет прав для редактирования", 7: "Создатель канала заблокирован"
            ])
            let updated = response["channel"].int("id") > 0 ? Channel(response["channel"]) : channel
            guard let updated else { throw APIError.badResponse }
            // Keep the new id on a failed upload so a retry never creates a duplicate.
            channel = updated
            saved = true
            onChange(updated)
            if let avatar {
                let jpeg = try await editorJPEG(avatar)
                _ = try api.check(try await api.upload("channel/avatar/upload/\(updated.id)", data: jpeg))
                self.avatar = nil
            }
            if let cover {
                let jpeg = try await editorJPEG(cover)
                _ = try api.check(try await api.upload("channel/cover/upload/\(updated.id)", data: jpeg))
                self.cover = nil
            } else if removeCover {
                _ = try await api.postOK("channel/cover/delete/\(updated.id)")
                removeCover = false
            }
            dismiss()
        } catch {
            self.error = (saved ? "Канал сохранён. Не удалось обновить изображение. " : "") + errorMessage(error)
        }
    }

    @MainActor private func delete(_ id: Int) async {
        guard !busy, session.isAuthorized else { return }
        busy = true
        defer { busy = false }
        do {
            let api = APIClient.shared
            _ = try api.editorResponse(try await api.post("channel/delete/\(id)"), messages: [2: "Канал не найден", 3: "Удалить канал может только создатель"])
            onChange(nil)
            dismiss()
        } catch { self.error = errorMessage(error) }
    }
}
