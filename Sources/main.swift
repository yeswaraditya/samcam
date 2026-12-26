import Cocoa
import AVFoundation
import Foundation

final class ZoomPreviewView: NSView {
    let previewLayer = AVCaptureVideoPreviewLayer()
    var onZoomDelta: ((CGFloat) -> Void)?

    private(set) var zoomFactor: CGFloat = 1.0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.masksToBounds = true
        previewLayer.videoGravity = .resizeAspect
        previewLayer.frame = bounds
        layer?.addSublayer(previewLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = bounds
        applyZoomTransform()
        CATransaction.commit()
    }

    func setZoom(_ factor: CGFloat, animated: Bool = true) {
        zoomFactor = max(1.0, min(4.0, factor))
        if animated {
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.12)
            applyZoomTransform()
            CATransaction.commit()
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            applyZoomTransform()
            CATransaction.commit()
        }
    }

    private func applyZoomTransform() {
        let cx = bounds.midX
        let cy = bounds.midY
        var t = CGAffineTransform.identity
        t = t.translatedBy(x: cx, y: cy)
        t = t.scaledBy(x: zoomFactor, y: zoomFactor)
        t = t.translatedBy(x: -cx, y: -cy)
        previewLayer.setAffineTransform(t)
    }

    override func magnify(with event: NSEvent) {
        if event.magnification > 0 { onZoomDelta?(event.magnification * 2.0) }
    }

    override func scrollWheel(with event: NSEvent) {
        if event.scrollingDeltaY != 0 {
            let step = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY * 0.01 : event.scrollingDeltaY * 0.1
            if step > 0 { onZoomDelta?(step) }
        }
    }
}

final class PreviewWindowController: NSWindowController, NSWindowDelegate {
    private let previewView = ZoomPreviewView(frame: NSRect(x: 0, y: 0, width: 960, height: 540))
    private let zoomSlider = NSSlider(value: 1.0, minValue: 1.0, maxValue: 4.0, target: nil, action: nil)
    private let zoomLabel = NSTextField(labelWithString: "1.0x")
    private let statusBanner = NSTextField(labelWithString: "")

    private var session: AVCaptureSession?
    private let sessionQueue = DispatchQueue(label: "com.eswaraditya.samcam.session")
    private let onZoomChanged: (CGFloat) -> Void

    init(initialZoom: CGFloat, onZoomChanged: @escaping (CGFloat) -> Void) {
        self.onZoomChanged = onZoomChanged

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "SamCam Preview"
        window.minSize = NSSize(width: 520, height: 340)
        window.center()
        super.init(window: window)
        window.delegate = self

        setupUI()
        setZoom(initialZoom, animated: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        let controlsBar = NSView()
        controlsBar.wantsLayer = true
        controlsBar.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        controlsBar.translatesAutoresizingMaskIntoConstraints = false

        let inButton = NSButton(title: "+", target: self, action: #selector(zoomInClicked))
        inButton.bezelStyle = .rounded
        inButton.toolTip = "Zoom In (+)"
        inButton.translatesAutoresizingMaskIntoConstraints = false

        let resetButton = NSButton(title: "Reset", target: self, action: #selector(resetClicked))
        resetButton.bezelStyle = .rounded
        resetButton.toolTip = "Reset Zoom (0)"
        resetButton.translatesAutoresizingMaskIntoConstraints = false

        zoomSlider.target = self
        zoomSlider.action = #selector(sliderChanged)
        zoomSlider.isContinuous = true
        zoomSlider.translatesAutoresizingMaskIntoConstraints = false

        zoomLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        zoomLabel.alignment = .right
        zoomLabel.translatesAutoresizingMaskIntoConstraints = false

        statusBanner.font = NSFont.systemFont(ofSize: 12)
        statusBanner.textColor = .secondaryLabelColor
        statusBanner.translatesAutoresizingMaskIntoConstraints = false

        previewView.translatesAutoresizingMaskIntoConstraints = false
        previewView.onZoomDelta = { [weak self] delta in
            guard let self = self else { return }
            self.setZoom(self.previewView.zoomFactor + delta, animated: false)
        }

        controlsBar.addSubview(statusBanner)
        controlsBar.addSubview(zoomSlider)
        controlsBar.addSubview(inButton)
        controlsBar.addSubview(zoomLabel)
        controlsBar.addSubview(resetButton)

        contentView.addSubview(previewView)
        contentView.addSubview(controlsBar)

        NSLayoutConstraint.activate([
            previewView.topAnchor.constraint(equalTo: contentView.topAnchor),
            previewView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            previewView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            previewView.bottomAnchor.constraint(equalTo: controlsBar.topAnchor),

            controlsBar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            controlsBar.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            controlsBar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            controlsBar.heightAnchor.constraint(equalToConstant: 52),

            statusBanner.leadingAnchor.constraint(equalTo: controlsBar.leadingAnchor, constant: 16),
            statusBanner.centerYAnchor.constraint(equalTo: controlsBar.centerYAnchor),

            zoomSlider.trailingAnchor.constraint(equalTo: inButton.leadingAnchor, constant: -8),
            zoomSlider.centerYAnchor.constraint(equalTo: controlsBar.centerYAnchor),
            zoomSlider.widthAnchor.constraint(equalToConstant: 180),

            inButton.trailingAnchor.constraint(equalTo: zoomLabel.leadingAnchor, constant: -10),
            inButton.centerYAnchor.constraint(equalTo: controlsBar.centerYAnchor),
            inButton.widthAnchor.constraint(equalToConstant: 32),

            zoomLabel.trailingAnchor.constraint(equalTo: resetButton.leadingAnchor, constant: -12),
            zoomLabel.centerYAnchor.constraint(equalTo: controlsBar.centerYAnchor),
            zoomLabel.widthAnchor.constraint(equalToConstant: 44),

            resetButton.trailingAnchor.constraint(equalTo: controlsBar.trailingAnchor, constant: -16),
            resetButton.centerYAnchor.constraint(equalTo: controlsBar.centerYAnchor)
        ])
    }

    func setZoom(_ factor: CGFloat, animated: Bool = true) {
        let clamped = max(1.0, min(4.0, factor))
        previewView.setZoom(clamped, animated: animated)
        zoomSlider.doubleValue = Double(clamped)
        zoomLabel.stringValue = String(format: "%.1fx", clamped)
        onZoomChanged(clamped)
    }

    @objc private func zoomInClicked() {
        setZoom(previewView.zoomFactor + 0.25)
    }

    @objc private func resetClicked() {
        setZoom(1.0)
    }

    @objc private func sliderChanged() {
        setZoom(CGFloat(zoomSlider.doubleValue), animated: false)
    }

    func startCamera() {
        let authStatus = AVCaptureDevice.authorizationStatus(for: .video)
        switch authStatus {
        case .authorized:
            configureSession()
        case .notDetermined:
            statusBanner.stringValue = "Requesting camera access…"
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.configureSession()
                    } else {
                        self?.statusBanner.stringValue = "Camera access denied in System Settings"
                    }
                }
            }
        default:
            statusBanner.stringValue = "Allow camera access in System Settings > Privacy > Camera"
        }
    }

