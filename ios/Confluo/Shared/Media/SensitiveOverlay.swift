// Blurs sensitive media behind "Sensitive content · Tap to show" until the user taps.
import SwiftUI

struct SensitiveOverlay: ViewModifier {
    let isHidden: Bool
    let onReveal: () -> Void

    func body(content: Content) -> some View {
        content
            .blur(radius: isHidden ? 40 : 0, opaque: true)
            .allowsHitTesting(!isHidden)
            .accessibilityHidden(isHidden)
            .overlay {
                if isHidden {
                    Button(action: onReveal) {
                        VStack(spacing: 6) {
                            Image(systemName: "eye.slash.fill").font(.title2)
                            Text("Sensitive content · Tap to show")
                                .font(.subheadline.weight(.semibold))
                                .multilineTextAlignment(.center)
                        }
                        .foregroundStyle(.white)
                        .padding()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

extension View {
    func sensitiveOverlay(isHidden: Bool, onReveal: @escaping () -> Void) -> some View {
        modifier(SensitiveOverlay(isHidden: isHidden, onReveal: onReveal))
    }
}
