import Foundation

/// Keep references only. Reject a different file occupying the same path.
struct ClipFile: Codable, Equatable {
    let url: URL
    let device: UInt64
    let inode: UInt64

    init?(_ url: URL) {
        guard url.isFileURL, url.host == nil || url.host == "" || url.host == "localhost",
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let device = attributes[.systemNumber] as? NSNumber,
              let inode = attributes[.systemFileNumber] as? NSNumber else { return nil }
        self.url = url
        self.device = device.uint64Value
        self.inode = inode.uint64Value
    }
}

/// One thing the user copied.
struct Clip: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case text, link, color, code, image, files }

    var id = UUID()
    var kind: Kind
    var text: String?
    var rtf: Data?
    var image: Data?  // PNG
    var files: [ClipFile]?
    var source: String?  // app it was copied from
    var date = Date()
    var pinned = false
    var expires: Date?  // one-time codes
    var syncSession: UUID?  // Capture evidence, absent on old and ineligible cards.

    var title: String {
        if let files { return files.map { $0.url.lastPathComponent }.joined(separator: ", ") }
        guard let text else { return "Image" }
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return String(line.prefix(300))
    }

    /// What the card shows: the copy itself, trimmed.
    var preview: String {
        String((text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
    }

    func sameContent(as other: Clip) -> Bool {
        kind == other.kind && text == other.text && image == other.image && files == other.files
    }

    func matches(_ query: String) -> Bool {
        query.isEmpty
            || (text ?? "").localizedCaseInsensitiveContains(query)
            || (files?.contains { $0.url.lastPathComponent.localizedCaseInsensitiveContains(query) } ?? false)
            || (source ?? "").localizedCaseInsensitiveContains(query)
    }
}

enum Classifier {
    static func kind(of string: String) -> Clip.Kind {
        let t = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.range(of: #"^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$"#, options: .regularExpression) != nil {
            return .color
        }
        if t.range(of: #"^https?://\S+$"#, options: .regularExpression) != nil, URL(string: t)?.host != nil {
            return .link
        }
        return looksLikeCode(t) ? .code : .text
    }

    // shortcut: keyword heuristic, misses some code and catches some prose; upgrade to a real tokenizer if it annoys.
    static func looksLikeCode(_ t: String) -> Bool {
        let commands = ["git ", "npm ", "npx ", "brew ", "cd ", "sudo ", "swift ", "xcodebuild ", "curl ", "docker ", "kubectl ", "./", "$ "]
        if commands.contains(where: t.hasPrefix) { return true }
        let markers = ["{", "}", ";", "=>", "->", "()", "func ", "def ", "</", "==", "&&", "import "]
        return markers.filter(t.contains).count >= 2
    }

    static func isOneTimeCode(_ string: String) -> Bool {
        string.trimmingCharacters(in: .whitespacesAndNewlines)
            .range(of: #"^\d{6,8}$"#, options: .regularExpression) != nil
    }
}
