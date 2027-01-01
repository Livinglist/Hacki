import Foundation
import WidgetKit

struct StoryTimelineProvider: AppIntentTimelineProvider {
    func snapshot(for configuration: SelectStoryTypeIntent, in context: Context) async -> StoryEntry {
        let stories = await StoryRepository.shared.fetchStories(
            from: configuration.source.storyType,
            limit: context.family.storyCount
        )
        let cache = StoryCache(source: configuration.source, limit: context.family.storyCount)
        let snapshot = cache.resolve(stories)
        return StoryEntry(
            date: .now,
            stories: snapshot?.stories ?? [],
            fetchedAt: snapshot?.fetchedAt,
            source: configuration.source
        )
    }

    func placeholder(in context: Context) -> StoryEntry {
        let stories = (1...context.family.storyCount).map { id in
            Story(
                id: id,
                title: "This is a placeholder story",
                text: "text",
                url: "",
                type: "story",
                by: "Hacki",
                score: 100,
                descendants: 24,
                time: Int(Date().timeIntervalSince1970)
            )
        }
        return StoryEntry(date: .now, stories: stories, fetchedAt: .now, source: .top)
    }

    func timeline(for configuration: SelectStoryTypeIntent, in context: Context) async -> Timeline<StoryEntry> {
        let entry = await snapshot(for: configuration, in: context)
        return Timeline(entries: [entry], policy: .atEnd)
    }
}

struct StoryCache {
    struct Snapshot: Codable {
        let stories: [Story]
        let fetchedAt: Date
    }

    let source: StorySource
    let limit: Int

    func resolve(_ stories: [Story]) -> Snapshot? {
        if stories.count < limit, let previous = bestSnapshot(), previous.stories.count > stories.count {
            return previous
        }
        guard !stories.isEmpty else { return nil }

        let snapshot = Snapshot(stories: stories, fetchedAt: .now)
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: file(for: limit), options: .atomic)
        } catch {
            // A cache write failure should not prevent the fresh stories from appearing.
            print("Unable to cache widget stories: \(error)")
        }
        return snapshot
    }

    private func file(for count: Int) -> URL {
        URL.cachesDirectory.appending(path: "stories-\(source.cacheKey)-\(count).json")
    }

    // A larger widget can supply a smaller one offline, and a small refresh
    // must never overwrite the only full list available to a larger widget.
    private func bestSnapshot() -> Snapshot? {
        let counts = Set(WidgetFamily.storyFamilies.map(\.storyCount))
        return counts.compactMap { count -> Snapshot? in
            guard let data = try? Data(contentsOf: file(for: count)),
                  let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return nil }
            return Snapshot(stories: Array(snapshot.stories.prefix(limit)), fetchedAt: snapshot.fetchedAt)
        }.max { ($0.stories.count, $0.fetchedAt) < ($1.stories.count, $1.fetchedAt) }
    }
}
