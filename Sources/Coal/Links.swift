import Core
import Cocoa
import WebKit

// MARK: - On-demand link hints

// Ask WebKit for visible link destinations and rectangles only. Draw in AppKit
// so page styles, page scripts and forms never receive our labels or keystrokes.
final class LinkHints {
    static let alphabet = Array("asdfghjklwertyuiopzxcvbnm")
    static let script = """
    (() => {
      const w = innerWidth, h = innerHeight, rows = [];
      for (const a of document.links) {
        if (rows.length >= 180) break;
        if (!(a instanceof HTMLAnchorElement) || !/^https?:$/.test(a.protocol) ||
            a.hasAttribute('download') || a.closest('[inert],[aria-hidden="true"],[aria-disabled="true"]')) continue;
        const r = a.getBoundingClientRect();
        if (r.right <= 0 || r.left >= w || r.bottom <= 0 || r.top >= h || r.width < 3 || r.height < 3) continue;
        if (a.checkVisibility && !a.checkVisibility({opacityProperty:true, visibilityProperty:true})) continue;
        const x = Math.max(0,r.left), y = Math.max(0,r.top);
        const node = document.elementFromPoint((x+Math.min(w,r.right))/2,(y+Math.min(h,r.bottom))/2);
        if (!node || !a.contains(node)) continue;
        rows.push({x:x/w, y:y/h, href:a.href});
      }
      return rows.sort((a,b) => a.y-b.y || a.x-b.x);
    })()
    """
    private(set) var active = false
    private(set) var targets: [(key:String,url:URL,label:NSTextField)] = []
    private var prefix = ""
    private var revision = 0
    private var pending: [(String,Bool)] = []
    var follow: ((URL,Bool) -> Void)?
    var report: ((String) -> Void)?

    func stop() {
        guard active else { return }
        revision += 1
        active = false
        prefix = ""
        pending.removeAll()
        for target in targets { target.label.removeFromSuperview() }
        targets.removeAll()
    }

    func start(_ page:WKWebView, in holder:NSView) {
        stop()
        active = true
        let generation = revision
        page.evaluateJavaScript(Self.script,in:nil,in:.world(name:"CoalLinkHints")) { [weak self,weak holder] result in
            guard let self, self.active, generation == self.revision, let holder else { return }
            guard case .success(let raw) = result, let list = raw as? [[String:Any]], !list.isEmpty else {
                self.stop()
                self.report?("no visible web links")
                return
            }
            let alphabet = Self.alphabet
            let count = list.count
            // The shortest possible labels go to the first links in reading order.
            let groups = max(0,(count - 2)/(alphabet.count - 1))
            let single = alphabet.count - groups
            for (i,row) in list.enumerated() {
                guard let x = row["x"] as? Double, let y = row["y"] as? Double,
                      let address = row["href"] as? String, let url = Address.safe(address),
                      ["http","https"].contains(url.scheme?.lowercased() ?? "") else { continue }
                let n = i - single
                let key = i < single ? String(alphabet[i]) :
                    String([alphabet[single + n / alphabet.count],alphabet[n % alphabet.count]])
                let label = NSTextField(labelWithString:key.uppercased())
                label.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .bold)
                label.alignment = .center
                label.textColor = NSColor.graphite
                label.wantsLayer = true
                label.layer?.backgroundColor = NSColor.mint.cgColor
                label.layer?.cornerRadius = 4
                label.layer?.borderWidth = 1
                label.layer?.borderColor = NSColor.graphite.cgColor
                let w:CGFloat = key.count == 1 ? 19 : 26
                let px = min(max(2,CGFloat(x)*holder.bounds.width-5),holder.bounds.width-w-2)
                let py = min(max(2,CGFloat(1-y)*holder.bounds.height-16),holder.bounds.height-22)
                var box = NSRect(x:px.rounded(),y:py.rounded(),width:w,height:20)
                for _ in 0..<4 where self.targets.contains(where:{ $0.label.frame.intersects(box) }) {
                    box.origin.x += w+1
                }
                guard holder.bounds.contains(box) else { continue }
                label.frame = box
                holder.addSubview(label)
                self.targets.append((key,url,label))
            }
            if self.targets.isEmpty { self.stop(); return }
            let keys = self.pending
            self.pending.removeAll()
            for (key,shift) in keys where self.active { self.type(key,background:shift) }
        }
    }

    func type(_ key:String, background:Bool) {
        guard active else { return }
        if targets.isEmpty { if pending.count < 2 { pending.append((key,background)) }; return }
        prefix.append(key)
        if let match = targets.first(where:{ $0.key == prefix }) {
            stop()
            follow?(match.url,background)
            return
        }
        guard targets.contains(where:{ $0.key.hasPrefix(prefix) }) else { stop(); return }
        for t in targets { t.label.isHidden = !t.key.hasPrefix(prefix) }
    }
}
