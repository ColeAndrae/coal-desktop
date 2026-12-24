import Foundation

public enum Tool: String, CaseIterable {
    case code, journal, shell, web
}

public enum Pane: Hashable {
    case session(Int)
    case tool(Tool)
}

public enum Action: Equatable {
    case select(Pane), swap, expand, toggleWeb
}

/// Only this reducer decides which surfaces are visible. It never starts a process.
public struct Workspace {
    public private(set) var session = 0
    public private(set) var tool = Tool.code
    public private(set) var leftFocused = true
    public private(set) var expanded = false
    private var previous = Tool.code
    private var wideWeb = true
    public let count: Int

    public init(count: Int) {
        precondition((1...9).contains(count))
        self.count = count
    }

    public var focused: Pane { leftFocused ? .session(session) : .tool(tool) }
    public var visible: [Pane] {
        expanded ? [focused] : [.session(session), .tool(tool)]
    }

    public mutating func handle(_ action: Action) {
        switch action {
        case .select(.session(let index)):
            guard (0..<count).contains(index) else { return }
            session = index
            leftFocused = true
            expanded = false
        case .select(.tool(let next)):
            if tool != .web { previous = tool }
            tool = next
            leftFocused = false
            expanded = false
        case .swap:
            expanded = false
            leftFocused.toggle()
        case .expand:
            expanded.toggle()
            if focused == .tool(.web) { wideWeb = expanded }
        case .toggleWeb:
            if focused == .tool(.web) {
                handle(.select(.tool(previous)))
            } else {
                handle(.select(.tool(.web)))
                expanded = wideWeb
            }
        }
    }

    public mutating func focus(left: Bool) {
        if !expanded { leftFocused = left }
    }
}

public struct Configuration: Decodable {
    public struct Session: Decodable {
        public let name: String
        public let command: [String]
        public let directory: String?
    }

    public let project: String
    public let sessions: [Session]
    public let editor, journal, shell: [String]
    public let font: String
    public let fontSize, split: Double
    public let globalShortcuts: Bool?
    public let restoreTabs, filterAds: Bool

    public static func read(_ data: Data) throws -> Self {
        func diagnostic(_ context: DecodingError.Context, key: CodingKey? = nil) -> Invalid {
            let keys = context.codingPath + (key.map { [$0] } ?? [])
            var location = ""
            for item in keys {
                if let i = item.intValue { location += "[\(i)]" }
                else { location += (location.isEmpty ? "" : ".") + item.stringValue }
            }
            return Invalid(location.isEmpty ? "Check the JSON syntax in config.json." :
                "Check \(location) in config.json. The value is missing or has the wrong type.")
        }
        let c: Self
        do { c = try JSONDecoder().decode(Self.self, from: data) }
        catch DecodingError.typeMismatch(_, let context) { throw diagnostic(context) }
        catch DecodingError.valueNotFound(_, let context) { throw diagnostic(context) }
        catch DecodingError.keyNotFound(let key, let context) { throw diagnostic(context, key: key) }
        catch DecodingError.dataCorrupted(let context) { throw diagnostic(context) }
        guard (1...9).contains(c.sessions.count),
              Set(c.sessions.map { $0.name.lowercased() }).count == c.sessions.count,
              c.sessions.allSatisfy({ (1...24).contains($0.name.count) &&
                  $0.name == $0.name.trimmingCharacters(in: .whitespaces) &&
                  $0.name.rangeOfCharacter(from: .controlCharacters) == nil })
        else { throw Invalid("Use 1–9 unique session names of 1–24 characters without leading or trailing spaces.") }
        for args in c.sessions.map(\.command) + [c.editor, c.journal, c.shell] {
            guard let first = args.first, !first.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !args.contains(where: { $0.contains("\0") })
            else { throw Invalid("Every command needs an executable and valid arguments.") }
        }
        guard (10...26).contains(c.fontSize), (0.3...0.7).contains(c.split) else {
            throw Invalid("Use a font size of 10–26 and a split between 0.3 and 0.7.")
        }
        for path in [c.project] + c.sessions.compactMap(\.directory) {
            guard !path.contains("\0"), path.hasPrefix("/") || path == "~" || path.hasPrefix("~/") else {
                throw Invalid("Use an absolute directory or a path starting with ~/.")
            }
        }
        return c
    }

    public func launch(_ pane: Pane) -> ([String], String) {
        switch pane {
        case .session(let i): return (sessions[i].command, sessions[i].directory ?? project)
        case .tool(.code): return (editor, project)
        case .tool(.journal): return (journal, project)
        case .tool(.shell): return (shell, project)
        case .tool(.web): preconditionFailure("Web has no command")
        }
    }
}

public struct Invalid: LocalizedError {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public enum Launch {
    public static func executable(_ name: String, path: String) -> String? {
        let fm = FileManager.default
        let candidates = name.hasPrefix("/") ? [name] :
            path.split(separator: ":").filter { $0.hasPrefix("/") && !name.contains("/") }.map { "\($0)/\(name)" }
        return candidates.first {
            var dir: ObjCBool = false
            return fm.fileExists(atPath: $0, isDirectory: &dir) && !dir.boolValue && fm.isExecutableFile(atPath: $0)
        }
    }

    public static func day(_ date: Date, zone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = zone
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}
