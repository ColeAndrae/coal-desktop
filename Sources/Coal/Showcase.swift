#if SHOWCASE
import AppKit
import WebKit
import Core

// Built only by scripts/check. No screen or keyboard access.
// This drives the same NSWindow and PTYs as the app, with a disposable HOME.
final class Showcase {
    let fm = FileManager.default
    let base = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let size = CGRect(x: 0, y: 0, width: 1320, height: 824)
    var win: CoalWindow!
    var desk: Desk!
    var frames: [[String: Any]] = []
    var output: URL { base.appendingPathComponent(".build/frames") }
    var record: Bool { CommandLine.arguments.contains("--record") }

    func start() {
        Timer.scheduledTimer(withTimeInterval: 0.01, repeats: false) { [self] _ in
            do {
                try run()
                desk.stop()
                try fm.removeItem(at: home)
                print("PASS  PTY · focus · Python · toggle · tab state · browser · Markdown")
                exit(0)
            } catch {
                desk?.stop()
                try? fm.removeItem(at: home)
                fputs("FAIL  \(error.localizedDescription)\n",stderr)
                exit(1)
            }
        }
    }

    func wait(_ name: String, timeout: Double = 7, _ condition: () -> Bool) throws {
        let end = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < end else { throw Invalid(name) }
            spin(0.03)
        }
    }

    func spin(_ duration: Double) {
        RunLoop.current.run(until: Date().addingTimeInterval(duration))
    }

    func key(_ chars: String, _ mods: NSEvent.ModifierFlags = .option, code: UInt16 = 0) {
        let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0,
            windowNumber: win.windowNumber, context: nil, characters: chars, charactersIgnoringModifiers: chars,
            isARepeat: false, keyCode: code)!
        win.sendEvent(e)
    }

    func text(_ pane: Pane) -> String {
        guard let c = desk.consoles[pane] else { return "" }
        return String(decoding: c.getTerminal().getBufferAsData(), as: UTF8.self)
    }

    func shot(_ keys: String, _ seconds: Double, web: NSImage? = nil) throws {
        guard record else { return }
        spin(0.035)
        desk.layoutSubtreeIfNeeded()
        desk.displayIfNeeded()
        let rep = desk.bitmapImageRepForCachingDisplay(in: size)!
        desk.cacheDisplay(in: size, to: rep)
        for pane in desk.state.visible {
            guard let c = desk.consoles[pane] else { continue }
            let bitmap = c.bitmapImageRepForCachingDisplay(in: c.bounds)!
            c.cacheDisplay(in: c.bounds, to: bitmap)
            NSGraphicsContext.saveGraphicsState()
            let gc = NSGraphicsContext(bitmapImageRep: rep)!
            NSGraphicsContext.current = gc
            let scale = CGFloat(rep.pixelsWide) / size.width / gc.cgContext.ctm.a
            gc.cgContext.scaleBy(x: scale, y: scale)
            let rect = desk.convert(c.bounds, from: c)
            NSColor.graphite.setFill()
            rect.fill()
            gc.cgContext.draw(bitmap.cgImage!, in: rect)
            NSGraphicsContext.restoreGraphicsState()
        }
        if let web, let page = desk.browser?.current {
            NSGraphicsContext.saveGraphicsState()
            let gc = NSGraphicsContext(bitmapImageRep: rep)!
            NSGraphicsContext.current = gc
            let scale = CGFloat(rep.pixelsWide) / size.width / gc.cgContext.ctm.a
            gc.cgContext.scaleBy(x: scale, y: scale)
            gc.cgContext.draw(web.cgImage(forProposedRect: nil, context: nil, hints: nil)!, in: desk.convert(page.bounds, from: page))
            NSGraphicsContext.restoreGraphicsState()
        }
        let name = String(format: "%03d.png", frames.count)
        try rep.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
        frames.append(["file":name, "keys":keys, "seconds":seconds])
    }

    func run() throws {
        let project = home.appendingPathComponent("orbit")
        let resources = base.appendingPathComponent("Resources")
        let demo = base.appendingPathComponent("Demo")
        try fm.createDirectory(at: project, withIntermediateDirectories: true)
        if record { try fm.createDirectory(at: output, withIntermediateDirectories: true) }
        try fm.copyItem(at: demo.appendingPathComponent("orbit.py"), to: project.appendingPathComponent("orbit.py"))
        let data = try Data(contentsOf: resources.appendingPathComponent("config.json"))
        var config = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let names = ["Atlas","Mentor","Forge"]
        config["sessions"] = names.map { ["name":$0, "command":["/bin/sh",demo.appendingPathComponent("dialogue.sh").path,$0]] }
        config["project"] = "~/orbit"
        config["fontSize"] = 17
        config["editor"] = (config["editor"] as! [String]) + ["orbit.py"]
        config["shell"] = ["/bin/bash","--noprofile","--norc","-i"]
        let env = ["HOME":home.path, "SHELL":"/bin/bash", "PATH":"/usr/bin:/bin", "LANG":"en_US.UTF-8",
                   "HISTFILE":"/dev/null","PS1":"\\[\\033[36m\\]orbit ›\\[\\033[0m\\] ", "BASH_SILENCE_DEPRECATION_WARNING":"1"]
        try JSONSerialization.data(withJSONObject:config).write(to:home.appendingPathComponent("config.json"))
        let p = try Profile.load(at:home,resources:resources,environment:env)
        win = CoalWindow(contentRect: size, styleMask: [.borderless], backing: .buffered, defer: false)
        desk = Desk(p, frame:size, isolated:true)
        win.contentView = desk
        win.desk = desk
        let code = Pane.tool(.code), journal = Pane.tool(.journal), shell = Pane.tool(.shell)
        desk.change(.select(.session(0)))
        let editor = desk.consoles[code]!
        spin(0.55)

        try wait("Vim startup") { text(code).contains("hypot") && text(.session(0)).contains("Atlas") }
        try shot("⌘1   Atlas",2.2)
        key("e")
        try wait("Code focus") { win.firstResponder === editor }
        editor.send(txt:" r")
        try wait("Python output missing") { text(code).contains("1.683") && text(code).contains("finished") }
        try shot("⌥E   Code      Space R   Run",2.7)
        editor.send(txt:" t")
        try wait("Hide output") { !text(code).contains("1.683") }
        editor.send(txt:" t")
        try wait("Restore output") { text(code).contains("1.683") }
        key("2",.command)
        try wait("Mentor") { text(.session(1)).contains("symplectic") }
        try shot("⌘2   Mentor",2.2)
        key("t")
        let terminal = desk.consoles[shell]!
        try wait("Shell") { text(shell).contains("orbit") }
        try shot("⌥T   Shell",0.5)
        for part in ["py","tho","n3 ","or","bit",".py"] {
            terminal.send(txt:part)
            try shot("⌥T   Shell",0.105)
        }
        terminal.send(txt:"\r")
        try wait("Shell output") { text(shell).contains("1.683") }
        try shot("⌥T   Shell",1.75)
        key("w")
        let web = desk.browser!
        try wait("WebKit filter setup", timeout: 15) { web.ready }
        guard web.filtered else { throw Invalid("Ad rules failed to compile") }
        web.sample(try String(contentsOf: demo.appendingPathComponent("orbits.html"), encoding:.utf8))
        let page = web.current!
        try wait("Fixture load") { !page.isLoading && page.title == "Orbital paths" }
        spin(0.3)
        func capture(_ frame: Int, _ caption: String, _ seconds: Double) throws {
            var drawn = false
            page.evaluateJavaScript("orbit(\(frame))") { _, err in drawn = err == nil }
            try wait("Render orbits") { drawn }
            spin(0.018)
            var image: NSImage?
            page.takeSnapshot(with:nil) { img,_ in image = img }
            try wait("WebKit snapshot") { image != nil }
            try shot(caption, seconds, web:image)
        }
        try capture(90, "⌥W   Web", 0.6)
        if record {
            for i in 1...60 { try capture(90 + 5*i, "⌥W   Web", 1.0 / 30) }
        }
        key("\r",.command,code:36)
        precondition(desk.state.expanded && desk.left.isHidden && web.current === page)
        spin(0.18)
        try capture(390, "⌘↩   Expand", 1.4)
        key("\r",.command,code:36)
        var linkReady = false
        page.evaluateJavaScript("document.body.innerHTML='<a href=\"https://example.org/\">Fixture</a>'; true") { _,e in linkReady = e == nil }
        try wait("Link page") { linkReady }
        key("j",.command)
        try wait("Link hints") { web.hints.targets.count == 1 }
        key("\u{1b}",[],code:53)
        precondition(!web.hints.active)
        key("t",.command)
        try wait("Web search focus") { win.firstResponder is NSTextView }
        for i in [3,1,2,3] {
            key(String(i),.command)
            precondition(desk.state.tool == .web && web.current === page)
            guard win.firstResponder === desk.consoles[.session(i-1)] else { throw Invalid("Focus lost from Web") }
        }
        web.webView(page, didFailProvisionalNavigation: nil, withError: URLError(.notConnectedToInternet))
        precondition(win.firstResponder === desk.consoles[.session(2)])
        try wait("Forge") { text(.session(2)).contains("assert") }
        key("f",[],code:3)
        try wait("Typing from Web did not reach the selected terminal") { text(.session(2)).trimmingCharacters(in:.whitespacesAndNewlines).hasSuffix("f") }
        desk.consoles[.session(2)]!.send(txt:"\u{7f}")
        try wait("Clear fixture keystroke") { !text(.session(2)).trimmingCharacters(in:.whitespacesAndNewlines).hasSuffix("f") }
        key("j")
        let entry = desk.consoles[journal]!
        try wait("Journal") { text(journal).contains("markdown") }
        entry.send(txt:":Journal 2030-06-10\r")
        try wait("Journal day") { text(journal).contains("2030-06-10") }
        entry.send(txt:"i# Launch speed\r\rAt unit speed, the orbit stays nearly circular.\r")
        try wait("Journal typing") { text(journal).contains("nearly") }
        try shot("⌘3   Forge      ⌥J   Journal",1.4)
        for word in ["At ", "1.12", ", the ", "peak ", "radius ", "is ", "1.683."] {
            entry.send(txt:word)
            try shot("⌥J   Journal",0.15)
        }
        entry.send(txt:"\u{1b}:w\r")
        let saved = home.appendingPathComponent("journal/2030-06-10.md")
        try wait("Journal save") { (try? String(contentsOf:saved, encoding:.utf8).contains("1.683")) == true }
        try shot(":w   Save",1.65)
        entry.send(txt:" p")
        try wait("Reading view") { !text(journal).contains("# Launch speed") && text(journal).contains("Launch speed") }
        entry.send(txt:" p")
        try wait("Writing view") { text(journal).contains("# Launch speed") }
        key("e")
        key("1",.command)
        try shot("⌥E   Back to work",1.5)
        precondition(editor === desk.consoles[code] && text(code).contains("1.683"))
        if record {
            try JSONSerialization.data(withJSONObject:frames).write(to:output.appendingPathComponent("sequence.json"))
        }
        key("w")
        // Closing two adjacent picker rows must keep the original live tab.
        for label in ["B", "C"] {
            web.sample("<title>\(label)</title><p>Temporary tab</p>")
            try wait("Secondary fixture") { web.current?.title == label && web.current?.isLoading == false }
        }
        key("\t",.control,code:48)
        guard web.current === page else { throw Invalid("Cycle to first tab") }
        key("t",.command)
        key("k",[])
        key("\u{7f}",[],code:51)
        key("\u{7f}",[],code:51)
        guard web.count == 1 && web.current === page else { throw Invalid("Delete jumped to the live tab") }
        key("\u{7f}",[],code:51)
        guard web.count == 0 && win.firstResponder is NSTextView else { throw Invalid("Empty Web lost search focus") }
        // An intentional exit and restart should retain the expanded layout.
        key("t")
        key("\r",.command,code:36)
        terminal.send(txt:"exit\r")
        try wait("Shell did not exit") { terminal.ended }
        key("r",.command)
        try wait("Shell restart") { desk.consoles[shell] !== terminal && text(shell).contains("orbit") }
        guard desk.state.expanded && desk.left.isHidden && win.firstResponder === desk.consoles[shell]
        else { throw Invalid("Restart changed layout or focus") }
        key("\r",.command,code:36)
        print("PASS  adjacent tab deletion · empty search focus · expanded shell restart")
        if CommandLine.arguments.contains("--providers") {
            // Only explicit, version-only probes. Do not start authenticated conversations.
            var other = config
            var environment = env
            // Finder supplies a short path. Resolve only the requested binaries
            // on the caller's PATH so dependent interpreters still have to work.
            let caller = ProcessInfo.processInfo.environment["PATH"] ?? ""
            guard let codex = Launch.executable("codex",path:caller),
                  let claude = Launch.executable("claude",path:caller),
                  let nvim = Launch.executable("nvim",path:caller) else {
                throw Invalid("Install Codex, Claude Code and Neovim for --providers.")
            }
            environment["CODEX_HOME"] = home.appendingPathComponent(".codex").path
            environment["CLAUDE_CONFIG_DIR"] = home.appendingPathComponent(".claude").path
            other["sessions"] = [codex,claude].map { ["name":URL(fileURLWithPath:$0).lastPathComponent, "command":[$0,"--version"]] }
            other["editor"] = [nvim,"-u","NONE","-i","NONE","orbit.py"]
            let alternate = Profile(data:home,resources:resources,
                config:try Configuration.read(JSONSerialization.data(withJSONObject:other)),environment:environment)
            for (pane,expected) in [(Pane.session(0),"codex"),(.session(1),"claude"),(.tool(.code),"hypot")] {
                let c = Console(frame:editor.frame)
                defer { if c.process.running { c.terminate() } }
                c.configure(alternate,pane:pane) { _ in }
                try wait("Alternate command " + expected) {
                    let result = String(decoding:c.getTerminal().getBufferAsData(),as:UTF8.self).lowercased()
                    return result.contains(expected) && !result.contains("unavailable") &&
                        (expected == "hypot" || result.range(of:"[0-9]+[.][0-9]+",options:.regularExpression) != nil)
                }
            }
            print("PASS  Codex and Claude version commands · Neovim file")
        }
        let start = ProcessInfo.processInfo.systemUptime
        for i in 0..<120 {
            key(["e","j","w","t"][i%4])
            key(String(1 + i%3),.command)
            precondition(win.firstResponder === desk.consoles[.session(i%3)])
            precondition(desk.right.body.subviews.count == 1 && desk.left.body.subviews.count == 1)
        }
        print("240 warm transitions in", (ProcessInfo.processInfo.systemUptime - start)*1000, "ms (dispatch only)")
    }
}
#endif
