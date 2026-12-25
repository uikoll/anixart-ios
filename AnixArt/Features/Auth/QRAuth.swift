import SwiftUI
import CoreImage.CIFilterBuiltins
import VisionKit
import Vision
import AVFoundation
import PhotosUI

private enum QRAuth {
    static func image(_ key: String) throws -> UIImage {
        var url = URLComponents()
        url.scheme = "https"
        url.host = "anixart-app.com"
        url.path = "/sign-in/qr"
        url.queryItems = [URLQueryItem(name: "key", value: key)]
        let qr = CIFilter.qrCodeGenerator()
        guard let link = url.url else { throw APIError.badResponse }
        qr.message = Data(link.absoluteString.utf8)
        qr.correctionLevel = "M"
        guard let image = qr.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = CIContext().createCGImage(image, from: image.extent) else { throw APIError.badResponse }
        return UIImage(cgImage: cg)
    }

    static func message(_ error: Error) -> String {
        if case APIError.server(let code, _) = error {
            switch code {
            case 2: return "Срок действия QR-кода истёк."
            case 3: return "Запрос на вход отклонён."
            case 4: return "Попытки исчерпаны. Запросите новый QR-код."
            case 5: return "Неверный код."
            case 6: return "Слишком много запросов. Попробуйте позже."
            default: return "Не удалось выполнить вход. Проверьте QR-код."
            }
        }
        return errorMessage(error)
    }
}

struct QRSignInView: View {
    @Environment(\.palette) private var p
    @EnvironmentObject private var session: Session
    @Environment(\.scenePhase) private var phase
    @State private var refresh = UUID()
    @State private var image: UIImage?
    @State private var pin = ""
    @State private var deadline = Date()
    @State private var scanned = false
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let message {
                    ErrorBanner(message: message)
                    Button("Новый QR-код") { refresh = UUID() }
                        .buttonStyle(PrimaryButtonStyle())
                } else if let image, phase == .active {
                    Text("Откройте настройки Anixart на устройстве, где вы уже вошли. Выберите «Сканировать QR-код» и наведите камеру на этот экран.")
                    Image(uiImage: image)
                        .interpolation(.none).resizable().scaledToFit()
                        .frame(maxWidth: 242)
                        .padding(24)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18))
                        .accessibilityLabel("QR-код для входа в Anixart")
                    Text(pin).font(.system(size: 34, weight: .bold, design: .monospaced))
                        .kerning(6).foregroundColor(p.textPrimary)
                    Text(scanned ? "Код отсканирован. Подтвердите вход на другом устройстве." : "Введите эти четыре цифры на другом устройстве.")
                    Text(deadline, style: .timer).monospacedDigit()
                        .frame(maxWidth: .infinity)
                    Text("Никому не сообщайте код.").font(.footnote)
                } else {
                    ProgressView().tint(p.accent).padding()
                }
            }
            .foregroundColor(p.textSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(20)
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Войти по QR-коду")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: refresh) { await poll() }
    }

    @MainActor private func poll() async {
        image = nil
        message = nil
        scanned = false
        do {
            let response = try await APIClient.shared.qrCreate(device: "Apple " + UIDevice.current.model)
            try Task.checkCancellation()
            let key = response.str("key"), secret = response.str("secret")
            // Spec: expires_in defaults to 600, poll_interval defaults to 3 and is never below 2 seconds.
            let interval = min(3600, max(2, response.int("poll_interval", 3)))
            let rawExpiry = response.int("expires_in")
            let expiry = rawExpiry > 0 ? rawExpiry : 600
            guard !key.isEmpty, !secret.isEmpty, response.str("pin").count == 4 else { throw APIError.badResponse }
            deadline = Date().addingTimeInterval(TimeInterval(expiry))
            pin = response.str("pin")
            image = try QRAuth.image(key)
            var failures = 0
            while Date() < deadline {
                try await Task.sleep(nanoseconds: UInt64(interval) * 1_000_000_000)
                guard Date().timeIntervalSince(deadline) <= Double(2 * interval) else { break }
                let status: JSON
                do {
                    status = try await APIClient.shared.qrStatus(key: key, secret: secret)
                    failures = 0
                } catch APIError.network(let reason) {
                    failures += 1
                    if failures >= 3 { throw APIError.network(reason) }
                    continue
                }
                try Task.checkCancellation()
                switch status.int("status", -1) {
                case 0: break
                case 1: scanned = true
                case 2:
                    try session.completeLogin(status)
                    return
                default: throw APIError.badResponse
                }
            }
            message = "Срок действия QR-кода истёк."
        } catch {
            if !Task.isCancelled { message = QRAuth.message(error) }
        }
    }
}

