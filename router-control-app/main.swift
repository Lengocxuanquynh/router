import Cocoa
import Darwin

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let rootDir = "/Users/chloe/Documents/Project/router"
    private let startScript = "/Users/chloe/Documents/Project/router/start-router-stack.sh"
    private let stopScript = "/Users/chloe/Documents/Project/router/stop-router-stack.sh"
    private let switchCodexScript = "/Users/chloe/Documents/Project/router/switch-codex-mode.sh"
    private let launchAgentLabel = "com.chloe.router-control"
    private var launchAgentPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return "\(home)/Library/LaunchAgents/\(launchAgentLabel).plist"
    }
    private var codexConfigPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return "\(home)/.codex/config.toml"
    }

    private var statusItem: NSStatusItem!
    private var pollTimer: Timer?
    private var isBusy = false
    private var freellmapiUp = false
    private var nineRouterUp = false

    private var freellmapiStatusItem = NSMenuItem(title: "FreeLLMAPI (3001): Đang kiểm tra...", action: nil, keyEquivalent: "")
    private var nineRouterStatusItem = NSMenuItem(title: "9Router (20128): Đang kiểm tra...", action: nil, keyEquivalent: "")
    private var startMenuItem: NSMenuItem!
    private var stopMenuItem: NSMenuItem!
    private var restartMenuItem: NSMenuItem!
    private var autoStartMenuItem: NSMenuItem!

    private var modeFlyRouterItem: NSMenuItem!
    private var modeFreeLLMAPIItem: NSMenuItem!
    private var modeOpenAIItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        setupMenu()
        updateUI()
        refreshStatus()

        pollTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.refreshStatus()
        }
    }

    private func setupMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let header = NSMenuItem(title: "Router Control (Localhost Only)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        freellmapiStatusItem.isEnabled = false
        nineRouterStatusItem.isEnabled = false
        menu.addItem(freellmapiStatusItem)
        menu.addItem(nineRouterStatusItem)

        menu.addItem(NSMenuItem.separator())

        startMenuItem = NSMenuItem(title: "▶  Bật toàn bộ Router", action: #selector(handleStart), keyEquivalent: "s")
        startMenuItem.target = self
        menu.addItem(startMenuItem)

        stopMenuItem = NSMenuItem(title: "■  Tắt toàn bộ Router", action: #selector(handleStop), keyEquivalent: "x")
        stopMenuItem.target = self
        menu.addItem(stopMenuItem)

        restartMenuItem = NSMenuItem(title: "↻  Khởi động lại Router", action: #selector(handleRestart), keyEquivalent: "r")
        restartMenuItem.target = self
        menu.addItem(restartMenuItem)

        menu.addItem(NSMenuItem.separator())

        let codexHeader = NSMenuItem(title: "Chế độ Codex (chọn xong Reload VS Code):", action: nil, keyEquivalent: "")
        codexHeader.isEnabled = false
        menu.addItem(codexHeader)

        modeFlyRouterItem = NSMenuItem(title: "FlyRouter Free (DeepSeek V4.1 Flash — 1M ctx)", action: #selector(selectModeFlyRouter), keyEquivalent: "")
        modeFlyRouterItem.target = self
        menu.addItem(modeFlyRouterItem)

        modeFreeLLMAPIItem = NSMenuItem(title: "FreeLLMAPI Router (auto — 5+ hãng miễn phí)", action: #selector(selectModeFreeLLMAPI), keyEquivalent: "")
        modeFreeLLMAPIItem.target = self
        menu.addItem(modeFreeLLMAPIItem)

        modeOpenAIItem = NSMenuItem(title: "Codex Real (OpenAI Sign-in)", action: #selector(selectModeOpenAI), keyEquivalent: "")
        modeOpenAIItem.target = self
        menu.addItem(modeOpenAIItem)

        menu.addItem(NSMenuItem.separator())

        let openFree = NSMenuItem(title: "Mở Dashboard FreeLLMAPI (3001)", action: #selector(openFreeLLMAPI), keyEquivalent: "1")
        openFree.target = self
        menu.addItem(openFree)

        let openNine = NSMenuItem(title: "Mở Dashboard 9Router (20128)", action: #selector(openNineRouter), keyEquivalent: "2")
        openNine.target = self
        menu.addItem(openNine)

        let openLogs = NSMenuItem(title: "Mở thư mục Logs", action: #selector(openLogsFolder), keyEquivalent: "l")
        openLogs.target = self
        menu.addItem(openLogs)

        menu.addItem(NSMenuItem.separator())

        autoStartMenuItem = NSMenuItem(title: "Tự khởi động cùng macOS", action: #selector(toggleAutoStart), keyEquivalent: "")
        autoStartMenuItem.target = self
        menu.addItem(autoStartMenuItem)

        menu.addItem(NSMenuItem.separator())

        let stopAndQuit = NSMenuItem(title: "Tắt Router & Thoát App", action: #selector(handleStopAndQuit), keyEquivalent: "")
        stopAndQuit.target = self
        menu.addItem(stopAndQuit)

        let quitOnly = NSMenuItem(title: "Thoát App (giữ Router chạy ngầm)", action: #selector(handleQuitOnly), keyEquivalent: "q")
        quitOnly.target = self
        menu.addItem(quitOnly)

        statusItem.menu = menu
    }

    private func currentCodexMode() -> String {
        guard let text = try? String(contentsOfFile: codexConfigPath, encoding: .utf8) else {
            return "openai"
        }
        if text.contains("model_provider = \"fosta\"") { return "fosta" }
        if text.contains("model_provider = \"flyrouter\"") { return "flyrouter" }
        if text.contains("model_provider = \"freellmapi\"") { return "freellmapi" }
        return "openai"
    }

    private func isPortOpen(_ port: UInt16) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        if fd < 0 { return false }
        defer { close(fd) }

        var timeout = timeval(tv_sec: 0, tv_usec: 300_000)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr)

        let result = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return result == 0
    }

    private func refreshStatus() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let fUp = self.isPortOpen(3001)
            let nUp = self.isPortOpen(20128)
            DispatchQueue.main.async {
                self.freellmapiUp = fUp
                self.nineRouterUp = nUp
                self.updateUI()
            }
        }
    }

    private func updateUI() {
        if let button = statusItem.button {
            let symbolName: String
            let tint: NSColor
            if isBusy {
                symbolName = "arrow.triangle.2.circlepath.circle.fill"
                tint = .systemOrange
            } else if freellmapiUp && nineRouterUp {
                symbolName = "bolt.horizontal.circle.fill"
                tint = .systemGreen
            } else if freellmapiUp || nineRouterUp {
                symbolName = "bolt.horizontal.circle.fill"
                tint = .systemYellow
            } else {
                symbolName = "bolt.horizontal.circle"
                tint = .secondaryLabelColor
            }
            if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Router Control") {
                let cfg = NSImage.SymbolConfiguration(paletteColors: [tint])
                button.image = img.withSymbolConfiguration(cfg)
                button.title = ""
            } else {
                button.title = (freellmapiUp && nineRouterUp) ? "● RT" : "○ RT"
            }
        }

        freellmapiStatusItem.title = freellmapiUp
            ? "🟢 FreeLLMAPI (3001): Đang chạy"
            : "⚪ FreeLLMAPI (3001): Đã tắt"
        nineRouterStatusItem.title = nineRouterUp
            ? "🟢 9Router (20128): Đang chạy"
            : "⚪ 9Router (20128): Đã tắt"

        startMenuItem.isEnabled = !isBusy && !(freellmapiUp && nineRouterUp)
        stopMenuItem.isEnabled = !isBusy && (freellmapiUp || nineRouterUp)
        restartMenuItem.isEnabled = !isBusy
        autoStartMenuItem.state = FileManager.default.fileExists(atPath: launchAgentPath) ? .on : .off

        let mode = currentCodexMode()
        modeFlyRouterItem.state = (mode == "flyrouter") ? .on : .off
        modeFreeLLMAPIItem.state = (mode == "freellmapi") ? .on : .off
        modeOpenAIItem.state = (mode == "openai") ? .on : .off
    }

    private func runShell(_ script: String, args: [String] = [], completion: (() -> Void)? = nil) {
        isBusy = true
        updateUI()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/bash")
            proc.arguments = [script] + args
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            try? proc.run()
            proc.waitUntilExit()
            DispatchQueue.main.async {
                self?.isBusy = false
                self?.refreshStatus()
                completion?()
            }
        }
    }

    @objc private func handleStart() {
        runShell(startScript)
    }

    @objc private func handleStop() {
        runShell(stopScript)
    }

    @objc private func handleRestart() {
        isBusy = true
        updateUI()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let stopProc = Process()
            stopProc.executableURL = URL(fileURLWithPath: "/bin/bash")
            stopProc.arguments = [self.stopScript]
            try? stopProc.run()
            stopProc.waitUntilExit()

            Thread.sleep(forTimeInterval: 0.8)

            let startProc = Process()
            startProc.executableURL = URL(fileURLWithPath: "/bin/bash")
            startProc.arguments = [self.startScript]
            try? startProc.run()
            startProc.waitUntilExit()

            DispatchQueue.main.async {
                self.isBusy = false
                self.refreshStatus()
            }
        }
    }

    @objc private func selectModeFlyRouter() {
        runShell(switchCodexScript, args: ["flyrouter"])
    }

    @objc private func selectModeFreeLLMAPI() {
        runShell(switchCodexScript, args: ["freellmapi"])
    }

    @objc private func selectModeOpenAI() {
        runShell(switchCodexScript, args: ["openai"])
    }

    @objc private func openFreeLLMAPI() {
        if let url = URL(string: "http://127.0.0.1:3001") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openNineRouter() {
        if let url = URL(string: "http://127.0.0.1:20128") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openLogsFolder() {
        let logDir = URL(fileURLWithPath: "\(rootDir)/.logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(logDir)
    }

    @objc private func toggleAutoStart() {
        let fm = FileManager.default
        if fm.fileExists(atPath: launchAgentPath) {
            try? fm.removeItem(atPath: launchAgentPath)
        } else {
            let dir = (launchAgentPath as NSString).deletingLastPathComponent
            try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key>
                <string>\(launchAgentLabel)</string>
                <key>ProgramArguments</key>
                <array>
                    <string>/usr/bin/open</string>
                    <string>-a</string>
                    <string>/Applications/RouterControl.app</string>
                </array>
                <key>RunAtLoad</key>
                <true/>
            </dict>
            </plist>
            """
            try? plist.write(toFile: launchAgentPath, atomically: true, encoding: .utf8)
        }
        updateUI()
    }

    @objc private func handleStopAndQuit() {
        runShell(stopScript) {
            NSApplication.shared.terminate(nil)
        }
    }

    @objc private func handleQuitOnly() {
        NSApplication.shared.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
