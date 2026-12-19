import Foundation

/// English layouts and long-press alternatives from FullKeyboard.
nonisolated enum KeyboardLanguage: String, CaseIterable, Sendable {
    case english = "en"
    var displayName: String { "English" }
    var shortName: String { displayName }
    var baseLanguage: String { rawValue }
    var inputModeLanguage: String { "en-US" }
    var isLatin: Bool { true }
    var lettersKeyLabel: String { "ABC" }
    var usesEnglishFixes: Bool { true }
    var letterLayouts: [KeyboardLetterLayout] { [.qwerty, .azerty, .qwertz, .dvorak] }
    var defaultLetterLayout: KeyboardLetterLayout { .qwerty }
    func offered(_ letters: KeyboardLetterLayout?) -> KeyboardLetterLayout { letters ?? .qwerty }
    var spellCheckCandidates: [String] { ["en_US", "en"] }
    func spellCheckLanguage(available: [String]) -> String? { spellCheckCandidates.first(where: available.contains) }
    var symbolHolds: [String: [String]] { [:] }
    var accentSuggestions: [String: String] { [:] }
    var accentRestorations: [String: String] { [:] }
    var quickAccentPrimaries: [String: String] { ["a": "á", "e": "é", "i": "í", "o": "ó", "u": "ú"] }
    func letterHolds(on letters: KeyboardLetterLayout) -> [String: [String]] { letterHolds }
    private var ownLetterRows: [String] { ["qwertyuiop", "asdfghjkl", "zxcvbnm"] }
    var letterRows: [[String]] { letterRows(defaultLetterLayout) }
    nonisolated(unsafe) static var systemMajorVersion = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
    func letterRows(_ letters: KeyboardLetterLayout) -> [[String]] {
        let rows: [String] = switch offered(letters) {
        case .own: ownLetterRows
        case .qwerty: ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        case .qwertz: ["qwertzuiop", "asdfghjkl", "yxcvbnm"]
        case .azerty: ["azertyuiop", "qsdfghjklm", "wxcvbn"]
        case .dvorak: ["pyfgcrl", "aoeuidhtns", "qjkxbmwvz"]
        }
        return rows.map { $0.map(String.init) }
    }
    var letterHolds: [String: [String]] {
            [
                "w": ["w", "ŵ"],
                "e": ["e", "ë", "é", "è", "ê", "ě", "ẽ", "ē", "ė", "ę"],
                "r": ["r", "ř"],
                "t": ["t", "ț", "ť", "þ"],
                "y": ["y", "ý", "ŷ", "ÿ"],
                "u": ["u", "ū", "ǔ", "û", "ù", "ú", "ü", "ũ", "ű", "ů", "ų"],
                "i": ["i", "ǐ", "î", "ì", "í", "ï", "ĩ", "ī", "ı", "į"],
                "o": ["o", "ô", "ò", "ó", "ö", "ǒ", "œ", "ø", "õ", "ō", "ő"],
                "a": ["a", "à", "á", "â", "ä", "ǎ", "æ", "ã", "å", "ā", "ă", "ą"],
                "s": ["s", "ß", "ş", "ș", "ś", "š"],
                "d": ["d", "ď", "ð"],
                "g": ["g", "ğ", "ġ"],
                "h": ["h", "ħ"],
                "k": ["k", "ķ"],
                "l": ["l", "ł", "ļ", "ľ"],
                "z": ["z", "ź", "ž", "ż"],
                "c": ["c", "ç", "ć", "č", "ċ"],
                "n": ["n", "ñ", "ń", "ņ", "ň"],
            ]
    }
    var commonTwoLetterWords: [String] {
            ["to", "of", "in", "it", "is", "be", "as", "at", "so", "we", "he", "by", "or", "on",
             "do", "if", "me", "my", "up", "an", "go", "no", "us", "am"]
    }
    func keyCoordinates(_ letters: KeyboardLetterLayout? = nil) -> [Character: (Double, Double)] {
        var map: [Character: (Double, Double)] = [:]
        let letters = offered(letters)
        let offsets = switch letters {
        case .azerty: [0.0, 0.0, 2.0]
        case .dvorak: [1.85, 0.0, 1.33]
        default: [0.0, 0.5, 1.5]
        }
        for (row, letters) in letterRows(letters).enumerated() {
            for (column, letter) in letters.enumerated() {
                guard let character = letter.first else { continue }
                map[character] = (Double(row), Double(column) + offsets[row])
            }
        }
        return map
    }
}
nonisolated enum KeyboardLetterLayout: String, CaseIterable, Sendable {
    /// The language's own keys, with letters of their own (German's ü ö ä, Spanish's ñ).
    case own
    case qwerty
    case qwertz
    case azerty
    /// Apple's iPhone Dvorak (English): P Y F G C R L and delete, A O E U I D H T N S edge to
    /// edge, shift and Q J K X B M W V Z, on keys a little narrower so that row fits.
    case dvorak
}