struct QRApprovalView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @State private var key: String?
    @State private var link = ""
    @State private var scanning = false
    @State private var picker: PhotosPickerItem?
    @State private var problem: String?

    init(key: String?) {
        _key = State(initialValue: key)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if !session.isAuthorized {
                    Text("Для подтверждения войдите в свой аккаунт на этом устройстве.")
                    Button("Войти") { _ = session.requireAuth() }
                        .buttonStyle(PrimaryButtonStyle())
                } else if let key {
                    QRDecisionView(key: key).id(session.profileId)
                } else {
                    scanControls
                }
            }
            .multilineTextAlignment(.center)
            .foregroundColor(p.textPrimary)
            .padding(20)
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Вход на другом устройстве")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $scanning) {
            NavigationStack {
                QRScanner(finish: { value in
                    scanning = false
                    accept(value)
                }, failed: {
                    scanning = false
                    problem = "Не удалось запустить камеру. Проверьте разрешение в настройках."
                })
                .navigationTitle("Сканировать QR-код")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { scanning = false } } }
            }
        }
        .task(id: picker) {
            guard let picker else { return }
            let data = try? await picker.loadTransferable(type: Data.self)
            let value = await Self.readPhoto(data)
            guard !Task.isCancelled else { return }
            self.picker = nil
            accept(value)
        }
    }

    private var scanControls: some View {
        Group {
            Image(systemName: "qrcode.viewfinder").font(.system(size: 58)).foregroundColor(p.accent)
            Text("Отсканируйте QR-код с экрана устройства, на котором хотите войти в Anixart.")
            if let problem { ErrorBanner(message: problem) }
            if DataScannerViewController.isSupported {
                Button("Открыть камеру") {
                    Task {
                        if await AVCaptureDevice.requestAccess(for: .video),
                           DataScannerViewController.isAvailable {
                            scanning = true
                        } else {
                            problem = "Камера недоступна. Проверьте разрешение в настройках или выберите снимок."
                        }
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            PhotosPicker(selection: $picker, matching: .images) {
                Label("Выбрать снимок с кодом", systemImage: "photo")
            }.buttonStyle(SoftButtonStyle())
            TextField("Ссылка из QR-кода", text: $link)
                .textInputAutocapitalization(.never).keyboardType(.URL)
                .autocorrectionDisabled().textFieldStyle(AnixTextFieldStyle())
                .onSubmit { accept(link) }
            Button("Открыть ссылку") { accept(link) }
                .disabled(link.isEmpty).foregroundColor(p.accent)
        }
    }

    nonisolated private static func readPhoto(_ data: Data?) async -> String? {
        guard let data, let image = CIImage(data: data, options: [.applyOrientationProperty: true]),
              let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                        options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]) else { return nil }
        return detector.features(in: image).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
            .first { value in URL(string: value).flatMap(DeepLink.qrKey) != nil }
    }

    private func accept(_ value: String?) {
        guard let value, let url = URL(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              let key = DeepLink.qrKey(url) else {
            problem = "Не удалось распознать код входа Anixart."
            return
        }
        self.key = key
    }
}

private struct QRScanner: UIViewControllerRepresentable {
    let finish: (String?) -> Void
    let failed: () -> Void

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var finish: ((String?) -> Void)?
        var failed: (() -> Void)?
        init(_ finish: @escaping (String?) -> Void, failed: @escaping () -> Void) {
            self.finish = finish
            self.failed = failed
        }

        func dataScanner(_ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let code) = item, let payload = code.payloadStringValue {
                    scanner.stopScanning()
                    finish?(payload)
                    finish = nil
                    return
                }
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(finish, failed: failed) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])],
                                               isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        let coordinator = context.coordinator
        DispatchQueue.main.async {
            do { try scanner.startScanning() } catch { coordinator.failed?() }
        }
        return scanner
    }
    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}
    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        coordinator.finish = nil
        coordinator.failed = nil
        scanner.stopScanning()
    }
}

