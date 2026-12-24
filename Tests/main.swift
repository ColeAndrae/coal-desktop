import Core
import Foundation

// A CLI test target keeps the project buildable with Command Line Tools alone.
func check(_ ok: @autoclosure () -> Bool, _ message: String, line: Int = #line) {
    if !ok() { fatalError("line \(line) · \(message)") }
}

var w = Workspace(count: 3)
w.handle(.select(.tool(.journal)))
w.handle(.select(.session(2)))
check(w.visible == [.session(2),.tool(.journal)], "Switching session replaced Journal")
w.handle(.swap)
w.handle(.toggleWeb)
check(w.visible == [.tool(.web)], "Web width")
w.handle(.toggleWeb)
check(w.focused == .tool(.journal), "Return from Web")
w.handle(.select(.tool(.web)))
w.handle(.select(.session(1)))
check(w.visible == [.session(1),.tool(.web)] && w.focused == .session(1), "Typing focus")
w.handle(.swap)
check(w.focused == .tool(.web), "Restore browser")
w.handle(.swap)
check(w.focused == .session(1), "Return to last session")

let actions: [Action] = [.swap,.expand,.toggleWeb] +
    Tool.allCases.map { .select(.tool($0)) } + (-1...9).map { .select(.session($0)) }
var seed: UInt64 = 42
for count in 1...9 {
    var workspace = Workspace(count: count)
    for _ in 0..<10000 {
        seed = seed &* 6364136223846793005 &+ 1
        let action = actions[Int(seed >> 32) % actions.count]
        let old = workspace
        workspace.handle(action)
        check(workspace.visible.contains(workspace.focused), "Focus outside workspace")
        check((0..<count).contains(workspace.session), "Invalid tab")
        check(Set(workspace.visible).count == (workspace.expanded ? 1 : 2), "Stacked surfaces")
        if case .select(.session(let i)) = action {
            check(workspace.tool == old.tool, "Wrong right pane")
            if !(0..<count).contains(i) { check(old.visible == workspace.visible, "Unknown shortcut") }
        }
    }
}

let template = try Data(contentsOf: URL(fileURLWithPath:"Resources/config.json"))
let c = try Configuration.read(template)
check(c.sessions.count == 3 && !c.restoreTabs, "Starter privacy defaults")
let object = try JSONSerialization.jsonObject(with: template) as! [String:Any]
func config(_ key: String, _ value: Any) -> Configuration? {
    var copy = object
    copy[key] = value
    return try? Configuration.read(JSONSerialization.data(withJSONObject:copy))
}
for (key,value) in [("fontSize",0 as Any), ("split",1), ("project","../relative"),
                    ("sessions",[]), ("shell",[""]), ("journal",["a\u{0}b"])] {
    check(config(key,value) == nil, "Invalid \(key) accepted")
}
let session: [String:Any] = ["name":"Review","command":["agent","--model","sample model"],"directory":"~/a b"]
check(config("sessions",[session,session]) == nil, "Duplicate session names")
let custom = config("sessions",[session])!
check(custom.launch(.session(0)).0.last == "sample model" && custom.launch(.session(0)).1 == "~/a b", "Argument splitting")
check(Launch.executable("sh",path:".:/bin") == "/bin/sh", "Executable resolution")
check(Launch.executable("./sh",path:"/bin") == nil && Launch.executable("/bin",path:"/bin") == nil, "Unsafe lookup")
check(Launch.day(Date(timeIntervalSince1970:0),zone:TimeZone(secondsFromGMT:-3600)!) == "1969-12-31", "Local date")
for address in ["file:///etc/hosts", "javascript:alert(1)", "https://a:b" + "@example.org", "/tmp", "custom://tool","data:,a",""] {
    check(Address.resolve(address) == nil, "Unexpected URL allowed")
}
check(Address.resolve("example.org/a")?.absoluteString == "https://example.org/a", "HTTPS")
check(Address.resolve("localhost:3000")?.scheme == "http", "Loopback")
check(Address.resolve("C++ tips")?.absoluteString.contains("C%2B%2B") == true, "Search encoding")
var lib = Library()
lib.toggle("file:///")
check(lib.saved.isEmpty, "Unsafe bookmark")
lib.toggle("https://example.org")
let restored = try JSONDecoder().decode(Library.self, from: JSONEncoder().encode(lib))
check(restored.saved.count == 1, "Bookmark persistence")
lib.toggle("https://example.org")
check(lib.saved.isEmpty, "Bookmark removal")
print("PASS  90,000 transitions · configuration · launch · dates · addresses · storage")

var padded = session
padded["name"] = "  review  "
check(config("sessions",[session,padded]) == nil, "Visually duplicate session")
check(config("editor",["  "]) == nil, "Whitespace executable")
check(config("project","/a\u{0}b") == nil, "Invalid path")
var invalid = object
invalid["sessions"] = [["name":"Build", "command":["cli",42]]]
let badCommand = try JSONSerialization.data(withJSONObject:invalid)
do {
    _ = try Configuration.read(badCommand)
    fatalError("Accepted number in argv")
} catch {
    check(error.localizedDescription.contains("sessions[0].command[1]"), "Missing configuration location")
}
print("PASS  session labels · invalid paths · configuration diagnostics")
