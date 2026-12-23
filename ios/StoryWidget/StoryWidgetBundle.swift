import WidgetKit
import SwiftUI

@main
struct StoryWidgetBundle: WidgetBundle {
    var body: some Widget {
        StoryWidget()
        ThreadActivityWidget()
    }
}
