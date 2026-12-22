import Foundation

extension String {
    /// Joins words and sentences.
    static let space = " "
    /// Joins the items of a list in running text.
    static let commaSeparator = ", "
    /// Ends one sentence and starts the next.
    static let sentenceSeparator = ". "
    /// Separates short items on one line, e.g. a recipe's yield and time.
    static let dotSeparator = " · "
    /// Marks a list item. Not localised: it is punctuation, not text.
    static let bullet = "•"
    /// Sets a label apart from what it labels.
    static let colonSeparator = ": "
    static let comma = ","
    static let semicolon = ";"
    static let fullStop = "."
    static let hyphen = "-"
    static let newline = "\n"
    static let pathSeparator = "/"
}

extension Character {
    static let space: Character = " "
    static let semicolon: Character = ";"
    static let colon: Character = ":"
    static let fullStop: Character = "."
    static let hyphen: Character = "-"
    static let newline: Character = "\n"
    static let pathSeparator: Character = "/"
}
