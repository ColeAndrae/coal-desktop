import AppKit
import Core

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var globalKeys: Hotkeys?
    var window: CoalWindow?
    private let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/coal-desktop")
    private var configFile: URL { root.appendingPathComponent("config.json") }

    func applicationDidFinishLaunching(_ note: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.appearance = NSAppearance(named: .darkAqua)
        #if SHOWCASE
        Showcase().start()
        #else
        if CommandLine.arguments.dropFirst().first == "--verify" {
            Timer.scheduledTimer(withTimeInterval: 0.01, repeats: false) { _ in
                MainActor.assumeIsolated {
                    do { try verifyBundle(); exit(0) }
                    catch { fputs("FAIL  \(error.localizedDescription)\n",stderr); exit(1) }
                }
            }
            return
        }
        configureMenu()
        do {
            let profile = try Profile.load(at: root, resources: Bundle.main.resourceURL!,
                                           environment: ProcessInfo.processInfo.environment)
            let area = NSScreen.main!.visibleFrame.insetBy(dx: 24, dy: 24)
            let win = CoalWindow(contentRect: area, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                                 backing: .buffered, defer: false)
            window = win
            win.setFrame(area, display: false)
            win.minSize = NSSize(width: 840, height: 460)
            win.title = "Coal"
            win.titleVisibility = .hidden
            win.titlebarAppearsTransparent = true
            win.isReleasedWhenClosed = false
            win.backgroundColor = NSColor(rgb: 0x07080a)
            win.delegate = self
            let desk = Desk(profile, frame: win.contentView!.bounds)
            win.contentView = desk
            win.desk = desk
            desk.openConfig = { [weak self] in self?.editConfig() }
            desk.change(.select(.session(0)))
            win.makeKeyAndOrderFront(nil)
            NSApp.activate()
            if profile.config.globalShortcuts == true {
                let keys = Hotkeys(sessions: desk.state.count) { [weak win] action in
                    guard let win, win.attachedSheet == nil, NSApp.modalWindow == nil else { return }
                    let wasActive = NSApp.isActive && win.isVisible && !win.isMiniaturized
                    NSApp.unhide(nil)
                    win.makeKeyAndOrderFront(nil)
                    NSApp.activate()
                    if !wasActive && action == .toggleWeb && win.desk?.state.focused == .tool(.web) {
                        win.desk?.focus()
                    } else { win.desk?.change(action) }
                }
                if keys.register() { globalKeys = keys }
                else {
                    let alert = NSAlert()
                    alert.messageText = "A shortcut is already in use"
                    alert.informativeText = "Shortcuts will stay local to Coal. Quit the conflicting app or disable globalShortcuts."
                    alert.beginSheetModal(for: win)
                }
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Coal couldn’t open the workspace"
            alert.informativeText = "\(error.localizedDescription)\nCheck ~/.config/coal-desktop/config.json and relaunch."
            alert.addButton(withTitle: "Edit Configuration")
            alert.addButton(withTitle: "Quit")
            if alert.runModal() == .alertFirstButtonReturn { editConfig() }
            NSApp.terminate(nil)
        }
        #endif
    }

    private func configureMenu() {
        let bar = NSMenu()
        func menu(_ name: String) -> NSMenu {
            let m = NSMenu(title: name)
            bar.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = m
            return m
        }
        let app = menu("Coal")
        app.addItem(withTitle: "About Coal", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(withTitle: "Edit Configuration…", action: #selector(editConfig), keyEquivalent: ",").target = self
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Coal", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Quit Coal", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = menu("Edit")
        for (label, key, sel) in [("Undo","z","undo:"),("Cut","x","cut:"),("Copy","c","copy:"),
                                   ("Paste","v","paste:"),("Select All","a","selectAll:")] {
            edit.addItem(withTitle: label, action: NSSelectorFromString(sel), keyEquivalent: key)
        }
        let view = menu("Workspace")
        for (name, key) in [("Code","e"),("Journal","j"),("Shell","t"),("Web","w")] {
            let item = view.addItem(withTitle: name, action: #selector(showTool(_:)), keyEquivalent: key)
            item.keyEquivalentModifierMask = .option
            item.target = self
        }
        view.addItem(withTitle: "Toggle Width", action: #selector(width), keyEquivalent: "\r").target = self
        NSApp.mainMenu = bar
    }
    @objc private func width() { window?.desk?.change(.expand) }
    @objc private func showTool(_ item: NSMenuItem) {
        if let t = Tool(rawValue: item.title.lowercased()) { window?.desk?.change(.select(.tool(t))) }
    }
    @objc private func editConfig() {
        let workspace = NSWorkspace.shared
        if let editor = workspace.urlForApplication(withBundleIdentifier: "com.apple.TextEdit") {
            workspace.open([configFile], withApplicationAt: editor, configuration: NSWorkspace.OpenConfiguration())
        } else { workspace.activateFileViewerSelecting([configFile]) }
    }
    func windowDidBecomeKey(_ notification: Notification) { window?.desk?.focus() }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        NSApp.hide(nil)
        return false
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window?.makeKeyAndOrderFront(nil)
        return true
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let desk = window?.desk, desk.consoles.values.contains(where: { $0.process.running }) else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "End all Coal sessions?"
        alert.informativeText = "Unsaved edits and running jobs may be lost. Close the window to keep sessions alive."
        alert.addButton(withTitle: "Keep Working")
        alert.addButton(withTitle: "Quit")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
    func applicationWillTerminate(_ notification: Notification) { window?.desk?.stop() }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
#if SHOWCASE
app.setActivationPolicy(.prohibited)
#else
app.setActivationPolicy(CommandLine.arguments.dropFirst().first == "--verify" ? .prohibited : .regular)
#endif
app.run()
