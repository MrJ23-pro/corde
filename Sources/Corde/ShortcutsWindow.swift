import AppKit
import Carbon
import CordeKit

final class ShortcutField: NSButton {
    var shortcut: Shortcut {
        didSet { refresh() }
    }
    let fallback: Shortcut
    var onChange: (Shortcut) -> Void = { _ in }
    var onRecording: (Bool) -> Void = { _ in }

    private var recording = false {
        didSet {
            refresh()
            onRecording(recording)
        }
    }

    init(shortcut: Shortcut, fallback: Shortcut) {
        self.shortcut = shortcut
        self.fallback = fallback
        super.init(frame: NSRect(x: 0, y: 0, width: 170, height: 28))
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(startRecording)
        refresh()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    @objc private func startRecording() {
        recording = true
        window?.makeFirstResponder(self)
    }

    private func refresh() {
        title = recording ? tr("Tapez le raccourci…") : shortcut.display
    }

    override func resignFirstResponder() -> Bool {
        if recording { recording = false }
        return super.resignFirstResponder()
    }

    override func keyDown(with event: NSEvent) {
        guard recording else { return super.keyDown(with: event) }
        handle(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard recording, event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
        handle(event)
        return true
    }

    private func handle(_ event: NSEvent) {
        let candidate = Shortcut(event: event)
        switch Int(event.keyCode) {
        case kVK_Escape where candidate.modifiers == 0:
            recording = false
        case kVK_Delete where candidate.modifiers == 0:
            shortcut = fallback
            recording = false
            onChange(fallback)
        default:
            guard candidate.isUsable else {
                NSSound.beep()
                return
            }
            shortcut = candidate
            recording = false
            onChange(candidate)
        }
    }
}

final class ShortcutsWindow: NSWindowController {
    let toggleField: ShortcutField
    let searchField: ShortcutField

    init(toggle: Shortcut, search: Shortcut) {
        toggleField = ShortcutField(shortcut: toggle, fallback: .toggleLine)
        searchField = ShortcutField(shortcut: search, fallback: .search)

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 170),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = tr("Raccourcis")
        window.isReleasedWhenClosed = false
        super.init(window: window)

        let grid = NSGridView(views: [
            [NSTextField(labelWithString: tr("Afficher ou ranger la corde")), toggleField],
            [NSTextField(labelWithString: tr("Rechercher sur la corde")), searchField]
        ])
        grid.rowSpacing = 12
        grid.columnSpacing = 16
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline

        let hint = NSTextField(wrappingLabelWithString: tr("Cliquez sur un raccourci puis tapez le nouveau. ⌫ remet celui par défaut, Échap annule."))
        hint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        hint.textColor = .secondaryLabelColor

        let stack = NSStackView(views: [grid, hint])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 22, left: 22, bottom: 22, right: 22)
        hint.preferredMaxLayoutWidth = 370
        window.contentView = stack
        window.center()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
