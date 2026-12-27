#if canImport(ActivityKit) && canImport(WidgetKit) && os(iOS)
import SwiftUI
import WidgetKit

@main
struct RestTimerWidgetBundle: WidgetBundle {
    var body: some Widget {
        RestTimerLiveActivity()
    }
}
#endif
