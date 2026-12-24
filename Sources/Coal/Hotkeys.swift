import AppKit
import Carbon
import Core

/// Optional Carbon registration. Does not monitor arbitrary keyboard events.
final class Hotkeys {
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private let routes: [(Int, Int, Action)]
    private let deliver: (Action) -> Void

    init(sessions: Int, deliver: @escaping (Action) -> Void) {
        self.deliver = deliver
        let tools = [kVK_ANSI_E,kVK_ANSI_J,kVK_ANSI_T,kVK_ANSI_W]
        let numbers = [kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3,kVK_ANSI_4,kVK_ANSI_5,kVK_ANSI_6,kVK_ANSI_7,kVK_ANSI_8,kVK_ANSI_9]
        var keys: [(Int,Int,Action)] = [(kVK_Space,optionKey,.toggleWeb)]
        for (code, tool) in zip(tools, Tool.allCases) { keys.append((code,optionKey,.select(.tool(tool)))) }
        for i in 0..<sessions { keys.append((numbers[i],cmdKey,.select(.session(i)))) }
        routes = keys
    }

    func register() -> Bool {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            let manager = Unmanaged<Hotkeys>.fromOpaque(context).takeUnretainedValue()
            var key = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                  key.signature == 0x434f414c, manager.routes.indices.contains(Int(key.id)) else {
                return OSStatus(eventNotHandledErr)
            }
            manager.deliver(manager.routes[Int(key.id)].2)
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else { return false }
        for (i, route) in routes.enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x434f414c, id: UInt32(i))
            guard RegisterEventHotKey(UInt32(route.0), UInt32(route.1), id, GetApplicationEventTarget(), 0, &ref) == noErr,
                  let ref else { remove(); return false }
            refs.append(ref)
        }
        return true
    }
    private func remove() {
        for ref in refs { UnregisterEventHotKey(ref) }
        refs.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }
    deinit { remove() }
}
