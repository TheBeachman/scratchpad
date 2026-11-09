import AppKit

// MARK: - List lines

enum ListKind { case bullet, number, check }

/// A line that starts with a list marker: "• x", "- x", "* x", "3. x", "☐ x", "☑ x",
/// optionally indented.
struct ListLine {
    static let regex = try! NSRegularExpression(pattern: "^([ \\t]*)(•|-|\\*|[0-9]+\\.|☐|☑) (.*)$")

    let indent: String
    let token: String
    let content: String

    init?(_ line: String) {
        let ns = line as NSString
        guard let m = Self.regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return nil }
        indent = ns.substring(with: m.range(at: 1))
        token = ns.substring(with: m.range(at: 2))
        content = ns.substring(with: m.range(at: 3))
    }

    var kind: ListKind {
        switch token {
        case "☐", "☑": return .check
        case "•", "-", "*": return .bullet
        default: return .number
        }
    }
    var number: Int { Int(token.dropLast()) ?? 1 }
    var prefix: String { indent + token + " " }
    var prefixLength: Int { (prefix as NSString).length }

    /// Marker for the line that follows when you press Return.
    var nextToken: String {
        switch kind {
        case .bullet: return token
        case .number: return "\(number + 1)."
        case .check: return "☐"
        }
    }

    static func token(for kind: ListKind, number: Int = 1) -> String {
        switch kind {
        case .bullet: return "•"
        case .number: return "\(number)."
        case .check: return "☐"
        }
    }
}

// MARK: - Text view

/// Plain-text editor with the list niceties of a notes app: auto bullets, numbered lists,
/// checklists, indent/outdent, renumbering, hanging indents. The file stays plain text.
final class PadTextView: NSTextView {
    var onEscape: (() -> Void)?
    static let indentUnit = "    "

    override func cancelOperation(_ sender: Any?) { onEscape?() }

    private var nsText: NSString { string as NSString }

    // MARK: Helpers

    /// The lines touched by the selection, each range without its trailing newline.
    func selectedLineRanges() -> [NSRange] {
        let s = nsText
        let sel = selectedRange()
        let whole = s.lineRange(for: sel)
        var out: [NSRange] = []
        var loc = whole.location
        repeat {
            var r = s.lineRange(for: NSRange(location: loc, length: 0))
            let next = NSMaxRange(r)
            if r.length > 0, s.character(at: next - 1) == 10 { r.length -= 1 }
            out.append(r)
            if next <= loc { break }
            loc = next
        } while loc < NSMaxRange(whole)
        return out
    }

    @discardableResult
    func replace(_ range: NSRange, with text: String, select: NSRange? = nil) -> Bool {
        guard shouldChangeText(in: range, replacementString: text) else { return false }
        textStorage?.replaceCharacters(in: range, with: text)
        didChangeText()
        if let select { setSelectedRange(select) }
        return true
    }

    // MARK: Typing rules

    /// Called just before a space is typed. "-" or "*" at the start of a line becomes a
    /// bullet, "[]" becomes a checkbox. Returns true if it swallowed the space.
    func autoFormatBeforeSpace(at range: NSRange) -> Bool {
        guard range.length == 0 else { return false }
        let s = nsText
        let lineStart = s.lineRange(for: NSRange(location: range.location, length: 0)).location
        let before = s.substring(with: NSRange(location: lineStart, length: range.location - lineStart))
        let indentLen = before.prefix { $0 == " " || $0 == "\t" }.count
        let marker = String(before.dropFirst(indentLen))
        let replacement: String
        switch marker {
        case "-", "*": replacement = "• "
        case "[]", "[ ]": replacement = "☐ "
        default: return false
        }
        insertText(replacement, replacementRange: NSRange(location: lineStart + indentLen, length: (marker as NSString).length))
        return true
    }

    /// Return on a list line continues the list; Return on an empty item ends it (or
    /// steps it out one level). Returns false when the default newline should happen.
    func handleNewline() -> Bool {
        let sel = selectedRange()
        guard sel.length == 0, let r = selectedLineRanges().first,
              let item = ListLine(nsText.substring(with: r)),
              sel.location - r.location >= item.prefixLength else { return false }
        if item.content.trimmingCharacters(in: .whitespaces).isEmpty {
            if item.indent.isEmpty {
                replace(r, with: "", select: NSRange(location: r.location, length: 0))
            } else {
                shiftIndent([r], by: -1)
            }
            return true
        }
        insertText("\n" + item.indent + item.nextToken + " ", replacementRange: sel)
        renumber()
        return true
    }

