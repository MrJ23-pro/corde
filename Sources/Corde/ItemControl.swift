import AppKit
import SwiftUI
import CordeKit

final class ItemControl: NSView, NSDraggingSource {
    static let all = NSHashTable<ItemControl>.weakObjects()

    var item: Item
    weak var actions: ItemActions?
    var onHover: (Bool) -> Void = { _ in }

    private var downPoint: NSPoint?
    private var pressingClose = false
    private var dragging = false
    private var heldDown = false
    private var holdTimer: Timer?
    private var tracking: NSTrackingArea?
    private var dragged: [Item] = []

    init(item: Item) {
        self.item = item
        super.init(frame: .zero)
        Self.all.add(self)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var screenFrame: NSRect? {
        guard let window, !isHiddenOrHasHiddenAncestor else { return nil }
        return window.convertToScreen(convert(bounds, to: nil))
    }

    private var closeRect: NSRect {
        NSRect(x: 0, y: 0, width: 30, height: 30)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHover(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHover(false)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        dragging = false
        heldDown = false
        if event.modifierFlags.contains(.shift) {
            actions?.shiftClick(item)
            downPoint = nil
            return
        }
        if closeRect.contains(point) {
            pressingClose = true
            return
        }
        downPoint = point
        holdTimer?.invalidate()
        let timer = Timer(timeInterval: 0.6, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.dragging, self.downPoint != nil else { return }
                self.heldDown = true
                self.actions?.edit(self.item)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        holdTimer = timer
    }

    override func mouseDragged(with event: NSEvent) {
        guard !pressingClose, !dragging, !heldDown, let downPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard hypot(point.x - downPoint.x, point.y - downPoint.y) > 4 else { return }
        holdTimer?.invalidate()
        dragging = true
        beginDrag(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        holdTimer?.invalidate()
        let point = convert(event.locationInWindow, from: nil)
        defer {
            pressingClose = false
            downPoint = nil
            heldDown = false
        }
        if pressingClose {
            if closeRect.contains(point) { actions?.remove(item) }
            return
        }
        guard !dragging, !heldDown, downPoint != nil else { return }
        if event.clickCount >= 2 {
            actions?.open(item)
        } else {
            actions?.click(item)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let menu = actions?.menu(for: item, in: self) else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    private static func writer(for item: Item) -> NSPasteboardWriting? {
        switch item.kind {
        case .image, .video: item.file.map { $0 as NSURL }
        case .link: item.linkURL.map { $0 as NSURL }
        case .text: (item.text ?? "") as NSString
        }
    }

    private func beginDrag(with event: NSEvent) {
        guard let actions else { return }
        let group = actions.dragGroup(for: item)
        var draggingItems: [NSDraggingItem] = []
        for (index, member) in group.enumerated() {
            guard let writer = Self.writer(for: member) else { continue }
            let image = actions.dragImage(for: member)
            let fitted = Self.fit(image.size, into: bounds.size)
            let shift = CGFloat(index) * 8
            let origin = NSPoint(x: (bounds.width - fitted.width) / 2 + shift, y: (bounds.height - fitted.height) / 2 + shift)
            let draggingItem = NSDraggingItem(pasteboardWriter: writer)
            draggingItem.setDraggingFrame(NSRect(origin: origin, size: fitted), contents: image)
            draggingItems.append(draggingItem)
        }
        guard !draggingItems.isEmpty else { return }
        dragged = group
        let session = beginDraggingSession(with: draggingItems, event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        if draggingItems.count > 1 { session.draggingFormation = .pile }
        actions.dragBegan()
    }

    private static func fit(_ size: NSSize, into box: NSSize) -> NSSize {
        guard size.width > 0, size.height > 0 else { return box }
        let scale = min(box.width / size.width, box.height / size.height)
        return NSSize(width: size.width * scale, height: size.height * scale)
    }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        guard context == .outsideApplication else { return [] }
        return dragged.allSatisfy(\.isFile) ? [.copy, .move, .delete] : [.copy, .delete]
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        dragging = false
        let group = dragged
        dragged = []
        actions?.dragEnded(group, operation: operation)
    }
}

struct ItemControlView: NSViewRepresentable {
    let item: Item
    weak var actions: ItemActions?
    let onHover: (Bool) -> Void

    func makeNSView(context: Context) -> ItemControl {
        let view = ItemControl(item: item)
        update(view)
        return view
    }

    func updateNSView(_ view: ItemControl, context: Context) {
        update(view)
    }

    private func update(_ view: ItemControl) {
        view.item = item
        view.actions = actions
        view.onHover = onHover
    }
}
