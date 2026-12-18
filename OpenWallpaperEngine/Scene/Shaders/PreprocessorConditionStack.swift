import Foundation

/// The `#if` blocks enclosing a line of shader source, read line by line, as one preprocessor
/// expression: what a line inside them needs to be compiled. `#elif` and `#else` branches carry
/// the negation of the branches before them.
struct PreprocessorConditionStack {
    /// Per open block: the conditions of the branches already passed, and the current branch's.
    private var frames: [(passed: [String], current: String?)] = []

    /// The enclosing blocks' condition, or nil outside any.
    var condition: String? {
        let terms = frames.flatMap { frame in frame.passed.map { "!(\($0))" } + [frame.current.map { "(\($0))" }].compactMap { $0 } }
        return terms.isEmpty ? nil : terms.joined(separator: " && ")
    }

    mutating func read(_ line: String) {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("#") else { return }
        let directive = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
        let keyword = directive.prefix { $0.isLetter }
        let argument = Self.stripComment(String(directive.dropFirst(keyword.count))).trimmingCharacters(in: .whitespaces)
        switch keyword {
        case "if": frames.append(([], argument))
        case "ifdef": frames.append(([], "defined(\(argument))"))
        case "ifndef": frames.append(([], "!defined(\(argument))"))
        case "elif":
            guard let last = frames.popLast() else { return }
            frames.append((last.passed + [last.current].compactMap { $0 }, argument))
        case "else":
            guard let last = frames.popLast() else { return }
            frames.append((last.passed + [last.current].compactMap { $0 }, nil))
        case "endif": _ = frames.popLast()
        default: return
        }
    }

    private static func stripComment(_ text: String) -> String {
        guard let range = text.range(of: "//") else { return text }
        return String(text[..<range.lowerBound])
    }
}
