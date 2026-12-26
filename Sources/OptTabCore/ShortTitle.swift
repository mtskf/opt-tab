import Foundation
import RegexBuilder

/// A window title without the parts that would only repeat from row to row: the app's name, which the panel
/// shows once above the list, and a browser profile that all the windows share. Only for showing. To find a
/// window again, use the title as the app gave it.
public struct ShortTitle: Equatable {
    public var page: String
    /// The browser's mark for a private window, such as " (Incognito)", which the panel shows as an icon and
    /// VoiceOver reads. Empty for any other window.
    public var incognito: String
    /// What else tells more about the window than its page, such as " (Guest)" or " – Anna". A long page is
    /// cut before it, and this is cut only if it is longer than the row.
    public var ending: String

    public init(page: String, incognito: String = "", ending: String = "") {
        self.page = page
        self.incognito = incognito
        self.ending = ending
    }

    /// The browsers that put the profile after their name. Not for every app, because Safari shows
    /// "News - Safari - Apple Developer" for a page with that name. Not for the web apps that these browsers
    /// install either, which have longer identifiers.
    private static let chromiumBrowsers: Set = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.dev", "com.google.Chrome.canary",
        "com.microsoft.edgemac", "com.microsoft.edgemac.Beta", "com.microsoft.edgemac.Dev",
        "com.microsoft.edgemac.Canary",
    ]

    /// Without their brackets, which can be full width in Japanese. Only these are known to stand for a private
    /// window. Any other mark, such as "Guest" or one in another language, stays as text.
    private static let incognitoMarks: Set = ["Incognito", "InPrivate", "シークレット モード"]

    /// One for each title, in the same order. A title that could not be read is empty and stays so.
    /// `menuTitles` has the positions of those from the Window menu. Chrome leaves its name and marks out
    /// there, so what looks like a mark can be a part of the page's name, and stays as text.
    public static func list(
        of titles: [String], menuTitles: Set<Int> = [], appName: String, bundleID: String?
    ) -> [ShortTitle] {
        guard !appName.isEmpty else { return titles.map { ShortTitle(page: $0) } }
        if bundleID == "com.apple.Safari", let profile = sharedSafariProfile(of: titles) {
            return titles.map { title in
                let page = String(title.dropFirst(profile.count))
                // Nothing more at the start: a page can begin with the app's name.
                return isBlank(page) ? ShortTitle(page: title) : ShortTitle(page: withoutName(page, appName) ?? page)
            }
        }
        if let bundleID, chromiumBrowsers.contains(bundleID) {
            return chromiumList(of: titles, menuTitles: menuTitles, appName: appName)
        }
        return titles.map { ShortTitle(page: withoutName($0, appName) ?? withoutNameAtStart($0, appName)) }
    }

    private static func chromiumList(
        of titles: [String], menuTitles: Set<Int>, appName: String
    ) -> [ShortTitle] {
        let parts = titles.map { split($0, at: appName) }
        // Compared without the separator. A window that names the browser but no profile also makes the others
        // worth telling apart. But without the browser's name, as in the Window menu, the profile is unknown.
        let profiles = Set(parts.compactMap { $0?.profile.dropFirst(" – ".count) })
        return zip(titles, parts).enumerated().map { index, title in
            let (title, parts) = title
            guard let parts else { return ShortTitle(page: withoutNameAtStart(title, appName)) }
            let profile = profiles.count > 1 ? parts.profile : ""
            return isIncognito(parts.mark) && !menuTitles.contains(index)
                ? ShortTitle(page: parts.page, incognito: parts.mark, ending: profile)
                : ShortTitle(page: parts.page, ending: parts.mark + profile)
        }
    }

    private static func isIncognito(_ mark: String) -> Bool {
        incognitoMarks.contains(mark.trimmingCharacters(in: CharacterSet(charactersIn: " ()（）")))
    }

    /// The title without the app's name at its end, or nil if it does not end with it.
    private static func withoutName(_ title: String, _ appName: String) -> String? {
        guard let parts = split(title, at: appName), parts.mark.isEmpty, parts.profile.isEmpty else { return nil }
        return parts.page
    }

    /// Splits at the last " - App", and leaves out the app's name and version. What can follow them is a mark
    /// such as " (Incognito)" and then a profile. Nil for any other title, and if there is nothing before the name.
    private static func split(
        _ title: String, at appName: String
    ) -> (page: String, mark: String, profile: String)? {
        let pattern = Regex {
            Capture { ZeroOrMore(.any) }
            #/\s[-–—]\s/#
            appName
            #/(?:\s[0-9]+(?:\.[0-9]+)*)?/#
            Capture { #/(?:\s?[(（][^()（）]+[)）])?/# }
            Capture { #/(?:\s[-–—]\s.+)?/# }
        }
        guard let match = title.wholeMatch(of: pattern), !isBlank(match.1) else { return nil }
        return (String(match.1), String(match.2), String(match.3))
    }

    /// Only before an em dash, as cmux writes it, because a page can be called "Safari - Apple".
    private static func withoutNameAtStart(_ title: String, _ appName: String) -> String {
        let start = "\(appName) — "
        guard title.hasPrefix(start) else { return title }
        let page = title.dropFirst(start.count)
        return isBlank(page) ? title : String(page)
    }

    /// The "Personal — " that all the titles start with. Nil for a single title, where it can just as well be a
    /// part of the page's name.
    private static func sharedSafariProfile(of titles: [String]) -> String? {
        let read = titles.filter { !$0.isEmpty }
        guard read.count > 1, let end = read[0].firstRange(of: " — ")?.upperBound else { return nil }
        let profile = String(read[0][..<end])
        return !profile.hasPrefix(" — ") && read.allSatisfy { $0.hasPrefix(profile) } ? profile : nil
    }

    private static func isBlank(_ text: some StringProtocol) -> Bool { text.allSatisfy(\.isWhitespace) }
}
