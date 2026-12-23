import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

struct ThreadActivityWidget: Widget {
    private typealias Context = ActivityViewContext<ThreadActivityAttributes>

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ThreadActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    countLabel(context)
                    Spacer()
                    refreshButton
                }
                details(context)
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .widgetURL(storyURL(context))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    countLabel(context)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    refreshButton
                }
                DynamicIslandExpandedRegion(.bottom) {
                    details(context)
                }
            } compactLeading: {
                Image(systemName: context.isStale ? "exclamationmark.bubble.fill" : "bubble.left.fill")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
            } compactTrailing: {
                compactCount(context)
            } minimal: {
                Image(systemName: "bubble.left.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                    .overlay {
                        compactCount(context)
                            .font(.caption2.bold())
                            .foregroundStyle(.black)
                            .padding(.horizontal, 3)
                            .padding(.bottom, 3)
                    }
            }
            .widgetURL(storyURL(context))
            .keylineTint(.orange)
        }
    }

    private func storyURL(_ context: Context) -> URL? {
        ThreadActivityAttributes.storyURL(context.attributes.storyID)
    }

    private func spokenCount(_ context: Context) -> Text {
        let count = context.state.newCount
        return count == 1 ? Text("1 new comment") : Text("\(count) new comments")
    }

    private func compactCount(_ context: Context) -> some View {
        let count = context.state.newCount
        return Text(count > 99 ? "99+" : count == 0 ? "0" : "+\(count)")
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityLabel(spokenCount(context))
    }

    private func countLabel(_ context: Context) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "bubble.left.fill").foregroundStyle(.orange)
            Text("\(context.state.newCount) new").monospacedDigit()
        }
        .font(.subheadline.bold())
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenCount(context))
    }

    private var refreshButton: some View {
        Button(intent: RefreshThreadIntent()) {
            Label("Refresh comments", systemImage: "arrow.clockwise")
                .labelStyle(.iconOnly)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
    }

    private func details(_ context: Context) -> some View {
        let state = context.state
        return VStack(alignment: .leading, spacing: 4) {
            Text(context.attributes.title)
                .privacySensitive()
                .font(.subheadline.bold())
                .lineLimit(1)
            if let preview = state.preview {
                Text("\(Text(state.author ?? "Anonymous").bold())  \(preview)")
                    .font(.footnote)
                    .lineLimit(2)
                    .privacySensitive()
            }
            HStack(spacing: 4) {
                if context.isStale {
                    Text("Out of date ·").bold()
                }
                Text("Checked \(state.checkedAt, style: .relative) ago")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
