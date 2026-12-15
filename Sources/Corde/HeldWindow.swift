import AppKit
import CordeKit
import Quartz

final class HeldWindow: NSPanel, NSWindowDelegate, NSTextViewDelegate {
    private static var open: [HeldWindow] = []

    private var onEdit: ((String) -> Void)?

    static func hold(_ item: Item, onEdit: ((String) -> Void)? = nil) {
        if let onEdit, let existing = open.first(where: { $0.itemID == item.id && $0.onEdit != nil }) {
            existing.onEdit = onEdit
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }
        guard let window = HeldWindow(item: item, onEdit: onEdit) else { return }
        open.append(window)
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            let offset = CGFloat(open.count - 1) * 24
            window.setFrameOrigin(NSPoint(x: visible.midX - window.frame.width / 2 + offset,
                                          y: visible.midY - window.frame.height / 2 - offset))
        }
        if onEdit != nil {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderFrontRegardless()
        }
    }

    private let itemID: UUID

    private init?(item: Item, onEdit: ((String) -> Void)?) {
        itemID = item.id
        let content: NSView
        var size: NSSize
        switch item.kind {
        case .image:
            guard let file = item.file, let image = NSImage(contentsOf: file) else { return nil }
            size = Self.fit(image.size, max: 520)
            let view = NSImageView(image: image)
            view.imageScaling = .scaleProportionallyUpOrDown
            content = view
        case .text, .link:
            size = NSSize(width: 380, height: 260)
            let scroll = NSTextView.scrollableTextView()
            let text = scroll.documentView as! NSTextView
            text.string = item.text ?? ""
            text.isEditable = onEdit != nil
            text.isSelectable = true
            text.isRichText = false
            text.allowsUndo = true
            text.font = .systemFont(ofSize: 13)
            text.textContainerInset = NSSize(width: 12, height: 30)
            text.drawsBackground = true
            text.backgroundColor = .textBackgroundColor
            content = scroll
        case .video:
            return nil
        }

        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel, .utilityWindow],
                   backing: .buffered, defer: false)
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        isMovableByWindowBackground = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        delegate = self
        contentView = content
        self.onEdit = onEdit
        if onEdit != nil, let text = (content as? NSScrollView)?.documentView as? NSTextView {
            text.delegate = self
            title = tr("Modifier la note")
            makeFirstResponder(text)
        }
        if item.kind == .image { contentAspectRatio = size }
        minSize = NSSize(width: 120, height: 90)
    }

    override var canBecomeKey: Bool { true }

    func textDidChange(_ notification: Notification) {
        guard let text = notification.object as? NSTextView else { return }
        onEdit?(text.string)
    }

    func windowWillClose(_ notification: Notification) {
        Self.open.removeAll { $0 === self }
    }

    private static func fit(_ size: NSSize, max side: CGFloat) -> NSSize {
        guard size.width > 0, size.height > 0 else { return NSSize(width: side, height: side) }
        let scale = min(1, side / Swift.max(size.width, size.height))
        return NSSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }
}

final class QuickLook: NSObject, QLPreviewPanelDataSource {
    static let shared = QuickLook()
    private var urls: [URL] = []

    func show(_ url: URL) {
        urls = [url]
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.reloadData()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        urls.count
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        urls[index] as NSURL
    }
}
