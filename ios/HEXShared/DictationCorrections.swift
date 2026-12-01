import Foundation

/// Recognition hints from the user's explicit custom vocabulary only.
/// No corrections or personal learning data are collected or applied.
nonisolated enum DictationCorrections {
    static func recognitionHints(vocabulary: [String], language: String? = nil) -> [String] {
        let limit = CustomVocabularySettings.maxTermCount
        var seen = Set<String>()
        var hints: [String] = []
        for term in vocabulary {
            guard hints.count < limit else { break }
            let key = VocabularySpelling.normalizedKey(term)
            guard key.count >= 2, seen.insert(key).inserted else { continue }
            hints.append(term)
        }
        return hints
    }
}
