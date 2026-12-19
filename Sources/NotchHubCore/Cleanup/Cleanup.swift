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
    /// Apps (bundle ids) or tools (process names) that use this folder: while one runs, it is left alone.
    public let usedBy: [String]

    public init(id: String, title: String, detail: String, relativePath: String, suggested: Bool, usedBy: [String] = []) {
        self.id = id; self.title = title; self.detail = detail
        self.relativePath = relativePath; self.suggested = suggested; self.usedBy = usedBy
    }

    public func url(home: URL) -> URL { home.appendingPathComponent(relativePath, isDirectory: true) }

    public static let all: [CleanupCategory] = [
        CleanupCategory(id: "caches", title: "App caches", detail: "Apps rebuild these; caches of open apps are skipped.",
                        relativePath: "Library/Caches", suggested: true),
        CleanupCategory(id: "derived", title: "Xcode DerivedData", detail: "Build output; the next build is slower once.",
                        relativePath: "Library/Developer/Xcode/DerivedData", suggested: true,
                        usedBy: ["com.apple.dt.Xcode", "xcodebuild", "swift-build", "SourceKitService"]),
        CleanupCategory(id: "devicesupport", title: "iOS device support",
                        detail: "Debug symbols; downloaded again when a device connects.",
                        relativePath: "Library/Developer/Xcode/iOS DeviceSupport", suggested: false,
                        usedBy: ["com.apple.dt.Xcode", "xcodebuild", "swift-build", "SourceKitService"]),
        CleanupCategory(id: "simcaches", title: "Simulator caches", detail: "Rebuilt by the iOS Simulator.",
                        relativePath: "Library/Developer/CoreSimulator/Caches", suggested: true,
                        usedBy: ["com.apple.iphonesimulator", "com.apple.dt.Xcode"]),
        CleanupCategory(id: "gradle", title: "Gradle caches", detail: "Downloaded again on the next Android build.",
                        relativePath: ".gradle/caches", suggested: false,
                        usedBy: ["java", "gradle", "com.google.android.studio"]),
        CleanupCategory(id: "npm", title: "npm cache", detail: "Packages are downloaded again when needed.",
                        relativePath: ".npm/_cacache", suggested: true,
                        usedBy: ["npm", "npx"]),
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

    /// Entry names to delete, leaving those of running apps alone: a folder named after the app's
    /// bundle id ("com.google.Chrome") or after a word in it ("Google", "Firefox").
    public static func deletable(_ names: [String], skipping running: Set<String>) -> [String] {
        let words = Set(running.flatMap { id in
            id.split(separator: ".").map { $0.lowercased() }.filter { $0.count > 2 && !genericWords.contains($0) }
        })
        return names.filter { !running.contains($0) && !words.contains($0.lowercased()) }
    }

    private static let genericWords: Set<String> = ["com", "org", "net", "app", "apps", "dev", "mac", "macos", "client", "helper"]

    /// True while an app or tool that uses the folder runs (by bundle id or process name).
    public static func inUse(_ category: CleanupCategory, running: Set<String>) -> Bool {
        category.usedBy.contains { running.contains($0) }
    }

    /// Space freed: how much each cleaned folder shrank (a folder that grew meanwhile counts 0).
    public static func freed(before: [String: Int64], after: [String: Int64], cleaned: Set<String>) -> Int64 {
        cleaned.reduce(0) { $0 + max(0, (before[$1] ?? 0) - (after[$1] ?? 0)) }
    }

    public static func total(_ sizes: [String: Int64], selected: Set<String>) -> Int64 {
        sizes.filter { selected.contains($0.key) }.values.reduce(0, +)
    }
}
