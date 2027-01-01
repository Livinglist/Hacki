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
            ids = try page.select("#hnmain tr.athing[id]:not(.comtr)").compactMap { Int($0.id()) }
        }
        var seen = Set<Int>()
        return ids.filter { $0 > 0 && seen.insert($0).inserted }
    }
}
