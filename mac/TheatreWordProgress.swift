import SwiftUI

enum TheatreWordProgress {
    private static let word = #/[\p{L}\p{N}]+(?:['’‘][\p{L}\p{N}]+)*/#

    private static func key(_ token: Substring, language: TheatreLanguage) -> String {
        let text = token.lowercased().replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "‘", with: "'")
        guard language == .french else { return text }
        return text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr"))
            .replacingOccurrences(of: "œ", with: "oe").replacingOccurrences(of: "æ", with: "ae")
            .replacingOccurrences(of: "ʼ", with: "'")
    }

    // Speech can return “l’amour” as “l amour” or “lamour”. Join split
    // elisions only when the script actually contains that contraction.
    private static func joinElisions(_ heard: [String], contractions: Set<String>) -> [String] {
        guard !contractions.isEmpty else { return heard }
        var result: [String] = []
        for token in heard {
            if let previous = result.last, contractions.contains(previous + "'" + token) {
                result[result.count - 1] = previous + "'" + token
            } else {
                result.append(token)
            }
        }
        return result
    }

    // Each partial replaces the last one. Only the script supplies display characters.
    static func caption(_ script: String, transcript: String?, language: TheatreLanguage) -> AttributedString {
        var result = AttributedString(script)
        result.foregroundColor = Color(white: 0.65)
        guard let transcript, !transcript.isEmpty else { return result }

        let words = script.matches(of: word)
        var keys = words.map { key($0.output, language: language) }
        var heard = transcript.matches(of: word).map { key($0.output, language: language) }
        if language == .french {
            let contractions = Set(keys.filter { $0.contains("'") })
            heard = joinElisions(heard, contractions: contractions)
            keys = keys.map { $0.replacingOccurrences(of: "'", with: "") }
            heard = heard.map { $0.replacingOccurrences(of: "'", with: "") }
        }
        for index in matches(keys, heard: heard) {
            if let range = Range(words[index].range, in: result) {
                result[range].foregroundColor = .white
            }
        }
        return result
    }

    private static func matches(_ script: [String], heard: [String]) -> [Int] {
        guard !script.isEmpty, !heard.isEmpty else { return [] }
        // Bound the alignment table. For exceptionally long inputs, search only a
        // short distance ahead of the last match, without truncating the caption.
        guard script.count <= 65_536 / heard.count else {
            var next = 0
            return heard.compactMap { token in
                guard let index = script[next...].prefix(64).firstIndex(of: token) else { return nil }
                next = index + 1
                return index
            }
        }

        // Longest common subsequence of each pair of suffixes. Walking forward
        // lets the first occurrence of a repeated word light up first.
        let width = heard.count + 1
        var lengths = Array(repeating: 0, count: (script.count + 1) * width)
        for i in script.indices.reversed() {
            for j in heard.indices.reversed() {
                let cell = i * width + j
                lengths[cell] = script[i] == heard[j] ? 1 + lengths[cell + width + 1]
                    : max(lengths[cell + width], lengths[cell + 1])
            }
        }

        var indices: [Int] = []
        var i = 0, j = 0
        while i < script.count, j < heard.count {
            let cell = i * width + j
            if script[i] == heard[j] {
                indices.append(i)
                i += 1
                j += 1
            } else if lengths[cell + 1] >= lengths[cell + width] {
                j += 1
            } else {
                i += 1
            }
        }
        return indices
    }
}
