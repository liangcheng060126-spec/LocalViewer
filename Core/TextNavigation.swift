import Foundation

enum TextNavigation {
    // Sorted offsets use an upper bound, preserving the old last <= semantics.
    static func page(for offset: Int, starts: [Int]) -> Int {
        var low = 0, high = starts.count
        while low < high {
            let mid = low + (high - low) / 2
            if starts[mid] <= offset { low = mid + 1 } else { high = mid }
        }
        return max(0, low - 1)
    }
    static func formFeeds(in text: NSString, isCancelled: () -> Bool = { false }) throws -> [Int] {
        var result: [Int] = [], start = 0
        while start < text.length {
            if isCancelled() { throw CancellationError() }
            let range = text.range(of: "\u{000C}", range: NSRange(location: start, length: text.length - start))
            if range.location == NSNotFound { break }
            result.append(range.location); start = NSMaxRange(range)
        }
        return result
    }
    static func pageLength(in text: NSString, offset: Int, available: Int, visible: Int) throws -> Int {
        guard offset >= 0, offset < text.length, available > 0, available <= text.length - offset else { throw DocumentError.corrupt }
        if visible > 0 {
            var count = min(available, visible)
            let last = text.rangeOfComposedCharacterSequence(at: offset + count - 1)
            if NSMaxRange(last) > offset + count { count = last.location - offset }
            guard count > 0 else { throw DocumentError.unavailable }
            return count
        }
        let cluster = text.rangeOfComposedCharacterSequence(at: offset)
        guard cluster.location == offset, cluster.length > 0, cluster.length <= available else { throw DocumentError.corrupt }
        return cluster.length
    }
}
