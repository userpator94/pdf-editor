import Foundation

/// Ошибки разбора диапазона страниц.
public enum PageRangeError: Error, Equatable, CustomStringConvertible {
    case empty
    case invalid(String)
    case outOfBounds(Int)

    public var description: String {
        switch self {
        case .empty: return "Не задан диапазон страниц"
        case .invalid(let s): return "Некорректный диапазон страниц: \(s)"
        case .outOfBounds(let n): return "Страница \(n) вне документа"
        }
    }
}

/// Парсер диапазонов страниц вида "1-3,5,8-10".
public enum PageRange {
    /// Разбирает строку в упорядоченные уникальные номера страниц (1-based).
    /// - Parameters:
    ///   - raw: строка диапазона, например "1-3, 5, 8-10".
    ///   - pageCount: число страниц документа (для проверки границ).
    public static func parse(_ raw: String, pageCount: Int) throws -> [Int] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw PageRangeError.empty }

        var result = Set<Int>()
        for part in trimmed.split(separator: ",") {
            let s = part.trimmingCharacters(in: .whitespaces)
            guard !s.isEmpty else { throw PageRangeError.invalid(raw) }

            if s.contains("-") {
                let bounds = s.split(separator: "-", omittingEmptySubsequences: false)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                guard bounds.count == 2,
                      let a = Int(bounds[0]), let b = Int(bounds[1]) else {
                    throw PageRangeError.invalid(raw)
                }
                for n in min(a, b)...max(a, b) { result.insert(n) }
            } else if let n = Int(s), n > 0 {
                result.insert(n)
            } else {
                throw PageRangeError.invalid(raw)
            }
        }

        let sorted = result.sorted()
        guard let first = sorted.first else { throw PageRangeError.empty }
        guard first >= 1, (sorted.last ?? 0) <= pageCount else {
            throw PageRangeError.outOfBounds(sorted.last ?? 0)
        }
        return sorted
    }

    /// 1-based номера -> 0-based индексы.
    public static func zeroBased(_ numbers: [Int]) -> [Int] {
        numbers.map { $0 - 1 }
    }
}
