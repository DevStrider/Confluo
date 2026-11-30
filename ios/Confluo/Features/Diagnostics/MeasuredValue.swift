// A small "label value" pair for a measurement; VoiceOver reads a missing value as "not measured".
import SwiftUI

struct MeasuredValue: View {
    let label: String
    /// Already formatted by DiagnosticsFormat ("412 ms", "reused", "—").
    let value: String

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .foregroundStyle(.secondary)
            Text(value)
                .monospacedDigit()
        }
        .font(.caption)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(DiagnosticsFormat.accessibilityValue(value))")
    }
}
