import Foundation

/// Finds a video-call link in an event. Invite text comes from whoever sent it, so only
/// https links to exact, known meeting hosts are trusted (no lookalikes, credentials or ports).
public enum MeetingLinks {
    private static let exactHosts: Set<String> = ["meet.google.com", "teams.microsoft.com", "teams.live.com"]
    private static let domainHosts = ["zoom.us"]  // the domain and its subdomains (us02web.zoom.us)

    public static func isSafe(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "https",
              parts.user == nil, parts.password == nil, parts.port == nil,
              let host = parts.host?.lowercased() else { return false }
        if exactHosts.contains(host) { return true }
        return domainHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// The first safe link, looking at the event's URL field, then location, then notes.
    public static func find(url: URL?, location: String?, notes: String?) -> URL? {
        if let url, isSafe(url) { return url }
        for text in [location, notes].compactMap({ $0 }) {
            if let link = links(in: text).first(where: isSafe) { return link }
        }
        return nil
    }

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    private static func links(in text: String) -> [URL] {
        guard let detector else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, range: range).compactMap(\.url)
    }
}
