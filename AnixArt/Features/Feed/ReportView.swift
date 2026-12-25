// language: Swift 5.9, file: ReportView.swift, target: iOS 16+
import SwiftUI

/// Complaint form for releases, articles, channels, profiles, collections, episodes and comments.
/// `kind` mirrors the API path: "release", "article", "channel", "profile", "collection", "episode",
/// or "comment_release" / "comment_collection" / "comment_article".
struct ReportView: View {
    let kind: String
    let target: Int

    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss

    private struct Reason: Identifiable, Hashable {
        let id: Int
        let name: String
    }

    @State private var reasons: [Reason] = []
    @State private var selected: Int?
    @State private var message = ""
    @State private var loading = true
    @State private var loadError: String?
    @State private var submitError: String?
    @State private var busy = false
    @State private var done = false

    /// "comment_release" → "comment/release"; plain kinds stay as is.
    private var path: String {
        kind.replacingOccurrences(of: "_", with: "/")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if loading {
                    LoadingView(text: "Загружаем причины...").frame(minHeight: 320)
                } else if let loadError {
                    ErrorRetryView(message: loadError) { Task { await load() } }.frame(minHeight: 320)
                } else if done {
                    VStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 46))
                            .foregroundColor(p.accent)
                        Text("Жалоба отправлена")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundColor(p.textPrimary)
                        Text("Спасибо! Модераторы проверят объект и примут решение.")
                            .font(.system(size: 14))
                            .foregroundColor(p.textSecondary)
                            .multilineTextAlignment(.center)
                        Button("Готово") { dismiss() }
                            .buttonStyle(PrimaryButtonStyle())
                            .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 70)
                } else {
                    Text("Выберите причину")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(p.textSecondary)
                    VStack(spacing: 8) {
                        ForEach(reasons) { r in
                            Button {
                                selected = r.id
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: selected == r.id ? "largecircle.fill.circle" : "circle")
                                        .font(.system(size: 19))
                                        .foregroundColor(selected == r.id ? p.accent : p.textTertiary)
                                    Text(r.name)
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundColor(p.textPrimary)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                                .padding(12)
                                .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(selected == r.id ? p.accent.opacity(0.6) : Color.clear, lineWidth: 1)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("Комментарий для модератора (необязательно)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(p.textSecondary)
                        .padding(.top, 4)
                    TextEditor(text: $message)
                        .font(.system(size: 15))
                        .foregroundColor(p.textPrimary)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 110)
                        .background(p.secondaryBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(alignment: .topLeading) {
                            if message.isEmpty {
                                Text("Опишите проблему")
                                    .font(.system(size: 15))
                                    .foregroundColor(p.textTertiary)
                                    .padding(.horizontal, 15).padding(.vertical, 18)
                                    .allowsHitTesting(false)
                            }
                        }

                    if let submitError {
                        ErrorBanner(message: submitError)
                    }

                    Button {
                        Task { await submit() }
                    } label: {
                        if busy { ProgressView().tint(p.onAccent) } else { Text("Отправить жалобу") }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(selected == nil || busy)
                    .opacity(selected == nil ? 0.55 : 1)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(16)
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Жалоба")
        .navigationBarTitleDisplayMode(.inline)
        .task { if reasons.isEmpty && !done { await load() } }
    }

    private func load() async {
        loading = true
        loadError = nil
        do {
            let arr = try await APIClient.shared.reportReasons(kind: path)
            let parsed: [Reason] = arr.compactMap { item in
                let id = item.int("id")
                let name = item.str("name")
                return id != 0 && !name.isEmpty ? Reason(id: id, name: name) : nil
            }
            await MainActor.run {
                reasons = parsed
                loading = false
                if parsed.isEmpty { loadError = "Список причин пуст" }
            }
        } catch {
            await MainActor.run {
                loading = false
                loadError = errorMessage(error)
            }
        }
    }

    private func submit() async {
        guard let selected, !busy else { return }
        busy = true
        submitError = nil
        do {
            let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
            _ = try await APIClient.shared.report(kind: path, target: target, reasonId: selected, message: text.isEmpty ? nil : text)
            await MainActor.run {
                busy = false
                done = true
            }
        } catch {
            await MainActor.run {
                busy = false
                if let api = error as? APIError, case .server(let code, let msg) = api {
                    switch code {
                    case 2: submitError = msg ?? "Объект не найден — возможно, он уже удалён"
                    case 3: submitError = msg ?? "Слишком длинный комментарий"
                    case 4: submitError = msg ?? "Эта причина больше недоступна"
                    default: submitError = msg ?? errorMessage(error)
                    }
                } else {
                    submitError = errorMessage(error)
                }
            }
        }
    }
}
