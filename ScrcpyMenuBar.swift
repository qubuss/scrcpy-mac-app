// ─────────────────────────────────────────────────────────────
// ScrcpyMenuBar.swift
// Native macOS menu bar app for scrcpy (Android screen mirroring)
// https://github.com/JakubFryga/scrcpy-mac-app
// ─────────────────────────────────────────────────────────────

import Cocoa
import UserNotifications

// MARK: - Data Models

struct DeviceInfo {
    let serial: String
    let status: String       // "device", "unauthorized", "offline"
    let model: String
    let manufacturer: String
    let androidVersion: String
    let batteryLevel: String
    let resolution: String
    let ipAddress: String
}

// MARK: - Config Manager

class ConfigManager {
    static let shared = ConfigManager()

    private let configDir: String
    private let configFile: String
    private var values: [String: String] = [:]

    private let defaults: [String: String] = [
        "MAX_FPS": "60",
        "BIT_RATE": "8M",
        "MAX_SIZE": "0",
        "VIDEO_CODEC": "h264",
        "STAY_AWAKE": "false",
        "TURN_SCREEN_OFF": "false",
        "SHOW_TOUCHES": "false",
        "NO_AUDIO": "false",
        "ALWAYS_ON_TOP": "false",
        "SCREENSHOT_DIR": "~/Pictures/Scrcpy",
        "RECORD_DIR": "~/Desktop",
        "LAUNCH_AT_LOGIN": "false",
        "SCREENSHOT_HOTKEY": "cmd+shift+7",
    ]

    private init() {
        let home = NSHomeDirectory()
        configDir = "\(home)/.config/scrcpy-app"
        configFile = "\(configDir)/config"
        load()
    }

    func load() {
        values.removeAll()

        // Ensure config directory exists
        let fm = FileManager.default
        if !fm.fileExists(atPath: configDir) {
            try? fm.createDirectory(atPath: configDir, withIntermediateDirectories: true)
        }

        guard fm.fileExists(atPath: configFile),
              let content = try? String(contentsOfFile: configFile, encoding: .utf8) else {
            return
        }

        for line in content.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            let parts = trimmed.split(separator: "=", maxSplits: 1)
            if parts.count == 2 {
                let key = String(parts[0]).trimmingCharacters(in: .whitespaces)
                var val = String(parts[1]).trimmingCharacters(in: .whitespaces)
                // Remove surrounding quotes if present
                if (val.hasPrefix("\"") && val.hasSuffix("\"")) ||
                   (val.hasPrefix("'") && val.hasSuffix("'")) {
                    val = String(val.dropFirst().dropLast())
                }
                values[key] = val
            }
        }
    }

    func get(_ key: String) -> String {
        return values[key] ?? defaults[key] ?? ""
    }

    func getBool(_ key: String) -> Bool {
        return get(key).lowercased() == "true"
    }

    func set(_ key: String, value: String) {
        values[key] = value
        save()
    }

    func expandPath(_ path: String) -> String {
        if path.hasPrefix("~/") {
            return NSHomeDirectory() + String(path.dropFirst(1))
        }
        return path
    }

    private func save() {
        var lines: [String] = []
        // Preserve comments and structure from original file if exists
        let allKeys = Set(defaults.keys).union(Set(values.keys))
        for key in allKeys.sorted() {
            let val = values[key] ?? defaults[key] ?? ""
            lines.append("\(key)=\(val)")
        }
        let content = lines.joined(separator: "\n") + "\n"
        try? content.write(toFile: configFile, atomically: true, encoding: .utf8)
    }
}

// MARK: - Command Runner

func runCommand(_ command: String, arguments: [String] = []) -> (output: String, exitCode: Int32) {
    let process = Process()
    let pipe = Pipe()

    process.executableURL = URL(fileURLWithPath: command)
    process.arguments = arguments
    process.standardOutput = pipe
    process.standardError = pipe

    // Ensure scrcpy/adb can be found
    var env = ProcessInfo.processInfo.environment
    let extraPaths = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    if let existingPath = env["PATH"] {
        env["PATH"] = "\(extraPaths):\(existingPath)"
    } else {
        env["PATH"] = extraPaths
    }
    process.environment = env

    do {
        try process.run()
        process.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""
        return (output.trimmingCharacters(in: .whitespacesAndNewlines), process.terminationStatus)
    } catch {
        return ("", -1)
    }
}

func findExecutable(_ name: String) -> String? {
    let searchPaths = [
        "/opt/homebrew/bin/\(name)",
        "/usr/local/bin/\(name)",
        "/usr/bin/\(name)",
    ]
    for path in searchPaths {
        if FileManager.default.fileExists(atPath: path) {
            return path
        }
    }
    // Fallback: try `which`
    let result = runCommand("/usr/bin/which", arguments: [name])
    if result.exitCode == 0 && !result.output.isEmpty {
        return result.output
    }
    return nil
}

