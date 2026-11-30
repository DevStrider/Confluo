// The Feed tab: posts as cards, newest first, with pull to refresh, infinite scroll, filters and banners.
import SwiftUI

struct FeedView: View {
    let model: FeedModel

    @State private var playback = PlaybackCoordinator()
    @State private var showsFilters = false

    var body: some View {
        NavigationStack {
            ScrollView {
                // Re-renders every minute so "5m" becomes "6m".
                TimelineView(.everyMinute) { context in
                    LazyVStack(spacing: 12) {
                        ForEach(model.posts) { post in
                            PostCard(post: post, now: context.date)
                                .task { await model.loadMoreIfNeeded(current: post) }
                        }
                        if model.isLoadingMore {
                            ProgressView().padding()
                        }
                    }
                    .padding()
                }
            }
            .background(Color(.systemGroupedBackground))
            .overlay { if model.posts.isEmpty { emptyState } }
            .safeAreaInset(edge: .top) {
                if let banner = model.banner {
                    FeedBannerView(banner: banner,
                                   onRetry: { Task { await model.reload() } },
                                   onDismiss: { model.dismissBanner() })
                }
            }
            .animation(.default, value: model.banner)
            .navigationTitle("Feed")
            .navigationDestination(for: Post.self) { PostDetailView(post: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    FilterButton(activeCount: model.filters.activeCount) { showsFilters = true }
                }
            }
            .sheet(isPresented: $showsFilters) { FiltersView(model: model) }
            // Only the first time: switching tabs must not jump back to page 1.
            .task { if !model.hasLoaded { await model.reload() } }
            .refreshable { await model.refresh() }
            // "Up to date" is good news, so it hides itself after a moment.
            .task(id: model.banner) {
                guard model.banner == .upToDate else { return }
                do {
                    try await Task.sleep(for: .seconds(2))
                    model.dismissBanner()
                } catch {
                    // The banner changed (or the view went away) first: leave it alone.
                }
            }
        }
        .environment(playback)
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.isLoading {
            ProgressView()
        } else if model.hasLoaded && model.filters.activeCount > 0 {
            ContentUnavailableView {
                Label("No matching posts", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("No stored posts match these filters.")
            } actions: {
                Button("Clear Filters") { Task { await model.apply(FiltersState()) } }
            }
        } else if model.hasLoaded {
            ContentUnavailableView("No posts yet", systemImage: "rectangle.stack",
                                   description: Text("Connect an account in the Accounts tab, then pull down to refresh."))
        } else if model.banner != nil {
            ContentUnavailableView("Couldn't load the feed", systemImage: "wifi.exclamationmark",
                                   description: Text("Tap Retry or pull down to try again."))
        }
    }
}

#if DEBUG
#Preview("Feed") {
    FeedView(model: FeedModel(api: PreviewFeedAPI(), onUnauthorized: {}))
}

#Preview("Feed – dark, large text") {
    FeedView(model: FeedModel(api: PreviewFeedAPI(), onUnauthorized: {}))
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.xxxLarge)
}
#endif
