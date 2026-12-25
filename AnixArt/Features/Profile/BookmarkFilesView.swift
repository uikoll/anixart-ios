// language: Swift 5.9, file: BookmarkFilesView.swift, target: iOS 16+
import SwiftUI
import UniformTypeIdentifiers

/// Export bookmarks to CSV / TXT / JSON and import them back from a JSON / CSV-like text.
struct BookmarkFilesView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p

    @State private var mode = 0 // 0 export, 1 import

    // export
    @State private var selectedLists: Set<Int> = [1, 2, 3, 4, 5]
    @State private var format = 0 // 0 CSV, 1 TXT, 2 JSON
    @State private var exporting = false
    @State private var exportError: String?
    @State private var exportFile: ShareItem?

    // import
    @State private var importerName = "Anixart"
    @State private var importText = ""
    @State private var importing = false
    @State private var importError: String?
    @State private var importResult: String?
    @State private var showFileImporter = false

    private struct ShareItem: Identifiable {
        let id = UUID()
        let url: URL
    }

    private let listOptions: [(id: Int, title: String)] = [
        (0, "Избранное"), (1, "Смотрю"), (2, "В планах"), (3, "Просмотрено"), (4, "Отложено"), (5, "Брошено")
    ]

    var body: some View {
        VStack(spacing: 0) {
            Picker("Режим", selection: $mode) {
                Text("Экспорт").tag(0)
                Text("Импорт").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            if mode == 0 {
                exportView
            } else {
                importView
            }
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Закладки в файлы")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $exportFile) { item in
            ShareSheet(items: [item.url])
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.json, .plainText, .commaSeparatedText]) { result in
            switch result {
            case .success(let url):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url), data.count <= 8 * 1024 * 1024 {
                    importText = String(decoding: data, as: UTF8.self)
                    importError = nil
                } else {
                    importError = "Не удалось прочитать файл (максимум 8 МБ)"
                }
            case .failure:
                importError = "Не удалось выбрать файл"
            }
        }
    }

    // MARK: export

    private var exportView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Списки для экспорта")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(p.textSecondary)
                VStack(spacing: 0) {
                    ForEach(Array(listOptions.enumerated()), id: \.offset) { idx, item in
                        HStack(spacing: 10) {
                            Image(systemName: selectedLists.contains(item.id) ? "checkmark.square.fill" : "square")
                                .font(.system(size: 19))
                                .foregroundColor(selectedLists.contains(item.id) ? p.accent : p.textTertiary)
                            Text(item.title).font(.system(size: 15)).foregroundColor(p.textPrimary)
                            Spacer()
                        }
                        .padding(.horizontal, 12).frame(height: 46)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if selectedLists.contains(item.id) { selectedLists.remove(item.id) }
                            else { selectedLists.insert(item.id) }
                        }
                        if idx < listOptions.count - 1 {
                            Divider().background(p.separator).padding(.leading, 40)
                        }
                    }
                }
                .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                Text("Формат файла")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(p.textSecondary)
                Picker("Формат", selection: $format) {
                    Text("CSV").tag(0)
                    Text("TXT").tag(1)
                    Text("JSON").tag(2)
                }
                .pickerStyle(.segmented)

                Text(formatHint)
                    .font(.system(size: 12))
                    .foregroundColor(p.textTertiary)

                if let exportError {
                    ErrorBanner(message: exportError)
                }

                Button {
                    Task { await export() }
                } label: {
                    if exporting { ProgressView().tint(p.onAccent) } else { Text("Экспортировать") }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(exporting || selectedLists.isEmpty)
                .opacity(selectedLists.isEmpty ? 0.55 : 1)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            }
            .padding(16)
        }
    }

    private var formatHint: String {
        switch format {
        case 0: return "CSV с колонками: id, название, оригинальное название, год, категория, статус, оценка. Открывается в Excel и таблицах."
        case 1: return "TXT: по одной строке на релиз — «Название (год) · оценка»."
        default: return "JSON можно загрузить обратно в этом же разделе («Импорт»)."
        }
    }

    private func export() async {
        guard !exporting, !selectedLists.isEmpty else { return }
        exporting = true
        exportError = nil
        do {
            let lists = Array(selectedLists).sorted()
            let releases = try await APIClient.shared.exportBookmarks(lists: lists)
            let stamp = formatDate(Int(Date().timeIntervalSince1970), "yyyy-MM-dd")
            let filename: String
            let text: String
            switch format {
            case 0:
                filename = "anixart-bookmarks-\(stamp).csv"
                text = buildCSV(releases)
            case 1:
                filename = "anixart-bookmarks-\(stamp).txt"
                text = buildTXT(releases)
            default:
                filename = "anixart-bookmarks-\(stamp).json"
                text = buildJSON(releases)
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
            var data = Data(text.utf8)
            if format == 0 { data.insert(contentsOf: [0xEF, 0xBB, 0xBF] as [UInt8], at: 0) } // UTF-8 BOM for Excel
            try data.write(to: url, options: .atomic)
            await MainActor.run {
                exporting = false
                exportFile = ShareItem(url: url)
                session.showToast("Экспортировано релизов: \(releases.count)")
            }
        } catch {
            await MainActor.run {
                exporting = false
                exportError = errorMessage(error)
            }
        }
    }

    private func statusTitle(_ release: Release) -> String {
        if release.isFavorite { return "Избранное" }
        return ProfileListStatus(rawValue: release.profileListStatus)?.title ?? ""
    }

    private func buildCSV(_ releases: [Release]) -> String {
        func esc(_ s: String) -> String {
            let needs = s.contains(",") || s.contains("\"") || s.contains("\n") || s.contains("\r")
            return needs ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        }
        var lines = ["id,title,title_original,year,category,status,grade,your_vote"]
        for r in releases {
            lines.append([
                "\(r.id)", esc(r.title), esc(r.titleOriginal), esc(r.year), esc(r.categoryName),
                esc(statusTitle(r)), String(format: "%.2f", r.grade), "\(r.yourVote)"
            ].joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    private func buildTXT(_ releases: [Release]) -> String {
        releases.map { r in
            var line = r.title
            if !r.year.isEmpty { line += " (\(r.year))" }
            if r.grade > 0 { line += String(format: " · оценка %.2f", r.grade) }
            let st = statusTitle(r)
            if !st.isEmpty { line += " · \(st)" }
            return line
        }.joined(separator: "\n") + "\n"
    }

    private func buildJSON(_ releases: [Release]) -> String {
        var lists: [String: [Int]] = ["watching": [], "plans": [], "completed": [], "holdOn": [], "dropped": []]
        var items: [[String: Any]] = []
        for r in releases {
            switch r.profileListStatus {
            case 1: lists["watching"]?.append(r.id)
            case 2: lists["plans"]?.append(r.id)
            case 3: lists["completed"]?.append(r.id)
            case 4: lists["holdOn"]?.append(r.id)
            case 5: lists["dropped"]?.append(r.id)
            default: break
            }
            items.append([
                "id": r.id, "title": r.title, "title_original": r.titleOriginal, "year": r.year,
                "status": r.profileListStatus, "is_favorite": r.isFavorite,
                "grade": r.grade, "your_vote": r.yourVote
            ])
        }
        let root: [String: Any] = [
            "app": "Anixart iOS",
            "exported_at": Int(Date().timeIntervalSince1970),
            "watching": lists["watching"] ?? [], "plans": lists["plans"] ?? [],
            "completed": lists["completed"] ?? [], "holdOn": lists["holdOn"] ?? [],
            "dropped": lists["dropped"] ?? [],
            "releases": items
        ]
        if let data = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]),
           let s = String(data: data, encoding: .utf8) {
            return s
        }
        return "{}"
    }

    // MARK: import

    private var importView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Вставьте JSON (например, из экспорта или Shikimori-конвертера) или выберите файл. Поддерживаются списки id по категориям: watching, plans, completed, holdOn, dropped; массив id попадёт в «Смотрю».")
                    .font(.system(size: 12))
                    .foregroundColor(p.textSecondary)
                TextField("Название импортёра", text: $importerName)
                    .textFieldStyle(AnixTextFieldStyle())
                TextEditor(text: $importText)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(p.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(minHeight: 180)
                    .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        if importText.isEmpty {
                            Text("{\"watching\":[12345],\"completed\":[67890]}")
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(p.textTertiary)
                                .padding(.horizontal, 15).padding(.vertical, 18)
                                .allowsHitTesting(false)
                        }
                    }
                HStack(spacing: 10) {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Выбрать файл", systemImage: "folder")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(p.accent)
                            .padding(.horizontal, 14).frame(height: 40)
                            .background(Capsule().fill(p.accentSoft))
                    }
                    .buttonStyle(.plain)
                    Button {
                        importText = ""
                        importError = nil
                        importResult = nil
                    } label: {
                        Label("Очистить", systemImage: "xmark")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(p.textSecondary)
                            .padding(.horizontal, 14).frame(height: 40)
                            .background(Capsule().fill(p.secondaryBg))
                    }
                    .buttonStyle(.plain)
                }
                if let importError { ErrorBanner(message: importError) }
                if let importResult {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle.fill").foregroundColor(p.accent)
                        Text(importResult).font(.system(size: 13)).foregroundColor(p.textPrimary)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(p.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                Button {
                    Task { await runImport() }
                } label: {
                    if importing { ProgressView().tint(p.onAccent) } else { Text("Импортировать") }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(importing || importText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(importText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.55 : 1)
                .frame(maxWidth: .infinity)
            }
            .padding(16)
        }
    }

    private struct ImportPayload {
        var watching: [Int] = []
        var plans: [Int] = []
        var completed: [Int] = []
        var holdOn: [Int] = []
        var dropped: [Int] = []
        var total: Int { watching.count + plans.count + completed.count + holdOn.count + dropped.count }
    }

    private func parseImport(_ raw: String) -> ImportPayload? {
        var payload = ImportPayload()
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let data = text.data(using: .utf8), let j = try? JSON.parse(data) {
            if let obj = j.objectValue {
                func ids(_ keys: [String]) -> [Int] {
                    for key in keys {
                        if let arr = obj[key]?.arrayValue {
                            return arr.compactMap { item in
                                if let i = item.intValue { return i }
                                return item["id"].intValue
                            }.filter { $0 > 0 }
                        }
                    }
                    return []
                }
                payload.watching = ids(["watching", "watch", "Смотрю"])
                payload.plans = ids(["plans", "plan", "planned", "В планах"])
                payload.completed = ids(["completed", "complete", "Просмотрено"])
                payload.holdOn = ids(["holdOn", "hold_on", "hold", "Отложено"])
                payload.dropped = ids(["dropped", "drop", "Брошено"])
                if payload.total == 0, let arr = obj["releases"]?.arrayValue ?? obj["ids"]?.arrayValue {
                    for item in arr {
                        if let i = item.intValue, i > 0 {
                            payload.watching.append(i)
                        } else if let i = item["id"].intValue, i > 0 {
                            switch item.int("status") {
                            case 2: payload.plans.append(i)
                            case 3: payload.completed.append(i)
                            case 4: payload.holdOn.append(i)
                            case 5: payload.dropped.append(i)
                            default: payload.watching.append(i)
                            }
                        }
                    }
                }
            } else if let arr = j.arrayValue {
                for item in arr {
                    let i = item.intValue ?? item["id"].intValue ?? 0
                    guard i > 0 else { continue }
                    switch item.int("status") {
                    case 2: payload.plans.append(i)
                    case 3: payload.completed.append(i)
                    case 4: payload.holdOn.append(i)
                    case 5: payload.dropped.append(i)
                    default: payload.watching.append(i)
                    }
                }
            }
        }
        if payload.total == 0 {
            // Plain text lines: "12345" or "12345,3" (status)
            for line in text.components(separatedBy: .newlines) {
                let parts = line.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\t" }).map { Int($0.trimmingCharacters(in: .whitespaces)) }
                guard let first = parts.first ?? nil, first > 0 else { continue }
                let status = parts.count > 1 ? (parts[1] ?? 0) : 0
                switch status {
                case 2: payload.plans.append(first)
                case 3: payload.completed.append(first)
                case 4: payload.holdOn.append(first)
                case 5: payload.dropped.append(first)
                default: payload.watching.append(first)
                }
            }
        }
        payload.watching = Array(Set(payload.watching))
        payload.plans = Array(Set(payload.plans))
        payload.completed = Array(Set(payload.completed))
        payload.holdOn = Array(Set(payload.holdOn))
        payload.dropped = Array(Set(payload.dropped))
        return payload.total > 0 ? payload : nil
    }

    private func runImport() async {
        guard !importing else { return }
        importError = nil
        importResult = nil
        guard let payload = parseImport(importText) else {
            importError = "Не удалось найти id релизов. Проверьте формат JSON или строк."
            return
        }
        importing = true
        do {
            let name = importerName.trimmingCharacters(in: .whitespacesAndNewlines)
            let j = try await APIClient.shared.importBookmarks(
                importer: name.isEmpty ? "Anixart" : name,
                watching: payload.watching, plans: payload.plans, completed: payload.completed,
                holdOn: payload.holdOn, dropped: payload.dropped
            )
            let code = j.int("code")
            await MainActor.run {
                importing = false
                if code == 2 {
                    importError = "Достигнут лимит импорта"
                } else {
                    importResult = "Импорт завершён: \(payload.total) релизов передано в списки. Обновите закладки, чтобы увидеть изменения."
                    importText = ""
                }
            }
            await session.refreshFullProfile()
        } catch {
            await MainActor.run {
                importing = false
                if let api = error as? APIError, case .server(let code, _) = api, code == 2 {
                    importError = "Достигнут лимит импорта"
                } else {
                    importError = errorMessage(error)
                }
            }
        }
    }
}
