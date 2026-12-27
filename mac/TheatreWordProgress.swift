import SwiftUI

enum TheatreWordProgress {
    private static let word = #/[\p{L}\p{N}]+(?:['’‘][\p{L}\p{N}]+)*/#

    private static func key(_ token: Substring) -> String {
        token.lowercased().replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "‘", with: "'")
    }

    // Each partial replaces the last one. Only the script supplies display characters.
    static func caption(_ script: String, transcript: String?) -> AttributedString {
        var result = AttributedString(script)
        result.foregroundColor = Color(white: 0.65)
        guard let transcript, !transcript.isEmpty else { return result }

        let words = script.matches(of: word)
        let heard = transcript.matches(of: word).map { key($0.output) }
        for index in matches(words.map { key($0.output) }, heard: heard) {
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
