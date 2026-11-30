// The app entry point: builds the shared objects once and shows the root view.
import SwiftUI

@main
struct ConfluoApp: App {
    @State private var environment = AppEnvironment.live()

    var body: some Scene {
        WindowGroup {
            RootView(environment: environment)
        }
    }
}
