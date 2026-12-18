import Foundation

/// A folder of things that are rebuilt when needed (caches, build output, logs).
/// Cleaning removes what is inside it, never the folder itself.
public struct CleanupCategory: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    /// Relative to the home folder.
    public let relativePath: String
    /// Ticked by default.
    public let suggested: Bool

    public func url(home: URL) -> URL { home.appendingPathComponent(relativePath, isDirectory: true) }

    public static let all: [CleanupCategory] = [
        CleanupCategory(id: "caches", title: "App caches", detail: "Apps rebuild these; caches of open apps are skipped.",
                        relativePath: "Library/Caches", suggested: true),
        CleanupCategory(id: "derived", title: "Xcode DerivedData", detail: "Build output; the next build is slower once.",
                        relativePath: "Library/Developer/Xcode/DerivedData", suggested: true),
        CleanupCategory(id: "devicesupport", title: "iOS device support",
                        detail: "Debug symbols; downloaded again when a device connects.",
                        relativePath: "Library/Developer/Xcode/iOS DeviceSupport", suggested: false),
        CleanupCategory(id: "simcaches", title: "Simulator caches", detail: "Rebuilt by the iOS Simulator.",
                        relativePath: "Library/Developer/CoreSimulator/Caches", suggested: true),
        CleanupCategory(id: "gradle", title: "Gradle caches", detail: "Downloaded again on the next Android build.",
                        relativePath: ".gradle/caches", suggested: false),
        CleanupCategory(id: "npm", title: "npm cache", detail: "Packages are downloaded again when needed.",
                        relativePath: ".npm/_cacache", suggested: true),
        CleanupCategory(id: "logs", title: "Logs", detail: "Old app and system logs for your account.",
                        relativePath: "Library/Logs", suggested: true),
    ]
}

public enum CleanupPlan {
    /// True only for a direct child of `root`, after resolving `..` (and links, for real paths).
    public static func isSafeChild(_ url: URL, of root: URL) -> Bool {
        let child = url.standardizedFileURL.resolvingSymlinksInPath()
        let parent = root.standardizedFileURL.resolvingSymlinksInPath()
        return child.deletingLastPathComponent().path == parent.path && child.path != parent.path
    }

    /// Entry names to delete, leaving those of running apps (by bundle id) alone.
    public static func deletable(_ names: [String], skipping: Set<String>) -> [String] {
        names.filter { !skipping.contains($0) }
    }

    public static func total(_ sizes: [String: Int64], selected: Set<String>) -> Int64 {
        sizes.filter { selected.contains($0.key) }.values.reduce(0, +)
    }
}