    /// Tab / Shift-Tab indents or outdents list lines and multi-line selections.
    func handleTab(back: Bool) -> Bool {
        let ranges = selectedLineRanges()
        let onList = ranges.count == 1 && ListLine(nsText.substring(with: ranges[0])) != nil
        guard ranges.count > 1 || onList else { return false }
        shiftIndent(ranges, by: back ? -1 : 1)
        return true
    }

    func shiftIndent(_ ranges: [NSRange], by delta: Int) {
        guard let first = ranges.first, let last = ranges.last else { return }
        let block = NSRange(location: first.location, length: NSMaxRange(last) - first.location)
        let lines = nsText.substring(with: block).components(separatedBy: "\n")
        let sel = selectedRange()
        var out: [String] = []
        var changed = false
        var lineStart = block.location
        var shiftBefore = 0
        var ownShift = 0
        var ownStart = block.location
        for line in lines {
            var new = line
            if delta > 0 {
                if let item = ListLine(line), item.kind == .number {
                    new = Self.indentUnit + item.indent + "1. " + item.content     // nested numbering restarts
                } else {
                    new = Self.indentUnit + line
                }
            } else if line.hasPrefix(Self.indentUnit) {
                new = String(line.dropFirst(Self.indentUnit.count))
            } else if line.hasPrefix("\t") {
                new = String(line.dropFirst())
            } else {
                new = String(line.drop { $0 == " " })
            }
            let len = (line as NSString).length
            let d = (new as NSString).length - len
            if d != 0 { changed = true }
            if sel.location >= lineStart && sel.location <= lineStart + len {
                ownShift = d
                ownStart = lineStart + shiftBefore
            } else if lineStart + len < sel.location {
                shiftBefore += d
            }
            lineStart += len + 1
            out.append(new)
        }
        guard changed else { return }
        let joined = out.joined(separator: "\n")
        let newSel = sel.length == 0
            ? NSRange(location: max(ownStart, sel.location + shiftBefore + ownShift), length: 0)
            : NSRange(location: block.location, length: (joined as NSString).length)
        replace(block, with: joined, select: newSel)
        renumber()
    }

    // MARK: Menu commands

    @objc func toggleBulletList(_ sender: Any?) { toggleList(.bullet) }
    @objc func toggleNumberedList(_ sender: Any?) { toggleList(.number) }
    @objc func toggleChecklist(_ sender: Any?) { toggleList(.check) }
    @objc func indentLines(_ sender: Any?) { shiftIndent(selectedLineRanges(), by: 1) }
    @objc func outdentLines(_ sender: Any?) { shiftIndent(selectedLineRanges(), by: -1) }

    @objc func insertDateTime(_ sender: Any?) {
        let f = DateFormatter()
        f.dateFormat = "EEE MMM d, h:mm a"
        insertText(f.string(from: Date()), replacementRange: selectedRange())
    }

    /// Turn the selected lines into a list of `kind`, or back into plain lines if they
    /// already are one.
    func toggleList(_ kind: ListKind) {
        let ranges = selectedLineRanges()
        guard let first = ranges.first, let last = ranges.last else { return }
        let block = NSRange(location: first.location, length: NSMaxRange(last) - first.location)
        let lines = nsText.substring(with: block).components(separatedBy: "\n")
        let multi = lines.count > 1
        let targets = lines.indices.filter { !multi || !lines[$0].trimmingCharacters(in: .whitespaces).isEmpty }
        let allOn = targets.allSatisfy { ListLine(lines[$0])?.kind == kind }
        var out = lines
        var counter = 1
        for i in targets {
            let item = ListLine(lines[i])
            let indent = item?.indent ?? String(lines[i].prefix { $0 == " " || $0 == "\t" })
            let content = item?.content ?? String(lines[i].dropFirst(indent.count))
            if allOn {
                out[i] = indent + content
            } else {
                out[i] = indent + ListLine.token(for: kind, number: counter) + " " + content
                counter += 1
            }
        }
        let joined = out.joined(separator: "\n")
        let len = (joined as NSString).length
        let newSel = multi ? NSRange(location: block.location, length: len)
                           : NSRange(location: block.location + len, length: 0)
        replace(block, with: joined, select: newSel)
        renumber()
    }

    @objc func toggleCheckbox(_ sender: Any?) {
        guard let r = selectedLineRanges().first, let item = ListLine(nsText.substring(with: r)),
              item.kind == .check else { NSSound.beep(); return }
        flipCheckbox(at: r.location + (item.indent as NSString).length)
    }

