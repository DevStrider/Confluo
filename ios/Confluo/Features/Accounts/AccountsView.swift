// The Accounts tab: one row per platform with Connect / Reconnect / Disconnect, and "Sign out this device".
import SwiftUI

struct AccountsView: View {
    @Bindable var model: AccountsModel
    let session: SessionModel

    @State private var pendingDisconnect: Platform?
    @State private var confirmingSignOut = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Platform.allCases) { platform in
                        AccountRow(
                            platform: platform,
                            account: model.account(for: platform),
                            isBusy: model.busyPlatform == platform,
                            onConnect: { Task { await model.connect(platform) } },
                            onDisconnect: { pendingDisconnect = platform }
                        )
                    }
                } header: {
                    Text("Platforms")
                } footer: {
                    Text("You log in on Instagram's and Mastodon's own pages. Confluo never sees your password.")
                }

                if let notice = model.notice {
                    Section {
                        Label(notice, systemImage: "info.circle")
                    }
                }

                Section {
                    Button("Sign Out This Device", role: .destructive) { confirmingSignOut = true }
                } footer: {
                    Text("Ends this device's session. You will need a new pairing code to use Confluo again.")
                }
            }
            .navigationTitle("Accounts")
            .task { await model.load() }
            .refreshable { await model.load() }
            .confirmationDialog(
                "Disconnect \(pendingDisconnect?.displayName ?? "")?",
                isPresented: Binding(get: { pendingDisconnect != nil }, set: { if !$0 { pendingDisconnect = nil } }),
                titleVisibility: .visible,
                presenting: pendingDisconnect
            ) { platform in
                Button("Disconnect \(platform.displayName)", role: .destructive) {
                    Task { await model.disconnect(platform) }
                }
            } message: { platform in
                Text("Its posts will be removed from Confluo. You can connect again at any time.")
            }
            .confirmationDialog("Sign out this device?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
                Button("Sign Out", role: .destructive) { Task { await session.signOut() } }
            }
            .alert(
                "Couldn't complete that",
                isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.errorMessage ?? "")
            }
        }
    }
}

/// One platform: logo, handle, sync status and the action that fits its state.
private struct AccountRow: View {
    let platform: Platform
    let account: Account?
    let isBusy: Bool
    let onConnect: () -> Void
    let onDisconnect: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            PlatformLogo(platform, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(platform.displayName).font(.headline)
                if let account {
                    Text(account.handle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    status(of: account)
                } else {
                    Text("Not connected")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            action
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func status(of account: Account) -> some View {
        if account.status == .reauthRequired {
            Label("Needs reconnect", systemImage: "exclamationmark.triangle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
        } else if let lastSynced = account.lastSyncedAt {
            Text("Last synced \(lastSynced, format: .relative(presentation: .named))")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Text("Not synced yet")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var action: some View {
        if isBusy {
            ProgressView()
        } else if let account {
            Menu {
                Button("Reconnect", systemImage: "arrow.triangle.2.circlepath", action: onConnect)
                Button("Disconnect", systemImage: "minus.circle", role: .destructive, action: onDisconnect)
            } label: {
                if account.status == .reauthRequired {
                    Text("Reconnect")
                } else {
                    Image(systemName: "ellipsis.circle")
                        .imageScale(.large)
                        .accessibilityLabel("Manage \(platform.displayName)")
                }
            }
            .buttonStyle(.bordered)
            .tint(account.status == .reauthRequired ? .orange : .secondary)
        } else {
            Button("Connect", action: onConnect)
                .buttonStyle(.borderedProminent)
                .tint(PlatformStyle.accent(for: platform))
        }
    }
}
