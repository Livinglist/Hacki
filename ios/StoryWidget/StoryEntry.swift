import Foundation
import WidgetKit

struct StoryEntry: TimelineEntry {
    let date: Date
    let stories: [Story]
    let fetchedAt: Date?
    let source: StorySource
    let theme = StoryWidgetTheme.load()
}

extension WidgetFamily {
    private static let storySizes: [(family: WidgetFamily, count: Int)] = {
        var sizes: [(WidgetFamily, Int)] = [
            (.systemSmall, 1),
            (.systemMedium, 3),
            (.systemLarge, 6),
            (.accessoryRectangular, 1)
        ]
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            sizes.append((.systemExtraLargePortrait, 10))
        }
        #endif
        return sizes
    }()

    static var storyFamilies: [WidgetFamily] {
        storySizes.map(\.family)
    }

    var storyCount: Int {
        Self.storySizes.first { $0.family == self }?.count ?? 1
    }
}
