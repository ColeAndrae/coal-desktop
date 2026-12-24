import AppKit
import WebKit
import Core

/// WebKit has no bridge into the terminal or the filesystem.
final class Browser: NSView, WKNavigationDelegate, WKUIDelegate, NSTextFieldDelegate {
    private let profile: Profile
    let hints = LinkHints()
    private let field = NSTextField()
    private let list = NSStackView()
    private let prompt = NSView()
    private let error = NSTextField(wrappingLabelWithString: "")
    private var links = Library()
    private var restoring = true
    private var tabs: [WKWebView] = []
    private var addresses: [URL?] = []
    private var index = 0
    private var closed: [URL] = []
    private var rules: WKContentRuleList?
    private var editing = false
    private var literal = false
    private var selection = -1
    private var rows: [(String, Int?, URL?)] = []
    private let store: WKWebsiteDataStore
    private var file: URL { profile.data.appendingPathComponent("web.json") }
    var current: WKWebView? { tabs.indices.contains(index) ? tabs[index] : nil }
    var target: NSView { prompt.isHidden ? (current as NSView? ?? field) : field }
    var ready: Bool { !restoring }
    var count: Int { tabs.count }
    var filtered: Bool { rules != nil }

    init(profile: Profile, frame: CGRect, ephemeral: Bool = false) {
        self.profile = profile
        store = ephemeral ? .nonPersistent() : .default()
        super.init(frame: frame)
        hints.follow = { [weak self] url, background in
            guard let self else { return }
            if background { self.append(url); self.persist() }
            else { self.current?.load(URLRequest(url: url)) }
        }
        wantsLayer = true
        layer?.backgroundColor = NSColor.graphite.cgColor
        prompt.wantsLayer = true
        prompt.layer?.backgroundColor = NSColor.graphite.cgColor
        field.isBordered = false
        field.drawsBackground = false
        field.textColor = .white
        field.font = profile.font
        field.focusRingType = .none
        field.isEnabled = false
        field.placeholderString = "Preparing Web…"
        field.delegate = self
        field.setAccessibilityLabel("Address or search")
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 8
        error.font = profile.font
        error.textColor = .systemYellow
        addSubview(prompt)
        prompt.addSubview(field)
        prompt.addSubview(list)
        prompt.addSubview(error)
        if profile.config.filterAds {
            WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "CoalNetwork",
                encodedContentRuleList: blockRules()) { [weak self] rules, _ in
                    self?.rules = rules
                    self?.restore()
                }
        } else { restore() }
    }
    required init?(coder: NSCoder) { fatalError() }

    private func restore() {
        let focused = ownsFocus
        if FileManager.default.fileExists(atPath: file.path) {
            do { links = try JSONDecoder().decode(Library.self, from: Data(contentsOf: file)) }
            catch { readOnly = true; persistentWarning = "Unreadable web.json. Saving disabled until relaunch." }
        }
        let urls = profile.config.restoreTabs ? links.tabs.compactMap(Address.safe) : []
        for url in urls { append(url) }
        restoring = false
        if urls.isEmpty { present() }
        else { show(max(0, min(links.selected, urls.count - 1))) }
        if !profile.config.restoreTabs && !links.tabs.isEmpty { persist() }
        if profile.config.filterAds && rules == nil { persistentWarning = "Filter unavailable. Web is unfiltered."; report(persistentWarning) }
        if let url = pending { pending = nil; append(url); show(tabs.count - 1) }
        if focused { activate() }
    }

    private var ownsFocus: Bool {
        guard let responder = window?.firstResponder as? NSView else { return false }
        return responder === self || responder.isDescendant(of: self) || responder === field.currentEditor()
    }
    private var persistentWarning = ""
    private var readOnly = false
    private func report(_ message: String) {
        error.stringValue = message.isEmpty ? persistentWarning : message
    }

    func persist() {
        guard !restoring, !readOnly else { return }
        links.tabs = profile.config.restoreTabs ? tabs.indices.compactMap { address($0)?.absoluteString } : []
        links.selected = profile.config.restoreTabs ? index : 0
        do { try JSONEncoder().encode(links).write(to: file, options: .atomic) }
        catch { report("Could not save web.json.") }
    }

    override var acceptsFirstResponder: Bool { true }
    func activate() {
        guard window != nil, !isHiddenOrHasHiddenAncestor else { return }
        window?.makeFirstResponder(restoring ? self : target)
    }

    override func layout() {
        super.layout()
        current?.frame = bounds
        prompt.frame = bounds
        field.frame = CGRect(x: 18, y: bounds.height - 49, width: max(1, bounds.width - 36), height: 30)
        list.frame = CGRect(x: 18, y: bounds.height - 62 - list.fittingSize.height,
                            width: max(1, bounds.width - 36), height: list.fittingSize.height)
        error.frame = CGRect(x: 18, y: 10, width: max(1, bounds.width - 36), height: 55)
    }

    private func address(_ i: Int) -> URL? {
        guard tabs.indices.contains(i) else { return nil }
        return tabs[i].url.flatMap { Address.safe($0.absoluteString) } ?? addresses[i]
    }

    private func append(_ url: URL?) {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = store
        cfg.preferences.javaScriptCanOpenWindowsAutomatically = false
        if let rules { cfg.userContentController.add(rules) }
        if let tempo = WebPlayback.tempo { cfg.userContentController.addUserScript(tempo) }
        cfg.userContentController.addUserScript(WebPlayback.speed)
        let page = WKWebView(frame: bounds, configuration: cfg)
        page.navigationDelegate = self
        page.uiDelegate = self
        page.underPageBackgroundColor = .graphite
        page.allowsBackForwardNavigationGestures = true
        tabs.append(page)
        addresses.append(url)
    }

    private func show(_ i: Int) {
        guard tabs.indices.contains(i) else { return }
        hints.stop()
        current?.removeFromSuperview()
        index = i
        let page = tabs[i]
        page.frame = bounds
        addSubview(page, positioned: .below, relativeTo: prompt)
        prompt.isHidden = true
        if page.url == nil, !page.isLoading, let url = addresses[i] { page.load(URLRequest(url: url)) }
    }

    func open(_ url: URL) {
        guard Address.safe(url.absoluteString) != nil else { return }
        if restoring { pending = url; return }
        let focused = ownsFocus
        append(url)
        show(tabs.count - 1)
        if focused { activate() }
    }
    private var pending: URL?

    #if SHOWCASE
    func sample(_ html: String) {
        precondition(ready && !store.isPersistent)
        append(nil)
        show(tabs.count - 1)
        current?.loadHTMLString(html, baseURL: nil)
    }
    #endif

    func present(address: Bool = false) {
        guard !restoring else { return }
        hints.stop()
        report("")
        literal = false
        editing = address && current != nil
        field.isEnabled = true
        field.placeholderString = editing ? "Enter an address…" : "›  Switch tabs, search or enter an address…"
        field.stringValue = editing ? self.address(index)?.absoluteString ?? "" : ""
        prompt.isHidden = false
        refresh()
    }

    private func refresh(highlighting next: Int? = nil) {
        let q = field.stringValue
        rows = []
        if !editing {
            for i in tabs.indices {
                let url = address(i)
                let title = tabs[i].title?.replacingOccurrences(of: #"^\(\d+\)\s+"#, with: "", options: .regularExpression)
                let label = [title, url?.host].compactMap { $0 }.joined(separator: "  ·  ")
                if q.isEmpty || label.localizedCaseInsensitiveContains(q) ||
                    url?.absoluteString.localizedCaseInsensitiveContains(q) == true {
                    rows.append((label, i, url))
                }
            }
            if !q.isEmpty {
                for s in links.saved where s.localizedCaseInsensitiveContains(q) {
                    if let url = Address.safe(s), !rows.contains(where: { $0.2 == url }) {
                        rows.append(("★  " + s, nil, url))
                    }
                }
            }
        }
        selection = q.isEmpty && !rows.isEmpty ? min(next ?? index, rows.count - 1) : -1
        drawRows()
    }

    private func drawRows() {
        list.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let limit = max(1, Int((bounds.height - 140) / (profile.font.pointSize + 16)))
        let start = max(0, selection - limit + 1)
        for (i, row) in rows.enumerated().dropFirst(start).prefix(limit) {
            let b = NSButton(title: (i == selection ? "›  " : "   ") + row.0, target: self, action: #selector(clicked(_:)))
            b.tag = i
            b.font = profile.font
            b.isBordered = false
            b.alignment = .left
            b.lineBreakMode = .byTruncatingTail
            b.contentTintColor = i == selection ? .mint : .muted
            b.setAccessibilityLabel(row.0)
            list.addArrangedSubview(b)
            b.widthAnchor.constraint(lessThanOrEqualTo: list.widthAnchor).isActive = true
        }
        needsLayout = true
    }

    @objc private func clicked(_ b: NSButton) { selection = b.tag; accept() }
    func controlTextDidChange(_ obj: Notification) {
        report("")
        refresh()
    }

    private func accept() {
        if rows.indices.contains(selection) {
            let row = rows[selection]
            if let tab = row.1 { show(tab); activate() }
            else if let url = row.2 { open(url) }
        } else if let url = Address.resolve(field.stringValue) {
            if editing, let page = current {
                addresses[index] = url
                prompt.isHidden = true
                page.load(URLRequest(url: url))
                activate()
            } else { open(url) }
        } else { report("Enter a search or an HTTP(S) address.") }
    }

    private func close(_ i: Int, fromPicker: Bool = false) {
        guard tabs.indices.contains(i) else { return }
        if let url = address(i) { closed = Array(([url] + closed).prefix(12)) }
        let removedActive = i == index
        let showing = !prompt.isHidden
        let page = tabs.remove(at: i)
        addresses.remove(at: i)
        page.navigationDelegate = nil
        page.stopLoading()
        page.removeFromSuperview()
        if i < index { index -= 1 }
        index = max(0, min(index, tabs.count - 1))
        // Deleting a row should not reparent the still-active page. Keep
        // the next row under the cursor, or select the preceding row at the end.
        if removedActive && !tabs.isEmpty { show(index) }
        if tabs.isEmpty { present() }
        else if fromPicker {
            prompt.isHidden = false
            refresh(highlighting: i)
        } else if showing { present() }
        activate()
        persist()
    }

    func key(_ event: NSEvent) -> Bool {
        let m = event.modifierFlags.intersection([.option, .command, .shift, .control])
        let k = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if hints.active {
            if m.isEmpty || m == .shift {
                if event.keyCode == 53 { hints.stop() }
                else { hints.type(k, background: m == .shift) }
                return true
            }
            hints.stop()
        }
        if m == .command {
            switch k {
            case "t", "l":
                present(address: k == "l")
                activate()
                if editing { field.selectText(nil) }
            case "j":
                if let page = current, prompt.isHidden { hints.start(page, in: self) }
            case "w": close(index)
            case "r": current?.reload()
            case "[": current?.goBack()
            case "]": current?.goForward()
            case "d":
                if let url = address(index) {
                    links.toggle(url.absoluteString)
                    persist()
                }
            case "=", "+": if let p = current { p.pageZoom = min(3, p.pageZoom + 0.1) }
            case "-": if let p = current { p.pageZoom = max(0.5, p.pageZoom - 0.1) }
            case "0": current?.pageZoom = 1
            default: return false
            }
        } else if m == [.command, .shift], k == "t" {
            if !closed.isEmpty { open(closed.removeFirst()) }
        } else if event.keyCode == 48, m == .control || m == [.control, .shift] {
            if !tabs.isEmpty { show((index + (m.contains(.shift) ? -1 : 1) + tabs.count) % tabs.count); activate() }
        } else if !prompt.isHidden {
            if m.isEmpty && field.stringValue.isEmpty && k == "/" && !literal {
                literal = true
                field.placeholderString = "Search…"
            } else if m.isEmpty && event.keyCode == 53 {
                if current != nil { prompt.isHidden = true; activate() }
                else { present(); activate() }
            } else if m.isEmpty && [36,76].contains(event.keyCode) { accept() }
            else if m.isEmpty && event.keyCode == 51 && !literal && field.stringValue.isEmpty && rows.indices.contains(selection) {
                if let i = rows[selection].1 { close(i, fromPicker: true) }
            } else if (m == .control && ["j","k"].contains(k)) ||
                        (m.isEmpty && ([125,126].contains(event.keyCode) ||
                         (field.stringValue.isEmpty && !rows.isEmpty && !literal && ["j","k"].contains(k)))) {
                if !rows.isEmpty {
                    let step = k == "j" || event.keyCode == 126 ? -1 : 1
                    selection = selection < 0 ? (step == 1 ? 0 : rows.count - 1) : (selection + step + rows.count) % rows.count
                    drawRows()
                }
            } else { return false }
        } else { return false }
        return true
    }

    func webView(_ page: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url
        let safe = url.flatMap { Address.safe($0.absoluteString) }
        let nested = action.targetFrame?.isMainFrame == false && ["blob","data"].contains(url?.scheme)
        decisionHandler(safe != nil || url?.absoluteString == "about:blank" || nested ? .allow : .cancel)
    }
    func webView(_ page: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.navigationType == .linkActivated, let url = action.request.url { open(url) }
        return nil
    }
    func webView(_ page: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if page === current { hints.stop() }
    }
    func webView(_ page: WKWebView, didFinish navigation: WKNavigation!) { persist() }
    func webView(_ page: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError failure: Error) {
        guard (failure as NSError).code != NSURLErrorCancelled, page === current, prompt.isHidden else { return }
        let focused = ownsFocus
        present(address: true)
        report(failure.localizedDescription)
        if focused { activate() }
    }
    func webViewWebContentProcessDidTerminate(_ page: WKWebView) {
        guard page === current, prompt.isHidden else { return }
        let focused = ownsFocus
        present(address: true)
        report("The page stopped. Press Return to reopen it.")
        if focused { activate() }
    }
}
