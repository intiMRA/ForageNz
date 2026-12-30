import Foundation

extension AttributedString {
    /// Only http and https are linked: the detector also matches bare domains and email
    /// addresses, and a citation should never open a mail draft.
    ///
    /// The detector finds where each address starts; the address then runs to the next space.
    /// It stops before a `<placeholder>` (a sources line may write "CHR%20<number>"), and
    /// punctuation that ends the sentence, such as a colon after the address, is left out.
    nonisolated init(linkingWebAddressesIn text: String) {
        self.init(text)
        // `.link` is a valid checking type, so this initialiser cannot throw in practice; were
        // it ever to, the citation still reads correctly as plain text.
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return
        }
        var linkedUpTo = text.startIndex
        for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let detected = Range(match.range, in: text), detected.lowerBound >= linkedUpTo,
                  let address = WebAddress(in: text, detected: detected, detectedURL: match.url),
                  let linkRange = Range<AttributedString.Index>(address.range, in: self)
            else { continue }
            self[linkRange].link = address.url
            linkedUpTo = address.range.upperBound
        }
    }
}

private nonisolated struct WebAddress {
    let range: Range<String.Index>
    let url: URL

    /// The address the detector found at `detected`, or `nil` when it did not read it as an http
    /// or https address (an email address reads as mailto). An address written with a scheme or
    /// `www.` runs to the next space; a bare domain ("GBIF.org's") keeps the detector's end.
    init?(in text: String, detected: Range<String.Index>, detectedURL: URL?) {
        guard let detectedScheme = detectedURL?.scheme?.lowercased(), Self.webSchemes.contains(detectedScheme) else {
            return nil
        }
        let start = detected.lowerBound
        let found = text[detected]
        let hasScheme = found.range(of: Self.schemeSeparator) != nil
        let runsToSpace = hasScheme || found.lowercased().hasPrefix(Self.wwwPrefix)
        let end = runsToSpace ? text[start...].firstIndex(where: Self.endsAddress) ?? text.endIndex : detected.upperBound
        let trimmed = Self.trimmingSentencePunctuation(text[start..<end])
        guard !trimmed.isEmpty else { return nil }
        let written = String(trimmed)
        // An address with no scheme ("GBIF.org", "www.…") is read as the detector reads it: http.
        guard let url = URL(string: hasScheme ? written : Self.httpScheme + written),
              let scheme = url.scheme?.lowercased(), Self.webSchemes.contains(scheme)
        else { return nil }
        range = trimmed.startIndex..<trimmed.endIndex
        self.url = url
    }

    private static let webSchemes: Set<String> = ["http", "https"]
    private static let schemeSeparator = "://"
    private static let httpScheme = "http" + schemeSeparator
    private static let wwwPrefix = "www."
    private static let addressBreaks: Set<Character> = ["<", ">", "\"", "“", "”"]
    private static let sentencePunctuation: Set<Character> = [".", ",", ";", ":", "!", "?", "'", "\"", "”", "’"]

    private static func endsAddress(_ character: Character) -> Bool {
        character.isWhitespace || addressBreaks.contains(character)
    }

    /// `address` without the punctuation that ends its sentence, nor a closing bracket it never opened.
    private static func trimmingSentencePunctuation(_ address: Substring) -> Substring {
        var trimmed = address
        while let last = trimmed.last {
            let unbalanced = (last == ")" && trimmed.count(of: ")") > trimmed.count(of: "("))
                || (last == "]" && trimmed.count(of: "]") > trimmed.count(of: "["))
            guard sentencePunctuation.contains(last) || unbalanced else { break }
            trimmed = trimmed.dropLast()
        }
        return trimmed
    }
}

private extension Substring {
    nonisolated func count(of character: Character) -> Int {
        reduce(0) { $1 == character ? $0 + 1 : $0 }
    }
}
