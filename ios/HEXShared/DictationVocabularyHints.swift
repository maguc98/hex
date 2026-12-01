import Foundation

/// Best-effort recognition hints from explicitly configured custom vocabulary only.
nonisolated enum DictationVocabularyHints {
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
