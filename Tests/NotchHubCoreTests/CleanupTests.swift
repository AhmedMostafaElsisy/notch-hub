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

    @Test func totalsOnlySelected() {
        let sizes = ["a": Int64(100), "b": 50, "c": 7]
        #expect(CleanupPlan.total(sizes, selected: ["a", "c"]) == 107)
    }
}
