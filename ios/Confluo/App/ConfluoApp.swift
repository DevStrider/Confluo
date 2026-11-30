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
                FeedView(model: FeedModel.preview)
            } else {
                RootView(environment: environment)
            }
            #else
            RootView(environment: environment)
            #endif
        }
    }
}
