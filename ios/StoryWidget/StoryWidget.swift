import AppIntents
import SwiftUI
import WidgetKit

struct StoryWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: StoryEntry

    private var palette: StoryWidgetTheme.Palette? {
        colorScheme == .dark ? entry.theme?.dark : entry.theme?.light
    }

    private var metadataColor: Color {
        palette.map { Color(argb: $0.metadata) } ?? .secondary
    }

    private func font(_ size: CGFloat, bold: Bool = false) -> Font {
        StoryWidgetTheme.textFont(for: palette?.font, size: size, bold: bold)
    }

    var body: some View {
        Group {
            if let story = entry.stories.first {
                VStack(spacing: 3) {
                    switch family {
                    case .accessoryRectangular:
                        accessory(story)
                    case .systemSmall:
                        small(story)
                    default:
                        storyList
                    }
                    footer
                }
                .widgetURL(family.storyCount == 1 ? story.deepLink : nil)
            } else {
                Text(Story.errorPlaceholder.title.orEmpty)
                    .font(font(13))
            }
        }
        .foregroundStyle(palette.map { Color(argb: $0.title) } ?? .primary)
        .containerBackground(for: .widget) {
            palette.map { Color(argb: $0.background) } ?? Color(uiColor: .secondarySystemBackground)
        }
    }

    private var storyList: some View {
        VStack(spacing: 0) {
            ForEach(entry.stories) { story in
                if story.id != entry.stories.first?.id { Divider() }
                Link(destination: story.deepLink) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(story.title.orEmpty)
                            .font(font(family == .systemMedium ? 15 : 16, bold: true))
                            .lineLimit(family == .systemMedium ? 1 : 2)
                            .minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(story.metadata)
                            .font(font(10))
                            .foregroundStyle(metadataColor)
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 3) {
            Text(StorySource.caseDisplayRepresentations[entry.source]?.title ?? "Top")
                .textCase(.uppercase)
            Spacer(minLength: 0)
            if let fetchedAt = entry.fetchedAt {
                Image(systemName: "arrow.clockwise")
                Text(fetchedAt, format: .dateTime.month(.abbreviated).day().hour().minute())
                    .accessibilityLabel("Last fetched \(fetchedAt.formatted())")
            }
        }
        .font(font(family.storyCount == 1 ? 9 : 10))
        .foregroundStyle(metadataColor)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .layoutPriority(2)
    }

    private func accessory(_ story: Story) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(story.shortMetadata)
                .lineLimit(1)
                .font(font(12))
                .foregroundStyle(metadataColor)
            Text(story.title.orEmpty)
                .font(font(14, bold: true))
                .minimumScaleFactor(0.9)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            Spacer(minLength: 0)
        }
    }

    private func small(_ story: Story) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(story.title.orEmpty)
                .font(font(16))
                .lineLimit(3)
                .minimumScaleFactor(0.9)
                .layoutPriority(1)
            if let text = story.text, text.isNotEmpty {
                Text(text.replacingOccurrences(of: "\n", with: " "))
                    .font(font(12))
                    .lineLimit(3)
                    .foregroundStyle(metadataColor)
            }
            Spacer(minLength: 0)
            if let url = story.readableUrl {
                Text(url)
                    .font(font(8))
                    .lineLimit(1)
                    .foregroundStyle(palette.map { Color(argb: $0.body) } ?? .secondary)
            }
            Divider()
            Text(story.metadata)
                .font(font(showsBackground ? 10 : 8))
                .lineLimit(2)
                .foregroundStyle(metadataColor)
                .padding(.top, showsBackground ? 2 : 0)
        }
        .padding(showsBackground ? 0 : 8)
    }
}

private extension Story {
    var deepLink: URL {
        URL(string: "hacki:///item?id=\(id)")!
    }
}

struct StoryWidget: Widget {
    let kind: String = "StoryWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectStoryTypeIntent.self,
            provider: StoryTimelineProvider()
        ) { entry in
            StoryWidgetView(entry: entry)
        }
        .supportedFamilies(WidgetFamily.storyFamilies)
        .configurationDisplayName("Stories on Hacker News")
        .description("See the latest stories from your selected category.")
    }
}
