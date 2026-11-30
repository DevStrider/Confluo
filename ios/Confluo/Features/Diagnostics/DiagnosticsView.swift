// The Diagnostics tab: measured backend→platform runs, database facts, and the app's own request timings.
import SwiftUI

struct DiagnosticsView: View {
    let model: DiagnosticsModel

    var body: some View {
        NavigationStack {
            List {
                if let message = model.bannerMessage {
                    Section {
                        Label(message, systemImage: "wifi.exclamationmark")
                            .foregroundStyle(.orange)
                        if model.server != nil {
                            Text("Showing the last data that loaded.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if let server = model.server {
                    Section {
                        ForEach(server.platforms, id: \.platform) { platform in
                            PlatformHeaderRow(platform: platform, now: server.serverTime)
                            ForEach(Array(platform.recentRuns.enumerated()), id: \.offset) { _, run in
                                RefreshRunRow(run: run, now: server.serverTime)
                            }
                        }
                    } header: {
                        Text("Backend → Platforms")
                    } footer: {
                        Text("Recorded by the server during each refresh: the last 5 runs per platform.")
                    }

                    DatabaseSection(db: server.db)
                } else if model.isLoading {
                    Section { ProgressView().frame(maxWidth: .infinity) }
                }

                Section {
                    if model.client.isEmpty {
                        Text("No requests yet.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.client) { RequestMetricRow(metric: $0) }
                } header: {
                    Text("App → Backend")
                } footer: {
                    Text("Measured by iOS for this app's last 20 requests. “—” means iOS reported no value; "
                        + "“reused” means an open connection was reused, so there was no DNS, connect or TLS step.")
                }
            }
            .navigationTitle("Diagnostics")
            .task { await model.load() }
            .refreshable { await model.load() }
        }
    }
}

/// A platform's name, connection state and last successful sync, above its runs.
private struct PlatformHeaderRow: View {
    let platform: PlatformDiagnostics
    let now: Date

    var body: some View {
        HStack(spacing: 12) {
            PlatformLogo(platform.platform)
            VStack(alignment: .leading, spacing: 2) {
                Text(platform.platform.displayName)
                    .font(.headline)
                Text(connectionText)
                    .font(.caption)
                    .foregroundStyle(platform.status == .reauthRequired ? Color.red : Color.secondary)
            }
            Spacer()
            MeasuredValue(label: "Last sync", value: DiagnosticsFormat.relative(platform.lastSyncedAt, now: now))
        }
        .accessibilityElement(children: .combine)
    }

    private var connectionText: String {
        guard platform.connected else { return "Not connected" }
        let state = platform.status == .reauthRequired ? "Login expired" : "Connected"
        return platform.recentRuns.isEmpty ? "\(state) · no refreshes yet" : state
    }
}

/// Totals counted by the database, plus how SQLite is configured.
private struct DatabaseSection: View {
    let db: DatabaseInfo

    var body: some View {
        Section("Database") {
            LabeledContent("Total posts", value: "\(db.totalPosts)")
            ForEach(Platform.allCases) { platform in
                let count = db.postsByPlatform[platform.rawValue].map(String.init) ?? DiagnosticsFormat.dash
                LabeledContent(platform.displayName, value: count)
                    .accessibilityValue(DiagnosticsFormat.accessibilityValue(count))
            }
            LabeledContent("Journal mode", value: db.journalMode.uppercased())
            LabeledContent("Foreign keys", value: db.foreignKeys ? "On" : "Off")
        }
    }
}
