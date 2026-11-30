import SwiftUI

// MARK: - Common UI Components

struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct PremiumScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(.spring(response: 0.2, dampingFraction: 0.7, blendDuration: 0.1), value: configuration.isPressed)
    }
}

struct ConfigReloadPromptView: View {
    var translationCode: String
    var textConfig: TextConfiguration
    var onReload: () -> Void

    var body: some View {
        Button(action: onReload) {
            HStack(spacing: DS.Space.xs) {
                Image(systemName: "arrow.clockwise.circle.fill")
                    .font(DS.Font.footnote)
                Text("Reload with new font settings")
                    .font(DS.Font.caption.weight(.medium))
            }
            .padding(.horizontal, DS.Space.md)
            .padding(.vertical, DS.Space.sm)
        }
        .buttonStyle(PrimaryButtonStyle(cornerRadius: DS.Radius.pill))
    }
}

struct CardStyle: ViewModifier {
    let cornerRadius: CGFloat
    let shadow: DS.Shadow.Spec

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(DS.Color.bgElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .stroke(DS.Color.borderSubtle, lineWidth: 1)
                    )
                    .dsShadow(shadow)
            )
    }
}

struct PillStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, DS.Space.md)
            .padding(.vertical, DS.Space.sm)
            .background(
                Capsule(style: .continuous)
                    .fill(DS.Color.accentMuted)
            )
            .foregroundColor(DS.Color.accent)
    }
}

struct TileButtonContainerStyle: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                    .fill(isSelected ? DS.Color.accentMuted : DS.Color.bgElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                            .stroke(isSelected ? DS.Color.accent : DS.Color.borderSubtle, lineWidth: 1)
                    )
            )
    }
}

struct ToolbarChromeStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(.thinMaterial)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(DS.Color.borderSubtle)
                    .frame(height: 1)
            }
    }
}

struct HairlineDivider: ViewModifier {
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(DS.Color.divider)
                    .frame(height: 1)
            }
    }
}

extension View {
    func cardStyle(cornerRadius: CGFloat = DS.Radius.lg, shadow: DS.Shadow.Spec = DS.Shadow.md) -> some View {
        modifier(CardStyle(cornerRadius: cornerRadius, shadow: shadow))
    }

    func pillStyle() -> some View {
        modifier(PillStyle())
    }

    func tileButtonStyle(isSelected: Bool = false) -> some View {
        modifier(TileButtonContainerStyle(isSelected: isSelected))
    }

    func toolbarChromeStyle() -> some View {
        modifier(ToolbarChromeStyle())
    }

    func hairlineDivider() -> some View {
        modifier(HairlineDivider())
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = DS.Radius.md

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.Font.headline)
            .foregroundColor(DS.Color.textOnAccent)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(DS.Color.accent)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.Font.headline)
            .foregroundColor(DS.Color.accent)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                    .fill(DS.Color.bgElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                            .stroke(DS.Color.border, lineWidth: 1)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

struct IconButtonStyle: ButtonStyle {
    var tint: Color = DS.Color.textPrimary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 22, weight: .regular))
            .foregroundColor(tint)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

struct ChipButtonStyle: ButtonStyle {
    var isSelected: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.Font.subhead.weight(isSelected ? .semibold : .regular))
            .foregroundColor(isSelected ? DS.Color.textOnAccent : DS.Color.textPrimary)
            .padding(.horizontal, DS.Space.md)
            .frame(minHeight: 32)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? DS.Color.accent : DS.Color.bgElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(isSelected ? DS.Color.accent : DS.Color.borderSubtle, lineWidth: 1)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

struct CalmEmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: DS.Space.lg) {
            Image(systemName: systemImage)
                .font(.system(size: 46, weight: .regular))
                .symbolRenderingMode(.hierarchical)
                .foregroundColor(DS.Color.accent)
                .frame(width: 80, height: 80)
                .background(
                    Circle()
                        .fill(DS.Color.accentMuted)
                )

            VStack(spacing: DS.Space.sm) {
                Text(title)
                    .font(DS.Font.title)
                    .foregroundColor(DS.Color.textPrimary)
                    .multilineTextAlignment(.center)

                Text(message)
                    .font(DS.Font.subhead)
                    .foregroundColor(DS.Color.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
            }

            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .padding(.horizontal, DS.Space.xl)
                        .padding(.vertical, DS.Space.md)
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(DS.Space.xxl)
        .frame(maxWidth: 360)
    }
}

struct BrandedLoadingView: View {
    @State private var activeDot = 0

    var body: some View {
        VStack(spacing: DS.Space.xl) {
            Image("CanvasBibleLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 82, height: 82)
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))

            HStack(spacing: DS.Space.sm) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(index == activeDot ? DS.Color.accent : DS.Color.textTertiary.opacity(0.35))
                        .frame(width: 7, height: 7)
                        .scaleEffect(index == activeDot ? 1.25 : 1)
                }
            }
        }
        .padding(DS.Space.xxl)
        .cardStyle(shadow: DS.Shadow.lg)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: false)) {
                activeDot = 2
            }
        }
    }
}

struct CalmSectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text(title)
                .font(DS.Font.headline)
                .foregroundColor(DS.Color.textPrimary)
            if let subtitle {
                Text(subtitle)
                    .font(DS.Font.caption)
                    .foregroundColor(DS.Color.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
