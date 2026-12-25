import Foundation

/// Compares an app's Window menu with the windows that were read. The menu also has the windows of other
/// Spaces, but nothing in it says which window an item belongs to, except its title and its mark.
enum WindowMenu {
    struct Item {
        /// Empty if it could not be read.
        var title: String
        /// "✓" for the current window, "◆" for a minimised one, as AppKit sets them.
        var mark: String?

        var isCurrent: Bool { mark == "✓" }
        var isMinimised: Bool { mark == "◆" }
    }

    struct Window {
        var title: String
        var isFocused: Bool
        var isMinimised: Bool
        /// False for a dialog or another window that the panel leaves out.
        var isListed: Bool
    }

    /// How well an item fits a window. A later case is better.
    private enum Fit: Int {
        /// Only a guess. But a listed window is almost always in the menu, and without the guess it would be
        /// shown twice.
        case unrelated
        /// Also a guess, but a better one, because an item without a title is not listed anyway.
        case unknownTitle
        case longerTitle, currentWindow, sameTitle
    }

    /// The position of each window's item, or nil. No item belongs to two windows. The best fits are paired first.
    static func match(_ items: [Item], to windows: [Window]) -> [Int?] {
        typealias Pair = (window: Int, item: Int, rank: [Int])
        var pairs: [Pair] = []
        for (w, window) in windows.enumerated() {
            for (i, item) in items.enumerated() {
                guard let fit = fit(of: item, to: window) else { continue }
                let marksAgree = item.isCurrent == window.isFocused && item.isMinimised == window.isMinimised
                let common = item.title.commonPrefix(with: window.title).count
                // The positions only make the result the same every time.
                pairs.append((w, i, [fit.rawValue, marksAgree ? 1 : 0, common, -w, -i]))
            }
        }
        var result = [Int?](repeating: nil, count: windows.count)
        var taken = Set<Int>()
        for pair in pairs.sorted(by: { $1.rank.lexicographicallyPrecedes($0.rank) })
        where result[pair.window] == nil && !taken.contains(pair.item) {
            result[pair.window] = pair.item
            taken.insert(pair.item)
        }
        return result
    }

    private static func fit(of item: Item, to window: Window) -> Fit? {
        let isSameTitle = item.title == window.title && !item.title.isEmpty
        guard window.isListed else { return isSameTitle ? .sameTitle : nil }
        guard item.isMinimised == window.isMinimised else {
            // An app may not mark its minimised windows. But a mark that says something else is right.
            return isSameTitle && item.mark == nil ? .unrelated : nil
        }
        if isSameTitle { return .sameTitle }
        // A window without a title is not in the menu.
        guard !window.title.isEmpty else { return nil }
        if item.isCurrent, window.isFocused { return .currentWindow }
        if item.title.isEmpty { return .unknownTitle }
        return isShortened(item.title, from: window.title) ? .longerTitle : .unrelated
    }

    /// Chrome's windows add the app and the profile to the title, and its menu cuts the middle out of a long one.
    private static func isShortened(_ short: String, from title: String) -> Bool {
        let parts = short.components(separatedBy: "…")
        guard !parts[0].isEmpty, title.hasPrefix(parts[0]) else { return false }
        var rest = title.dropFirst(parts[0].count)
        for part in parts.dropFirst() where !part.isEmpty {
            guard let range = rest.range(of: part) else { return false }
            rest = rest[range.upperBound...]
        }
        return true
    }
}
