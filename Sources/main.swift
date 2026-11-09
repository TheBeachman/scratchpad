// Scratchpad: a note pad that floats above every window (full-screen apps included), so you
// can dictate notes with Superwhisper over whatever you're looking at.
//
// - Click the Dock icon or press ⌃⌥N to show the pad and put the cursor in it.
// - Esc or ⌃⌥N again hides it and hands focus back to the app you came from.
// - Every keystroke is autosaved to ~/Library/Application Support/Scratchpad/Notes/.
//   "New" starts a fresh file, "History" lists every note; nothing is ever deleted.

import AppKit
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTextViewDelegate, NSMenuItemValidation {
    struct Theme { let name: String; let note: NSColor; let ink: NSColor }
    static let themes = [
        Theme(name: "Grey", note: NSColor(calibratedWhite: 0.80, alpha: 1), ink: NSColor(calibratedWhite: 0.10, alpha: 1)),
        Theme(name: "Yellow", note: NSColor(calibratedRed: 1.0, green: 0.906, blue: 0.42, alpha: 1),
              ink: NSColor(calibratedRed: 0.20, green: 0.16, blue: 0.05, alpha: 1)),
    ]
    static let fontSizes: [CGFloat] = [12, 13, 14, 15, 16, 18, 20, 24, 28, 34]
    static let opacities: [Double] = [1.0, 0.85, 0.7, 0.55, 0.4]

    let store = Store()
    var panel: Panel!
    var textView: PadTextView!
    var scroll: NSScrollView!
    var historyView: HistoryView!
    var historyMode = false
    var historyShown = 0
    var historyTotal = 0
    var statusLabel: NSTextField!
    var saveWork: DispatchWorkItem?
    var previousApp: NSRunningApplication?
    var hotKeyRef: EventHotKeyRef?
    var header: HeaderView!
    var grip: GripView!
    var rule: NSBox!
    var closeButton: NSButton!
    var copyButton: NSButton!
    var newButton: NSButton!
    var historyButton: NSButton!

    var themeIndex: Int {
        get { min(max(UserDefaults.standard.integer(forKey: "theme"), 0), Self.themes.count - 1) }
        set { UserDefaults.standard.set(newValue, forKey: "theme") }
    }
    var theme: Theme { Self.themes[themeIndex] }

    var fontSize: CGFloat {
        get { let v = UserDefaults.standard.double(forKey: "fontSize"); return v == 0 ? 15 : CGFloat(v) }
        set { UserDefaults.standard.set(Double(newValue), forKey: "fontSize") }
    }
    var opacity: Double {
        get { let v = UserDefaults.standard.double(forKey: "opacity"); return v == 0 ? 0.85 : v }
        set { UserDefaults.standard.set(newValue, forKey: "opacity") }
    }

    // MARK: Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        buildPanel()
        registerHotKey()
        show()
        if ProcessInfo.processInfo.environment["SCRATCHPAD_OPEN_HISTORY"] != nil { openHistory() }
        if ProcessInfo.processInfo.environment["SCRATCHPAD_OPEN_HELP"] != nil { showFormattingGuide() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return false
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let m = NSMenu()
        m.addItem(withTitle: "New Note", action: #selector(newNote), keyEquivalent: "").target = self
        m.addItem(withTitle: "History", action: #selector(toggleHistory), keyEquivalent: "").target = self
        m.addItem(withTitle: "Copy All", action: #selector(copyAll), keyEquivalent: "").target = self
        return m
    }

    func applicationWillTerminate(_ notification: Notification) { saveNow() }
    func applicationDidResignActive(_ notification: Notification) { saveNow() }

    // MARK: Panel

    func buildPanel() {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = NSSize(width: 340, height: 260)
        let rect = NSRect(x: screen.maxX - size.width - 24, y: screen.maxY - size.height - 24,
                          width: size.width, height: size.height)
        panel = Panel(contentRect: rect,
                      styleMask: [.titled, .closable, .resizable, .utilityWindow, .fullSizeContentView],
                      backing: .buffered, defer: false)
        panel.title = "Scratchpad"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.hasShadow = true
        panel.isOpaque = false
        panel.appearance = NSAppearance(named: .aqua)           // light controls on a light note
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.minSize = NSSize(width: 300, height: 160)
        panel.delegate = self
        panel.setFrameAutosaveName("ScratchpadPanel")
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(b)?.isHidden = true
        }

        let root = NSView()
        panel.contentView = root

        // Text
        scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.findBarPosition = .aboveContent

        textView = PadTextView()
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 10, height: 6)
        textView.drawsBackground = false
        textView.isRichText = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.font = .systemFont(ofSize: fontSize)
        textView.string = store.load()
        textView.delegate = self
        textView.onEscape = { [weak self] in self?.hide() }
        textView.restyle()
        textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))   // dictate at the end
        scroll.documentView = textView

        // History (sits where the text sits, swapped in by the History button)
        historyView = HistoryView()
        historyView.translatesAutoresizingMaskIntoConstraints = false
        historyView.isHidden = true
        historyView.onOpen = { [weak self] entry in self?.openNote(entry) }
        historyView.onClose = { [weak self] in self?.closeHistory() }
        historyView.onCount = { [weak self] shown, total in
            self?.historyShown = shown
            self?.historyTotal = total
            self?.updateStatus(saved: true)
        }

        // Top drag bar
        header = HeaderView()
        header.translatesAutoresizingMaskIntoConstraints = false
        closeButton = barButton("✕", #selector(hideFromButton), size: 13)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(closeButton)

        // Bottom bar
        rule = NSBox()
        rule.boxType = .custom
        rule.borderWidth = 0
        rule.translatesAutoresizingMaskIntoConstraints = false

        statusLabel = NSTextField(labelWithString: "")
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        copyButton = barButton("Copy", #selector(copyAll))
        newButton = barButton("New", #selector(newNote))
        historyButton = barButton("History", #selector(toggleHistory))
        let buttons = NSStackView(views: [copyButton, newButton, historyButton])
        buttons.spacing = 12
        buttons.translatesAutoresizingMaskIntoConstraints = false

        grip = GripView()
        grip.translatesAutoresizingMaskIntoConstraints = false

        [scroll, historyView, header, rule, statusLabel, buttons, grip].forEach { root.addSubview($0) }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: root.topAnchor),
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 28),
            closeButton.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 6),
            closeButton.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 24),
            closeButton.heightAnchor.constraint(equalToConstant: 24),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: rule.topAnchor),
            historyView.topAnchor.constraint(equalTo: header.bottomAnchor),
            historyView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            historyView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            historyView.bottomAnchor.constraint(equalTo: rule.topAnchor),
            rule.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            rule.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            rule.heightAnchor.constraint(equalToConstant: 1),
            rule.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -28),
            statusLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            statusLabel.centerYAnchor.constraint(equalTo: root.bottomAnchor, constant: -14),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: buttons.leadingAnchor, constant: -8),
            grip.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            grip.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            grip.widthAnchor.constraint(equalToConstant: 30),
            grip.heightAnchor.constraint(equalToConstant: 28),
            buttons.trailingAnchor.constraint(equalTo: grip.leadingAnchor, constant: -4),
            buttons.centerYAnchor.constraint(equalTo: root.bottomAnchor, constant: -14),
        ])
        applyTheme()
        updateStatus(saved: true)
    }

    func barButton(_ title: String, _ action: Selector, size: CGFloat = 11) -> NSButton {
        let b = NSButton(title: title, target: self, action: action)
        b.isBordered = false
        b.tag = Int(size)
        return b
    }

    func styleButton(_ b: NSButton) {
        b.attributedTitle = NSAttributedString(string: b.title, attributes: [
            .font: NSFont.systemFont(ofSize: CGFloat(b.tag), weight: .semibold),
            .foregroundColor: theme.ink.withAlphaComponent(0.75),
        ])
    }

    func applyTheme() {
        let t = theme
        textView.textColor = t.ink
        textView.insertionPointColor = t.ink
        textView.selectedTextAttributes = [.backgroundColor: t.ink.withAlphaComponent(0.22)]
        statusLabel.textColor = t.ink.withAlphaComponent(0.55)
        rule.fillColor = t.ink.withAlphaComponent(0.18)
        header.ink = t.ink
        grip.ink = t.ink
        [closeButton, copyButton, newButton, historyButton].forEach { styleButton($0) }
        applyOpacity()
        if historyMode { historyView.reload(store.entries(), current: store.file, ink: t.ink) }
    }

    func applyOpacity() {
        panel.backgroundColor = theme.note.withAlphaComponent(opacity)
    }

    // MARK: Show / hide

    func show() {
        if !NSApp.isActive, let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApp = front
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        if historyMode { historyView.focusSearch() } else { panel.makeFirstResponder(textView) }
    }

    func hide() {
        saveNow()
        panel.orderOut(nil)
        previousApp?.activate()
    }

    @objc func toggle() {
        if panel.isVisible && NSApp.isActive { hide() } else { show() }
    }

    @objc func hideFromButton() { hide() }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }

    // MARK: Text + saving

    func textDidChange(_ notification: Notification) {
        textView.restyle()
        updateStatus(saved: false)
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    /// Typing rules: "- " and "* " become bullets, "[] " a checkbox.
    func textView(_ tv: NSTextView, shouldChangeTextIn range: NSRange, replacementString string: String?) -> Bool {
        if string == " ", let pad = tv as? PadTextView, pad.autoFormatBeforeSpace(at: range) { return false }
        return true
    }

    /// Return continues lists; Tab / Shift-Tab indent and outdent them.
    func textView(_ tv: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard let pad = tv as? PadTextView else { return false }
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): return pad.handleNewline()
        case #selector(NSResponder.insertTab(_:)): return pad.handleTab(back: false)
        case #selector(NSResponder.insertBacktab(_:)): return pad.handleTab(back: true)
        default: return false
        }
    }

    func saveNow() {
        saveWork?.cancel()
        guard textView != nil else { return }
        store.save(textView.string)
        updateStatus(saved: true)
    }

    func updateStatus(saved: Bool) {
        if historyMode {
            statusLabel.stringValue = historyShown == historyTotal
                ? "\(historyTotal) saved note\(historyTotal == 1 ? "" : "s")"
                : "\(historyShown) of \(historyTotal) notes"
            return
        }
        let words = textView.string.split { $0.isWhitespace || $0.isNewline }.count
        let w = words == 1 ? "1 word" : "\(words) words"
        statusLabel.stringValue = (saved ? "Saved · " : "Saving… · ") + w
    }

    @objc func copyAll() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(textView.string, forType: .string)
        statusLabel.stringValue = "Copied to clipboard"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.updateStatus(saved: true) }
    }

    @objc func newNote() {
        if historyMode { closeHistory() }
        saveNow()
        guard !textView.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { show(); return }
        store.startNewNote()
        textView.string = ""
        textView.undoManager?.removeAllActions()
        updateStatus(saved: true)
        show()
    }

    @objc func showNotesFolder() { NSWorkspace.shared.open(store.dir) }

    // MARK: History

    @objc func toggleHistory() {
        if historyMode { closeHistory() } else { openHistory() }
    }

    func openHistory() {
        saveNow()
        historyView.reload(store.entries(), current: store.file, ink: theme.ink)
        historyMode = true
        scroll.isHidden = true
        historyView.isHidden = false
        historyButton.title = "Back"
        styleButton(historyButton)
        updateStatus(saved: true)
        show()
        historyView.focusSearch()
    }

    func closeHistory() {
        historyMode = false
        scroll.isHidden = false
        historyView.isHidden = true
        historyButton.title = "History"
        styleButton(historyButton)
        panel.makeFirstResponder(textView)
        updateStatus(saved: true)
    }

    /// Make an older note the current one. The note you were on is already on disk.
    func openNote(_ entry: NoteEntry) {
        saveNow()
        let text = store.open(entry.url)
        textView.string = text
        textView.undoManager?.removeAllActions()
        textView.restyle()
        textView.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
        closeHistory()
    }

    // MARK: Format

    @objc func biggerText() { stepFont(+1) }
    @objc func smallerText() { stepFont(-1) }
    func stepFont(_ delta: Int) {
        let sizes = Self.fontSizes
        let i = sizes.firstIndex(where: { $0 >= fontSize }) ?? 3
        fontSize = sizes[max(0, min(sizes.count - 1, i + delta))]
        textView.font = .systemFont(ofSize: fontSize)
        textView.restyle()
    }

    @objc func showFormattingGuide() { HelpWindowController.shared.show() }

    @objc func setOpacity(_ sender: NSMenuItem) {
        opacity = Self.opacities[sender.tag]
        applyOpacity()
    }

    @objc func setTheme(_ sender: NSMenuItem) {
        themeIndex = sender.tag
        applyTheme()
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(setTheme(_:)) { item.state = item.tag == themeIndex ? .on : .off }
        if item.action == #selector(setOpacity(_:)) {
            item.state = abs(Self.opacities[item.tag] - opacity) < 0.01 ? .on : .off
        }
        return true
    }

    // MARK: Global hotkey (⌃⌥N)

    func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { (NSApp.delegate as? AppDelegate)?.toggle() }
            return noErr
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x53435043), id: 1)
        RegisterEventHotKey(UInt32(kVK_ANSI_N), UInt32(controlKey | optionKey), id,
                            GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    // MARK: Menu (the app needs an Edit menu or ⌘C / ⌘V / ⌘Z do nothing)

    func buildMenu() {
        let main = NSMenu()
        @discardableResult
        func add(_ menu: NSMenu, _ title: String, _ action: Selector?, _ key: String = "",
                 mods: NSEvent.ModifierFlags = [.command], target: AnyObject? = nil, tag: Int = 0) -> NSMenuItem {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = mods
            item.target = target
            item.tag = tag
            return item
        }
        func submenu(_ title: String) -> NSMenu {
            let item = main.addItem(withTitle: title, action: nil, keyEquivalent: "")
            let m = NSMenu(title: title)
            main.setSubmenu(m, for: item)
            return m
        }

        let app = submenu("Scratchpad")
        add(app, "Formatting Guide…", #selector(showFormattingGuide), "/", mods: [.command, .shift], target: self)
        app.addItem(.separator())
        add(app, "Hide Scratchpad", #selector(NSApplication.hide(_:)), "h")
        app.addItem(.separator())
        add(app, "Quit Scratchpad", #selector(NSApplication.terminate(_:)), "q")

        let note = submenu("Note")
        add(note, "New Note", #selector(newNote), "n", target: self)
        add(note, "History", #selector(toggleHistory), "y", target: self)
        add(note, "Copy All", #selector(copyAll), "c", mods: [.command, .shift], target: self)
        add(note, "Show Notes in Finder", #selector(showNotesFolder), "", target: self)
        note.addItem(.separator())
        add(note, "Hide Pad", #selector(toggle), "w", target: self)

        let edit = submenu("Edit")
        add(edit, "Undo", Selector(("undo:")), "z")
        add(edit, "Redo", Selector(("redo:")), "z", mods: [.command, .shift])
        edit.addItem(.separator())
        add(edit, "Cut", #selector(NSText.cut(_:)), "x")
        add(edit, "Copy", #selector(NSText.copy(_:)), "c")
        add(edit, "Paste", #selector(NSText.paste(_:)), "v")
        add(edit, "Select All", #selector(NSText.selectAll(_:)), "a")
        edit.addItem(.separator())
        add(edit, "Find…", #selector(NSResponder.performTextFinderAction(_:)), "f",
            tag: NSTextFinder.Action.showFindInterface.rawValue)
        add(edit, "Find Next", #selector(NSResponder.performTextFinderAction(_:)), "g",
            tag: NSTextFinder.Action.nextMatch.rawValue)
        add(edit, "Find Previous", #selector(NSResponder.performTextFinderAction(_:)), "g",
            mods: [.command, .shift], tag: NSTextFinder.Action.previousMatch.rawValue)

        let format = submenu("Format")
        add(format, "Bulleted List", #selector(PadTextView.toggleBulletList(_:)), "8", mods: [.command, .shift])
        add(format, "Numbered List", #selector(PadTextView.toggleNumberedList(_:)), "7", mods: [.command, .shift])
        add(format, "Checklist", #selector(PadTextView.toggleChecklist(_:)), "l", mods: [.command, .shift])
        add(format, "Tick / Untick Checkbox", #selector(PadTextView.toggleCheckbox(_:)), "\r")
        format.addItem(.separator())
        add(format, "Indent", #selector(PadTextView.indentLines(_:)), "]")
        add(format, "Outdent", #selector(PadTextView.outdentLines(_:)), "[")
        format.addItem(.separator())
        add(format, "Insert Date & Time", #selector(PadTextView.insertDateTime(_:)), "d", mods: [.command, .shift])

        let view = submenu("View")
        add(view, "Bigger Text", #selector(biggerText), "+", target: self)
        add(view, "Smaller Text", #selector(smallerText), "-", target: self)
        view.addItem(.separator())
        let colour = NSMenuItem(title: "Colour", action: nil, keyEquivalent: "")
        let colourMenu = NSMenu(title: "Colour")
        for (i, t) in Self.themes.enumerated() {
            let item = colourMenu.addItem(withTitle: t.name, action: #selector(setTheme(_:)), keyEquivalent: "")
            item.tag = i
            item.target = self
        }
        colour.submenu = colourMenu
        view.addItem(colour)
        let op = NSMenuItem(title: "Opacity", action: nil, keyEquivalent: "")
        let opMenu = NSMenu(title: "Opacity")
        for (i, v) in Self.opacities.enumerated() {
            let item = opMenu.addItem(withTitle: "\(Int(v * 100))%", action: #selector(setOpacity(_:)), keyEquivalent: "")
            item.tag = i
            item.target = self
        }
        op.submenu = opMenu
        view.addItem(op)

        NSApp.mainMenu = main
    }
}

#if SELFTEST
exit(runSelfTests())
#else
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
#endif
