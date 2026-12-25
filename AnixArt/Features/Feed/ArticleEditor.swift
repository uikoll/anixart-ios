import SwiftUI
import PhotosUI

struct ArticleEditor: View {
    let source: Channel?
    var article: Article? = nil
    var suggestion = false
    var repost: Article? = nil
    var onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @EnvironmentObject private var session: Session
    @State private var choices: [Channel] = []
    @State private var selected: Channel?
    @State private var loading = false
    @State private var problem: String?
    @State private var askCreateBlog = false

    var body: some View {
        NavigationStack {
            Group {
                if let channel = source ?? selected {
                    PostComposer(channel: channel, article: article, suggestion: suggestion, repost: repost,
                                 profileID: session.profileId, onSaved: onSaved)
                } else {
                    chooser.navigationTitle("Куда опубликовать?")
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
                        }
                        .task { await loadChannels() }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var chooser: some View {
        List {
            if loading { ProgressView() }
            if let problem {
                Text(problem).foregroundColor(p.danger)
                Button("Обновить список") { Task { await loadChannels() } }
            } else if !loading {
                ForEach(choices) { channel in
                    Button { selected = channel } label: {
                        HStack {
                            AvatarView(url: channel.avatar, size: 36)
                            Text(channel.title).foregroundColor(p.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right").foregroundColor(p.textTertiary)
                        }
                    }
                }
                if !choices.contains(where: { $0.isBlog }) {
                    Button("Создать личный блог") { askCreateBlog = true }
                        .alert("Создать блог в профиле?", isPresented: $askCreateBlog) {
                            Button("Создать") { Task { await loadChannels(createBlog: true) } }
                            Button("Отмена", role: .cancel) {}
                        }
                }
            }
        }
        .scrollContentBackground(.hidden).background(p.bg)
    }

    @MainActor private func loadChannels(createBlog: Bool = false) async {
        guard session.isAuthorized, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let api = APIClient.shared
            problem = nil
            if createBlog {
                let response = try await api.post("channel/blog/create")
                _ = try api.editorResponse(response, messages: [2: "Недостаточно репутации для создания блога"])
                if response["channel"].int("id") > 0 { selected = Channel(response["channel"]); return }
            }
            let response = try await api.getOK("channel/editor/available/all", query: ["only_subscribed": "false"])
            choices = response.arr("channels").filter { $0.int("id") > 0 }.map { Channel($0) }
        } catch { problem = errorMessage(error) }
    }
}

private struct PostComposer: View {
    let channel: Channel
    let article: Article?
    let suggestion: Bool
    let repost: Article?
    let profileID: Int
    let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var p
    @EnvironmentObject private var session: Session
    @State private var draft = ArticleDraft(article: nil, repost: false)
    @State private var preview = false
    @State private var mediaToken = ""
    @State private var limits: JSON = [:]
    @State private var ready = false
    @State private var busy = false
    @State private var initialized = false
    @State private var problem: String?
    @State private var photo: PhotosPickerItem?
    @State private var askLink = false
    @State private var link = ""
    @State private var confirmReset = false
    @State private var draftConflict = false
    @State private var restored = false
    @State private var success = false
    @State private var baseline: ArticleDraft?

    private var repostID: Int? { repost?.id ?? article?.repostArticleRaw.optInt("id") }
    private var key: String {
        "post.v1.\(profileID).\(channel.id).\(article?.id ?? 0).\(repostID ?? 0).\(suggestion)"
    }
    private var canPublish: Bool {
        guard ready, !busy, profileID == session.profileId, session.isAuthorized else { return false }
        return (!draft.blocks.isEmpty || repostID != nil) && draft.blocks.count <= limits.int("max_block_count", .max)
            && draft.blocks.allSatisfy { $0.valid(limits) }
    }
    private var action: String {
        if article != nil { return "Сохранить" }
        return suggestion ? "Предложить" : "Опубликовать"
    }

    var body: some View {
        List {
            Section {
                Label(channel.title, systemImage: suggestion ? "envelope" : "megaphone")
                if let repostID {
                    Label(repost?.titleText ?? "Запись №\(repostID)", systemImage: "arrow.2.squarepath").lineLimit(3)
                }
                if restored { Text("Восстановлен черновик").font(.footnote).foregroundColor(p.textSecondary) }
                if !suggestion && !channel.isBlog {
                    Toggle("Подписать запись", isOn: $draft.signed).disabled(preview || busy)
                }
            }
            if let problem {
                Text(problem).foregroundColor(p.danger)
                if !ready { Button("Повторить") { Task { await prepare() } }.disabled(busy) }
            }
            if preview {
                ArticleBody(blocks: draft.blocks.map { ArticleBlock($0.encoded) })
            } else {
                Section {
                    ForEach($draft.blocks) { $block in
                        PostBlockRow(block: $block, limits: limits)
                    }
                    .onDelete { draft.blocks.remove(atOffsets: $0) }
                    .onMove { draft.blocks.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text("Меняйте порядок блоков кнопкой «Править». Для удаления смахните блок влево. Черновик сохраняется на этом устройстве.")
                }
                .disabled(busy)
                insertSection
                Button("Сбросить черновик", role: .destructive) { confirmReset = true }
                    .disabled(busy)
                    .alert("Вернуть исходное содержимое?", isPresented: $confirmReset) {
                        Button("Сбросить", role: .destructive) {
                            resetDraft()
                            baseline = draft
                            UserDefaults.standard.removeObject(forKey: key)
                        }
                        Button("Отмена", role: .cancel) {}
                    }
            }
        }
        .scrollContentBackground(.hidden).background(p.bg)
        .navigationTitle(preview ? "Предпросмотр" : (article == nil ? "Новая запись" : "Изменить запись"))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(preview ? "Назад" : "Закрыть") { if preview { preview = false } else { dismiss() } }.disabled(busy)
            }
            ToolbarItem(placement: .confirmationAction) {
                if busy { ProgressView() }
                else if preview { Button(action) { Task { await publish() } }.disabled(!canPublish) }
                else { Button("Далее") { preview = true }.disabled(!canPublish) }
            }
            ToolbarItem(placement: .bottomBar) { if !preview { EditButton().disabled(busy) } }
        }
        .interactiveDismissDisabled(busy)
        .task {
            if !initialized {
                resetDraft()
                if let data = UserDefaults.standard.data(forKey: key),
                   let saved = try? JSONDecoder().decode(ArticleDraft.self, from: data) {
                    if saved.revision == draft.revision { draft = saved; restored = true }
                    else { draftConflict = true }
                }
                baseline = draft
                initialized = true
            }
            await prepare()
        }
        .onChange(of: draft) { value in
            // Only user edits differ from the untouched baseline; opening the editor must not create a draft.
            guard initialized && !success && !draftConflict else { return }
            if value != baseline {
                UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        .alert("На сервере запись изменилась", isPresented: $draftConflict) {
            Button("Открыть черновик") {
                if let data = UserDefaults.standard.data(forKey: key),
                   let saved = try? JSONDecoder().decode(ArticleDraft.self, from: data) {
                    draft.blocks = saved.blocks
                    draft.signed = saved.signed
                    restored = true
                }
            }
            Button("Удалить черновик", role: .destructive) { UserDefaults.standard.removeObject(forKey: key) }
        }
    }

    private var insertSection: some View {
        Section {
            Menu {
                Button("Абзац") { draft.blocks.append(PostBlock("paragraph")) }
                Button("Заголовок") { draft.blocks.append(PostBlock("header")) }
                Button("Цитата") { draft.blocks.append(PostBlock("quote")) }
                Button("Список") { draft.blocks.append(PostBlock("list")) }
                Button("Разделитель") { draft.blocks.append(PostBlock("delimiter")) }
            } label: { Label("Добавить блок", systemImage: "plus.circle") }
            if !mediaToken.isEmpty {
                PhotosPicker(selection: $photo, matching: .images) { Label("Фотография", systemImage: "photo") }
                    .onChange(of: photo) { item in
                        if let item { Task { await attach(item: item) } }
                    }
                Button { link = ""; askLink = true } label: { Label("Вставить ссылку", systemImage: "link") }
                    .alert("Ссылка на публикацию или видео", isPresented: $askLink) {
                        TextField("https://", text: $link).keyboardType(.URL).textInputAutocapitalization(.never)
                        Button("Вставить") { Task { await attach(link: link.trimmedPostText) } }
                        Button("Отмена", role: .cancel) {}
                    }
            }
        }
        .disabled(busy || draft.blocks.count >= limits.int("max_block_count", .max))
    }

    private func resetDraft() {
        draft = ArticleDraft(article: article, repost: repostID != nil)
        restored = false
    }

    @MainActor private func prepare() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let api = APIClient.shared
            let result = try await api.get("channel/\(channel.id)/editor/available", query: [
                "is_suggestion": String(suggestion), "is_edit_mode": String(article != nil)
            ])
            let j = try api.editorResponse(result, messages: [
                2: "Публикации временно отключены", 3: "Лимит публикаций исчерпан", 4: "Канал не найден",
                5: "Недостаточно прав", 6: "Автор канала заблокирован", 7: "Сначала создайте блог"
            ])
            mediaToken = j.str("media_upload_token")
            limits = j["limits"]
            ready = true
            problem = nil
        } catch { problem = errorMessage(error) }
    }

    /// Short-lived upload token expired (401 from the editor service): ask the API for a fresh one.
    @MainActor private func refreshMediaToken() async -> Bool {
        let api = APIClient.shared
        guard let result = try? await api.get("channel/\(channel.id)/editor/available", query: [
            "is_suggestion": String(suggestion), "is_edit_mode": String(article != nil)
        ]) else { return false }
        guard let j = try? api.editorResponse(result, messages: [:]) else { return false }
        mediaToken = j.str("media_upload_token")
        if j["limits"].objectValue != nil { limits = j["limits"] }
        return !mediaToken.isEmpty
    }

    @MainActor private func attach(item: PhotosPickerItem? = nil, link: String? = nil) async {
        guard !busy else { return }
        busy = true
        defer { busy = false; photo = nil }
        do {
            var jpeg: Data?
            if let item { jpeg = try await editorJPEG(item) }
            do {
                let block = try await EditorContent.fetch(token: mediaToken, jpeg: jpeg, link: link)
                draft.blocks.append(block)
            } catch APIError.unauthorized {
                guard await refreshMediaToken() else {
                    throw APIError.server(code: -1, message: "Сессия загрузки истекла. Откройте редактор заново.")
                }
                let block = try await EditorContent.fetch(token: mediaToken, jpeg: jpeg, link: link)
                draft.blocks.append(block)
            }
            problem = nil
        } catch { problem = errorMessage(error) }
    }

    @MainActor private func publish() async {
        guard canPublish else { return }
        busy = true
        defer { busy = false }
        do {
            try await draft.publish(channel: channel.id, article: article?.id, suggestion: suggestion, repostId: repostID)
            success = true
            UserDefaults.standard.removeObject(forKey: key)
            onSaved()
            dismiss()
        } catch { problem = errorMessage(error) }
    }
}

private struct PostBlockRow: View {
    @Binding var block: PostBlock
    let limits: JSON
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch block.type {
            case "paragraph", "quote", "header", "list":
                let names = ["paragraph": "Абзац", "quote": "Цитата", "header": "Заголовок", "list": "Список"]
                Text(names[block.type] ?? block.type).font(.caption.weight(.medium)).foregroundColor(p.textSecondary)
                TextField(block.type == "list" ? "Каждый пункт с новой строки" : "Введите текст", text: $block.text, axis: .vertical)
                    .font(block.type == "header" ? .headline : .body).lineLimit(1...15)
                if block.type == "quote" { TextField("Автор цитаты", text: $block.caption) }
                if block.type == "list" { Toggle("Нумерация", isOn: $block.ordered) }
            case "delimiter": Label("Разделитель", systemImage: "minus").font(.caption)
            default: ArticleBody(blocks: [ArticleBlock(block.encoded)])
            }
            if !block.valid(limits) {
                Text(block.type == "unsupported" ? "Этот тип блока нельзя изменить" : "Заполните блок или сократите текст")
                    .font(.footnote).foregroundColor(p.danger)
            }
        }
    }
}
