import Foundation

/// Turns text into the token ids `TextEncoder.mlpackage` reads, as the model's own uncased BERT
/// tokenizer does: lowercase, accents stripped, split at spaces and punctuation, then each word
/// cut into the longest pieces the vocabulary holds ("blackberry" → "black", "##berry").
///
/// `SemanticSearchTests` holds this to the Python tokenizer that encoded the shipped vectors:
/// re-encoding entries here must give back the vectors the tools wrote.
nonisolated struct WordPieceTokenizer: Sendable {
    struct Tokens: Equatable {
        let ids: [Int32]
        /// 1 for a real token, 0 for padding.
        let attentionMask: [Int32]
    }

    private static let unknown = "[UNK]"
    private static let start = "[CLS]"
    private static let end = "[SEP]"
    private static let padding = "[PAD]"
    private static let continuation = "##"
    /// A longer word is read as unknown, as the model's tokenizer does.
    private static let maximumWordLength = 100

    private let ids: [String: Int32]
    private let unknownID: Int32
    private let startID: Int32
    private let endID: Int32
    private let paddingID: Int32

    /// `vocabulary` is one token per line; a token's id is its line number.
    init(vocabulary: String) throws(SemanticSearchError) {
        var ids: [String: Int32] = [:]
        for (index, token) in vocabulary.split(separator: .newline, omittingEmptySubsequences: false).enumerated()
        where !token.isEmpty {
            ids[String(token)] = Int32(index)
        }
        guard let unknownID = ids[Self.unknown], let startID = ids[Self.start],
              let endID = ids[Self.end], let paddingID = ids[Self.padding] else {
            throw .vocabularyUnreadable
        }
        self.ids = ids
        self.unknownID = unknownID
        self.startID = startID
        self.endID = endID
        self.paddingID = paddingID
    }

    /// `text` as start, the word pieces, end, then padding to the shortest of `lengths` that
    /// holds them all, or cut short to the longest. `lengths` is in ascending order.
    func tokens(for text: String, lengths: [Int]) -> Tokens {
        let allPieces = Self.words(in: text).flatMap(pieceIDs(for:))
        let length = lengths.first { $0 >= allPieces.count + 2 } ?? lengths.last ?? allPieces.count + 2
        let pieces = allPieces.prefix(length - 2)
        let real = [startID] + pieces + [endID]
        let pad = length - real.count
        return Tokens(
            ids: real + Array(repeating: paddingID, count: pad),
            attentionMask: Array(repeating: 1, count: real.count) + Array(repeating: 0, count: pad)
        )
    }

    /// Greedy longest match from the left; a word with any piece missing is one unknown token.
    private func pieceIDs(for word: String) -> [Int32] {
        let characters = Array(word)
        guard characters.count <= Self.maximumWordLength else { return [unknownID] }
        var result: [Int32] = []
        var start = 0
        while start < characters.count {
            var end = characters.count
            var match: Int32?
            while start < end {
                let piece = (start > 0 ? Self.continuation : "") + String(characters[start..<end])
                if let id = ids[piece] {
                    match = id
                    break
                }
                end -= 1
            }
            guard let match else { return [unknownID] }
            result.append(match)
            start = end
        }
        return result
    }

    /// Lowercased words with accents and control characters removed, every punctuation mark and
    /// CJK ideograph a word of its own.
    private static func words(in text: String) -> [String] {
        var words: [String] = []
        var current = ""
        for scalar in text.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
            let category = scalar.properties.generalCategory
            if scalar.properties.isWhitespace {
                if !current.isEmpty { words.append(current) }
                current = ""
            } else if category == .nonspacingMark || category == .control || category == .format {
                continue
            } else if isPunctuation(scalar) || isIdeograph(scalar) {
                if !current.isEmpty { words.append(current) }
                current = ""
                words.append(String(scalar))
            } else {
                current.unicodeScalars.append(scalar)
            }
        }
        if !current.isEmpty { words.append(current) }
        current = ""
        return words
    }

    /// The CJK ideograph blocks the model's tokenizer splits into single characters.
    private static let ideographs: [ClosedRange<UInt32>] = [
        0x4E00...0x9FFF, 0x3400...0x4DBF, 0x20000...0x2A6DF, 0x2A700...0x2B73F,
        0x2B740...0x2B81F, 0x2B820...0x2CEAF, 0xF900...0xFAFF, 0x2F800...0x2FA1F
    ]

    private static func isIdeograph(_ scalar: Unicode.Scalar) -> Bool {
        ideographs.contains { $0.contains(scalar.value) }
    }

    /// The model's tokenizer counts every non-alphanumeric ASCII character as punctuation
    /// ("$", "+", "^" are symbols to Unicode), and any other character Unicode files as
    /// punctuation.
    private static func isPunctuation(_ scalar: Unicode.Scalar) -> Bool {
        if scalar.isASCII {
            return !(scalar.properties.isAlphabetic || ("0"..."9").contains(scalar)) && scalar.value > 32
                && scalar.value < 127
        }
        switch scalar.properties.generalCategory {
        case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation,
             .initialPunctuation, .finalPunctuation, .otherPunctuation:
            return true
        default:
            return false
        }
    }
}
