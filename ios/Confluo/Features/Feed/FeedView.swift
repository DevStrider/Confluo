// The Feed tab: the stored posts as cards, newest first. (Refresh, paging and filters arrive with FeedModel in Task 18.)
import SwiftUI

struct FeedView: View {
    /// Loads the first page of stored posts (GET /api/feed).
    let loadPosts: () async throws -> [Post]
    /// Lets the session react to a 401.
    let onError: (APIError) -> Void

    private enum LoadState: Equatable {
        case loading, loaded, failed(String)
    }

    @State private var posts: [Post] = []
    @State private var loadState = LoadState.loading
    @State private var playback = PlaybackCoordinator()

    var body: some View {
        NavigationStack {
            ScrollView {
                // Re-renders every minute so "5m" becomes "6m".
                TimelineView(.everyMinute) { context in
                    LazyVStack(spacing: 12) {
                        ForEach(posts) { post in
                            PostCard(post: post, now: context.date)
                        }
                    }
                    .padding()
                }
            }
            .background(Color(.systemGroupedBackground))
            .overlay { if posts.isEmpty { emptyState } }
            .navigationTitle("Feed")
            .navigationDestination(for: Post.self) { PostDetailView(post: $0) }
            .task { await load() }
            .refreshable { await load() }
        }
        .environment(playback)
    }

    @ViewBuilder
    private var emptyState: some View {
        switch loadState {
        case .loading:
            ProgressView()
        case .loaded:
            ContentUnavailableView("No posts yet", systemImage: "rectangle.stack",
                                   description: Text("Connect an account in the Accounts tab to see posts here."))
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn't load the feed", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { Task { await load() } }
            }
        }
    }

    private func load() async {
        do {
            posts = try await loadPosts()
            loadState = .loaded
        } catch let error as APIError {
            onError(error)
            loadState = .failed(error.userMessage)
        } catch is CancellationError {
            return
        } catch {
            loadState = .failed("Something went wrong. Please try again.")
        }
    }
}

#if DEBUG
#Preview("Feed") {
    FeedView(loadPosts: { PreviewPosts.all }, onError: { _ in })
}

#Preview("Feed – dark, large text") {
    FeedView(loadPosts: { PreviewPosts.all }, onError: { _ in })
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.xxxLarge)
}
#endif
