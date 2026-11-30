// One recorded backend→platform fetch: endpoint, outcome, status, latency, size, retries, post counts, error.
import SwiftUI

struct RefreshRunRow: View {
    let run: RefreshRun
    /// The server's clock, so "2 minutes ago" is right even if the phone's clock is off.
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Label(run.outcome.title, systemImage: run.outcome.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(run.outcome.color)
                Spacer()
                Text(DiagnosticsFormat.relative(run.startedAt, now: now))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(run.endpoint)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(2)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow {
                    MeasuredValue(label: "HTTP", value: DiagnosticsFormat.status(run.httpStatus))
                    MeasuredValue(label: "Latency", value: DiagnosticsFormat.ms(run.latencyMs.map(Double.init)))
                    MeasuredValue(label: "Size", value: DiagnosticsFormat.bytes(run.responseBytes))
                }
            }

            Text("Fetched \(run.fetched) · Inserted \(run.inserted) · Updated \(run.updated) · Skipped \(run.skipped)")
                .font(.caption)
                .monospacedDigit()

            if let attempts = DiagnosticsFormat.attempts(run.attempts) {
                Label(attempts, systemImage: "arrow.clockwise")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            if let error = run.error {
                Text(error.message)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// How each outcome looks: a word, an SF Symbol and a colour (never colour alone).
extension RefreshOutcome {
    var title: String {
        switch self {
        case .success: "Success"
        case .partial: "Partial"
        case .error: "Error"
        case .skipped: "Skipped"
        }
    }

    var symbol: String {
        switch self {
        case .success: "checkmark.circle.fill"
        case .partial: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        case .skipped: "minus.circle"
        }
    }

    var color: Color {
        switch self {
        case .success: .green
        case .partial: .orange
        case .error: .red
        case .skipped: .secondary
        }
    }
}
