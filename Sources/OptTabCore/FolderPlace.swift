import Foundation

/// Where the folder of a Finder window is. Finder's titles are only the names of the folders, so two folders
/// with the same name look alike without it.
public enum FolderPlace {
    public static let finderBundleID = "com.apple.finder"

    /// The position of the folder that contains the window's folder, among the names in its path bar, which run
    /// from the disk to the window's folder. A selected file, or one in a subfolder that is open in the list,
    /// comes after that, so this looks for the title from the end. Nil if there is no such folder, as usual in
    /// search results, or if it is not clear. Search results and tags show the path of the selected item, so one
    /// that is called like a folder on that path cannot be told from that folder.
    static func parent(of title: String, in pathBar: [String]) -> Int? {
        // Two in a row: the folder with a selected item of its name, or a folder in one of its name. They look the
        // same, and no place is better than a wrong one.
        guard !title.isEmpty, !zip(pathBar, pathBar.dropFirst()).contains(where: { $0 == title && $1 == title }),
              let folder = pathBar.lastIndex(of: title), folder > 0 else { return nil }
        return folder - 1
    }

    /// The path, with "~" for the home folder and "/" at its end.
    static func text(for url: URL, home: String = NSHomeDirectory()) -> String? {
        guard url.isFileURL else { return nil }
        // The top of a disk already ends with it.
        let path = url.path.hasSuffix("/") ? url.path : url.path + "/"
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }
}
