// The app's root: the Pairing screen until a session exists, then the Feed / Accounts / Diagnostics tabs.
import SwiftUI

struct RootView: View {
    let environment: AppEnvironment

    var body: some View {
        Group {
            switch environment.session.state {
            case .unpaired:
                PairingView(session: environment.session, serverHost: AppConfig.apiBaseURL.host() ?? "")
            case .paired:
                MainTabView(environment: environment)
            }
        }
        .animation(.default, value: environment.session.state)
    }
}

/// The three tabs shown once the device is paired.
private struct MainTabView: View {
    let environment: AppEnvironment

    var body: some View {
        TabView {
            FeedView(
                loadPosts: { [api = environment.api] in try await api.feed(FeedQuery(), cursor: nil).posts },
                onError: { [session = environment.session] in session.handle($0) }
            )
            .tabItem { Label("Feed", systemImage: "rectangle.stack") }

            AccountsView(model: environment.accounts, session: environment.session)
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

/// A tab that has not been built yet.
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
