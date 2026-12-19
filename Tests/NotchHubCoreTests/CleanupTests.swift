import Foundation
import Testing
@testable import NotchHubCore

@Suite("Storage cleanup")
struct CleanupTests {
    let home = URL(fileURLWithPath: "/Users/me")

    @Test func everyCategoryStaysInsideHome() {
        for c in CleanupCategory.all {
            let url = c.url(home: home)
            #expect(url.path.hasPrefix("/Users/me/"), "\(c.id)")
            #expect(!c.relativePath.contains(".."))
        }
    }

    @Test func neverOffersPersonalOrRiskyFolders() {
        let paths = CleanupCategory.all.map(\.relativePath)
        for banned in ["Documents", "Desktop", "Downloads", "Library/Developer/Xcode/Archives", ".Trash", "Library/Mobile Documents"] {
            #expect(!paths.contains(banned))
        }
    }

    @Test func onlyDirectChildrenOfTheRootAreDeletable() {
        let root = URL(fileURLWithPath: "/Users/me/Library/Caches")
        #expect(CleanupPlan.isSafeChild(URL(fileURLWithPath: "/Users/me/Library/Caches/com.foo"), of: root))
        #expect(!CleanupPlan.isSafeChild(root, of: root))
        #expect(!CleanupPlan.isSafeChild(URL(fileURLWithPath: "/Users/me/Library/Caches/../Preferences"), of: root))
        #expect(!CleanupPlan.isSafeChild(URL(fileURLWithPath: "/Users/me/Library/Preferences/x"), of: root))
        #expect(!CleanupPlan.isSafeChild(URL(fileURLWithPath: "/Users/me/Library/Caches/a/b"), of: root))
    }

    @Test func skipsCachesOfRunningApps() {
        let names = ["com.google.Chrome", "com.spotify.client", "Homebrew", "dev.notchhub.NotchHub"]
        let kept = CleanupPlan.deletable(names, skipping: ["com.google.Chrome", "dev.notchhub.NotchHub"])
        #expect(kept == ["com.spotify.client", "Homebrew"])
    }

    @Test func skipsVendorCacheFoldersOfRunningApps() {
        // Chrome keeps its cache in "Google", Firefox in "Firefox": matched by the bundle id's words.
        let names = ["Google", "Firefox", "Homebrew", "com.old.Thing"]
        let kept = CleanupPlan.deletable(names, skipping: ["com.google.Chrome", "org.mozilla.firefox"])
        #expect(kept == ["Homebrew", "com.old.Thing"])
    }

    @Test func genericBundleWordsDoNotProtectEverything() {
        // "com" or "app" are not vendor names.
        let kept = CleanupPlan.deletable(["com", "app", "Spotify"], skipping: ["com.example.app"])
        #expect(kept == ["com", "app", "Spotify"])
    }

    @Test func foldersInUseAreLeftWhole() {
        let derived = CleanupCategory.all.first { $0.id == "derived" }!
        #expect(CleanupPlan.inUse(derived, running: ["com.apple.dt.Xcode"]))
        #expect(CleanupPlan.inUse(derived, running: ["xcodebuild"]))
        #expect(!CleanupPlan.inUse(derived, running: ["com.spotify.client"]))
        let gradle = CleanupCategory.all.first { $0.id == "gradle" }!
        #expect(CleanupPlan.inUse(gradle, running: ["java"]))
        let caches = CleanupCategory.all.first { $0.id == "caches" }!
        #expect(!CleanupPlan.inUse(caches, running: ["com.apple.dt.Xcode", "java"]))
    }

    @Test func freedIsTheDropInTheCleanedFolders() {
        let before = ["a": Int64(100), "b": 50, "c": 7]
        let after = ["a": Int64(10), "b": 60, "c": 0]
        // b grew while cleaning (not cleaned); only a and c count.
        #expect(CleanupPlan.freed(before: before, after: after, cleaned: ["a", "c"]) == 97)
    }

    @Test func totalsOnlySelected() {
        let sizes = ["a": Int64(100), "b": 50, "c": 7]
        #expect(CleanupPlan.total(sizes, selected: ["a", "c"]) == 107)
    }
}
