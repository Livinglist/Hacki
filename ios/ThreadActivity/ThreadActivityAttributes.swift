import ActivityKit
import Foundation

struct ThreadActivityAttributes: ActivityAttributes {
    let storyID: Int
    let title: String
    let startedAt: Date

    static func storyURL(_ id: Int) -> URL? {
        URL(string: "hacki:///item?id=\(id)&source=liveActivity")
    }

    var expiresAt: Date { startedAt.addingTimeInterval(3600) }

    struct ContentState: Codable, Hashable {
        let newCount: Int
        let author: String?
        let preview: String?
        let checkedAt: Date

        init(newCount: Int, author: String?, preview: String?, checkedAt: Date) {
            self.newCount = newCount
            self.author = author.map { String($0.prefix(32)) }
            self.preview = preview.map { String($0.prefix(180)) }
            self.checkedAt = checkedAt
        }
    }

    func content(_ state: ContentState) -> ActivityContent<ContentState> {
        ActivityContent(state: state, staleDate: min(expiresAt, state.checkedAt.addingTimeInterval(900)))
    }
}

typealias ThreadActivity = Activity<ThreadActivityAttributes>