    func flipCheckbox(at index: Int) {
        let c = nsText.substring(with: NSRange(location: index, length: 1))
        replace(NSRange(location: index, length: 1), with: c == "☐" ? "☑" : "☐")
    }

    /// Clicking a checkbox glyph ticks it instead of placing the cursor.
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 1, let lm = layoutManager, let tc = textContainer {
            let p = convert(event.locationInWindow, from: nil)
            let pt = NSPoint(x: p.x - textContainerOrigin.x, y: p.y - textContainerOrigin.y)
            var fraction: CGFloat = 0
            let idx = lm.characterIndex(for: pt, in: tc, fractionOfDistanceBetweenInsertionPoints: &fraction)
            let s = nsText
            if idx < s.length {
                let line = s.lineRange(for: NSRange(location: idx, length: 0))
                let text = s.substring(with: line).trimmingCharacters(in: .newlines)
                if let item = ListLine(text), item.kind == .check,
                   idx == line.location + (item.indent as NSString).length {
                    let glyph = lm.glyphRange(forCharacterRange: NSRange(location: idx, length: 1), actualCharacterRange: nil)
                    if lm.boundingRect(forGlyphRange: glyph, in: tc).insetBy(dx: -5, dy: -3).contains(pt) {
                        flipCheckbox(at: idx)
                        return
                    }
                }
            }
        }
        super.mouseDown(with: event)
    }

    // MARK: Numbering

    /// Keep numbered lists counting 1, 2, 3 after lines are added, moved or indented.
    /// The first item of a run keeps whatever number it has, so a list that starts at 5
    /// stays at 5. Blank lines and other markers at the same level end a run.
    func renumber() {
        let old = string
        let lines = old.components(separatedBy: "\n")
        var newLines = lines
        var stack: [(indent: Int, n: Int)] = []
        let sel = selectedRange()
        var lineStart = 0
        var shift = 0
        var changed = false
        for (i, line) in lines.enumerated() {
            let item = ListLine(line)
            let indentLen = item.map { ($0.indent as NSString).length }
                ?? line.prefix { $0 == " " || $0 == "\t" }.count
            if let item, item.kind == .number {
                while let top = stack.last, top.indent > indentLen { stack.removeLast() }
                var n = item.number
                if let top = stack.last, top.indent == indentLen {
                    n = top.n + 1
                    stack[stack.count - 1].n = n
                } else {
                    stack.append((indentLen, n))
                }
                if n != item.number {
                    let new = item.indent + "\(n). " + item.content
                    newLines[i] = new
                    changed = true
                    if sel.location > lineStart + indentLen { shift += (new as NSString).length - (line as NSString).length }
                }
            } else {
                let blank = line.trimmingCharacters(in: .whitespaces).isEmpty
                let depth = blank ? 0 : indentLen
                while let top = stack.last, top.indent >= depth { stack.removeLast() }
            }
            lineStart += (line as NSString).length + 1
        }
        guard changed else { return }
        let new = newLines.joined(separator: "\n")
        let a = Array(old.utf16), b = Array(new.utf16)
        var p = 0
        while p < min(a.count, b.count), a[p] == b[p] { p += 1 }
        var q = 0
        while q < min(a.count, b.count) - p, a[a.count - 1 - q] == b[b.count - 1 - q] { q += 1 }
        let oldMid = NSRange(location: p, length: a.count - p - q)
        let newMid = (new as NSString).substring(with: NSRange(location: p, length: b.count - p - q))
        replace(oldMid, with: newMid, select: NSRange(location: max(0, sel.location + shift), length: sel.length))
    }

    // MARK: Hanging indents

    /// Wrapped lines of a list item line up under the text, not under the marker.
    func restyle() {
        guard let ts = textStorage, !hasMarkedText() else { return }
        let f = font ?? NSFont.systemFont(ofSize: 15)
        let attrs: [NSAttributedString.Key: Any] = [.font: f]
        let text = ts.string as NSString
        guard text.length > 0 else { return }
        ts.beginEditing()
        var loc = 0
        while loc < text.length {
            let r = text.lineRange(for: NSRange(location: loc, length: 0))
            let line = text.substring(with: r).trimmingCharacters(in: .newlines)
            let style = NSMutableParagraphStyle()
            if let item = ListLine(line) {
                let indentW = (item.indent as NSString).size(withAttributes: attrs).width
                let markerW = ((item.token + " ") as NSString).size(withAttributes: attrs).width
                style.headIndent = indentW + markerW
            }
            ts.addAttribute(.paragraphStyle, value: style, range: r)
            if NSMaxRange(r) <= loc { break }
            loc = NSMaxRange(r)
        }
        ts.endEditing()
    }
}
