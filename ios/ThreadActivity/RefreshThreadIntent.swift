import ActivityKit
import AppIntents
import Foundation

struct RefreshThreadIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Refresh comments"
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
        try await ThreadRefresh.refresh()
        return .result()
    }
}

// LiveActivityIntent runs in the app process, including after a cold launch.
// Keep filters and proxy settings out of the ActivityKit payload.
struct ThreadRefresh {
    static let optionsKey = "threadActivity.refreshOptions"

    private struct SearchResult: Decodable {
        struct Hit: Decodable {
            let author: String?
            let comment_text: String?
        }

        let nbHits: Int
        let hits: [Hit]
    }

    static func refresh() async throws {
        guard let activity = ThreadActivity.activities.first else { return }
        let attributes = activity.attributes
        guard attributes.expiresAt > .now else {
            await activity.end(nil, dismissalPolicy: .immediate)
            return
        }
        guard let options = UserDefaults.standard.dictionary(forKey: optionsKey) else { return }

        let configuration = URLSessionConfiguration.ephemeral
        if let host = options["proxyHost"] as? String, let port = options["proxyPort"] as? Int {
            configuration.connectionProxyDictionary = [
                "HTTPSEnable": 1, "HTTPSProxy": host, "HTTPSPort": port,
                "HTTPEnable": 1, "HTTPProxy": host, "HTTPPort": port
            ]
        }
        configuration.timeoutIntervalForResource = 10
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        // A single date-sorted search counts nested replies too. Keep the
        // cutoff fixed across refreshes, even when older comments disappear.
        let since = Int(attributes.startedAt.timeIntervalSince1970)
        let url = URL(string: "https://hn.algolia.com/api/v1/search_by_date?tags=comment,story_\(attributes.storyID)&numericFilters=created_at_i%3E\(since)&hitsPerPage=1")!
        let checkedAt = Date()
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }

        let state = try decode(data, previous: activity.content.state, options: options, checkedAt: checkedAt)
        try Task.checkCancellation()
        guard activity.content.state.checkedAt < checkedAt else { return }
        await activity.update(attributes.content(state))
    }

    static func decode(
        _ data: Data,
        previous: ThreadActivityAttributes.ContentState,
        options: [String: Any],
        checkedAt: Date
    ) throws -> ThreadActivityAttributes.ContentState {
        let result = try JSONDecoder().decode(SearchResult.self, from: data)
        if result.nbHits == 0 && previous.newCount == 0 {
            return .init(newCount: 0, author: previous.author, preview: previous.preview, checkedAt: checkedAt)
        }

        let hit = result.hits.first
        let blocked = options["blocked"] as? [String] ?? []
        let keywords = options["keywords"] as? [String] ?? []
        let text = (hit?.comment_text ?? "")
            .replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&#x2F;", with: "/")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let hide = text.isEmpty || blocked.contains(hit?.author ?? "") ||
            keywords.contains { text.localizedCaseInsensitiveContains($0) }
        return .init(
            newCount: result.nbHits,
            author: hide ? nil : hit?.author,
            preview: hide ? nil : text,
            checkedAt: checkedAt
        )
    }
}
