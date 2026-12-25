import Carbon
import os

/// What a switch needs from the hotkeys.
@MainActor
protocol Hotkeys {
    var isRegistered: Bool { get }
    func setPanelKeysEnabled(_ enabled: Bool)
}

/// Global hotkeys through Carbon. The system delivers only the registered combinations,
/// so this app never sees ordinary key presses.
@MainActor
final class HotkeyManager: Hotkeys {
    enum Action: UInt32 {
        case next, previous, left, right, up, down, cancel
    }

    struct Hotkey {
        let action: Action
        let keyCode: Int
        let modifiers: Int
    }

    private static let switchKeys = [
        Hotkey(action: .next, keyCode: kVK_Tab, modifiers: optionKey),
        Hotkey(action: .previous, keyCode: kVK_Tab, modifiers: optionKey | shiftKey),
    ]
    /// Option is held during a switch, and Shift may be, so both are part of the combination.
    static let panelKeys = [optionKey, optionKey | shiftKey].flatMap { modifiers in
        [
            Hotkey(action: .left, keyCode: kVK_LeftArrow, modifiers: modifiers),
            Hotkey(action: .right, keyCode: kVK_RightArrow, modifiers: modifiers),
            Hotkey(action: .up, keyCode: kVK_UpArrow, modifiers: modifiers),
            Hotkey(action: .down, keyCode: kVK_DownArrow, modifiers: modifiers),
            Hotkey(action: .cancel, keyCode: kVK_Escape, modifiers: modifiers),
        ]
    } + [
        // After a quick tap, the panel can say that there is no window while Option is already up.
        Hotkey(action: .cancel, keyCode: kVK_Escape, modifiers: 0),
    ]

    private static let signature: OSType = 0x4F505442 // "OPTB"
    private let log = Logger(subsystem: "local.opttab", category: "hotkeys")
    private let onAction: (Action) -> Void
    private var panelRefs: [EventHotKeyRef] = []

    /// False if Option+Tab or Option+Shift+Tab could not be registered.
    private(set) var isRegistered = false

    init(onAction: @escaping (Action) -> Void) {
        self.onAction = onAction
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            let status = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, let context, let action = Action(rawValue: id.id) else {
                return OSStatus(eventNotHandledErr)
            }
            // Carbon calls this on the main thread. The manager lives as long as the app.
            MainActor.assumeIsolated {
                Unmanaged<HotkeyManager>.fromOpaque(context).takeUnretainedValue().onAction(action)
            }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        if status != noErr { log.error("Installing the hotkey handler failed: \(status)") }

        let refs = Self.switchKeys.compactMap(register)
        isRegistered = status == noErr && refs.count == Self.switchKeys.count
    }

    /// Esc and the arrows are taken only while a switch is in progress.
    func setPanelKeysEnabled(_ enabled: Bool) {
        panelRefs.forEach { UnregisterEventHotKey($0) }
        panelRefs = enabled ? Self.panelKeys.compactMap(register) : []
    }

    private func register(_ hotkey: Hotkey) -> EventHotKeyRef? {
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(hotkey.keyCode), UInt32(hotkey.modifiers),
            EventHotKeyID(signature: Self.signature, id: hotkey.action.rawValue),
            GetApplicationEventTarget(), 0, &ref)
        if status != noErr {
            log.error("Registering key \(hotkey.keyCode) with modifiers \(hotkey.modifiers) failed: \(status)")
        }
        return status == noErr ? ref : nil
    }
}
