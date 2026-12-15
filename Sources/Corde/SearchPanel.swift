import AppKit

final class SearchPanel: NSPanel, NSSearchFieldDelegate {
    var onChange: (String) -> Void = { _ in }
    var onSubmit: () -> Void = {}
    var onClose: () -> Void = {}

    private let field = NSSearchField()

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 320, height: 44),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        hidesOnDeactivate = false

        let background = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 320, height: 44))
        background.material = .popover
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 12
        background.layer?.masksToBounds = true

        field.frame = NSRect(x: 10, y: 9, width: 300, height: 26)
        field.placeholderString = tr("Rechercher sur la corde")
        field.font = .systemFont(ofSize: 14)
        field.focusRingType = .none
        field.sendsSearchStringImmediately = true
        field.delegate = self
        background.addSubview(field)
        contentView = background
    }

    override var canBecomeKey: Bool { true }

    var isOpen: Bool { isVisible }

    func open(below frame: NSRect) {
        field.stringValue = ""
        let origin = NSPoint(x: frame.midX - self.frame.width / 2, y: frame.minY - self.frame.height - 6)
        setFrameOrigin(origin)
        makeKeyAndOrderFront(nil)
        makeFirstResponder(field)
    }

    func close(notify: Bool) {
        orderOut(nil)
        if notify { onClose() }
    }

    func controlTextDidChange(_ obj: Notification) {
        onChange(field.stringValue)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            onSubmit()
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            close(notify: true)
            return true
        default:
            return false
        }
    }

    override func resignKey() {
        super.resignKey()
        if isVisible { close(notify: true) }
    }
}
