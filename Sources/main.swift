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
                ?? devices.first(where: { $0.localizedName.uppercased().contains("MAX64380") })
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

    private let plistPath = NSHomeDirectory() + "/Library/LaunchAgents/com.local.samsung-tvcam-fwloader.plist"
    private let launchAgentsDir = NSHomeDirectory() + "/Library/LaunchAgents"
    private let launchLabel = "com.local.samsung-tvcam-fwloader"
    private let samsungVendorID = 0x04e8

    // Pre-firmware (bootloader) and post-firmware USB product IDs.
    // ioreg reports these values in decimal.
    private let cameraModels: [CameraModel] = [
        CameraModel(name: "VG-STC2000", bootProductID: 0x2059, readyProductID: 0x205a),
        CameraModel(name: "VG-STC3000", bootProductID: 0x205c, readyProductID: 0x205d),
        CameraModel(name: "VG-STC4000", bootProductID: 0x2061, readyProductID: 0x2062),
        CameraModel(name: "VG-STC5000", bootProductID: 0x2065, readyProductID: 0x2066),
    ]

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

    private struct CameraModel {
        let name: String
        let bootProductID: Int
        let readyProductID: Int
    }

    private enum CameraState {
        case ready(CameraModel)
        case needsFirmware(CameraModel)
        case disconnected
        case unknown
        case loaderMissing
    }

    private func updateStatusIcon(state: CameraState) {
        guard let button = statusItem.button else { return }
        switch state {
        case .ready:
            button.image = NSImage(systemSymbolName: "video.fill", accessibilityDescription: "SamCam Ready")
            button.title = ""
        case .needsFirmware, .loaderMissing:
            button.image = NSImage(systemSymbolName: "video.badge.exclamationmark", accessibilityDescription: "SamCam Needs Firmware")
            button.title = ""
        case .disconnected, .unknown:
            button.image = NSImage(systemSymbolName: "video.slash", accessibilityDescription: "SamCam Disconnected")
            button.title = ""
        }
    }

    private struct ProcessResult {
        let status: Int32
        let output: String
    }

    private func runProcess(_ executable: String, _ arguments: [String], environment: [String: String]? = nil) -> ProcessResult {
        let task = Process()
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = arguments
        if let environment = environment {
            task.environment = environment
        }
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return ProcessResult(status: task.terminationStatus, output: String(data: data, encoding: .utf8) ?? "")
        } catch {
            return ProcessResult(status: 1, output: "")
        }
    }

    private func isExecutable(_ path: String) -> Bool {
        FileManager.default.isExecutableFile(atPath: path)
    }

    private func brewPrefix() -> String? {
        if let prefix = ProcessInfo.processInfo.environment["HOMEBREW_PREFIX"], !prefix.isEmpty {
            return prefix
        }
        for candidate in ["/opt/homebrew", "/usr/local"] {
            if FileManager.default.isExecutableFile(atPath: candidate + "/bin/brew") {
                return candidate
            }
        }
        let result = runProcess("/usr/bin/env", ["brew", "--prefix"])
        let prefix = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return (result.status == 0 && !prefix.isEmpty) ? prefix : nil
    }

    private func resolveLoaderPath() -> String? {
        let env = ProcessInfo.processInfo.environment
        for key in ["SAMCAM_FWLOADER", "SAMSUNG_TVCAM_FWLOADER"] {
            if let override = env[key], isExecutable(override) {
                return override
            }
        }

        var candidates: [String] = []
        if let exeDir = Bundle.main.executableURL?.deletingLastPathComponent().path {
            candidates.append(exeDir + "/samsung_tvcam_fwload")
            candidates.append(exeDir + "/samsung_tvcam_fwload_local")
        }
        if let prefix = brewPrefix() {
            candidates.append(prefix + "/bin/samsung_tvcam_fwload")
            candidates.append(prefix + "/bin/samsung_tvcam_fwload_local")
        }
        candidates.append(contentsOf: [
            "/opt/homebrew/bin/samsung_tvcam_fwload",
            "/usr/local/bin/samsung_tvcam_fwload",
            "/opt/homebrew/bin/samsung_tvcam_fwload_local",
            "/usr/local/bin/samsung_tvcam_fwload_local",
        ])

        if let pathEnv = env["PATH"] {
            for dir in pathEnv.split(separator: ":") {
                candidates.append(String(dir) + "/samsung_tvcam_fwload")
                candidates.append(String(dir) + "/samsung_tvcam_fwload_local")
            }
        }

        for path in candidates where isExecutable(path) {
            return path
        }
        return nil
    }

    private func resolveFirmwareDir() -> String? {
        if let override = ProcessInfo.processInfo.environment["SAMSUNG_TVCAM_FW_DIR"],
           FileManager.default.fileExists(atPath: override) {
            return override
        }

        var candidates: [String] = []
        if let resourceDir = Bundle.main.resourceURL?.path {
            candidates.append(resourceDir + "/firmware")
        }
        if let loader = resolveLoaderPath() {
            let loaderDir = URL(fileURLWithPath: loader).deletingLastPathComponent().path
            candidates.append(loaderDir + "/../Resources/firmware")
            candidates.append(loaderDir + "/../share/samcam/firmware")
            candidates.append(loaderDir + "/firmware")
        }
        if let prefix = brewPrefix() {
            candidates.append(prefix + "/share/samcam/firmware")
        }
        candidates.append(contentsOf: [
            "/opt/homebrew/share/samcam/firmware",
            "/usr/local/share/samcam/firmware",
        ])

        for path in candidates {
            let resolved = URL(fileURLWithPath: path).standardizedFileURL.path
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: resolved, isDirectory: &isDir), isDir.boolValue {
                return resolved
            }
        }
        return nil
    }

    private func loaderEnvironment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        if let firmwareDir = resolveFirmwareDir() {
            environment["SAMSUNG_TVCAM_FW_DIR"] = firmwareDir
        }
        let extraPath = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        let currentPath = environment["PATH"] ?? ""
        environment["PATH"] = (extraPath + [currentPath]).filter { !$0.isEmpty }.joined(separator: ":")
        return environment
    }

    private func xmlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private func launchAgentPlist(loaderPath: String, firmwareDir: String?) -> String {
        var environmentEntries = """
            <key>PATH</key>
            <string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
        """
        if let firmwareDir = firmwareDir {
            environmentEntries += """

            <key>SAMSUNG_TVCAM_FW_DIR</key>
            <string>\(xmlEscape(firmwareDir))</string>
        """
        }

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>Label</key>
          <string>\(xmlEscape(launchLabel))</string>
          <key>ProgramArguments</key>
          <array>
            <string>\(xmlEscape(loaderPath))</string>
            <string>-a</string>
          </array>
          <key>RunAtLoad</key>
          <true/>
          <key>StartInterval</key>
          <integer>5</integer>
          <key>EnvironmentVariables</key>
          <dict>
        \(environmentEntries)
          </dict>
        </dict>
        </plist>
        """
    }

    private func isAutoLoadEnabled() -> Bool {
        let uid = getuid()
        let printed = runProcess("/bin/launchctl", ["print", "gui/\(uid)/\(launchLabel)"])
        if printed.status == 0 {
            return true
        }
        let listed = runProcess("/bin/launchctl", ["list"])
        return listed.output.split(separator: "\n").contains { line in
            line.split(whereSeparator: { $0.isWhitespace }).last == Substring(launchLabel)
        }
    }

    private func writeLaunchAgentPlist() -> Bool {
        guard let loaderPath = resolveLoaderPath() else {
            return false
        }
        do {
            try FileManager.default.createDirectory(atPath: launchAgentsDir, withIntermediateDirectories: true)
            let plist = launchAgentPlist(loaderPath: loaderPath, firmwareDir: resolveFirmwareDir())
            try plist.write(toFile: plistPath, atomically: true, encoding: .utf8)
            return true
        } catch {
            return false
        }
    }

    private func usbRegistryDump() -> String {
        let hostDevices = runProcess("/usr/sbin/ioreg", ["-l", "-w0", "-r", "-c", "IOUSBHostDevice"])
        if hostDevices.status == 0 && !hostDevices.output.isEmpty {
            return hostDevices.output
        }
        return runProcess("/usr/sbin/ioreg", ["-p", "IOUSB", "-w0", "-l"]).output
    }

    private func parseIORegInt(_ line: String, key: String) -> Int? {
        guard line.contains("\"\(key)\"") else { return nil }
        guard let equals = line.firstIndex(of: "=") else { return nil }
        let raw = line[line.index(after: equals)...].trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.lowercased().hasPrefix("0x") {
            return Int(raw.dropFirst(2), radix: 16)
        }
        return Int(raw)
    }

    private func connectedSamsungProducts(from dump: String) -> Set<Int> {
        var products = Set<Int>()
        var currentVendor: Int?
        for line in dump.split(separator: "\n", omittingEmptySubsequences: false) {
            let text = String(line)
            if let vendor = parseIORegInt(text, key: "idVendor") {
                currentVendor = vendor
            }
            if let product = parseIORegInt(text, key: "idProduct") {
                if currentVendor == samsungVendorID {
                    products.insert(product)
                }
                currentVendor = nil
            }
        }
        return products
    }

    private func detectCameraState(from dump: String) -> CameraState {
        let products = connectedSamsungProducts(from: dump)
        for model in cameraModels where products.contains(model.readyProductID) {
            return .ready(model)
        }
        for model in cameraModels where products.contains(model.bootProductID) {
            return .needsFirmware(model)
        }
        return .disconnected
    }

    private func refreshState() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let dump = self.usbRegistryDump()
            var state = self.detectCameraState(from: dump)
            if case .needsFirmware = state, self.resolveLoaderPath() == nil {
                state = .loaderMissing
            }
            let autoLoaded = self.isAutoLoadEnabled()

            DispatchQueue.main.async {
                self.autoLoadMenuItem.state = autoLoaded ? .on : .off
                switch state {
                case .ready(let model):
                    self.statusMenuItem.title = "Camera: Ready (\(model.name))"
                    self.updateStatusIcon(state: state)
                case .needsFirmware(let model):
                    self.statusMenuItem.title = "Camera: \(model.name) connected (needs firmware)"
                    self.updateStatusIcon(state: state)
                case .loaderMissing:
                    self.statusMenuItem.title = "Camera: Needs firmware (loader not found)"
                    self.updateStatusIcon(state: state)
                case .disconnected, .unknown:
                    self.statusMenuItem.title = "Camera: Not Connected"
                    self.updateStatusIcon(state: state)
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
            guard let loader = self.resolveLoaderPath() else {
                DispatchQueue.main.async {
                    self.statusMenuItem.title = "Firmware loader not found"
                    self.updateStatusIcon(state: .loaderMissing)
                }
                return
            }
            _ = self.runProcess(loader, ["-a"], environment: self.loaderEnvironment())
            sleep(2)
            self.refreshState()
        }
    }

    @objc private func toggleAutoLoad() {
        let uid = getuid()
        if isAutoLoadEnabled() {
            _ = runProcess("/bin/launchctl", ["bootout", "gui/\(uid)/\(launchLabel)"])
            try? FileManager.default.removeItem(atPath: plistPath)
        } else {
            guard writeLaunchAgentPlist() else {
                statusMenuItem.title = "Could not enable auto-load (loader missing?)"
                refreshState()
                return
            }
            _ = runProcess("/bin/launchctl", ["bootout", "gui/\(uid)/\(launchLabel)"])
            let bootstrap = runProcess("/bin/launchctl", ["bootstrap", "gui/\(uid)", plistPath])
            if bootstrap.status != 0 {
                _ = runProcess("/bin/launchctl", ["load", "-w", plistPath])
            }
            _ = runProcess("/bin/launchctl", ["enable", "gui/\(uid)/\(launchLabel)"])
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