private struct QRDecisionView: View {
    let key: String
    @EnvironmentObject private var session: Session
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    @State private var request: JSON?
    @State private var pin = ""
    @State private var problem: String?
    @State private var done: Bool?
    @State private var busy = true
    @State private var action: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 18) {
            if let done {
                Image(systemName: done ? "checkmark.circle" : "xmark.circle")
                    .font(.system(size: 48)).foregroundColor(p.accent)
                Text(done ? "Вход подтверждён" : "Вход отклонён").font(.headline)
                Button("Готово") { dismiss() }.buttonStyle(PrimaryButtonStyle())
            } else {
                if let problem { ErrorBanner(message: problem) }
                if let request {
                    Text("Разрешить вход в аккаунт \(session.me?.login ?? "")?").font(.headline)
                    Label(request.str("device", "Неизвестное устройство"), systemImage: "desktopcomputer")
                    if let country = request.optStr("country_code"), !country.isEmpty {
                        Text(Locale.current.localizedString(forRegionCode: country.uppercased()) ?? country)
                    }
                    Text("Подтверждайте вход только на своём устройстве. Введите четыре цифры рядом с QR-кодом. Никому их не сообщайте.")
                        .font(.subheadline).foregroundColor(p.textSecondary)
                    TextField("Код", text: $pin)
                        .keyboardType(.numberPad)
                        .textFieldStyle(AnixTextFieldStyle())
                        .font(.title2.monospacedDigit())
                        .onChange(of: pin) { v in pin = String(v.filter { $0.isASCII && $0.isNumber }.prefix(4)) }
                    Button("Разрешить вход") { submit(allow: true) }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(busy || pin.count != 4)
                        .opacity(busy || pin.count != 4 ? 0.6 : 1)
                    Button("Отклонить") { submit(allow: false) }
                        .buttonStyle(SoftButtonStyle(destructive: true)).disabled(busy)
                } else if !busy {
                    Button("Проверить ещё раз") { action = Task { await open() } }
                        .buttonStyle(SoftButtonStyle())
                }
                if busy { ProgressView().tint(p.accent) }
            }
        }
        .task { if request == nil && done == nil { await open() } }
        .onDisappear { action?.cancel() }
    }

    @MainActor private func open() async {
        busy = true
        problem = nil
        defer { busy = false }
        do {
            let j = try await APIClient.shared.qrOpen(key: key)
            try Task.checkCancellation()
            guard j.int("code", -1) == 0 else { throw APIError.badResponse }
            request = j
        } catch {
            if !Task.isCancelled { problem = QRAuth.message(error) }
        }
    }

    private func submit(allow: Bool) {
        guard !busy else { return }
        busy = true
        problem = nil
        action = Task { @MainActor in
            defer { busy = false }
            do {
                let j: JSON
                if allow {
                    j = try await APIClient.shared.postForm("auth/qr/confirm", fields: ["key": key, "pin": pin])
                    if j.int("code") == 5 {
                        pin = ""
                        let left = j.optInt("attempts_left").map { " Осталось попыток — \($0)." } ?? ""
                        problem = "Неверный код." + left
                        return
                    }
                    try APIClient.shared.check(j)
                } else {
                    j = try await APIClient.shared.qrDecline(key: key)
                }
                try Task.checkCancellation()
                guard j.int("code", -1) == 0 else { throw APIError.badResponse }
                done = allow
            } catch {
                if !Task.isCancelled {
                    if case APIError.server(let code, _) = error, [2, 3, 4].contains(code) { request = nil }
                    problem = QRAuth.message(error)
                }
            }
        }
    }
}
