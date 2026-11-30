// One app→backend request in Diagnostics: status, total time, the DNS/connect/TLS/TTFB breakdown, size, protocol.
import SwiftUI

struct RequestMetricRow: View {
    let metric: RequestMetric

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(metric.method) \(metric.path)")
                    .font(.subheadline.monospaced())
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Text(DiagnosticsFormat.ms(metric.totalMs))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .accessibilityLabel("Total: \(DiagnosticsFormat.accessibilityValue(DiagnosticsFormat.ms(metric.totalMs)))")
            }

            statusLine

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow {
                    MeasuredValue(label: "DNS", value: DiagnosticsFormat.timing(metric.dns))
                    MeasuredValue(label: "Connect", value: DiagnosticsFormat.timing(metric.connect))
                    MeasuredValue(label: "TLS", value: DiagnosticsFormat.timing(metric.tls))
                }
                GridRow {
                    MeasuredValue(label: "TTFB", value: DiagnosticsFormat.ms(metric.ttfbMs))
                    MeasuredValue(label: "Size", value: DiagnosticsFormat.bytes(metric.bytes))
                    MeasuredValue(label: "Protocol", value: DiagnosticsFormat.text(metric.protocolName))
                }
            }

            if let note = DiagnosticsFormat.transactions(metric.transactionCount) {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    /// The HTTP status, or the error for a request that got no response.
    @ViewBuilder
    private var statusLine: some View {
        if let status = metric.status {
            Label("HTTP \(status)", systemImage: (200..<300).contains(status) ? "checkmark.circle" : "exclamationmark.circle")
                .font(.caption)
                .foregroundStyle((200..<300).contains(status) ? Color.green : Color.red)
        } else {
            Label(metric.error ?? "No response", systemImage: "xmark.octagon")
                .font(.caption)
                .foregroundStyle(.red)
        }
    }
}
