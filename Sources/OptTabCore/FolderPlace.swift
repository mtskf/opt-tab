import Foundation

/// Where the folder of a Finder window is. Finder's titles are only the names of the folders, so two folders
/// with the same name look alike without it.
public enum FolderPlace {
    public static let finderBundleID = "com.apple.finder"

    /// The position of the folder that contains the window's folder, among the names in its path bar, which run
    /// from the disk to the window's folder. A selected file, or one in a subfolder that is open in the list,
    /// comes after that, so this looks for the title from the end. Nil if there is no such folder, as in search
    /// results, or if it is not clear.
    static func parent(of title: String, in pathBar: [String]) -> Int? {
        guard !title.isEmpty, let folder = pathBar.lastIndex(of: title), folder > 0 else { return nil }
        // Two in a row: the folder with a selected item of its name, or a folder in one of its name. They look the
        // same, and no place is better than a wrong one.
        return pathBar[folder - 1] == title ? nil : folder - 1
    }

    /// The path, with "~" for the home folder.
    static func text(for url: URL, home: String = NSHomeDirectory()) -> String? {
        guard url.isFileURL else { return nil }
        let path = url.path
        if path == home { return "~" }
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }
}
