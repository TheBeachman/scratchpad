import AppKit

final class HistoryTable: NSTableView {
    var onReturn: (() -> Void)?
    var onEscape: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76 { onReturn?() } else { super.keyDown(with: event) }
    }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

final class HistoryRowView: NSTableRowView {
    var ink: NSColor = .black
    override func drawSelection(in dirtyRect: NSRect) {
        ink.withAlphaComponent(0.14).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 6, dy: 2), xRadius: 6, yRadius: 6).fill()
    }
}

/// Every saved note, newest first, with search. Click a note (or press Return) to open it in
/// the pad. The note you were on is already saved, so opening another never loses anything.
final class HistoryView: NSView, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    var onOpen: ((NoteEntry) -> Void)?
    var onClose: (() -> Void)?
    var onCount: ((Int, Int) -> Void)?

    let search = NSSearchField()
    private let table = HistoryTable()
    private let scroll = NSScrollView()
    private let empty = NSTextField(labelWithString: "")
    private var all: [NoteEntry] = []
    private var shown: [NoteEntry] = []
    private var currentURL: URL?
    private var ink: NSColor = .black

    private static let dates: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        f.doesRelativeDateFormatting = true
        return f
    }()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        search.placeholderString = "Search notes"
        search.delegate = self
        search.translatesAutoresizingMaskIntoConstraints = false

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("note"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.backgroundColor = .clear
        table.rowHeight = 58
        table.intercellSpacing = .zero
        table.focusRingType = .none
        table.style = .plain
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(rowClicked)
        table.onReturn = { [weak self] in self?.openSelected() }
        table.onEscape = { [weak self] in self?.onClose?() }

        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.translatesAutoresizingMaskIntoConstraints = false

        empty.font = .systemFont(ofSize: 12)
        empty.alignment = .center
        empty.translatesAutoresizingMaskIntoConstraints = false

        [search, scroll, empty].forEach { addSubview($0) }
        NSLayoutConstraint.activate([
            search.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            search.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            search.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            search.heightAnchor.constraint(equalToConstant: 24),
            scroll.topAnchor.constraint(equalTo: search.bottomAnchor, constant: 6),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            empty.centerXAnchor.constraint(equalTo: centerXAnchor),
            empty.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 10),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func reload(_ entries: [NoteEntry], current: URL?, ink: NSColor) {
        all = entries
        currentURL = current
        self.ink = ink
        empty.textColor = ink.withAlphaComponent(0.55)
        search.stringValue = ""
        applyFilter()
        table.scrollRowToVisible(0)
    }

    func focusSearch() { window?.makeFirstResponder(search) }

    private func applyFilter() {
        let q = search.stringValue.trimmingCharacters(in: .whitespaces).lowercased()
        shown = q.isEmpty ? all : all.filter { $0.lowercased.contains(q) }
        table.reloadData()
        empty.stringValue = all.isEmpty ? "No saved notes yet" : (shown.isEmpty ? "No matches" : "")
        onCount?(shown.count, all.count)
    }

    @objc private func rowClicked() {
        let r = table.clickedRow
        if r >= 0, r < shown.count { onOpen?(shown[r]) }
    }

    private func openSelected() {
        let r = table.selectedRow >= 0 ? table.selectedRow : 0
        if r < shown.count { onOpen?(shown[r]) }
    }

    // MARK: Search field

    func controlTextDidChange(_ obj: Notification) { applyFilter() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        switch sel {
        case #selector(NSResponder.insertNewline(_:)):
            openSelected()
            return true
        case #selector(NSResponder.moveDown(_:)):
            if !shown.isEmpty {
                window?.makeFirstResponder(table)
                if table.selectedRow < 0 { table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false) }
            }
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            if search.stringValue.isEmpty {
                onClose?()
            } else {
                search.stringValue = ""
                applyFilter()
            }
            return true
        default:
            return false
        }
    }

    // MARK: Table

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let v = HistoryRowView()
        v.ink = ink
        return v
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let e = shown[row]
        let cell = NSView()

        let title = NSTextField(wrappingLabelWithString: e.preview)
        title.font = .systemFont(ofSize: 12.5, weight: .medium)
        title.textColor = ink
        title.maximumNumberOfLines = 2
        title.lineBreakMode = .byTruncatingTail
        title.translatesAutoresizingMaskIntoConstraints = false

        var meta = Self.dates.string(from: e.date) + " · " + (e.words == 1 ? "1 word" : "\(e.words) words")
        if e.url == currentURL { meta += " · current" }
        let sub = NSTextField(labelWithString: meta)
        sub.font = .systemFont(ofSize: 10.5)
        sub.textColor = ink.withAlphaComponent(0.55)
        sub.translatesAutoresizingMaskIntoConstraints = false

        cell.addSubview(title)
        cell.addSubview(sub)
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: cell.topAnchor, constant: 7),
            title.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 14),
            title.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -14),
            sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            sub.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            sub.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -7),
        ])
        return cell
    }
}
