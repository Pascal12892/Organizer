import Foundation

/// Liest Ankis Export „Notizen als Klartext“ (`.txt`): eine Notiz pro Zeile, Felder durch Tab getrennt,
/// Kopfzeilen wie `#separator:tab` oder `#html:true`. Übernommen werden die ersten beiden Felder (Vorder- und Rückseite).
public enum AnkiTextImport {
    public struct Card: Sendable, Hashable {
        public var front: String
        public var back: String
    }

    public static func cards(from text: String) -> [Card] {
        var separator: Character = "\t"
        var html = true
        var body: [Substring] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if body.isEmpty, trimmed.hasPrefix("#"), let colon = trimmed.firstIndex(of: ":") {
                let key = trimmed[trimmed.index(after: trimmed.startIndex)..<colon].lowercased()
                let value = trimmed[trimmed.index(after: colon)...].trimmingCharacters(in: .whitespaces).lowercased()
                switch key {
                case "separator":
                    switch value {
                    case "tab": separator = "\t"
                    case "comma": separator = ","
                    case "semicolon": separator = ";"
                    case "pipe": separator = "|"
                    case "space": separator = " "
                    case "colon": separator = ":"
                    default: if let first = value.first { separator = first }
                    }
                case "html": html = value != "false"
                default: break
                }
                continue
            }
            body.append(line)
        }

        return records(in: body.joined(separator: "\n"), separator: separator).compactMap { fields in
            let cleaned = fields.map { html ? plainText(fromHTML: $0) : $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard cleaned.count >= 2, !cleaned[0].isEmpty, !cleaned[1].isEmpty else { return nil }
            return Card(front: cleaned[0], back: cleaned[1])
        }
    }

    /// Zerlegt in Datensätze und Felder; Felder in Anführungszeichen dürfen Trennzeichen und Zeilenumbrüche enthalten.
    static func records(in text: String, separator: Character) -> [[String]] {
        var records: [[String]] = []
        var fields: [String] = []
        var field = ""
        var quoted = false
        var index = text.startIndex
        func endField() { fields.append(field); field = "" }
        func endRecord() {
            endField()
            if !(fields.count == 1 && fields[0].trimmingCharacters(in: .whitespaces).isEmpty) { records.append(fields) }
            fields = []
        }
        while index < text.endIndex {
            let character = text[index]
            let next = text.index(after: index)
            if quoted {
                if character == "\"" {
                    if next < text.endIndex, text[next] == "\"" {
                        field.append("\"")
                        index = text.index(after: next)
                        continue
                    }
                    quoted = false
                } else {
                    field.append(character)
                }
            } else if character == "\"", field.isEmpty {
                quoted = true
            } else if character == separator {
                endField()
            } else if character == "\n" || character == "\r\n" {
                endRecord()
            } else if character != "\r" {
                field.append(character)
            }
            index = next
        }
        if !field.isEmpty || !fields.isEmpty { endRecord() }
        return records
    }

    /// HTML aus Anki in lesbaren Text: Zeilenumbrüche bleiben, Tags verschwinden, Entities werden aufgelöst.
    public static func plainText(fromHTML html: String) -> String {
        var text = html
        for pattern in ["<br>", "<br/>", "<br />", "</div>", "</p>", "</li>"] {
            text = text.replacingOccurrences(of: pattern, with: "\n", options: .caseInsensitive)
        }
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let entities = ["&nbsp;": " ", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&amp;": "&"]
        for (entity, value) in entities { text = text.replacingOccurrences(of: entity, with: value) }
        return text
            .components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: "\n")
            .replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
