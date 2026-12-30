import AVFoundation
import SwiftUI
import UIKit

struct TvQrPairingSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss

    let initialCode: String

    @State private var mode: Int = 0 // 0 = QR Scanner, 1 = Manual Code
    @State private var codeInput: String = ""
    @State private var submitting: Bool = false
    @State private var statusOk: Bool? = nil
    @State private var statusMessage: String = ""
    @State private var cameraAuthStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var scannerPaused: Bool = false

    private var cleanCode: String {
        MainViewModel.extractTvCode(from: codeInput)
    }

    var body: some View {
        NavigationStack {
            LiquidGlassBackdrop {
                ScrollView {
                    VStack(spacing: 16) {
                        // Header hero badge
                        LiquidGlassCard(cornerRadius: 22) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 12) {
                                    ZStack {
                                        Circle()
                                            .fill(Color(hexString: "#0EA5E9").opacity(0.24))
                                            .frame(width: 46, height: 46)
                                        Image(systemName: "tv.and.mediabox")
                                            .font(.system(size: 20, weight: .bold))
                                            .foregroundStyle(Color(hexString: "#7DD3FC"))
                                    }
                                    .overlay(Circle().stroke(Color(hexString: "#7DD3FC").opacity(0.45), lineWidth: 1))

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("Вход на Smart TV и MSX")
                                            .font(.system(size: 17, weight: .heavy))
                                            .foregroundStyle(.white)
                                        Text("Аккаунт: \(vm.username.isEmpty ? "авторизован" : vm.username) — подтверждение в 1 касание")
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(PfColors.textSecondary)
                                    }
                                    Spacer(minLength: 0)
                                }

                                // Mode switcher (QR Scanner vs Manual Input)
                                HStack(spacing: 8) {
                                    modePill(title: "Сканер QR", icon: "qrcode.viewfinder", selected: mode == 0) {
                                        mode = 0
                                        scannerPaused = false
                                        requestCameraIfNeeded()
                                    }
                                    modePill(title: "Ввести код", icon: "keyboard", selected: mode == 1) {
                                        mode = 1
                                    }
                                }
                            }
                            .padding(16)
                        }

                        if mode == 0 {
                            qrScannerSection
                        }

                        // Code entry & 1-tap approval card (always visible so scanned code can be confirmed or edited)
                        LiquidGlassCard(cornerRadius: 22) {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack(spacing: 6) {
                                    Image(systemName: "key.horizontal.fill")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(Color(hexString: "#7DD3FC"))
                                    Text("Код с экрана телевизора")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(.white)
                                }

                                TextField("КОД С ТВ (НАПР. ZYRF899K)", text: $codeInput)
                                    .font(.system(size: 24, weight: .heavy, design: .monospaced))
                                    .multilineTextAlignment(.center)
                                    .textInputAutocapitalization(.characters)
                                    .autocorrectionDisabled(true)
                                    .foregroundStyle(.white)
                                    .padding(.vertical, 14)
                                    .padding(.horizontal, 12)
                                    .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(
                                                cleanCode.count >= 4 ? Color(hexString: "#38BDF8").opacity(0.75) : PfColors.glassBorder,
                                                lineWidth: 1.2
                                            )
                                    )
                                    .onChange(of: codeInput) { val in
                                        let filtered = val.uppercased().filter { $0.isLetter || $0.isNumber }
                                        let clipped = String(filtered.prefix(12))
                                        if clipped != val {
                                            codeInput = clipped
                                        }
                                    }

                                Button {
                                    approveCurrentCode()
                                } label: {
                                    HStack(spacing: 8) {
                                        if submitting {
                                            ProgressView().tint(.white)
                                        } else {
                                            Image(systemName: "checkmark.shield.fill")
                                                .font(.system(size: 16, weight: .bold))
                                        }
                                        Text(submitting ? "Подтверждаем вход…" : "Подтвердить вход на ТВ")
                                            .font(.system(size: 15.5, weight: .heavy))
                                    }
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(
                                        LinearGradient(
                                            colors: [Color(hexString: "#0EA5E9"), Color(hexString: "#2563EB")],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        in: Capsule()
                                    )
                                    .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .disabled(submitting || cleanCode.count < 4)
                                .opacity(submitting || cleanCode.count < 4 ? 0.52 : 1.0)

                                if let ok = statusOk, !statusMessage.isEmpty {
                                    HStack(alignment: .top, spacing: 10) {
                                        Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                            .font(.system(size: 18, weight: .bold))
                                            .foregroundStyle(ok ? Color(hexString: "#34D399") : Color(hexString: "#FCA5A5"))
                                        Text(statusMessage)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .foregroundStyle(ok ? Color(hexString: "#A7F3D0") : Color(hexString: "#FECACA"))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        (ok ? Color(hexString: "#10B981") : Color(hexString: "#EF4444")).opacity(0.18),
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke((ok ? Color(hexString: "#34D399") : Color(hexString: "#FCA5A5")).opacity(0.45), lineWidth: 1)
                                    )
                                }

                                Text("Работает с Samsung Tizen, LG webOS (Media Station X), Android TV и браузерным режимом /tv-mode.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                            .padding(16)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Вход на ТВ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Закрыть") {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(hexString: "#7DD3FC"))
                }
            }
        }
        .onAppear {
            let initClean = MainViewModel.extractTvCode(from: initialCode)
            if !initClean.isEmpty {
                codeInput = initClean
                mode = 1
            } else {
                mode = 0
                requestCameraIfNeeded()
            }
        }
    }

    @ViewBuilder
    private var qrScannerSection: some View {
        LiquidGlassCard(cornerRadius: 22) {
            VStack(spacing: 12) {
                if cameraAuthStatus == .authorized {
                    ZStack {
                        QrCameraPreviewRepresentable(isPaused: $scannerPaused) { scannedText in
                            let extracted = MainViewModel.extractTvCode(from: scannedText)
                            guard extracted.count >= 4 else { return }
                            scannerPaused = true
                            codeInput = extracted
                            let gen = UINotificationFeedbackGenerator()
                            gen.notificationOccurred(.success)
                            approveCurrentCode(codeOverride: extracted)
                        }
                        .frame(height: 250)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                        // Subtle viewfinder frame
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color(hexString: "#38BDF8").opacity(0.9), style: StrokeStyle(lineWidth: 2.5, dash: [18, 12]))
                            .frame(width: 176, height: 176)
                            .allowsHitTesting(false)

                        if scannerPaused {
                            VStack(spacing: 8) {
                                Image(systemName: "qrcode")
                                    .font(.system(size: 28, weight: .bold))
                                    .foregroundStyle(.white)
                                Text("QR-код считан")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white)
                                Button("Сканировать снова") {
                                    scannerPaused = false
                                    statusOk = nil
                                    statusMessage = ""
                                }
                                .font(.system(size: 13, weight: .bold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Color.white.opacity(0.18), in: Capsule())
                                .foregroundStyle(.white)
                            }
                            .padding(16)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }

                    Text("Наведите камеру на QR-код на экране телевизора — код считается и подтвердится автоматически.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(PfColors.textSecondary)
                        .multilineTextAlignment(.center)
                } else if cameraAuthStatus == .notDetermined {
                    VStack(spacing: 12) {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 36, weight: .semibold))
                            .foregroundStyle(Color(hexString: "#7DD3FC"))
                        Text("Нужен доступ к камере для сканирования QR-кода")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                        Button("Разрешить камеру") {
                            requestCameraIfNeeded()
                        }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(PfColors.accent, in: Capsule())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "video.slash.fill")
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundStyle(Color(hexString: "#FCA5A5"))
                        Text("Доступ к камере запрещён в настройках iOS")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                        Text("Вы можете ввести код с экрана телевизора вручную ниже или включить камеру в Настройках.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(PfColors.textSecondary)
                            .multilineTextAlignment(.center)
                        if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
                            Button("Открыть настройки iOS") {
                                UIApplication.shared.open(settingsUrl)
                            }
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(Color(hexString: "#7DD3FC"))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private func modePill(title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                Text(title)
                    .font(.system(size: 13.5, weight: .bold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                selected ? PfColors.accent.opacity(0.82) : Color.white.opacity(0.08),
                in: Capsule()
            )
            .overlay(
                Capsule().stroke(selected ? Color.white.opacity(0.45) : PfColors.glassBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func requestCameraIfNeeded() {
        let cur = AVCaptureDevice.authorizationStatus(for: .video)
        cameraAuthStatus = cur
        if cur == .notDetermined {
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    cameraAuthStatus = granted ? .authorized : .denied
                }
            }
        }
    }

    private func approveCurrentCode(codeOverride: String? = nil) {
        let target = MainViewModel.extractTvCode(from: codeOverride ?? codeInput)
        guard target.count >= 4 else {
            statusOk = false
            statusMessage = "Введите код с экрана телевизора (минимум 4 символа)."
            return
        }
        submitting = true
        statusOk = nil
        statusMessage = ""
        Task {
            do {
                let res = try await vm.api.approveTvCode(code: target)
                await MainActor.run {
                    submitting = false
                    if res.ok == true {
                        statusOk = true
                        let uname = (res.username?.isEmpty == false ? res.username! : vm.username)
                        statusMessage = "Вход для \(uname.isEmpty ? "аккаунта" : uname) разрешён! На телевизоре в MSX нажмите «Проверить вход» — или подождите 2 секунды."
                        let gen = UINotificationFeedbackGenerator()
                        gen.notificationOccurred(.success)
                    } else {
                        statusOk = false
                        statusMessage = res.error ?? "Код не найден или устарел. Нажмите «Получить новый код» на ТВ."
                        scannerPaused = false
                    }
                }
            } catch {
                await MainActor.run {
                    submitting = false
                    statusOk = false
                    statusMessage = "Ошибка сети: \(error.localizedDescription)"
                    scannerPaused = false
                }
            }
        }
    }
}

private struct QrCameraPreviewRepresentable: UIViewRepresentable {
    @Binding var isPaused: Bool
    let onDetected: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> QrPreviewContainerView {
        let view = QrPreviewContainerView()
        context.coordinator.startSession(in: view)
        return view
    }

    func updateUIView(_ uiView: QrPreviewContainerView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.setPaused(isPaused)
    }

    static func dismantleUIView(_ uiView: QrPreviewContainerView, coordinator: Coordinator) {
        coordinator.stopSession()
    }

    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        var parent: QrCameraPreviewRepresentable
        private let session = AVCaptureSession()
        private let sessionQueue = DispatchQueue(label: "com.panderflix.qrscanner")
        private var configured = false
        private var lastCode: String = ""
        private var lastTs: TimeInterval = 0

        init(parent: QrCameraPreviewRepresentable) {
            self.parent = parent
        }

        func startSession(in view: QrPreviewContainerView) {
            sessionQueue.async { [weak self] in
                guard let self = self else { return }
                if !self.configured {
                    self.session.beginConfiguration()
                    if let device = AVCaptureDevice.default(for: .video),
                       let input = try? AVCaptureDeviceInput(device: device),
                       self.session.canAddInput(input) {
                        self.session.addInput(input)
                    }
                    let output = AVCaptureMetadataOutput()
                    if self.session.canAddOutput(output) {
                        self.session.addOutput(output)
                        output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
                        if output.availableMetadataObjectTypes.contains(.qr) {
                            output.metadataObjectTypes = [.qr]
                        }
                    }
                    self.session.commitConfiguration()
                    self.configured = true
                }
                DispatchQueue.main.async {
                    view.attach(session: self.session)
                }
                if !self.session.isRunning {
                    self.session.startRunning()
                }
            }
        }

        func setPaused(_ paused: Bool) {
            sessionQueue.async { [weak self] in
                guard let self = self, self.configured else { return }
                if paused && self.session.isRunning {
                    self.session.stopRunning()
                } else if !paused && !self.session.isRunning {
                    self.session.startRunning()
                }
            }
        }

        func stopSession() {
            sessionQueue.async { [weak self] in
                guard let self = self else { return }
                if self.session.isRunning {
                    self.session.stopRunning()
                }
            }
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !parent.isPaused else { return }
            guard let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
                  obj.type == .qr,
                  let val = obj.stringValue,
                  !val.isEmpty else { return }
            let now = Date().timeIntervalSince1970
            if val == lastCode && (now - lastTs) < 2.0 { return }
            lastCode = val
            lastTs = now
            parent.onDetected(val)
        }
    }
}

private final class QrPreviewContainerView: UIView {
    private var previewLayer: AVCaptureVideoPreviewLayer?

    func attach(session: AVCaptureSession) {
        if previewLayer?.session === session { return }
        previewLayer?.removeFromSuperlayer()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = bounds
        self.layer.insertSublayer(layer, at: 0)
        self.previewLayer = layer
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        previewLayer?.frame = bounds
    }
}
