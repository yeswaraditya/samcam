import Cocoa
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!
    private var autoLoadMenuItem: NSMenuItem!
    private var timer: Timer?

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
        NSApplication.shared.terminate(nil)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
