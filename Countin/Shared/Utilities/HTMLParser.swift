import Foundation

enum HTMLParser {
    /// Strip HTML tags and decode entities, returning clean plain text.
    static func stripHTML(_ html: String) -> String {
        // Remove script and style blocks entirely
        var text = html
        for tag in ["script", "style"] {
            if let regex = try? NSRegularExpression(
                pattern: "<\(tag)[^>]*>.*?</\(tag)>",
                options: [.caseInsensitive, .dotMatchesLineSeparators]
            ) {
                let range = NSRange(text.startIndex..., in: text)
                text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: " ")
            }
        }

        // Replace block-level elements with newlines
        let blockTags = ["br", "p", "div", "li", "tr", "td", "th", "h1", "h2", "h3", "h4", "h5", "h6"]
        for tag in blockTags {
            if let regex = try? NSRegularExpression(
                pattern: "</?(\(tag))[^>]*>",
                options: .caseInsensitive
            ) {
                let range = NSRange(text.startIndex..., in: text)
                text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "\n")
            }
        }

        // Remove remaining HTML tags
        if let regex = try? NSRegularExpression(pattern: "<[^>]+>") {
            let range = NSRange(text.startIndex..., in: text)
            text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
        }

        // Decode HTML entities
        let entities: [(String, String)] = [
            ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&apos;", "'"), ("&nbsp;", " "),
            ("&#39;", "'"), ("&copy;", "©")
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement, options: .caseInsensitive)
        }

        // Decode numeric entities &#NNN;
        if let regex = try? NSRegularExpression(pattern: "&#([0-9]+);") {
            let range = NSRange(text.startIndex..., in: text)
            let matches = regex.matches(in: text, range: range).reversed()
            for match in matches {
                let codeRange = match.range(at: 1)
                if let swiftRange = Range(codeRange, in: text),
                   let code = UInt32(text[swiftRange]),
                   let scalar = Unicode.Scalar(code) {
                    let replacement = String(Character(scalar))
                    if let fullRange = Range(match.range, in: text) {
                        text = text.replacingCharacters(in: fullRange, with: replacement)
                    }
                }
            }
        }

        // Normalise whitespace: collapse multiple spaces/newlines
        text = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")

        return text
    }
}
