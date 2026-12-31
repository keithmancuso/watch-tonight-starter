import Foundation

/// On-disk locations shared by the caches. Directories are created lazily on first access.
public enum FileLocations {
    public static let appFolderName = "WatchTonight"

    /// `Caches/WatchTonight`
    public static var cacheDirectory: URL {
        ensure(base(for: .cachesDirectory).appending(path: appFolderName, directoryHint: .isDirectory))
    }

    /// `Caches/WatchTonight/Images` (URLCache backing store for artwork).
    public static var imageCacheDirectory: URL {
        ensure(cacheDirectory.appending(path: "Images", directoryHint: .isDirectory))
    }

    /// `Application Support/WatchTonight/Chats` (tvOS has no persistent Application Support → Caches).
    public static var chatDirectory: URL {
        #if os(tvOS)
        let root = cacheDirectory
        #else
        let root = ensure(base(for: .applicationSupportDirectory).appending(path: appFolderName, directoryHint: .isDirectory))
        #endif
        return ensure(root.appending(path: "Chats", directoryHint: .isDirectory))
    }

    private static func base(for directory: FileManager.SearchPathDirectory) -> URL {
        FileManager.default.urls(for: directory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    }

    @discardableResult
    static func ensure(_ url: URL) -> URL {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
