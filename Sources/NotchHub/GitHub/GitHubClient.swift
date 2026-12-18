import Foundation
import NotchHubCore

/// Thin GitHub API client. Uses ETags for REST polling: a 304 reply is free against the rate limit.
actor GitHubClient {
    private let token: String
    private let session: URLSession
    private var etags: [String: (etag: String, body: Data)] = [:]
    private static let base = URL(string: "https://api.github.com")!

    init(token: String) {
        self.token = token
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
    }

    func inbox() async throws -> GitHubInbox {
        var request = makeRequest(Self.base.appendingPathComponent("graphql"))
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": GitHubDecoder.inboxQuery])
        let (data, _) = try await send(request)
        return try GitHubDecoder.inbox(data)
    }

    func runs(repo: String) async throws -> [WorkflowRun] {
        guard RepoName.isValid(repo) else { throw GitHubError.api("Invalid repository name") }
        let url = URL(string: "https://api.github.com/repos/\(repo)/actions/runs?per_page=15")!
        return try GitHubDecoder.runs(try await getCached(url), repo: repo)
    }

    func repos() async throws -> [GitHubDecoder.Repo] {
        var all: [GitHubDecoder.Repo] = []
        for page in 1...3 {
            let url = URL(string: "https://api.github.com/user/repos?affiliation=owner,collaborator,organization_member&sort=pushed&per_page=100&page=\(page)")!
            let batch = try GitHubDecoder.repos(try await getCached(url))
            all += batch
            if batch.count < 100 { break }
        }
        return all
    }

    /// Runs an action. GitHub's own message ("Pull Request is not mergeable") comes back as the error.
    func perform(_ action: GitHubAction) async throws {
        guard let spec = action.request, let url = URL(string: "https://api.github.com" + spec.path) else {
            throw GitHubError.api("Invalid repository name")
        }
        var request = makeRequest(url)
        request.httpMethod = spec.method
        if let body = spec.body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        // Read this request's own reply: a background refresh may run at the same time.
        let (data, response) = try await sendRaw(request)
        guard (200..<300).contains(response.statusCode) else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["message"] as? String
            if response.statusCode == 401 { throw GitHubError.unauthorized }
            throw GitHubError.api(message ?? "GitHub said no (\(response.statusCode))")
        }
    }

    /// One request, with no status handling.
    private func sendRaw(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request) } catch {
            throw GitHubError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw GitHubError.network("No HTTP response") }
        return (data, http)
    }

    private func getCached(_ url: URL) async throws -> Data {
        var request = makeRequest(url)
        if let cached = etags[url.absoluteString] { request.setValue(cached.etag, forHTTPHeaderField: "If-None-Match") }
        let (data, response) = try await send(request)
        if response.statusCode == 304, let cached = etags[url.absoluteString] { return cached.body }
        if let etag = response.value(forHTTPHeaderField: "ETag") { etags[url.absoluteString] = (etag, data) }
        return data
    }

    private func makeRequest(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("NotchHub", forHTTPHeaderField: "User-Agent")
        return request
    }

    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, http) = try await sendRaw(request)
        switch http.statusCode {
        case 200..<300, 304: return (data, http)
        case 401: throw GitHubError.unauthorized
        case 403, 429:
            if http.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0" || http.statusCode == 429 {
                let reset = http.value(forHTTPHeaderField: "X-RateLimit-Reset").flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
                throw GitHubError.rateLimited(resetAt: reset)
            }
            throw GitHubError.api("GitHub refused the request (403). The token may lack access to this repository.")
        case 404: throw GitHubError.api("Not found (404). The repository may be gone or private to you.")
        default: throw GitHubError.api("GitHub replied \(http.statusCode)")
        }
    }
}
