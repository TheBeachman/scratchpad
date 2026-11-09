#if SELFTEST
import AppKit

/// Runs the list-editing rules against a text view with no window, so they can be checked
/// without typing. Build and run with scripts/selftest.sh.
func runSelfTests() -> Int32 {
    _ = NSApplication.shared
    var failures = 0

    func make(_ text: String, cursor: Int? = nil, select: NSRange? = nil) -> PadTextView {
        let v = PadTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        v.isRichText = false
        v.string = text
        v.setSelectedRange(select ?? NSRange(location: cursor ?? (text as NSString).length, length: 0))
        return v
    }
    func type(_ v: PadTextView, _ s: String) {
        for ch in s {
            let c = String(ch)
            if c == "\n" {
                if !v.handleNewline() { v.insertText("\n", replacementRange: v.selectedRange()) }
            } else if c == " " && v.autoFormatBeforeSpace(at: v.selectedRange()) {
                continue
            } else {
                v.insertText(c, replacementRange: v.selectedRange())
            }
        }
    }
    func check(_ name: String, _ got: String, _ want: String) {
        if got == want {
            print("PASS  \(name)")
        } else {
            failures += 1
            print("FAIL  \(name)\n   got:  \(got.debugDescription)\n   want: \(want.debugDescription)")
        }
    }

    // Bullets
    var v = make("")
    type(v, "- apple\npear\n\n")
    check("dash becomes bullet, Return continues, empty Return ends", v.string, "• apple\n• pear\n")
    check("cursor ends on the fresh line", "\(v.selectedRange().location)", "\((v.string as NSString).length)")

    v = make("")
    type(v, "* x\n")
    check("asterisk becomes bullet", v.string, "• x\n• ")

    // Numbers
    v = make("1. a")
    type(v, "\nb\nc")
    check("numbered list continues", v.string, "1. a\n2. b\n3. c")

    v = make("1. a\n2. b\n3. c", cursor: 4)
    _ = v.handleNewline()
    check("inserting mid-list renumbers", v.string, "1. a\n2. \n3. b\n4. c")
    check("cursor sits on the new item", "\(v.selectedRange().location)", "8")

    v = make("4. x\n5. y")
    type(v, "\nz")
    check("a list that starts at 4 keeps counting from 4", v.string, "4. x\n5. y\n6. z")

    // Indent / outdent
    v = make("1. a\n2. b")
    _ = v.handleTab(back: false)
    check("Tab nests and restarts numbering", v.string, "1. a\n    1. b")
    _ = v.handleTab(back: true)
    check("Shift-Tab outdents and rejoins the count", v.string, "1. a\n2. b")

    v = make("1. a\n2. b\n3. c")
    _ = v.handleTab(back: false)
    type(v, "\n")
    check("Return after nesting continues at the nested level", v.string, "1. a\n2. b\n    1. c\n    2. ")
    _ = v.handleNewline()
    check("Return on empty nested item steps out and renumbers", v.string, "1. a\n2. b\n    1. c\n3. ")

    v = make("a\nb", select: NSRange(location: 0, length: 3))
    _ = v.handleTab(back: false)
    check("Tab indents a multi-line selection", v.string, "    a\n    b")

    check("Tab on a plain line is left to the default", "\(make("plain").handleTab(back: false))", "false")
    check("Return on a plain line is left to the default", "\(make("plain").handleNewline())", "false")
    check("Return inside the marker is left to the default", "\(make("• a", cursor: 1).handleNewline())", "false")

    // Toggle lists
    v = make("x\ny", select: NSRange(location: 0, length: 3))
    v.toggleBulletList(nil)
    check("toggle bullets on", v.string, "• x\n• y")
    v.toggleBulletList(nil)
    check("toggle bullets off", v.string, "x\ny")

    v = make("x\n\ny", select: NSRange(location: 0, length: 4))
    v.toggleNumberedList(nil)
    check("numbered list skips blank lines", v.string, "1. x\n\n2. y")

    v = make("• x\n• y", select: NSRange(location: 0, length: 7))
    v.toggleNumberedList(nil)
    check("bullets switch to numbers", v.string, "1. x\n2. y")

    v = make("")
    v.toggleBulletList(nil)
    check("toggle on an empty line starts a bullet", v.string, "• ")

    // Checklists
    v = make("")
    type(v, "[] ")
    type(v, "ship it")
    check("[] becomes a checkbox", v.string, "☐ ship it")
    v.toggleCheckbox(nil)
    check("tick", v.string, "☑ ship it")
    v.toggleCheckbox(nil)
    check("untick", v.string, "☐ ship it")
    type(v, "\nnext")
    check("Return continues with an unticked box", v.string, "☐ ship it\n☐ next")

    // Notes store
    let tmp = NSTemporaryDirectory() + "scratchpad-selftest-\(getpid())"
    setenv("SCRATCHPAD_DIR", tmp, 1)
    let s = Store()
    s.save("first note")
    let firstURL = s.file!
    s.startNewNote()
    s.save("second note")
    check("History lists every note", "\(s.entries().count)", "2")
    check("New Note keeps the old file", try! String(contentsOf: firstURL, encoding: .utf8), "first note")
    check("open() returns an old note", s.open(firstURL), "first note")
    try? FileManager.default.removeItem(atPath: tmp)

    print(failures == 0 ? "\nAll passed" : "\n\(failures) FAILED")
    return failures == 0 ? 0 : 1
}
#endif
