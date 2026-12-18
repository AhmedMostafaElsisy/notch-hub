import Foundation

/// Which requests the hook listener accepts. Claude Code's curl hooks always send
/// `Host: 127.0.0.1:<port>`, a JSON content type and no Origin. A web page can't do all three:
/// browsers add Origin to cross-site POSTs, can't send JSON without a preflight we never answer,
/// and DNS-rebinding pages carry their own host name.
public enum HookRequestPolicy {
    public static func allows(_ request: HTTPRequest, port: UInt16) -> Bool {
        guard request.method == "POST", request.path.hasPrefix(HookConfig.marker) else { return false }
        guard request.headers["origin"] == nil, request.headers["referer"] == nil else { return false }
        let host = request.headers["host"]?.lowercased()
        guard host == "localhost" || host == "127.0.0.1:\(port)" || host == "localhost:\(port)" else { return false }
        let type = request.headers["content-type"]?.lowercased() ?? ""
        return type.hasPrefix("application/json")
    }
}