// MARK: - App Delegate

class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate {

    private var statusItem: NSStatusItem!
    private var statusMenu: NSMenu!

    // Paths to executables
    private var scrcpyPath: String?
    private var adbPath: String?

    // Mirroring state
    private var mirrorProcess: Process?
    private var mirrorSerial: String?
    private var mirrorDeviceName: String?
    private var isMirroring: Bool { return mirrorProcess != nil && mirrorProcess!.isRunning }

    // Recording state
    private var isRecording: Bool = false
    private var recordingProcess: Process?
    private var recordingFile: String?

    // Cached device list
    private var devices: [DeviceInfo] = []

    // Background timer
    private var pollTimer: Timer?

    // Global hotkey event tap
    private var eventTap: CFMachPort?

    // MARK: - App Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Request notification permission & set delegate
        let notificationCenter = UNUserNotificationCenter.current()
        notificationCenter.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        notificationCenter.delegate = self

        // Find executables
        scrcpyPath = findExecutable("scrcpy")
        adbPath = findExecutable("adb")

        // Check prerequisites
        if scrcpyPath == nil || adbPath == nil {
            showPrerequisiteAlert()
        }

        // Start adb server silently
        if let adb = adbPath {
            DispatchQueue.global(qos: .background).async {
                _ = runCommand(adb, arguments: ["start-server"])
            }
        }

        // Setup menu bar
        setupStatusItem()

        // Setup global hotkey (⌘⇧7 for screenshot)
        setupGlobalHotkey()

