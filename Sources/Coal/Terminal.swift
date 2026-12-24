import AppKit
import Core
import SwiftTerm

extension NSColor {
    convenience init(rgb: Int) {
        self.init(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                  blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    static let graphite = NSColor(rgb: 0x14161a)
    static let mint = NSColor(rgb: 0x92c9c1)
    static let muted = NSColor(rgb: 0xa1a9b5)
}

struct Profile {
    let data: URL
    let resources: URL
    let config: Configuration
    let environment: [String: String]
    var font: NSFont {
        NSFont(name: config.font, size: config.fontSize) ??
            .monospacedSystemFont(ofSize: config.fontSize, weight: .regular)
    }
    var file: URL { data.appendingPathComponent("config.json") }

    static func load(at data: URL, resources: URL, environment: [String: String]) throws -> Profile {
        let fm = FileManager.default
        try fm.createDirectory(at: data, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Code and Journal can boot concurrently. Prepare their shared parents
        // once before either PTY starts, including on the very first launch.
        for component in ["vim", "vim/swap", "vim/undo", "journal"] {
            try fm.createDirectory(at: data.appendingPathComponent(component), withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
        }
        let file = data.appendingPathComponent("config.json")
        if !fm.fileExists(atPath: file.path) {
            try fm.copyItem(at: resources.appendingPathComponent("config.json"), to: file)
        }
        let config = try Configuration.read(Data(contentsOf: file))
        return Profile(data: data, resources: resources, config: config, environment: environment)
    }

    // Finder does not run shell startup files. Prefer the existing path and
    // standard bins, then consider versioned Homebrew Node interpreters.
    private static let nodeBins: [String] = {
        ["/opt/homebrew/opt", "/usr/local/opt"].flatMap { root -> [String] in
            let names = (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? []
            return names.filter { $0.range(of: "^node@[0-9]+$", options: .regularExpression) != nil }
                .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
                .map { root + "/" + $0 + "/bin" }
                .filter { FileManager.default.isExecutableFile(atPath: $0 + "/node") }
        }
    }()

    func command(_ pane: Pane) throws -> (String, [String], [String], String) {
        let (args, folder) = config.launch(pane)
        var env = environment
        let home = env["HOME"] ?? NSHomeDirectory()
        let path = ([env["PATH"] ?? "", "/opt/homebrew/bin", "/usr/local/bin", home + "/.local/bin",
                    home + "/.npm-global/bin", home + "/.cargo/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"] + Self.nodeBins)
            .joined(separator: ":").split(separator: ":").filter { $0.hasPrefix("/") }.joined(separator: ":")
        func expand(_ s: String) -> String {
            if s == "~" || s.hasPrefix("~/") { return home + String(s.dropFirst()) }
            return s.replacingOccurrences(of: "{resources}", with: resources.path)
                .replacingOccurrences(of: "{shell}", with: env["SHELL"] ?? "/bin/zsh")
                .replacingOccurrences(of: "{today}", with: data.appendingPathComponent("journal/\(Launch.day(Date())).md").path)
        }
        let cwd = expand(folder)
        var directory: ObjCBool = false
        let fm = FileManager.default
        guard fm.fileExists(atPath: cwd, isDirectory: &directory), directory.boolValue,
              fm.isExecutableFile(atPath: cwd) else { throw Invalid("Directory unavailable. Check the project path.") }
        if pane == .tool(.journal) {
            try fm.createDirectory(at: data.appendingPathComponent("journal"), withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
        }
        guard let executable = Launch.executable(expand(args[0]), path: path) else {
            throw Invalid("Executable unavailable. Install \(args[0]) or change its path.")
        }
        env["TERM"] = "xterm-256color"
        env["TERM_PROGRAM"] = "Coal"
        env["COLORTERM"] = "truecolor"
        env["LANG"] = env["LANG"] ?? "en_US.UTF-8"
        env["PATH"] = path
        env["PWD"] = cwd
        env["COAL_DATA"] = data.path
        for key in ["NO_COLOR", "TERM_PROGRAM_VERSION", "COLUMNS", "LINES", "TMUX", "TMUX_PANE", "VIM", "VIMRUNTIME"] {
            env.removeValue(forKey: key)
        }
        return (executable, args.dropFirst().map(expand), env.map { "\($0.key)=\($0.value)" }, cwd)
    }
}

// Interpose on terminal escape requests. Explicit user copy and paste stay native.
final class TerminalPolicy: TerminalViewDelegate {
    weak var view: LocalProcessTerminalView?
    var open: ((URL) -> Void)?
    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        view?.sizeChanged(source: source, newCols: newCols, newRows: newRows)
    }
    func send(source: TerminalView, data: ArraySlice<UInt8>) { view?.send(source: source, data: data) }
    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        if let url = Address.safe(link) { open?(url) }
    }
    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) {}
    func bell(source: TerminalView) {}
    func clipboardCopy(source: TerminalView, content: Data) {}
    func clipboardRead(source: TerminalView) -> Data? { nil }
    func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
}

final class Console: LocalProcessTerminalView {
    let policy = TerminalPolicy()
    private(set) var ended = false

    func configure(_ profile: Profile, pane: Pane, open: @escaping (URL) -> Void) {
        font = profile.font
        nativeForegroundColor = NSColor(rgb: 0xf4f5f7)
        nativeBackgroundColor = .graphite
        caretColor = .mint
        subviews.compactMap { $0 as? NSScroller }.forEach { $0.isHidden = true }
        layer?.backgroundColor = NSColor.graphite.cgColor
        optionAsMetaKey = false
        let palette = [0x252930, 0xd87c7c, 0xb5bd8a, 0xf0c674, 0x88abcf, 0xc6a0cf, 0x92c9c1, 0xdcdfe4,
                       0x929da7, 0xf49a9a, 0xc7d997, 0xffdc93, 0xa1c6ed, 0xe1b8ef, 0xabe3d9, 0xffffff]
        installColors(palette.map { n in
            Color(red8: UInt16(n >> 16), green8: UInt16(n >> 8 & 255), blue8: UInt16(n & 255))
        })
        policy.view = self
        policy.open = open
        terminalDelegate = policy
        setAccessibilityLabel(pane.label(profile.config))
        do {
            let (exe, args, env, cwd) = try profile.command(pane)
            startProcess(executable: exe, args: args, environment: env, currentDirectory: cwd)
            if !process.running { throw Invalid("Could not start the terminal process.") }
        } catch {
            let safe = error.localizedDescription.components(separatedBy: .controlCharacters).joined(separator: " ")
            finish(safe)
        }
    }

    override func processTerminated(_ source: LocalProcess, exitCode: Int32?) {
        DispatchQueue.main.async { [weak self] in self?.finish("Session ended.") }
    }

    private func finish(_ reason: String) {
        ended = true
        feed(text: "\r\n\u{1b}[33m\(reason)\u{1b}[0m\r\n⌘,  configuration    ⌘R  reopen\r\n")
    }
}

extension Pane {
    func label(_ config: Configuration) -> String {
        switch self {
        case .session(let i): return config.sessions[i].name
        case .tool(let t): return t.rawValue.capitalized
        }
    }
}
