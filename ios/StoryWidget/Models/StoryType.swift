import Foundation
import SwiftSoup

/// A widget feed backed by the Firebase API or a Hacker News list page.
enum StoryType {
    case api(String)
    case web(String)

    var url: String {
        switch self {
        case .api(let endpoint): return "https://hacker-news.firebaseio.com/v0/\(endpoint).json"
        case .web(let path): return "https://news.ycombinator.com/\(path)"
        }
    }

    func storyIDs(from data: Data) throws -> [Int] {
        let ids: [Int]
        switch self {
        case .api:
            ids = try JSONDecoder().decode([Int].self, from: data)
        case .web:
            let page = try SwiftSoup.parse(String(decoding: data, as: UTF8.self))
            func matchingIDs(_ selector: String) throws -> [Int] {
                try page.select(selector).compactMap { Int($0.id()) }
            }

            // SwiftSoup may reject a selector supported by the app's HTML parser.
            let fallback = "#hnmain tr.athing[id]:not(.comtr)"
            let defaults = UserDefaults(suiteName: "group.com.jiaqi.hacki")
            if let selector = defaults?.string(forKey: "storyWidgetSelector"),
               !selector.isEmpty, selector != fallback,
               let matches = try? matchingIDs(selector), matches.contains(where: { $0 > 0 }) {
                ids = matches
            } else {
                ids = try matchingIDs(fallback)
            }
        }
        var seen = Set<Int>()
        return ids.filter { $0 > 0 && seen.insert($0).inserted }
    }
}