        // Start background polling timer (every 5 seconds)
        pollTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.backgroundPoll()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopMirror()
        stopRecording()
        pollTimer?.invalidate()
        if let tap = eventTap { CFMachPortInvalidate(tap) }
    }

    // MARK: - Status Bar Setup

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            if #available(macOS 11.0, *) {
                let config = NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)
                button.image = NSImage(systemSymbolName: "iphone", accessibilityDescription: "Scrcpy")?.withSymbolConfiguration(config)
            } else {
                button.title = "📱"
            }
        }

        statusMenu = NSMenu()
        statusMenu.delegate = self
        statusItem.menu = statusMenu
    }

    // MARK: - Menu Building (NSMenuDelegate)

    func menuWillOpen(_ menu: NSMenu) {
        refreshDeviceList()
        rebuildMenu()
    }

    private func rebuildMenu() {
        statusMenu.removeAllItems()

        // Status header
        if isMirroring, let name = mirrorDeviceName {
            let statusItem = NSMenuItem(title: "🟢 Mirroring: \(name)", action: nil, keyEquivalent: "")
            statusItem.isEnabled = false
            statusMenu.addItem(statusItem)
        } else if devices.isEmpty {
            let statusItem = NSMenuItem(title: "⚪ No devices connected", action: nil, keyEquivalent: "")
            statusItem.isEnabled = false
            statusMenu.addItem(statusItem)
        } else {
            let count = devices.filter { $0.status == "device" }.count
            let statusItem = NSMenuItem(title: "🟡 \(count) device\(count == 1 ? "" : "s") connected", action: nil, keyEquivalent: "")
            statusItem.isEnabled = false
            statusMenu.addItem(statusItem)
        }

        statusMenu.addItem(NSMenuItem.separator())

        // Device list
        if scrcpyPath == nil || adbPath == nil {
            let item = NSMenuItem(title: "⚠️ scrcpy/adb not found", action: #selector(showPrerequisiteAlert), keyEquivalent: "")
            item.target = self
            statusMenu.addItem(item)
        } else if !devices.isEmpty {
            for device in devices {
                if device.status == "device" {
                    let displayName = device.model.isEmpty ? device.serial : "\(device.model)"
                    let batteryStr = device.batteryLevel.isEmpty ? "" : " (\(device.batteryLevel)%)"

                    if isMirroring && mirrorSerial == device.serial {
                        // This device is being mirrored — show stop option
                        let item = NSMenuItem(title: "⏹ Stop Mirroring — \(displayName)", action: #selector(stopMirrorAction), keyEquivalent: "")
                        item.target = self
                        let attrs: [NSAttributedString.Key: Any] = [
                            .foregroundColor: NSColor.systemRed,
                            .font: NSFont.systemFont(ofSize: 14, weight: .medium)
                        ]
                        item.attributedTitle = NSAttributedString(string: "⏹ Stop Mirroring — \(displayName)", attributes: attrs)
                        statusMenu.addItem(item)
                    } else if !isMirroring {
                        // Available device — show mirror option
                        let item = NSMenuItem(title: "📱 Mirror \(displayName)\(batteryStr)", action: #selector(mirrorDeviceAction(_:)), keyEquivalent: "")
                        item.target = self
                        item.representedObject = device.serial
                        statusMenu.addItem(item)
                    } else {
                        // Another device is being mirrored, show this one as inactive
                        let item = NSMenuItem(title: "  \(displayName)\(batteryStr)", action: nil, keyEquivalent: "")
                        item.isEnabled = false
                        statusMenu.addItem(item)
                    }
                } else {
                    // Unauthorized or offline device
                    let statusEmoji = device.status == "unauthorized" ? "🔒" : "⚫"
                    let item = NSMenuItem(title: "\(statusEmoji) \(device.serial) (\(device.status))", action: nil, keyEquivalent: "")
                    item.isEnabled = false
                    statusMenu.addItem(item)
                }
            }
        }

        statusMenu.addItem(NSMenuItem.separator())

        // Actions (only when a device is available)
        let hasActiveDevice = isMirroring || devices.contains(where: { $0.status == "device" })
        if hasActiveDevice {
            // Screenshot
            let screenshotItem = NSMenuItem(title: "📸 Screenshot", action: #selector(takeScreenshotAction), keyEquivalent: "")
            screenshotItem.target = self
            screenshotItem.isEnabled = devices.contains(where: { $0.status == "device" })
            statusMenu.addItem(screenshotItem)

            // Recording
            if isRecording {
                let stopRecItem = NSMenuItem(title: "⏹ Stop Recording", action: #selector(stopRecordingAction), keyEquivalent: "")
                stopRecItem.target = self
                let attrs: [NSAttributedString.Key: Any] = [
                    .foregroundColor: NSColor.systemRed,
                    .font: NSFont.systemFont(ofSize: 14, weight: .medium)
                ]
                stopRecItem.attributedTitle = NSAttributedString(string: "⏹ Stop Recording", attributes: attrs)
                statusMenu.addItem(stopRecItem)
            } else {
                let recordItem = NSMenuItem(title: "🎥 Record Screen", action: #selector(startRecordingAction), keyEquivalent: "")
                recordItem.target = self
                recordItem.isEnabled = devices.contains(where: { $0.status == "device" })
                statusMenu.addItem(recordItem)
            }

            // Device Info
            let infoItem = NSMenuItem(title: "ℹ️ Device Info", action: #selector(showDeviceInfoAction), keyEquivalent: "")
            infoItem.target = self
            statusMenu.addItem(infoItem)

            statusMenu.addItem(NSMenuItem.separator())
        }

        // Wireless Connect
        let wirelessItem = NSMenuItem(title: "🔌 Wireless Connect...", action: #selector(wirelessConnectAction), keyEquivalent: "")
        wirelessItem.target = self
        wirelessItem.isEnabled = adbPath != nil
        statusMenu.addItem(wirelessItem)

        // Settings submenu
        statusMenu.addItem(buildSettingsSubmenu())

        statusMenu.addItem(NSMenuItem.separator())

        // Quit
        let quitItem = NSMenuItem(title: "Quit Scrcpy", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        statusMenu.addItem(quitItem)
    }

    // MARK: - Device Discovery

    private func refreshDeviceList() {
        devices = getDevices()
    }

    private func getDevices() -> [DeviceInfo] {
        guard let adb = adbPath else { return [] }

        let result = runCommand(adb, arguments: ["devices"])
        if result.exitCode != 0 { return [] }

        var deviceList: [DeviceInfo] = []
        let lines = result.output.components(separatedBy: .newlines)

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("List of") || trimmed.hasPrefix("*") { continue }

            let parts = trimmed.split(separator: "\t", maxSplits: 1)
            if parts.count >= 2 {
                let serial = String(parts[0])
                let status = String(parts[1]).trimmingCharacters(in: .whitespaces)

                if status == "device" {
                    let info = getDeviceInfo(serial: serial)
                    deviceList.append(info)
                } else {
                    deviceList.append(DeviceInfo(
                        serial: serial, status: status,
                        model: "", manufacturer: "",
                        androidVersion: "", batteryLevel: "",
                        resolution: "", ipAddress: ""
                    ))
                }
            }
        }

        return deviceList
    }

    private func getDeviceInfo(serial: String) -> DeviceInfo {
        guard let adb = adbPath else {
            return DeviceInfo(serial: serial, status: "device",
                            model: "", manufacturer: "",
                            androidVersion: "", batteryLevel: "",
                            resolution: "", ipAddress: "")
        }

        let model = runCommand(adb, arguments: ["-s", serial, "shell", "getprop", "ro.product.model"]).output
        let manufacturer = runCommand(adb, arguments: ["-s", serial, "shell", "getprop", "ro.product.manufacturer"]).output
        let androidVer = runCommand(adb, arguments: ["-s", serial, "shell", "getprop", "ro.build.version.release"]).output

        // Battery level
        let batteryOutput = runCommand(adb, arguments: ["-s", serial, "shell", "dumpsys", "battery"]).output
        var batteryLevel = ""
        for line in batteryOutput.components(separatedBy: .newlines) {
            if line.contains("level:") {
                batteryLevel = line.components(separatedBy: ":").last?.trimmingCharacters(in: .whitespaces) ?? ""
                break
            }
        }

        // Screen resolution
        let sizeOutput = runCommand(adb, arguments: ["-s", serial, "shell", "wm", "size"]).output
        var resolution = ""
        if let range = sizeOutput.range(of: "Physical size: ") {
            resolution = String(sizeOutput[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // IP address
        let ipOutput = runCommand(adb, arguments: ["-s", serial, "shell", "ip", "route"]).output
        var ipAddress = ""
        for line in ipOutput.components(separatedBy: .newlines) {
            if line.contains("src ") {
                let parts = line.components(separatedBy: "src ")
                if parts.count > 1 {
                    ipAddress = parts[1].components(separatedBy: " ").first ?? ""
                }
                break
            }
        }

        return DeviceInfo(
            serial: serial, status: "device",
            model: model, manufacturer: manufacturer,
            androidVersion: androidVer, batteryLevel: batteryLevel,
            resolution: resolution, ipAddress: ipAddress
        )
    }

    // MARK: - Mirror / Stop

    @objc private func mirrorDeviceAction(_ sender: NSMenuItem) {
        guard let serial = sender.representedObject as? String else { return }
        startMirror(serial: serial)
    }

    private func startMirror(serial: String) {
        guard let scrcpy = scrcpyPath else { return }

        // Stop existing mirror if any
        if isMirroring {
            stopMirror()
        }

        let config = ConfigManager.shared

        // Build scrcpy arguments
        var args: [String] = ["-s", serial]

        let maxFps = config.get("MAX_FPS")
        if !maxFps.isEmpty && maxFps != "0" {
            args.append(contentsOf: ["--max-fps", maxFps])
        }

        let bitRate = config.get("BIT_RATE")
        if !bitRate.isEmpty {
            args.append(contentsOf: ["--video-bit-rate", bitRate])
        }

        let maxSize = config.get("MAX_SIZE")
        if !maxSize.isEmpty && maxSize != "0" {
            args.append(contentsOf: ["--max-size", maxSize])
        }

        let codec = config.get("VIDEO_CODEC")
        if !codec.isEmpty && codec != "h264" {
            args.append(contentsOf: ["--video-codec", codec])
        }

        if config.getBool("STAY_AWAKE") { args.append("--stay-awake") }
        if config.getBool("TURN_SCREEN_OFF") { args.append("--turn-screen-off") }
        if config.getBool("SHOW_TOUCHES") { args.append("--show-touches") }
        if config.getBool("NO_AUDIO") { args.append("--no-audio") }
        if config.getBool("ALWAYS_ON_TOP") { args.append("--always-on-top") }

        // Find the device name for display
        let deviceInfo = devices.first(where: { $0.serial == serial })
        mirrorDeviceName = deviceInfo?.model.isEmpty == false ? deviceInfo!.model : serial
        mirrorSerial = serial

        // Save as recent device
        let recentFile = NSHomeDirectory() + "/.config/scrcpy-app/recent_device"
        try? serial.write(toFile: recentFile, atomically: true, encoding: .utf8)

        // Log
        let logFile = NSHomeDirectory() + "/.config/scrcpy-app/scrcpy.log"
        let logEntry = "\n[\(dateString())] Starting mirror: \(scrcpy) \(args.joined(separator: " "))\n"
        if let data = logEntry.data(using: .utf8),
           let handle = FileHandle(forWritingAtPath: logFile) {
            handle.seekToEndOfFile()
            handle.write(data)
            handle.closeFile()
        } else {
            try? logEntry.write(toFile: logFile, atomically: true, encoding: .utf8)
        }

        // Start scrcpy process
        let process = Process()
        process.executableURL = URL(fileURLWithPath: scrcpy)
        process.arguments = args

        var env = ProcessInfo.processInfo.environment
        let extraPaths = "/opt/homebrew/bin:/usr/local/bin"
        if let existingPath = env["PATH"] {
            env["PATH"] = "\(extraPaths):\(existingPath)"
        } else {
            env["PATH"] = extraPaths
        }
        process.environment = env

        // Redirect output to log
        let logPipe = Pipe()
        process.standardOutput = logPipe
        process.standardError = logPipe

        // Write scrcpy output to log file in background
        logPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { return }
            if let handle = FileHandle(forWritingAtPath: logFile) {
                handle.seekToEndOfFile()
                handle.write(data)
                handle.closeFile()
            }
        }

        // Handle process exit
        process.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async {
                guard let self = self else { return }
                let exitCode = proc.terminationStatus
                self.mirrorProcess = nil
                let exitedSerial = self.mirrorSerial ?? "unknown"
                let exitedName = self.mirrorDeviceName ?? "unknown"
                self.mirrorSerial = nil
                self.mirrorDeviceName = nil
                self.updateStatusIcon(connected: !self.devices.isEmpty)

                if exitCode != 0 && exitCode != 15 /* SIGTERM = normal stop */ {
                    self.showNotification(
                        title: "Scrcpy Stopped",
                        message: "Mirroring \(exitedName) ended unexpectedly (exit code \(exitCode))"
                    )
                }

                // Log
                let logEntry = "[\(dateString())] Mirror stopped for \(exitedSerial) (exit code: \(exitCode))\n"
                if let data = logEntry.data(using: .utf8),
                   let handle = FileHandle(forWritingAtPath: logFile) {
                    handle.seekToEndOfFile()
                    handle.write(data)
                    handle.closeFile()
                }
            }
        }

        do {
            try process.run()
            mirrorProcess = process
            updateStatusIcon(connected: true)
            showNotification(title: "Scrcpy", message: "Mirroring \(mirrorDeviceName ?? serial)")
        } catch {
            mirrorProcess = nil
            mirrorSerial = nil
            mirrorDeviceName = nil
            showNotification(title: "Scrcpy Error", message: "Failed to start mirroring: \(error.localizedDescription)")
        }
    }

    private func stopMirror() {
        guard let process = mirrorProcess, process.isRunning else {
            mirrorProcess = nil
            mirrorSerial = nil
            mirrorDeviceName = nil
            return
        }
        process.terminate()
        // Process terminationHandler will clean up state
    }

    @objc private func stopMirrorAction() {
        stopMirror()
    }

    // MARK: - Background Polling

    private func backgroundPoll() {
        // Don't poll while menu is open (menuWillOpen handles it)
        if statusMenu.highlightedItem != nil { return }

        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let newDevices = self.getDevices()

            DispatchQueue.main.async {
                self.devices = newDevices
                let hasDevices = !newDevices.isEmpty

                // Update icon
                self.updateStatusIcon(connected: self.isMirroring || hasDevices)

                // Check if mirroring process died
                if self.mirrorProcess != nil && !(self.mirrorProcess?.isRunning ?? false) {
                    self.mirrorProcess = nil
                    self.mirrorSerial = nil
                    self.mirrorDeviceName = nil
                }
            }
        }
    }

    private func updateStatusIcon(connected: Bool) {
        guard let button = statusItem.button else { return }

        if #available(macOS 11.0, *) {
            let symbolName = isMirroring ? "iphone.radiowaves.left.and.right" :
                            connected ? "iphone" : "iphone"
            let config = NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)
            button.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Scrcpy")?.withSymbolConfiguration(config)
        }
    }

    // MARK: - Prerequisite Check

    @objc private func showPrerequisiteAlert() {
        // Bring app to front for alert
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = "Missing Dependencies"
        alert.alertStyle = .warning

        var missing: [String] = []
        if scrcpyPath == nil { missing.append("scrcpy") }
        if adbPath == nil { missing.append("adb") }

        alert.informativeText = """
        The following tools are required but not found:
        \(missing.joined(separator: ", "))

        Install them using Homebrew:
          brew install scrcpy

        This will also install adb automatically.

        After installing, restart Scrcpy from the menu bar.
        """

        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Open Terminal")

        let response = alert.runModal()
        if response == .alertSecondButtonReturn {
            // Open Terminal to help user install
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Terminal")!)
            // Better: open Terminal.app directly
            if let terminalURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
                NSWorkspace.shared.open(terminalURL)
            }
        }
    }

    // MARK: - Notifications

    private func showNotification(title: String, message: String, filePath: String? = nil) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = message
        content.sound = .default

        if let path = filePath {
            content.userInfo = ["filePath": path]
        }

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil // Deliver immediately
        )
        UNUserNotificationCenter.current().add(request)
    }

    // Show notification even when app is in foreground
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    // Handle notification click — open file/folder in Finder
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let userInfo = response.notification.request.content.userInfo
        if let filePath = userInfo["filePath"] as? String {
            let url = URL(fileURLWithPath: filePath)
            if FileManager.default.fileExists(atPath: filePath) {
                // Select the file in Finder
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } else {
                // File gone — open the parent folder
                let folder = url.deletingLastPathComponent()
                NSWorkspace.shared.open(folder)
            }
        }
        completionHandler()
    }

    // MARK: - Actions

    @objc private func quitApp() {
        stopMirror()
        stopRecording()
        NSApp.terminate(nil)
    }

    // MARK: - Screenshot

    @objc private func takeScreenshotAction() {
        // Use the mirrored device or first available device
        let serial = mirrorSerial ?? devices.first(where: { $0.status == "device" })?.serial
        guard let deviceSerial = serial, let adb = adbPath else {
            showNotification(title: "Screenshot Error", message: "No device available")
            return
        }
        takeScreenshot(serial: deviceSerial, adbPath: adb)
    }

    private func takeScreenshot(serial: String, adbPath: String) {
        let config = ConfigManager.shared
        let screenshotDir = config.expandPath(config.get("SCREENSHOT_DIR"))

        // Ensure directory exists
        try? FileManager.default.createDirectory(atPath: screenshotDir, withIntermediateDirectories: true)

        let timestamp = dateString().replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: ":", with: "-")
        let filename = "screenshot_\(timestamp).png"
        let filepath = "\(screenshotDir)/\(filename)"

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // Use adb exec-out screencap -p > file
            let process = Process()
            process.executableURL = URL(fileURLWithPath: adbPath)
            process.arguments = ["-s", serial, "exec-out", "screencap", "-p"]

            // Set PATH so adb can find its dependencies
            var env = ProcessInfo.processInfo.environment
            let extraPaths = "/opt/homebrew/bin:/usr/local/bin"
            if let existingPath = env["PATH"] {
                env["PATH"] = "\(extraPaths):\(existingPath)"
            } else {
                env["PATH"] = extraPaths
            }
            process.environment = env

            let outputPipe = Pipe()
            process.standardOutput = outputPipe
            process.standardError = FileHandle.nullDevice

            do {
                try process.run()

                // IMPORTANT: Read data BEFORE waitUntilExit to avoid pipe buffer deadlock
                let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()

                if process.terminationStatus != 0 {
                    DispatchQueue.main.async {
                        self?.showNotification(title: "Screenshot Failed", message: "adb screencap exited with code \(process.terminationStatus)")
                    }
                    return
                }

                if data.count > 100 { // Valid PNG is at least a few hundred bytes
                    try data.write(to: URL(fileURLWithPath: filepath))
                    DispatchQueue.main.async {
                        self?.showNotification(title: "Screenshot Saved", message: filename, filePath: filepath)
                    }
                } else {
                    DispatchQueue.main.async {
                        self?.showNotification(title: "Screenshot Failed", message: "Device returned empty image (\(data.count) bytes)")
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self?.showNotification(title: "Screenshot Error", message: error.localizedDescription)
                }
            }
        }
    }

    // MARK: - Screen Recording

    @objc private func startRecordingAction() {
        let serial = mirrorSerial ?? devices.first(where: { $0.status == "device" })?.serial
        guard let deviceSerial = serial, let scrcpy = scrcpyPath else {
            showNotification(title: "Recording Error", message: "No device available")
            return
        }
        startRecording(serial: deviceSerial, scrcpyPath: scrcpy)
    }

    private func startRecording(serial: String, scrcpyPath: String) {
        NSApp.activate(ignoringOtherApps: true)

        let config = ConfigManager.shared
        let recordDir = config.expandPath(config.get("RECORD_DIR"))

        let panel = NSSavePanel()
        panel.title = "Save Screen Recording"
        panel.nameFieldStringValue = "recording_\(dateString().replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: ":", with: "-")).mp4"
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.directoryURL = URL(fileURLWithPath: recordDir)

        guard panel.runModal() == .OK, let url = panel.url else { return }

        // Remember directory
        config.set("RECORD_DIR", value: url.deletingLastPathComponent().path)

        recordingFile = url.path

        let process = Process()
        process.executableURL = URL(fileURLWithPath: scrcpyPath)
        process.arguments = ["-s", serial, "--no-playback", "--record", url.path]

        var env = ProcessInfo.processInfo.environment
        let extraPaths = "/opt/homebrew/bin:/usr/local/bin"
        if let existingPath = env["PATH"] {
            env["PATH"] = "\(extraPaths):\(existingPath)"
        } else {
            env["PATH"] = extraPaths
        }
        process.environment = env

        process.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async {
                self?.isRecording = false
                self?.recordingProcess = nil
                if let file = self?.recordingFile {
                    self?.showNotification(title: "Recording Saved", message: URL(fileURLWithPath: file).lastPathComponent, filePath: file)
                }
                self?.recordingFile = nil
            }
        }

        do {
            try process.run()
            recordingProcess = process
            isRecording = true
            showNotification(title: "Recording Started", message: "Recording to \(url.lastPathComponent)")
        } catch {
            showNotification(title: "Recording Error", message: error.localizedDescription)
        }
    }

    private func stopRecording() {
        guard let process = recordingProcess, process.isRunning else {
            isRecording = false
            recordingProcess = nil
            return
        }
        process.interrupt() // SIGINT — scrcpy saves the file properly on interrupt
    }

    @objc private func stopRecordingAction() {
        stopRecording()
    }

    // MARK: - Device Info

    @objc private func showDeviceInfoAction() {
        let serial = mirrorSerial ?? devices.first(where: { $0.status == "device" })?.serial
        guard let deviceSerial = serial else { return }

        let device = devices.first(where: { $0.serial == deviceSerial }) ?? getDeviceInfo(serial: deviceSerial)

        let info = """
        Model: \(device.model)
        Manufacturer: \(device.manufacturer)
        Android: \(device.androidVersion)
        Battery: \(device.batteryLevel)%
        Resolution: \(device.resolution)
        Serial: \(device.serial)
        IP: \(device.ipAddress.isEmpty ? "N/A" : device.ipAddress)
        """

        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Device Info — \(device.model.isEmpty ? device.serial : device.model)"
        alert.informativeText = info
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Copy to Clipboard")

        if alert.runModal() == .alertSecondButtonReturn {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(info, forType: .string)
        }
    }

    // MARK: - Wireless ADB

    @objc private func wirelessConnectAction() {
        guard let adb = adbPath else { return }

        // Use osascript dialog for IP input
        let script = """
        tell application "System Events"
            set dialogResult to display dialog "Enter device IP address and port:" \
                default answer "192.168.1.100:5555" \
                with title "Wireless ADB Connect" \
                buttons {"Cancel", "Connect"} default button "Connect"
            return text returned of dialogResult
        end tell
        """

        let result = runCommand("/usr/bin/osascript", arguments: ["-e", script])
        if result.exitCode != 0 || result.output.isEmpty { return }

        let address = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        if address.isEmpty { return }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let connectResult = runCommand(adb, arguments: ["connect", address])
            DispatchQueue.main.async {
                if connectResult.output.contains("connected") {
                    self?.showNotification(title: "Wireless ADB", message: "Connected to \(address)")
                } else {
                    self?.showNotification(title: "Wireless ADB Failed", message: connectResult.output)
                }
            }
        }
    }

    // MARK: - Settings Submenu

    private func buildSettingsSubmenu() -> NSMenuItem {
        let settingsItem = NSMenuItem(title: "⚙️ Settings", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        let config = ConfigManager.shared

        // Text input settings
        let textSettings: [(key: String, label: String)] = [
            ("MAX_FPS", "Max FPS"),
            ("BIT_RATE", "Bitrate"),
            ("MAX_SIZE", "Max Size (0=unlimited)"),
        ]
        for setting in textSettings {
            let val = config.get(setting.key)
            let item = NSMenuItem(title: "\(setting.label): \(val)", action: #selector(editTextSetting(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = [setting.key, setting.label] as [String]
            submenu.addItem(item)
        }

        // Video codec picker
        let codec = config.get("VIDEO_CODEC")
        let codecItem = NSMenuItem(title: "Video Codec: \(codec)", action: #selector(editCodecSetting), keyEquivalent: "")
        codecItem.target = self
        submenu.addItem(codecItem)

        submenu.addItem(NSMenuItem.separator())

        // Toggle settings
        let toggleSettings: [(key: String, label: String)] = [
            ("STAY_AWAKE", "Stay Awake"),
            ("TURN_SCREEN_OFF", "Turn Screen Off"),
            ("SHOW_TOUCHES", "Show Touches"),
            ("NO_AUDIO", "No Audio"),
            ("ALWAYS_ON_TOP", "Always On Top"),
        ]
        for setting in toggleSettings {
            let enabled = config.getBool(setting.key)
            let item = NSMenuItem(title: "\(enabled ? "✓" : "✗") \(setting.label)", action: #selector(toggleSetting(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = setting.key
            submenu.addItem(item)
        }

        submenu.addItem(NSMenuItem.separator())

        // Screenshot folder
        let ssDir = config.get("SCREENSHOT_DIR")
        let ssDirItem = NSMenuItem(title: "Screenshot Folder: \(ssDir)", action: #selector(chooseScreenshotDir), keyEquivalent: "")
        ssDirItem.target = self
        submenu.addItem(ssDirItem)

        // Launch at login
        let launchEnabled = config.getBool("LAUNCH_AT_LOGIN")
        let launchItem = NSMenuItem(title: "\(launchEnabled ? "✓" : "✗") Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchItem.target = self
        submenu.addItem(launchItem)

        settingsItem.submenu = submenu
        return settingsItem
    }

    @objc private func editTextSetting(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? [String], info.count == 2 else { return }
        let key = info[0]
        let label = info[1]
        let current = ConfigManager.shared.get(key)

        let script = """
        tell application "System Events"
            set dialogResult to display dialog "Enter value for \(label):" \
                default answer "\(current)" \
                with title "Scrcpy Settings" \
                buttons {"Cancel", "Save"} default button "Save"
            return text returned of dialogResult
        end tell
        """

        let result = runCommand("/usr/bin/osascript", arguments: ["-e", script])
        if result.exitCode == 0 && !result.output.isEmpty {
            ConfigManager.shared.set(key, value: result.output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    @objc private func editCodecSetting() {
        let current = ConfigManager.shared.get("VIDEO_CODEC")
        let script = """
        tell application "System Events"
            set codecChoice to choose from list {"h264", "h265", "av1"} \
                with title "Video Codec" \
                with prompt "Select video codec:" \
                default items {"\(current)"}
            if codecChoice is not false then
                return item 1 of codecChoice
            end if
        end tell
        """

        let result = runCommand("/usr/bin/osascript", arguments: ["-e", script])
        if result.exitCode == 0 && !result.output.isEmpty {
            ConfigManager.shared.set("VIDEO_CODEC", value: result.output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    @objc private func toggleSetting(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        let current = ConfigManager.shared.getBool(key)
        ConfigManager.shared.set(key, value: current ? "false" : "true")
    }

    @objc private func chooseScreenshotDir() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = "Choose Screenshot Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        let current = ConfigManager.shared.expandPath(ConfigManager.shared.get("SCREENSHOT_DIR"))
        panel.directoryURL = URL(fileURLWithPath: current)

        if panel.runModal() == .OK, let url = panel.url {
            // Store with ~ prefix if under home directory
            let home = NSHomeDirectory()
            let path = url.path.hasPrefix(home) ? "~" + url.path.dropFirst(home.count) : url.path
            ConfigManager.shared.set("SCREENSHOT_DIR", value: path)
        }
    }

    // MARK: - Launch at Login

    @objc private func toggleLaunchAtLogin() {
        let config = ConfigManager.shared
        let current = config.getBool("LAUNCH_AT_LOGIN")
        let newValue = !current

        let plistPath = NSHomeDirectory() + "/Library/LaunchAgents/com.jakubfryga.scrcpy-app.plist"

        if newValue {
            // Create LaunchAgent plist
            let appPath = Bundle.main.executablePath ?? "/Applications/Scrcpy.app/Contents/MacOS/ScrcpyMenuBar"
            let plistContent = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key>
                <string>com.jakubfryga.scrcpy-app</string>
                <key>ProgramArguments</key>
                <array>
                    <string>\(appPath)</string>
                </array>
                <key>RunAtLoad</key>
                <true/>
            </dict>
            </plist>
            """
            try? FileManager.default.createDirectory(
                atPath: NSHomeDirectory() + "/Library/LaunchAgents",
                withIntermediateDirectories: true
            )
            try? plistContent.write(toFile: plistPath, atomically: true, encoding: .utf8)
            showNotification(title: "Scrcpy", message: "Will launch at login")
        } else {
            // Remove LaunchAgent plist
            try? FileManager.default.removeItem(atPath: plistPath)
            showNotification(title: "Scrcpy", message: "Removed from login items")
        }

        config.set("LAUNCH_AT_LOGIN", value: newValue ? "true" : "false")
    }

    // MARK: - Global Hotkey (⌘⇧7 for Screenshot)

    private func setupGlobalHotkey() {
        // Check accessibility permission
        let options = [kAXTrustedCheckOptionPrompt.takeRetainedValue(): true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)

        if !trusted {
            // Will prompt user; hotkey won't work until they grant permission and restart
            return
        }

        func eventCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
            if type == .keyDown {
                let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
                let flags = event.flags

                // Key code 26 = "7", check for ⌘⇧
                if keyCode == 26 &&
                   flags.contains(.maskCommand) &&
                   flags.contains(.maskShift) {
                    // Trigger screenshot on main thread
                    DispatchQueue.main.async {
                        let del = Unmanaged<AppDelegate>.fromOpaque(refcon!).takeUnretainedValue()
                        del.takeScreenshotAction()
                    }
                    return nil // Consume the event
                }
            }
            // Re-enable tap if it gets disabled
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let refcon = refcon {
                    let del = Unmanaged<AppDelegate>.fromOpaque(refcon).takeUnretainedValue()
                    if let tap = del.eventTap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                }
            }
            return Unmanaged.passRetained(event)
        }

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let eventMask: CGEventMask = (1 << CGEventType.keyDown.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: eventCallback,
            userInfo: refcon
        ) else {
            // Failed to create event tap — accessibility permission not granted
            return
        }

        eventTap = tap
        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }
}

// MARK: - Helpers

func dateString() -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return formatter.string(from: Date())
}

// MARK: - Main Entry Point

let app = NSApplication.shared
app.setActivationPolicy(.accessory) // No dock icon
let delegate = AppDelegate()
app.delegate = delegate
app.run()
