import AppKit
import Core

/// Exercise bundled resources in the signed binary. Never read the user's profile
/// or start an AI session. No network, focus changes or persistent workspace.
@MainActor
func verifyBundle() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let env = ["HOME":root.path, "SHELL":"/bin/sh", "PATH":"/usr/bin:/bin"]
    guard let resources = Bundle.main.resourceURL else { throw Invalid("Bundle missing") }
    let p = try Profile.load(at: root, resources: resources, environment: env)
    guard NSImage(contentsOf: resources.appendingPathComponent("Coal.icns")) != nil,
          WebPlayback.tempo != nil else { throw Invalid("Missing icon or playback resource") }
    let code = Console(frame: CGRect(x:0,y:0,width:640,height:600))
    let journal = Console(frame: code.frame)
    defer {
        for terminal in [code, journal] where terminal.process.running { terminal.terminate() }
    }
    code.configure(p, pane: .tool(.code)) { _ in }
    journal.configure(p, pane: .tool(.journal)) { _ in }
    let deadline = Date().addingTimeInterval(8)
    while Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.04))
        let editor = String(decoding:code.getTerminal().getBufferAsData(),as:UTF8.self)
        let entry = String(decoding:journal.getTerminal().getBufferAsData(),as:UTF8.self)
        if editor.contains("[No Name]") && entry.contains("markdown") && entry.contains(Launch.day(Date())) {
            guard !editor.contains("Error detected") && !entry.contains("Error detected") else { break }
            print("PASS  signed app resources · fresh profile · editor · daily journal")
            return
        }
    }
    throw Invalid("The bundled editor or journal failed its startup check.")
}
