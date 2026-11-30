// The app entry point: builds the shared objects once and shows the root view.
import SwiftUI

@main
struct ConfluoApp: App {
    @State private var environment = AppEnvironment.live()

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            // Debug builds only: `-ConfluoPreviewFeed` shows the feed with sample posts (no backend), for screenshots.
            if ProcessInfo.processInfo.arguments.contains("-ConfluoPreviewFeed") {
                FeedView(loadPosts: { PreviewPosts.all }, onError: { _ in })
            } else {
                RootView(environment: environment)
            }
            #else
            RootView(environment: environment)
            #endif
        }
    }
}
