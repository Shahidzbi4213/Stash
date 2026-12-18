import Foundation

/// One thing the user copied.
struct Clip: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case text, link, color, code, image }

    var id = UUID()
    var kind: Kind
    var text: String?
    var rtf: Data?
    var image: Data?  // PNG
    var source: String?  // app it was copied from
    var date = Date()
    var pinned = false
    var expires: Date?  // one-time codes

    var title: String {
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
        kind == other.kind && text == other.text && image == other.image
    }

    func matches(_ query: String) -> Bool {
        query.isEmpty
            || (text ?? "").localizedCaseInsensitiveContains(query)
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
