import AppKit
import Core

final class Strip: NSView {
    var choose: ((Int) -> Void)?
    let buttons: [NSButton]
    init(labels: [String], font: NSFont) {
        buttons = labels.map { NSButton(title: $0, target: nil, action: nil) }
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor(rgb: 0x0e1013).cgColor
        for (i, button) in buttons.enumerated() {
            button.font = font
            button.tag = i
            button.isBordered = false
            button.focusRingType = .none
            button.lineBreakMode = .byTruncatingTail
            button.setAccessibilityLabel(button.title)
            button.target = self
            button.action = #selector(click(_:))
            addSubview(button)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func click(_ sender: NSButton) { choose?(sender.tag) }
    override func layout() {
        super.layout()
        let step = bounds.width / CGFloat(buttons.count)
        for (i, button) in buttons.enumerated() {
            let x = round(CGFloat(i) * step)
            button.frame = CGRect(x: x, y: 0, width: round(CGFloat(i+1)*step) - x, height: bounds.height)
        }
    }
    private var selected: Int?
    func select(_ index: Int) {
        guard selected != index else { return }
        selected = index
        for (i, button) in buttons.enumerated() {
            let p = NSMutableParagraphStyle()
            p.alignment = .center
            p.lineBreakMode = .byTruncatingTail
            button.attributedTitle = NSAttributedString(string: button.title, attributes: [
                .font: button.font!, .paragraphStyle: p,
                .foregroundColor: i == index ? NSColor.white : NSColor.muted])
            button.setAccessibilityValue(i == index ? 1 : 0)
        }
    }
}

final class Surface: NSView {
    let strip: Strip
    let body = NSView()
    init(labels: [String], font: NSFont) {
        strip = Strip(labels: labels, font: font)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.graphite.cgColor
        layer?.cornerRadius = 10
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        body.wantsLayer = true
        body.layer?.masksToBounds = true
        addSubview(body)
        addSubview(strip)
    }
    required init?(coder: NSCoder) { fatalError() }

    func highlight(_ active: Bool) {
        layer?.borderColor = (active ? NSColor(rgb: 0xb9c6c7) : NSColor(rgb: 0x303339)).cgColor
    }

    override func layout() {
        super.layout()
        strip.frame = CGRect(x: 1, y: bounds.height - 35, width: bounds.width - 2, height: 34)
        body.frame = CGRect(x: 12, y: 10, width: bounds.width - 24, height: bounds.height - 56)
    }
}

final class Desk: NSView {
    let profile: Profile
    private(set) var state: Workspace
    let left, right: Surface
    private(set) var consoles = [Pane: Console]()
    private(set) var browser: Browser?
    private let isolated: Bool
    var openConfig: (() -> Void)?

    init(_ profile: Profile, frame: CGRect, isolated: Bool = false) {
        self.profile = profile
        self.isolated = isolated
        let font = NSFontManager.shared.convert(profile.font, toSize: max(11, profile.config.fontSize - 1))
        state = Workspace(count: profile.config.sessions.count)
        left = Surface(labels: profile.config.sessions.map(\.name), font: font)
        right = Surface(labels: Tool.allCases.map { $0.rawValue.capitalized }, font: font)
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor(rgb: 0x07080a).cgColor
        addSubview(left)
        addSubview(right)
        left.strip.choose = { [weak self] in self?.change(.select(.session($0))) }
        right.strip.choose = { [weak self] in self?.change(.select(.tool(Tool.allCases[$0]))) }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let box = bounds.insetBy(dx: 14, dy: 14)
        let mid = round((box.width - 16) * profile.config.split)
        if !left.isHidden {
            left.frame = state.expanded ? box : CGRect(x: box.minX, y: box.minY, width: mid, height: box.height)
        }
        if !right.isHidden {
            right.frame = state.expanded ? box : CGRect(x: box.minX + mid + 16, y: box.minY,
                                                        width: box.width - mid - 16, height: box.height)
        }
    }

    private func screen(for pane: Pane, size: CGRect) -> NSView {
        if pane == .tool(.web) {
            if browser == nil { browser = Browser(profile: profile, frame: size, ephemeral: isolated) }
            return browser!
        }
        if let cached = consoles[pane] { return cached }
        let console = Console(frame: size)
        consoles[pane] = console
        console.configure(profile, pane: pane) { [weak self] url in
            self?.change(.select(.tool(.web)))
            self?.browser?.open(url)
        }
        return console
    }

    func change(_ action: Action) {
        browser?.hints.stop()
        state.handle(action)
        render()
    }

    private func render() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        left.isHidden = state.expanded && !state.leftFocused
        right.isHidden = state.expanded && state.leftFocused
        needsLayout = true
        layoutSubtreeIfNeeded()
        for pane in state.visible {
            let parent = (pane == .session(state.session) ? left : right).body
            let view = screen(for: pane, size: parent.bounds)
            if view.superview !== parent {
                parent.subviews.forEach { $0.removeFromSuperview() }
                view.frame = parent.bounds
                view.autoresizingMask = [.width, .height]
                parent.addSubview(view)
            }
        }
        left.strip.select(state.session)
        right.strip.select(Tool.allCases.firstIndex(of: state.tool)!)
        sync()
        focus()
    }

    func clicked(_ point: CGPoint) {
        browser?.hints.stop()
        if left.frame.contains(point) { state.focus(left: true) }
        else if right.frame.contains(point) { state.focus(left: false) }
        else { return }
        sync()
        focus()
    }

    func sync() {
        left.highlight(state.leftFocused)
        right.highlight(!state.leftFocused)
    }
    func focus() {
        if state.focused == .tool(.web) { browser?.activate() }
        else if let view = consoles[state.focused] { window?.makeFirstResponder(view) }
    }

    func key(_ event: NSEvent) -> Bool {
        let m = event.modifierFlags.intersection([.command,.control,.option,.shift])
        let k = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if m == .command, let i = Int(k), (1...state.count).contains(i) {
            change(.select(.session(i-1)))
        } else if m == .command && event.keyCode == 36 { change(.expand) }
        else if m == .command && k == "," { openConfig?() }
        else if m == .option {
            switch k {
            case "e": change(.select(.tool(.code)))
            case "t": change(.select(.tool(.shell)))
            case "w": change(.select(.tool(.web)))
            case "j": change(.select(.tool(.journal)))
            case " ": change(.toggleWeb)
            case "\t": change(.swap)
            default: return false
            }
        } else if state.focused == .tool(.web) { return browser?.key(event) ?? false }
        else if m == .command, k == "r", consoles[state.focused]?.ended == true {
            consoles.removeValue(forKey: state.focused)
            render()
        } else if m == [.command,.shift], let c = consoles[state.focused], ["j","k"].contains(k) {
            if k == "j" { c.scrollUp(lines: 12) } else { c.scrollDown(lines: 12) }
        } else { return false }
        return true
    }

    func stop() {
        browser?.persist()
        for c in consoles.values where c.process.running { c.terminate() }
    }
}

final class CoalWindow: NSWindow {
    weak var desk: Desk?
    override func sendEvent(_ event: NSEvent) {
        if attachedSheet == nil, let desk {
            if event.type == .scrollWheel { desk.browser?.hints.stop() }
            if event.type == .keyDown && desk.key(event) { return }
            if event.type == .leftMouseDown { desk.clicked(desk.convert(event.locationInWindow, from: nil)) }
        }
        super.sendEvent(event)
    }
}
