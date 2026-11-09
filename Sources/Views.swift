import AppKit

/// The drag bar along the top: a darker strip with a grab handle in the middle.
final class HeaderView: NSView {
    var ink: NSColor = .black { didSet { needsDisplay = true } }
    override var mouseDownCanMoveWindow: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        ink.withAlphaComponent(0.12).setFill()
        bounds.fill()
        ink.withAlphaComponent(0.18).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
        let pill = NSRect(x: bounds.midX - 26, y: bounds.midY - 2.5, width: 52, height: 5)
        ink.withAlphaComponent(0.45).setFill()
        NSBezierPath(roundedRect: pill, xRadius: 2.5, yRadius: 2.5).fill()
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}

/// The resize handle in the bottom-right corner: three diagonal lines, big hit area.
final class GripView: NSView {
    var ink: NSColor = .black { didSet { needsDisplay = true } }
    private var startMouse = NSPoint.zero
    private var startFrame = NSRect.zero
    override var mouseDownCanMoveWindow: Bool { false }
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath()
        path.lineWidth = 2
        path.lineCapStyle = .round
        for o in [7.0, 13.0, 19.0] as [CGFloat] {
            path.move(to: NSPoint(x: bounds.maxX - 5 - o, y: 5))
            path.line(to: NSPoint(x: bounds.maxX - 5, y: 5 + o))
        }
        ink.withAlphaComponent(0.6).setStroke()
        path.stroke()
    }
    override func resetCursorRects() {
        if #available(macOS 15.0, *) {
            addCursorRect(bounds, cursor: NSCursor.frameResize(position: .bottomRight, directions: .all))
        } else {
            addCursorRect(bounds, cursor: .crosshair)
        }
    }
    override func mouseDown(with event: NSEvent) {
        startMouse = NSEvent.mouseLocation
        startFrame = window?.frame ?? .zero
    }
    override func mouseDragged(with event: NSEvent) {
        guard let w = window else { return }
        let m = NSEvent.mouseLocation
        let width = max(w.minSize.width, startFrame.width + (m.x - startMouse.x))
        let height = max(w.minSize.height, startFrame.height - (m.y - startMouse.y))
        w.setFrame(NSRect(x: startFrame.minX, y: startFrame.maxY - height, width: width, height: height), display: true)
    }
}

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
