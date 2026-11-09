import AppKit

/// The formatting guide, opened from Scratchpad ▸ Formatting Guide… (⇧⌘/).
/// A normal window that floats at the pad's level so it also shows over full-screen apps.
final class HelpWindowController: NSObject, NSWindowDelegate {
    static let shared = HelpWindowController()
    private var window: NSWindow?

    private struct Section {
        let title: String
        let rows: [(String, String)]
    }

    private static let sections: [Section] = [
        Section(title: "Start a list (type at the start of a line)", rows: [
            ("-  or  *  then space", "Bullet •"),
            ("1.  then space", "Numbered list (also 2. 3. …)"),
            ("[]  then space", "Checkbox ☐"),
        ]),
        Section(title: "While you're in a list", rows: [
            ("Return", "Next item. Numbers count up, and renumber if you insert in the middle."),
            ("Return on empty item", "Ends the list (or steps out one level if it's nested)."),
            ("Tab / Shift-Tab", "Nest / un-nest an item. Nested numbering restarts at 1. ⌘] and ⌘[ do the same."),
            ("Click a checkbox", "Ticks or unticks it. ⌘Return does it for the current line."),
        ]),
        Section(title: "Turn lines into a list (select them first)", rows: [
            ("⇧⌘8", "Bulleted list"),
            ("⇧⌘7", "Numbered list"),
            ("⇧⌘L", "Checklist"),
            ("Same shortcut again", "Removes the list formatting."),
        ]),
        Section(title: "Notes", rows: [
            ("⌃⌥N", "Show or hide the pad from any app (Esc also hides it)."),
            ("⌘N", "New note. The old one is kept."),
            ("⌘Y", "History: every saved note, newest first, with search."),
            ("⇧⌘C", "Copy the whole note."),
            ("Nothing is deleted", "Notes autosave as you type. Note ▸ Show Notes in Finder opens the folder."),
        ]),
        Section(title: "Text", rows: [
            ("⇧⌘D", "Insert the date and time."),
            ("⌘F", "Find in the note (⌘G next, ⇧⌘G previous)."),
            ("⌘+ / ⌘-", "Bigger / smaller text."),
            ("View menu", "Colour (grey or yellow) and opacity."),
        ]),
    ]

    func show() {
        if window == nil { window = makeWindow() }
        guard let window else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 660),
                         styleMask: [.titled, .closable, .resizable, .miniaturizable],
                         backing: .buffered, defer: false)
        w.title = "Scratchpad Formatting Guide"
        w.isReleasedWhenClosed = false
        w.minSize = NSSize(width: 380, height: 300)
        w.appearance = NSAppearance(named: .aqua)
        w.delegate = self
        // Sit above the pad (status-bar level) and follow it into full-screen spaces.
        w.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.hidesOnDeactivate = false

        let scroll = NSScrollView(frame: w.contentView!.bounds)
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let tv = NSTextView(frame: scroll.bounds)
        tv.autoresizingMask = [.width]
        tv.isEditable = false
        tv.isSelectable = true
        tv.drawsBackground = false
        tv.textContainerInset = NSSize(width: 18, height: 16)
        tv.isVerticallyResizable = true
        tv.textContainer?.widthTracksTextView = true
        tv.textStorage?.setAttributedString(Self.content())
        scroll.documentView = tv
        w.contentView?.addSubview(scroll)
        w.center()
        return w
    }

    private static func content() -> NSAttributedString {
        let out = NSMutableAttributedString()
        let ink = NSColor(white: 0.12, alpha: 1)
        let faint = NSColor(white: 0.40, alpha: 1)
        let column: CGFloat = 200

        func para(spacingBefore: CGFloat, spacingAfter: CGFloat, hanging: Bool) -> NSParagraphStyle {
            let p = NSMutableParagraphStyle()
            p.paragraphSpacingBefore = spacingBefore
            p.paragraphSpacing = spacingAfter
            if hanging {
                p.tabStops = [NSTextTab(textAlignment: .left, location: column)]
                p.headIndent = column
                p.firstLineHeadIndent = 0
            }
            return p
        }

        out.append(NSAttributedString(string: "Formatting guide\n", attributes: [
            .font: NSFont.systemFont(ofSize: 20, weight: .bold), .foregroundColor: ink,
            .paragraphStyle: para(spacingBefore: 0, spacingAfter: 2, hanging: false)]))
        out.append(NSAttributedString(string: "Plain text, so everything pastes cleanly into email, Asana or Claude.\n", attributes: [
            .font: NSFont.systemFont(ofSize: 12), .foregroundColor: faint,
            .paragraphStyle: para(spacingBefore: 0, spacingAfter: 6, hanging: false)]))

        for s in sections {
            out.append(NSAttributedString(string: s.title + "\n", attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: ink,
                .paragraphStyle: para(spacingBefore: 14, spacingAfter: 4, hanging: false)]))
            for (key, text) in s.rows {
                let line = NSMutableAttributedString()
                line.append(NSAttributedString(string: key, attributes: [
                    .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .medium), .foregroundColor: ink]))
                line.append(NSAttributedString(string: "\t" + text + "\n", attributes: [
                    .font: NSFont.systemFont(ofSize: 12.5), .foregroundColor: ink]))
                line.addAttribute(.paragraphStyle, value: para(spacingBefore: 0, spacingAfter: 4, hanging: true),
                                  range: NSRange(location: 0, length: line.length))
                out.append(line)
            }
        }
        return out
    }
}
