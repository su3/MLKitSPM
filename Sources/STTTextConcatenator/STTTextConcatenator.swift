import Foundation

public final class STTTextConcatenator {
    private enum SegmentMode {
        case word
        case character
    }

    private static let wordSeparators: CharacterSet = {
        var set = CharacterSet.whitespacesAndNewlines
        set.formUnion(.punctuationCharacters)
        set.formUnion(.symbols)
        return set
    }()

    private let minWordOverlap: Int
    private let minCharacterOverlap: Int

    private var combinedText: String
    private var lastSegment: String?

    public init(minWordOverlap: Int = 3, minCharacterOverlap: Int = 10) {
        self.minWordOverlap = max(minWordOverlap, 0)
        self.minCharacterOverlap = max(minCharacterOverlap, 0)
        self.combinedText = ""
        self.lastSegment = nil
    }

    @discardableResult
    public func append(_ newSegment: String) -> String {
        guard !newSegment.isEmpty else {
            return combinedText
        }

        if combinedText.isEmpty {
            combinedText = newSegment
            lastSegment = newSegment
            return combinedText
        }

        guard let previousSegment = lastSegment, !previousSegment.isEmpty else {
            combinedText.append(newSegment)
            lastSegment = newSegment
            return combinedText
        }

        let overlapLength = findOverlap(between: previousSegment, and: newSegment)

        if overlapLength > 0,
           let removalStart = combinedText.index(combinedText.endIndex, offsetBy: -overlapLength, limitedBy: combinedText.startIndex) {
            combinedText.removeSubrange(removalStart..<combinedText.endIndex)
            combinedText.append(newSegment)
        } else {
            combinedText.append(newSegment)
        }

        lastSegment = newSegment
        return combinedText
    }

    public func getText() -> String {
        combinedText
    }

    public func reset() {
        combinedText = ""
        lastSegment = nil
    }

    private func findOverlap(between previousSegment: String, and newSegment: String) -> Int {
        let mode = detectMode(previousSegment: previousSegment, newSegment: newSegment)
        let maxPossible = min(previousSegment.count, newSegment.count)
        guard maxPossible > 0 else {
            return 0
        }

        var length = maxPossible
        while length > 0 {
            guard let previousStart = previousSegment.index(previousSegment.endIndex, offsetBy: -length, limitedBy: previousSegment.startIndex),
                  let newEnd = newSegment.index(newSegment.startIndex, offsetBy: length, limitedBy: newSegment.endIndex) else {
                length -= 1
                continue
            }

            let previousSuffix = previousSegment[previousStart..<previousSegment.endIndex]
            let newPrefix = newSegment[newSegment.startIndex..<newEnd]

            if previousSuffix.compare(newPrefix, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
                let substring = String(newPrefix)
                let trimmed = substring.trimmingCharacters(in: .whitespacesAndNewlines)

                if trimmed.isEmpty {
                    length -= 1
                    continue
                }

                let charCount = trimmed.count
                let wordCount = countWords(in: trimmed)
                let meetsThreshold: Bool

                switch mode {
                case .character:
                    meetsThreshold = (charCount >= minCharacterOverlap) || (wordCount >= minWordOverlap)
                case .word:
                    meetsThreshold = (wordCount >= minWordOverlap) || (charCount >= minCharacterOverlap)
                }

                if meetsThreshold {
                    return length
                }
            }

            length -= 1
        }

        return 0
    }

    private func detectMode(previousSegment: String, newSegment: String) -> SegmentMode {
        if containsCJK(in: previousSegment) || containsCJK(in: newSegment) {
            return .character
        }
        return .word
    }

    private func containsCJK(in text: String) -> Bool {
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x3400...0x4DBF,
                 0x4E00...0x9FFF,
                 0xF900...0xFAFF,
                 0x20000...0x2A6DF,
                 0x2A700...0x2B73F,
                 0x2B740...0x2B81F,
                 0x2B820...0x2CEAF,
                 0x2F800...0x2FA1F:
                return true
            default:
                continue
            }
        }
        return false
    }

    private func countWords(in text: String) -> Int {
        var count = 0
        var inWord = false

        for scalar in text.unicodeScalars {
            if Self.wordSeparators.contains(scalar) {
                if inWord {
                    count += 1
                    inWord = false
                }
            } else {
                inWord = true
            }
        }

        if inWord {
            count += 1
        }

        return count
    }
}
