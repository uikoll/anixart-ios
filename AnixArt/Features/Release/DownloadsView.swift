import AVKit
import SwiftUI

struct DownloadsView: View {
    @ObservedObject private var store = DownloadStore.shared
    @Environment(\.palette) private var p
    @State private var playing: DownloadedEpisode?
    @State private var removeAll = false
    @State private var unavailable = false

    var body: some View {
        List {
            Section {
                Toggle("Только по Wi-Fi", isOn: $store.wifiOnly)
                    .tint(p.brandPink)
                    .foregroundColor(p.textPrimary)
            } footer: {
                Text("При смене сети загрузки учитывают это ограничение. Смена настройки перезапускает незавершённые загрузки.")
                    .foregroundColor(p.textSecondary)
            }
            .listRowBackground(p.secondaryBg)

            if let error = store.diskError {
                Text(error).font(.footnote).foregroundColor(p.danger).listRowBackground(p.bg)
            }
            if store.items.isEmpty {
                EmptyStateView(icon: "arrow.down.circle", title: "Загрузок пока нет",
                               message: "Откройте меню плеера во время просмотра и выберите «Скачать». Загрузка доступна для прямых ссылок и HLS, если источник разрешает её.")
                    .padding(.vertical, 40)
                    .listRowBackground(p.bg)
            } else {
                Section {
                    ForEach(store.items) { item in
                        row(item)
                            .listRowBackground(p.secondaryBg)
                            .swipeActions {
                                Button(role: .destructive) { store.remove([item.id]) } label: {
                                    Label(item.status == .ready ? "Удалить" : "Отменить", systemImage: "trash")
                                }
                            }
                    }
                } header: {
                    let bytes = store.items.reduce(Int64(0)) { $0 + $1.bytes }
                    Text("Серий · \(store.items.count)   \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))")
                        .foregroundColor(p.textSecondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Загрузки")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !store.items.isEmpty {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { removeAll = true } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Удалить все загрузки")
                }
            }
        }
        .alert("Удалить все загрузки?", isPresented: $removeAll) {
            Button("Удалить все", role: .destructive) { store.remove(Set(store.items.map(\.id))) }
            Button("Отмена", role: .cancel) {}
        } message: { Text("Скачанные серии будут удалены, а незавершённые загрузки отменены.") }
        .alert("Файл недоступен", isPresented: $unavailable) {
            Button("Хорошо", role: .cancel) {}
        } message: { Text("Удалите запись и скачайте серию ещё раз.") }
        .fullScreenCover(item: $playing) { item in
            OfflineEpisodeView(item: item)
        }
    }

    private func row(_ item: DownloadedEpisode) -> some View {
        HStack(spacing: 12) {
            RemoteImage(url: item.poster).frame(width: 48, height: 68).clipShape(RoundedRectangle(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 5) {
                Text(item.title).font(.subheadline.bold()).lineLimit(2).foregroundColor(p.textPrimary)
                Text("\(item.episode) · \(item.quality)").font(.caption).foregroundColor(p.textSecondary)
                if item.status == .running || item.status == .paused {
                    ProgressView(value: item.progress).tint(p.brandPink)
                }
                Text(status(item)).font(.caption).foregroundColor(item.status == .failed ? p.danger : p.textSecondary)
            }
            Spacer(minLength: 0)
            switch item.status {
            case .queued, .running:
                button("Пауза", icon: "pause.circle") { store.pause(item.id) }
            case .paused:
                button("Возобновить", icon: "arrow.down.circle") { store.retry(item.id) }
            case .failed:
                button("Повторить", icon: "arrow.clockwise.circle") { store.retry(item.id) }
            case .ready:
                button("Воспроизвести", icon: "play.circle.fill") {
                    if store.exists(item) { playing = item } else { unavailable = true }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func button(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title).foregroundColor(p.accent).frame(width: 44, height: 44)
        }.buttonStyle(.borderless).accessibilityLabel(title)
    }

    private func status(_ item: DownloadedEpisode) -> String {
        let size = ByteCountFormatter.string(fromByteCount: item.bytes, countStyle: .file)
        switch item.status {
        case .queued, .running:
            if !store.connected { return "Ожидание сети" }
            if store.wifiOnly && !store.onWiFi { return "Ожидание Wi-Fi" }
            if item.status == .queued { return "В очереди" }
            if item.progress == 0 { return item.bytes > 0 ? size : "Подготовка…" }
            return "\(Int(item.progress * 100)) %" + (item.bytes > 0 ? " · \(size)" : "")
        case .paused: return "Пауза · \(Int(item.progress * 100)) %"
        case .failed: return item.message ?? "Не удалось скачать"
        case .ready: return item.bytes > 0 ? size : "Скачано"
        }
    }
}

private struct OfflineEpisodeView: View {
    let item: DownloadedEpisode
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @AppStorage("player_rate") private var speed = 1.0
    @AppStorage("player_resume") private var resume = true
    @State private var seconds: Double?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .accessibilityLabel("Закрыть")
                Text("\(item.title) · \(item.episode)").font(.subheadline.bold()).lineLimit(1)
                Spacer()
            }.padding(.horizontal)
            if let url = item.localURL, !failed {
                AVPlayerContainer(asset: AVURLAsset(url: url), startTime: resume ? item.playhead : 0, speed: speed, seekTo: .constant(nil),
                                  onTime: { seconds = $0 }, onEnd: { seconds = 0 }, onFailure: { failed = true })
            } else {
                Text("Не удалось открыть серию. Скачайте её заново.")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .multilineTextAlignment(.center)
                    .padding()
            }
        }
        .preferredColorScheme(.dark)
        .foregroundColor(.white)
        .background(Color.black.ignoresSafeArea())
        .onChange(of: phase) { if $0 != .active { save() } }
        .onDisappear { save() }
    }

    private func save() {
        guard let seconds else { return }
        DownloadStore.shared.savePlayhead(item, seconds: resume ? seconds : 0)
    }
}
