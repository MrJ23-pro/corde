import AppKit
import SwiftUI
import CordeKit

final class LinePanel: NSPanel {
    init(content: NSView) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isMovable = false
        ignoresMouseEvents = true
        contentView = content
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func place(on screen: NSScreen, height: CGFloat) {
        let visible = screen.visibleFrame
        let target = NSRect(x: visible.minX, y: visible.maxY - height, width: visible.width, height: height)
        if frame != target { setFrame(target, display: true) }
    }
}

@MainActor
final class LineController {
    let panel: LinePanel
    private let line: Line
    private let state: LineState

    var hoverEnabled = true
    var dragging = false
    var searching = false
    var onPointerOverLine: (Bool) -> Void = { _ in }
    var onHide: () -> Void = {}

    private var pointerOverLine = false {
        didSet { if pointerOverLine != oldValue { onPointerOverLine(pointerOverLine) } }
    }

    private var timer: Timer?
    private var monitors: [Any] = []
    private var restSince: Date?
    private var restAnchor: NSPoint?
    private var awaySince: Date?
    private var sticky = false
    private var entered = false
    private var peekUntil: Date?
    private var suppressed = false

    init(line: Line, state: LineState, actions: ItemActions) {
        self.line = line
        self.state = state
        let view = LineView(line: line, state: state, actions: actions)
        let hosting = NSHostingView(rootView: view)
        hosting.sizingOptions = []
        panel = LinePanel(content: hosting)
        if let screen = Self.screenUnderPointer() {
            panel.place(on: screen, height: state.metrics.panelHeight)
        }
        panel.orderFrontRegardless()
        start()
    }

    var isShown: Bool { state.revealed }

    static func screenUnderPointer() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }

    static func menuBarBand(of screen: NSScreen) -> NSRect {
        let inset = screen.frame.maxY - screen.visibleFrame.maxY
        let height = inset > 0 ? inset : 24
        return NSRect(x: screen.frame.minX, y: screen.frame.maxY - height, width: screen.frame.width, height: height)
    }

    static func revealZone(of screen: NSScreen) -> NSRect {
        let band = menuBarBand(of: screen)
        return band.insetBy(dx: band.width / 3, dy: 0)
    }

    func show(sticky: Bool, on screen: NSScreen? = nil) {
        guard let screen = screen ?? Self.screenUnderPointer() else { return }
        panel.place(on: screen, height: state.metrics.panelHeight)
        panel.orderFrontRegardless()
        self.sticky = sticky
        entered = false
        awaySince = nil
        peekUntil = nil
        state.revealed = true
    }

    func hide() {
        state.revealed = false
        state.hovered = nil
        state.selected = []
        pointerOverLine = false
        onHide()
        sticky = false
        peekUntil = nil
        restSince = nil
        panel.ignoresMouseEvents = true
    }

    func toggle() {
        state.revealed ? hide() : show(sticky: true)
    }

    func peek() {
        if state.revealed {
            state.swing += 1
            return
        }
        show(sticky: false)
        peekUntil = Date().addingTimeInterval(1.8)
    }

    func resize() {
        guard let screen = panel.screen ?? Self.screenUnderPointer() else { return }
        panel.place(on: screen, height: state.metrics.panelHeight)
    }

    private func start() {
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        let handler: (NSEvent) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.clicked() }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: handler) {
            monitors.append(global)
        }
    }

    private func clicked() {
        let mouse = NSEvent.mouseLocation
        let inMenuBar = NSScreen.screens.contains { NSMouseInRect(mouse, Self.menuBarBand(of: $0), false) }
        if inMenuBar {
            suppressed = true
            restSince = nil
            if state.revealed { hide() }
            return
        }
        if state.revealed, !searching, !NSMouseInRect(mouse, panel.frame, false) {
            hide()
        }
    }

    private func overCard(_ mouse: NSPoint) -> Bool {
        ItemControl.all.allObjects.contains { control in
            control.window === panel && (control.screenFrame.map { NSMouseInRect(mouse, $0, false) } ?? false)
        }
    }

    private func tick() {
        let mouse = NSEvent.mouseLocation
        let now = Date()
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
        let inMenuBar = screen.map { NSMouseInRect(mouse, Self.menuBarBand(of: $0), false) } ?? false
        if !inMenuBar { suppressed = false }

        if state.revealed {
            panel.ignoresMouseEvents = !overCard(mouse)
            let overPanel = NSMouseInRect(mouse, panel.frame, false)
            pointerOverLine = overPanel && !searching
            if dragging || searching { return }
            let overBar = panel.screen.map { NSMouseInRect(mouse, Self.menuBarBand(of: $0), false) } ?? false
            if overPanel { entered = true }

            if let peekUntil {
                if entered {
                    self.peekUntil = nil
                } else {
                    if now >= peekUntil { hide() }
                    return
                }
            }
            if overPanel || overBar {
                awaySince = nil
                return
            }
            if sticky && !entered { return }
            let since = awaySince ?? now
            awaySince = since
            if now.timeIntervalSince(since) > 0.5 { hide() }
            return
        }

        panel.ignoresMouseEvents = true
        pointerOverLine = false
        guard hoverEnabled, !line.isEmpty, !suppressed, let screen,
              NSMouseInRect(mouse, Self.revealZone(of: screen), false) else {
            restSince = nil
            return
        }
        if let anchor = restAnchor, hypot(mouse.x - anchor.x, mouse.y - anchor.y) > 3 {
            restSince = nil
        }
        if restSince == nil {
            restSince = now
            restAnchor = mouse
        }
        if let restSince, now.timeIntervalSince(restSince) >= 0.3 {
            self.restSince = nil
            show(sticky: false, on: screen)
            entered = true
        }
    }
}
