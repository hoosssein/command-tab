import Foundation

/// Model layer: smart titles (docs/kb/product-spec.md section 5).
/// When a title does not fit, the part it shares with the most similar title of the same app is cut,
/// so the row shows what is different.
public enum TitleShortener {
    public static let ellipsis = "…"
    /// A shared start or end shorter than this is not cut.
    public static let minimumCut = 4

    /// One display title per input title. `groups[i]` says which titles may be compared (the app's pid);
    /// `fits` says if a text fits in the row (the UI measures it with the row font).
    public static func displayTitles(_ titles: [String], groups: [Int32], fits: (String) -> Bool) -> [String] {
        precondition(titles.count == groups.count, "one group per title")
        var byGroup: [Int32: [String]] = [:]
        for (title, group) in zip(titles, groups) { byGroup[group, default: []].append(title) }
        return zip(titles, groups).map { title, group in
            shorten(title, siblings: byGroup[group] ?? [], fits: fits)
        }
    }

    /// The text to show for `title`, given the other titles of the same app (the list may include `title`).
    public static func shorten(_ title: String, siblings: [String], fits: (String) -> Bool) -> String {
        if title.isEmpty || fits(title) { return title }
        let chars = Array(title)
        var prefixCut = 0
        var suffixCut = 0
        for sibling in siblings where sibling != title {
            let other = Array(sibling)
            prefixCut = max(prefixCut, wordPrefix(chars, sharedPrefixLength(chars, other)))
            suffixCut = max(suffixCut, wordSuffix(chars, sharedSuffixLength(chars, other)))
        }
        if prefixCut + suffixCut >= chars.count { suffixCut = 0 }
        if prefixCut == 0 && suffixCut == 0 { return title }

        let head = prefixCut > 0 ? ellipsis : ""
        let rest = trimmed(chars[prefixCut...])
        if rest.isEmpty { return title }
        let withoutPrefix = head + rest
        if prefixCut > 0, fits(withoutPrefix) { return withoutPrefix }
        if suffixCut > 0 {
            let middle = trimmed(chars[prefixCut..<(chars.count - suffixCut)])
            if !middle.isEmpty { return head + middle + ellipsis }
        }
        return withoutPrefix
    }

    static func isSeparator(_ c: Character) -> Bool {
        if c.isWhitespace { return true }
        return "-–—|:/\\·•,;()[]{}<>_.".contains(c)
    }

    static func sharedPrefixLength(_ a: [Character], _ b: [Character]) -> Int {
        var n = 0
        while n < a.count, n < b.count, a[n] == b[n] { n += 1 }
        return n
    }

    static func sharedSuffixLength(_ a: [Character], _ b: [Character]) -> Int {
        var n = 0
        while n < a.count, n < b.count, a[a.count - 1 - n] == b[b.count - 1 - n] { n += 1 }
        return n
    }

    /// How many leading characters to cut: the shared start, ending at a word boundary
    /// (the next character is a separator, or the cut goes back to just after one).
    static func wordPrefix(_ chars: [Character], _ shared: Int) -> Int {
        guard shared < chars.count else { return 0 }  // the whole title is shared: nothing would be left
        var cut = shared
        if !isSeparator(chars[cut]) {
            while cut > 0, !isSeparator(chars[cut - 1]) { cut -= 1 }
        }
        return cut >= minimumCut ? cut : 0
    }

    /// How many trailing characters to cut: the shared end, starting at a space, so a file extension
    /// such as ".swift" stays with its name.
    static func wordSuffix(_ chars: [Character], _ shared: Int) -> Int {
        guard shared < chars.count else { return 0 }
        var start = chars.count - shared
        while start < chars.count, !chars[start].isWhitespace { start += 1 }
        let cut = chars.count - start
        return cut >= minimumCut ? cut : 0
    }

    /// Drops separators and spaces at both ends, so "…" never sits next to " — ".
    static func trimmed(_ slice: ArraySlice<Character>) -> String {
        var lower = slice.startIndex
        var upper = slice.endIndex
        while lower < upper, isSeparator(slice[lower]), slice[lower] != "(", slice[lower] != "[" { lower += 1 }
        while upper > lower, isSeparator(slice[upper - 1]), slice[upper - 1] != ")", slice[upper - 1] != "]" { upper -= 1 }
        return String(slice[lower..<upper])
    }
}
