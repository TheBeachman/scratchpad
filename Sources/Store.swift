import Foundation

/// A saved note as shown in History.
struct NoteEntry {
    let url: URL
    let date: Date
    let text: String
    let words: Int
    let preview: String
    let lowercased: String

    init(url: URL, date: Date, text: String) {
        self.url = url
        self.date = date
        self.text = text
        words = text.split { $0.isWhitespace }.count
        let flat = text.split(whereSeparator: { $0.isNewline })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        preview = String(flat.prefix(140))
        lowercased = text.lowercased()
    }
}

/// One text file per note, named by the time the note was started. "New Note" starts a
/// new file and never touches the old one, so nothing can be lost; History lists them all.
/// The note being edited is remembered across launches (UserDefaults "currentNote").
final class Store {
    let dir: URL
    private(set) var file: URL? { didSet { rememberCurrent() } }
    private let persist: Bool
    private var lastText: String?
    private static let key = "currentNote"

    init() {
        // SCRATCHPAD_DIR points the app at a scratch folder (used for testing).
        let override = ProcessInfo.processInfo.environment["SCRATCHPAD_DIR"]
        persist = override == nil
        if let override {
            dir = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            dir = support.appendingPathComponent("Scratchpad/Notes", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let names = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "txt" }
            .map { $0.lastPathComponent }
            .sorted()
        let newest = names.last.map { dir.appendingPathComponent($0) }
        if persist, let saved = UserDefaults.standard.string(forKey: Self.key) {
            if saved.isEmpty { file = nil }                                  // Ben had pressed New
            else if names.contains(saved) { file = dir.appendingPathComponent(saved) }
            else { file = newest }
        } else {
            file = newest
        }
    }

    private func rememberCurrent() {
        guard persist else { return }
        UserDefaults.standard.set(file?.lastPathComponent ?? "", forKey: Self.key)
    }

    func load() -> String {
        guard let file else { return "" }
        let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        lastText = text
        return text
    }

    /// Make an older note the current one and return its text.
    func open(_ url: URL) -> String {
        file = url
        return load()
    }

    func save(_ text: String) {
        if file == nil {
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd HH.mm.ss"
            let stamp = f.string(from: Date())
            var url = dir.appendingPathComponent("\(stamp).txt")
            var n = 2
            while FileManager.default.fileExists(atPath: url.path) {     // never overwrite another note
                url = dir.appendingPathComponent("\(stamp) \(n).txt")
                n += 1
            }
            file = url
        }
        guard text != lastText else { return }          // don't bump the modified date for nothing
        try? text.write(to: file!, atomically: true, encoding: .utf8)
        lastText = text
    }

    func startNewNote() {
        file = nil
        lastText = nil
    }

    /// Every non-empty note, most recently edited first.
    func entries() -> [NoteEntry] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return urls.filter { $0.pathExtension == "txt" }.compactMap { url in
            guard let text = try? String(contentsOf: url, encoding: .utf8),
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            return NoteEntry(url: url, date: date ?? .distantPast, text: text)
        }.sorted { $0.date > $1.date }
    }
}
