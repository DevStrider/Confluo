// The Feed toolbar's Filters button, with a badge counting the active filters.
import SwiftUI

struct FilterButton: View {
    let activeCount: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: activeCount > 0
                  ? "line.3.horizontal.decrease.circle.fill"
                  : "line.3.horizontal.decrease.circle")
                .overlay(alignment: .topTrailing) {
                    if activeCount > 0 {
                        Text(activeCount, format: .number)
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .background(Capsule().fill(.red))
                            .offset(x: 8, y: -8)
                    }
                }
        }
        .accessibilityLabel("Filters")
        .accessibilityValue(activeCount == 0 ? "None active" : "\(activeCount) active")
    }
}
