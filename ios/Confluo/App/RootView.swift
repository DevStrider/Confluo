import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            PlaceholderScreen(
                title: "Feed",
                systemImage: "rectangle.stack",
                message: "Posts from Instagram and Mastodon will appear here."
            )
            .tabItem { Label("Feed", systemImage: "rectangle.stack") }

            PlaceholderScreen(
                title: "Accounts",
                systemImage: "person.2",
                message: "Connect your Instagram and Mastodon accounts here."
            )
            .tabItem { Label("Accounts", systemImage: "person.2") }

            PlaceholderScreen(
                title: "Diagnostics",
                systemImage: "waveform.path.ecg",
                message: "Network measurements will appear here."
            )
            .tabItem { Label("Diagnostics", systemImage: "waveform.path.ecg") }
        }
    }
}

private struct PlaceholderScreen: View {
    let title: String
    let systemImage: String
    let message: String

    var body: some View {
        NavigationStack {
            ContentUnavailableView(title, systemImage: systemImage, description: Text(message))
                .navigationTitle(title)
        }
    }
}

#Preview {
    RootView()
}
