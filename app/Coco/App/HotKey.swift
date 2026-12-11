import Carbon.HIToolbox

/// A system-wide shortcut via Carbon's RegisterEventHotKey: works from any app and needs no Accessibility permission.
@MainActor
final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    /// ⌥⇧Space by default (plain ⌥Space is often taken by launchers such as Droppy or Raycast).
    init(keyCode: UInt32 = UInt32(kVK_Space), modifiers: UInt32 = UInt32(optionKey | shiftKey), action: @escaping () -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, ctx in
            guard let ctx else { return noErr }
            let me = Unmanaged<HotKey>.fromOpaque(ctx).takeUnretainedValue()
            MainActor.assumeIsolated { me.action() }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        // Fails quietly if another app already owns the combination; the popover's "Send a Message…" still works.
        RegisterEventHotKey(keyCode, modifiers, EventHotKeyID(signature: OSType(0x434F_434F), id: 1), // "COCO"
                            GetApplicationEventTarget(), 0, &ref)
    }

    isolated deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}
