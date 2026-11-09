# Scratchpad

A note pad that floats above every window, full-screen apps included. Built so you can dictate notes (Superwhisper, macOS Dictation) over whatever you're reviewing.

- **Show / hide:** click the Dock icon, or press **⌃⌥N** from anywhere. Esc also hides it and returns you to the app you were in.
- **Autosave:** every change is written to `~/Library/Application Support/Scratchpad/Notes/` as you type, one text file per note. Nothing is ever deleted.
- **New** (⌘N) starts a fresh note. **History** (⌘Y) lists every saved note, newest first, with search; click one (or press Return) to open it. Esc goes back. **Copy** (⇧⌘C) puts the whole note on the clipboard.
- **Lists** (plain text, so they paste anywhere):
  - Type `- ` or `* ` at the start of a line for a bullet, `1. ` for a numbered list, `[] ` for a checkbox.
  - Return continues the list (numbers count up and renumber if you insert mid-list); Return on an empty item ends it.
  - Tab / Shift-Tab (or ⌘] / ⌘[) nest and un-nest; nested numbering restarts at 1.
  - ⇧⌘8 bullets, ⇧⌘7 numbers, ⇧⌘L checklist on the selected lines (again to remove). ⌘Return or a click ticks a checkbox.
  - ⇧⌘D inserts the date and time. ⌘F finds in the note.
- **Help:** Scratchpad menu ▸ Formatting Guide… (⇧⌘/) opens this list of formatting and shortcuts in its own window.
- **View menu:** bigger / smaller text (⌘+ / ⌘-), colour (grey or yellow), opacity 100–40%.

## Build

```bash
./build.sh --open          # builds with swiftc (Command Line Tools only) and installs to ~/Applications
./scripts/selftest.sh      # checks the list-editing rules and the notes store (no typing needed)
python3 scripts/make-icon.py   # regenerates Resources/AppIcon.icns (needs Pillow)
```

Testing hooks: `SCRATCHPAD_DIR=<folder>` points the app at a scratch notes folder, and `SCRATCHPAD_OPEN_HISTORY=1` opens straight into History, `SCRATCHPAD_OPEN_HELP=1` opens the Formatting Guide.
