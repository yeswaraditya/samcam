import Cocoa
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!
    private var autoLoadMenuItem: NSMenuItem!
    private var timer: Timer?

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
        NSApplication.shared.terminate(nil)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
