import AVFoundation
import SwiftUI
import UIKit

enum CameraScannerStatus: Equatable {
    case checking
    case ready
    case permissionDenied
    case hardwareUnavailable
}

/// Live camera barcode and QR code scanner backed by `AVCaptureSession`.
struct BarcodeCameraView: UIViewControllerRepresentable {
    var isTorchOn: Bool
    var isPaused: Bool
    var zoomFactor: CGFloat = 1.0
    var onStatusChange: (CameraScannerStatus) -> Void
    var onCodeDetected: (String) -> Void

    func makeUIViewController(context: Context) -> ScannerCameraViewController {
        let controller = ScannerCameraViewController()
        controller.onStatusChange = onStatusChange
        controller.onCodeDetected = onCodeDetected
        return controller
    }

    func updateUIViewController(_ uiViewController: ScannerCameraViewController, context: Context) {
        uiViewController.onStatusChange = onStatusChange
        uiViewController.onCodeDetected = onCodeDetected
        uiViewController.setPaused(isPaused)
        uiViewController.setTorch(isTorchOn)
        uiViewController.setZoomFactor(zoomFactor)
        uiViewController.ensureRunningIfVisible()
    }
}

final class ScannerCameraViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onStatusChange: ((CameraScannerStatus) -> Void)?
    var onCodeDetected: ((String) -> Void)?

    private let captureSession = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.craftstock.scanner.session")
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var activeVideoDevice: AVCaptureDevice?
    private var metadataOutput: AVCaptureMetadataOutput?

    private var isConfigured = false
    private var isConfiguring = false
    private var isPaused = false
    private var desiredTorchOn = false
    private var appliedTorchOn: Bool?
    private var desiredZoomFactor: CGFloat = 1.0
    private var appliedZoomFactor: CGFloat?

    private var lastDetectedValue: String?
    private var lastDetectionDate: Date = .distantPast
    private var lastReportedStatus: CameraScannerStatus?
    private var observerTokens: [NSObjectProtocol] = []

    private let preferredSymbologies: [AVMetadataObject.ObjectType] = {
        var types: [AVMetadataObject.ObjectType] = [
            .qr,
            .ean13,
            .ean8,
            .upce,
            .code128,
            .code39,
            .code39Mod43,
            .code93,
            .interleaved2of5,
            .itf14,
            .aztec,
            .pdf417,
            .dataMatrix
        ]
        if #available(iOS 15.4, *) {
            types.append(contentsOf: [
                .codabar,
                .microQR,
                .microPDF417,
                .gs1DataBar,
                .gs1DataBarExpanded,
                .gs1DataBarLimited
            ])
        }
        return types
    }()

    deinit {
        observerTokens.forEach { NotificationCenter.default.removeObserver($0) }
        observerTokens.removeAll()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupTapToFocus()
        registerLifecycleObservers()
        checkPermissionAndConfigure()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer?.frame = view.bounds
        CATransaction.commit()
        updateVideoConnectionsRotation()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        startRunningIfNeeded()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        stopRunning()
    }

    func setPaused(_ paused: Bool) {
        let wasPaused = isPaused
        isPaused = paused
        if wasPaused && !paused {
            lastDetectedValue = nil
            lastDetectionDate = .distantPast
        }
    }

    func setTorch(_ enabled: Bool) {
        desiredTorchOn = enabled
        guard appliedTorchOn != enabled else { return }
        applyTorchIfConfigured()
    }

    func setZoomFactor(_ zoom: CGFloat) {
        let clamped = max(1.0, zoom)
        desiredZoomFactor = clamped
        guard appliedZoomFactor != clamped else { return }
        applyZoomIfConfigured()
    }

    func ensureRunningIfVisible() {
        guard view.window != nil, isConfigured else { return }
        startRunningIfNeeded()
    }

    // MARK: - Setup & Observers

    private func setupTapToFocus() {
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTapToFocus(_:)))
        tapGesture.cancelsTouchesInView = false
        view.addGestureRecognizer(tapGesture)
    }

    private func registerLifecycleObservers() {
        let center = NotificationCenter.default

        observerTokens.append(
            center.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let self else { return }
                if self.isConfigured {
                    self.startRunningIfNeeded()
                } else {
                    self.checkPermissionAndConfigure()
                }
            }
        )

        observerTokens.append(
            center.addObserver(
                forName: .AVCaptureSessionInterruptionEnded,
                object: captureSession,
                queue: .main
            ) { [weak self] _ in
                self?.startRunningIfNeeded()
            }
        )

        observerTokens.append(
            center.addObserver(
                forName: .AVCaptureSessionRuntimeError,
                object: captureSession,
                queue: .main
            ) { [weak self] notification in
                guard let self else { return }
                let error = notification.userInfo?[AVCaptureSessionErrorKey] as? AVError
                if error?.code == .mediaServicesWereReset {
                    self.sessionQueue.async {
                        self.isConfigured = false
                        self.activeVideoDevice = nil
                    }
                    self.checkPermissionAndConfigure()
                } else if self.view.window != nil {
                    self.startRunningIfNeeded()
                }
            }
        )
    }

    private func reportStatus(_ status: CameraScannerStatus) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.lastReportedStatus != status else { return }
            self.lastReportedStatus = status
            self.onStatusChange?(status)
        }
    }

    private static func selectBestBackCamera() -> AVCaptureDevice? {
        let preferredTypes: [AVCaptureDevice.DeviceType] = [
            .builtInTripleCamera,
            .builtInDualWideCamera,
            .builtInDualCamera,
            .builtInWideAngleCamera
        ]
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: preferredTypes,
            mediaType: .video,
            position: .back
        )
        for type in preferredTypes {
            if let match = discovery.devices.first(where: { $0.deviceType == type }) {
                return match
            }
        }
        return discovery.devices.first ?? AVCaptureDevice.default(for: .video)
    }

    private func checkPermissionAndConfigure() {
        guard Self.selectBestBackCamera() != nil else {
            reportStatus(.hardwareUnavailable)
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted {
                        self.configureSession()
                    } else {
                        self.reportStatus(.permissionDenied)
                    }
                }
            }
        case .denied, .restricted:
            reportStatus(.permissionDenied)
        @unknown default:
            reportStatus(.hardwareUnavailable)
        }
    }

    private func configureSession() {
        guard !isConfigured, !isConfiguring else { return }
        isConfiguring = true

        if previewLayer == nil {
            let layer = AVCaptureVideoPreviewLayer(session: captureSession)
            layer.videoGravity = .resizeAspectFill
            layer.frame = view.bounds
            view.layer.insertSublayer(layer, at: 0)
            previewLayer = layer
        }

        let targetTorch = desiredTorchOn
        let targetZoom = desiredZoomFactor

        sessionQueue.async { [weak self] in
            guard let self else { return }
            defer {
                DispatchQueue.main.async {
                    self.isConfiguring = false
                }
            }

            guard !self.isConfigured else { return }

            guard let videoDevice = Self.selectBestBackCamera(),
                  let videoInput = try? AVCaptureDeviceInput(device: videoDevice) else {
                self.reportStatus(.hardwareUnavailable)
                return
            }

            self.captureSession.beginConfiguration()

            if self.captureSession.canSetSessionPreset(.hd1920x1080) {
                self.captureSession.sessionPreset = .hd1920x1080
            } else if self.captureSession.canSetSessionPreset(.high) {
                self.captureSession.sessionPreset = .high
            }

            for existingInput in self.captureSession.inputs {
                self.captureSession.removeInput(existingInput)
            }
            for existingOutput in self.captureSession.outputs {
                self.captureSession.removeOutput(existingOutput)
            }

            guard self.captureSession.canAddInput(videoInput) else {
                self.captureSession.commitConfiguration()
                self.reportStatus(.hardwareUnavailable)
                return
            }
            self.captureSession.addInput(videoInput)

            let output = AVCaptureMetadataOutput()
            guard self.captureSession.canAddOutput(output) else {
                self.captureSession.commitConfiguration()
                self.reportStatus(.hardwareUnavailable)
                return
            }
            self.captureSession.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)

            let availableTypes = self.preferredSymbologies.filter {
                output.availableMetadataObjectTypes.contains($0)
            }
            output.metadataObjectTypes = availableTypes.isEmpty ? output.availableMetadataObjectTypes : availableTypes

            self.captureSession.commitConfiguration()

            self.configureInitialDeviceSettings(device: videoDevice, torchOn: targetTorch, zoomFactor: targetZoom)
            self.activeVideoDevice = videoDevice
            self.metadataOutput = output
            self.isConfigured = true

            if !self.captureSession.isRunning {
                self.captureSession.startRunning()
            }

            DispatchQueue.main.async {
                self.updateVideoConnectionsRotation()
                self.reportStatus(.ready)
            }
        }
    }

    private func configureInitialDeviceSettings(device: AVCaptureDevice, torchOn: Bool, zoomFactor: CGFloat) {
        do {
            try device.lockForConfiguration()
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isAutoFocusRangeRestrictionSupported {
                device.autoFocusRangeRestriction = .near
            }
            if device.isSmoothAutoFocusSupported {
                device.isSmoothAutoFocusEnabled = true
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            let maxZoom = min(4.0, device.activeFormat.videoMaxZoomFactor)
            device.videoZoomFactor = min(max(1.0, zoomFactor), maxZoom)
            if device.hasTorch {
                if torchOn && device.isTorchModeSupported(.on) {
                    try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
                } else if device.isTorchModeSupported(.off) {
                    device.torchMode = .off
                }
            }
            device.unlockForConfiguration()
            DispatchQueue.main.async {
                self.appliedTorchOn = torchOn
                self.appliedZoomFactor = zoomFactor
            }
        } catch {
            // Device configuration failures should not prevent scanning with defaults.
        }
    }

    private func startRunningIfNeeded() {
        let targetTorch = desiredTorchOn
        let targetZoom = desiredZoomFactor
        sessionQueue.async { [weak self] in
            guard let self, self.isConfigured else { return }
            if !self.captureSession.isRunning {
                self.captureSession.startRunning()
            }
            if let device = self.activeVideoDevice {
                self.applyTorch(targetTorch, on: device)
                self.applyZoom(targetZoom, on: device)
            }
            DispatchQueue.main.async {
                self.updateVideoConnectionsRotation()
                self.reportStatus(.ready)
            }
        }
    }

    private func stopRunning() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if let device = self.activeVideoDevice {
                self.applyTorch(false, on: device)
            }
            if self.captureSession.isRunning {
                self.captureSession.stopRunning()
            }
        }
    }

    private func applyTorchIfConfigured() {
        let enabled = desiredTorchOn
        sessionQueue.async { [weak self] in
            guard let self, self.isConfigured, let device = self.activeVideoDevice else { return }
            self.applyTorch(enabled, on: device)
        }
    }

    private func applyTorch(_ enabled: Bool, on device: AVCaptureDevice) {
        guard device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            if enabled && device.isTorchModeSupported(.on) {
                try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            } else if device.isTorchModeSupported(.off) {
                device.torchMode = .off
            }
            device.unlockForConfiguration()
            DispatchQueue.main.async {
                self.appliedTorchOn = enabled
            }
        } catch {
            // Ignore torch lock errors on transient states.
        }
    }

    private func applyZoomIfConfigured() {
        let zoom = desiredZoomFactor
        sessionQueue.async { [weak self] in
            guard let self, self.isConfigured, let device = self.activeVideoDevice else { return }
            self.applyZoom(zoom, on: device)
        }
    }

    private func applyZoom(_ zoom: CGFloat, on device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            let maxZoom = min(4.0, device.activeFormat.videoMaxZoomFactor)
            let clamped = min(max(1.0, zoom), maxZoom)
            device.ramp(toVideoZoomFactor: clamped, withRate: 6.0)
            device.unlockForConfiguration()
            DispatchQueue.main.async {
                self.appliedZoomFactor = zoom
            }
        } catch {
            // Ignore zoom lock errors on transient states.
        }
    }

    private func updateVideoConnectionsRotation() {
        if let connection = previewLayer?.connection, connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        if let outputConnection = metadataOutput?.connection(with: .video),
           outputConnection.isVideoRotationAngleSupported(90) {
            outputConnection.videoRotationAngle = 90
        }
    }

    @objc
    private func handleTapToFocus(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended, let previewLayer, !isPaused else { return }
        let tapPoint = gesture.location(in: view)
        let devicePoint = previewLayer.captureDevicePointConverted(fromLayerPoint: tapPoint)
        showFocusIndicator(at: tapPoint)

        sessionQueue.async { [weak self] in
            guard let self, let device = self.activeVideoDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = devicePoint
                }
                if device.isFocusModeSupported(.autoFocus) {
                    device.focusMode = .autoFocus
                } else if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = devicePoint
                }
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.unlockForConfiguration()

                // Return to continuous autofocus after lock-on so moving items stay sharp.
                self.sessionQueue.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                    guard let self, let device = self.activeVideoDevice else { return }
                    try? device.lockForConfiguration()
                    if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                    device.unlockForConfiguration()
                }
            } catch {
                // Ignore focus lock errors.
            }
        }
    }

    private func showFocusIndicator(at point: CGPoint) {
        let size: CGFloat = 68
        let ring = UIView(frame: CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size))
        ring.backgroundColor = .clear
        ring.layer.borderColor = UIColor.systemYellow.cgColor
        ring.layer.borderWidth = 2
        ring.layer.cornerRadius = 12
        ring.alpha = 0
        ring.transform = CGAffineTransform(scaleX: 1.25, y: 1.25)
        view.addSubview(ring)

        UIView.animate(withDuration: 0.18) {
            ring.alpha = 1
            ring.transform = .identity
        } completion: { _ in
            UIView.animate(withDuration: 0.3, delay: 0.45) {
                ring.alpha = 0
            } completion: { _ in
                ring.removeFromSuperview()
            }
        }
    }

    // MARK: - AVCaptureMetadataOutputObjectsDelegate

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !isPaused, view.window != nil else { return }
        guard let object = metadataObjects.compactMap({ $0 as? AVMetadataMachineReadableCodeObject }).first(where: {
            guard let text = $0.stringValue?.trimmed else { return false }
            return !text.isEmpty
        }),
        let value = object.stringValue?.trimmed else {
            return
        }

        let now = Date()
        if lastDetectedValue == value, now.timeIntervalSince(lastDetectionDate) < 1.5 {
            return
        }

        lastDetectedValue = value
        lastDetectionDate = now
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onCodeDetected?(value)
    }
}