    private func configureSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if self.session != nil {
                if self.session?.isRunning == false {
                    self.session?.startRunning()
                }
                return
            }

            let devices = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInWideAngleCamera, .external],
                mediaType: .video,
                position: .unspecified
            ).devices

            let preferred = devices.first(where: { $0.localizedName.uppercased().contains("SAMSUNG") })
                ?? devices.first(where: { $0.localizedName.uppercased().contains("HDCAM") })
                ?? devices.first

            guard let device = preferred else {
                DispatchQueue.main.async {
                    self.statusBanner.stringValue = "No camera found"
                }
                return
            }

            do {
                let input = try AVCaptureDeviceInput(device: device)
                let captureSession = AVCaptureSession()
                captureSession.sessionPreset = .high
                if captureSession.canAddInput(input) {
                    captureSession.addInput(input)
                }
                self.session = captureSession

                DispatchQueue.main.async {
                    self.previewView.previewLayer.session = captureSession
                    self.statusBanner.stringValue = device.localizedName
                }
                captureSession.startRunning()
            } catch {
                DispatchQueue.main.async {
                    self.statusBanner.stringValue = "Could not start camera: \(error.localizedDescription)"
                }
            }
        }
    }

    func stopCamera() {
        sessionQueue.async { [weak self] in
            self?.session?.stopRunning()
        }
    }

    func windowWillClose(_ notification: Notification) {
        stopCamera()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!
    private var autoLoadMenuItem: NSMenuItem!
    private var zoomStatusMenuItem: NSMenuItem!
    private var timer: Timer?
    private var previewController: PreviewWindowController?
    private var currentZoom: CGFloat = 1.0

    private let loaderDir = NSHomeDirectory() + "/OpenBot/Agents/agent-b58f39f3-c940-44c3-8842-2812095e7999/samsung-tvcam-fwloader"
    private let plistPath = NSHomeDirectory() + "/Library/LaunchAgents/com.local.samsung-tvcam-fwloader.plist"
    private let launchLabel = "com.local.samsung-tvcam-fwloader"

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusIcon(state: .unknown)

        let menu = NSMenu()
        statusMenuItem = NSMenuItem(title: "Checking camera...", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)

        menu.addItem(NSMenuItem.separator())

        let previewItem = NSMenuItem(title: "Open Camera Preview…", action: #selector(openPreview), keyEquivalent: "o")
        previewItem.target = self
        menu.addItem(previewItem)

        zoomStatusMenuItem = NSMenuItem(title: "Zoom: 1.0x", action: nil, keyEquivalent: "")
        zoomStatusMenuItem.isEnabled = false
        menu.addItem(zoomStatusMenuItem)

        let zoomInItem = NSMenuItem(title: "Zoom In (+0.25x)", action: #selector(zoomIn), keyEquivalent: "=")
        zoomInItem.target = self
        menu.addItem(zoomInItem)

        let zoomResetItem = NSMenuItem(title: "Reset Zoom (1.0x)", action: #selector(resetZoom), keyEquivalent: "0")
        zoomResetItem.target = self
        menu.addItem(zoomResetItem)

        menu.addItem(NSMenuItem.separator())

        let loadItem = NSMenuItem(title: "Load Firmware Now", action: #selector(loadFirmwareNow), keyEquivalent: "l")
        loadItem.target = self
        menu.addItem(loadItem)

        autoLoadMenuItem = NSMenuItem(title: "Auto-Load on Plug-in", action: #selector(toggleAutoLoad), keyEquivalent: "a")
        autoLoadMenuItem.target = self
        menu.addItem(autoLoadMenuItem)

        let photoBoothItem = NSMenuItem(title: "Open Photo Booth", action: #selector(openPhotoBooth), keyEquivalent: "p")
        photoBoothItem.target = self
        menu.addItem(photoBoothItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit SamCam", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu

        refreshState()
        timer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
            self?.refreshState()
        }
    }

    private enum CameraState {
        case ready
        case needsFirmware
        case disconnected
        case unknown
    }

    private func updateStatusIcon(state: CameraState) {
        guard let button = statusItem.button else { return }
        switch state {
        case .ready:
            button.image = NSImage(systemSymbolName: "video.fill", accessibilityDescription: "SamCam Ready")
            button.title = ""
        case .needsFirmware:
            button.image = NSImage(systemSymbolName: "video.badge.exclamationmark", accessibilityDescription: "SamCam Needs Firmware")
            button.title = ""
        case .disconnected, .unknown:
            button.image = NSImage(systemSymbolName: "video.slash", accessibilityDescription: "SamCam Disconnected")
            button.title = ""
        }
    }

    private func runShell(_ command: String) -> String {
        let task = Process()
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        task.executableURL = URL(fileURLWithPath: "/bin/bash")
        task.arguments = ["-c", command]
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }

    private func refreshState() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let ioregOut = self.runShell("ioreg -p IOUSB -w0 -l")
            let isInitialized = ioregOut.contains("\"idVendor\" = 1256") && ioregOut.contains("\"idProduct\" = 8290")
            let needsFW = ioregOut.contains("\"idVendor\" = 1256") && ioregOut.contains("\"idProduct\" = 8289")
            let autoLoaded = !self.runShell("launchctl list | grep \(self.launchLabel)").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

            DispatchQueue.main.async {
                self.autoLoadMenuItem.state = autoLoaded ? .on : .off
                if isInitialized {
                    self.statusMenuItem.title = "Camera: Ready (SAMSUNG VD USB HDCAM)"
                    self.updateStatusIcon(state: .ready)
                } else if needsFW {
                    self.statusMenuItem.title = "Camera: Connected (Needs Firmware)"
                    self.updateStatusIcon(state: .needsFirmware)
                } else {
                    self.statusMenuItem.title = "Camera: Not Connected"
                    self.updateStatusIcon(state: .disconnected)
                }
            }
        }
    }

    private func ensurePreviewController() -> PreviewWindowController {
        if let existing = previewController {
            return existing
        }
        let controller = PreviewWindowController(initialZoom: currentZoom) { [weak self] newZoom in
            self?.currentZoom = newZoom
            self?.zoomStatusMenuItem.title = String(format: "Zoom: %.1fx", newZoom)
        }
        previewController = controller
        return controller
    }

    @objc private func openPreview() {
        let controller = ensurePreviewController()
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        controller.startCamera()
    }

    @objc private func zoomIn() {
        let controller = ensurePreviewController()
        controller.setZoom(currentZoom + 0.25)
    }

    @objc private func resetZoom() {
        let controller = ensurePreviewController()
        controller.setZoom(1.0)
    }

    @objc private func loadFirmwareNow() {
        statusMenuItem.title = "Loading firmware..."
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            _ = self.runShell("cd \"\(self.loaderDir)\" && ./samsung_tvcam_fwload_local -a")
            sleep(2)
            self.refreshState()
        }
    }

    @objc private func toggleAutoLoad() {
        let uid = getuid()
        if autoLoadMenuItem.state == .on {
            _ = runShell("launchctl bootout gui/\(uid)/\(launchLabel) 2>/dev/null || true")
        } else {
            _ = runShell("launchctl bootstrap gui/\(uid) \"\(plistPath)\" 2>/dev/null || true")
        }
        refreshState()
    }

    @objc private func openPhotoBooth() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Photo Booth.app"))
    }

    @objc private func quitApp() {
        previewController?.stopCamera()
        NSApplication.shared.terminate(nil)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
