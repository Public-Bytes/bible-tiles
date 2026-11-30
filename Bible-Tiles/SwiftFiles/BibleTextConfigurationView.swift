import SwiftUI

// MARK: - TextConfigurationView and Subviews

struct TextConfigurationView: View {
    @Binding var textConfig: TextConfiguration
    @Binding var isShowing: Bool

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: DS.Space.lg) {
                LayoutOptionsView(textConfig: $textConfig)
                TextOptionsView(textConfig: $textConfig)
                BookOptionsView(textConfig: $textConfig)
            }
            .padding(DS.Space.lg)
        }
        .background(DS.Color.bg)
        }
    }

struct LayoutOptionsView: View {
    @Binding var textConfig: TextConfiguration
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                CalmSectionHeader(title: "Guide Lines")
                HStack(spacing: 12) {
                    ForEach(TextConfiguration.GuideLineType.allCases, id: \.rawValue) { type in
                        GuideLineButton(type: type, selectedType: textConfig.guideLines) {
                            withAnimation { textConfig.guideLines = type }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            Divider().padding(.vertical, 8)
            VStack(alignment: .leading, spacing: 12) {
                CalmSectionHeader(title: "Verse Layout")
                Picker("Canvas Layout", selection: $textConfig.canvasMovement) {
                    ForEach(CanvasMovement.allCases.filter { $0 != .free }, id: \.self) { movement in
                        Label {
                            Text(movement.rawValue.capitalized)
                        } icon: {
                            switch movement {
                            case .left:
                                Image(systemName: "arrow.left.to.line")
                            case .free:
                                Image(systemName: "arrow.left.and.right")
                            case .right:
                                Image(systemName: "arrow.right.to.line")
                            }
                        }
                        .tag(movement)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 4)
            }
        }
        .padding(DS.Space.lg)
        .background(DS.Color.bgElevated)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                .stroke(DS.Color.borderSubtle, lineWidth: 1)
        )
        .dsShadow(DS.Shadow.sm)

    }
}

struct TextOptionsView: View {
    @Binding var textConfig: TextConfiguration
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                CalmSectionHeader(title: "Verse Numbers")
                HStack {
                    Text("Show Verse Numbers")
                        .font(.subheadline)
                        .foregroundColor(Color.canvasPrimaryText)
                    Spacer()
                    Toggle("", isOn: $textConfig.showVerseNumbers)
                        .labelsHidden()
                        .toggleStyle(SwitchToggleStyle(tint: DS.Color.accent))
                }
                .padding(.horizontal, 4)
            }
            Divider().padding(.vertical, 8)
            
            VStack(alignment: .leading, spacing: 12) {
                CalmSectionHeader(title: "Font Size")
                HStack(spacing: 20) {
                    Button(action: {
                        if textConfig.fontSize.rawValue > TextConfiguration.FontSize.tiny.rawValue {
                            textConfig.fontSize = TextConfiguration.FontSize(rawValue: textConfig.fontSize.rawValue - 1) ?? .tiny
                        }
                    }) {
                        Text("a")
                            .font(.system(size: 16))
                            .foregroundColor(textConfig.fontSize == .tiny ? DS.Color.textTertiary : DS.Color.accent)
                            .frame(width: 40, height: 40)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(textConfig.fontSize == .tiny ? DS.Color.bg : DS.Color.accent.opacity(0.1))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(textConfig.fontSize == .tiny ? DS.Color.textTertiary.opacity(0.3) : DS.Color.accent, lineWidth: 1)
                            )
                    }
                    .disabled(textConfig.fontSize == .tiny)
                    
                    Button(action: {
                        if textConfig.fontSize.rawValue < TextConfiguration.FontSize.large.rawValue {
                            textConfig.fontSize = TextConfiguration.FontSize(rawValue: textConfig.fontSize.rawValue + 1) ?? .large
                        }
                    }) {
                        Text("A")
                            .font(.system(size: 22))
                            .foregroundColor(textConfig.fontSize == .large ? DS.Color.textTertiary : DS.Color.accent)
                            .frame(width: 40, height: 40)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(textConfig.fontSize == .large ? DS.Color.bg : DS.Color.accent.opacity(0.1))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(textConfig.fontSize == .large ? DS.Color.textTertiary.opacity(0.3) : DS.Color.accent, lineWidth: 1)
                            )
                    }
                    .disabled(textConfig.fontSize == .large)
                    
                    Spacer()
                    
                    Text(textConfig.fontSize.displayName)
                        .font(.subheadline)
                        .foregroundColor(Color.canvasSecondaryText)
                }
                .padding(.horizontal, 4)
            }
            Divider().padding(.vertical, 8)
            
            VStack(alignment: .leading, spacing: 12) {
                CalmSectionHeader(title: "Font Family")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(TextConfiguration.FontFamily.allCases) { family in
                            FontFamilyButton(family: family, isSelected: textConfig.fontFamily == family) {
                                textConfig.fontFamily = family
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            Divider().padding(.vertical, 8)
            VStack(alignment: .leading, spacing: 12) {
                CalmSectionHeader(title: "Text Formatting")
                HStack {
                    Text("Red Letter Text")
                        .font(.subheadline)
                        .foregroundColor(Color.canvasPrimaryText)
                    Spacer()
                    Toggle("", isOn: $textConfig.redLetterText)
                        .labelsHidden()
                        .toggleStyle(SwitchToggleStyle(tint: DS.Color.accent))
                }
                .padding(.horizontal, 4)
                Text("Show verses with Jesus's words in red")
                    .font(.caption)
                    .foregroundColor(Color.canvasSecondaryText)
                    .padding(.horizontal, 4)
            }
        }
        .padding(DS.Space.lg)
        .background(DS.Color.bgElevated)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                .stroke(DS.Color.borderSubtle, lineWidth: 1)
        )
        .dsShadow(DS.Shadow.sm)
    }
}

struct BookOptionsView: View {
    @Binding var textConfig: TextConfiguration
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                CalmSectionHeader(title: "Book View Style")
                VStack(spacing: 16) {
                    BookStyleOption(
                        title: "Organized View",
                        description: "Books grouped by category (Law, History, etc.)",
                        systemImage: "folder.fill",
                        isSelected: textConfig.organizedBooks
                    ) { withAnimation { textConfig.organizedBooks = true } }
                    BookStyleOption(
                        title: "Simple List",
                        description: "Traditional flat list of all books",
                        systemImage: "list.bullet",
                        isSelected: !textConfig.organizedBooks
                    ) { withAnimation { textConfig.organizedBooks = false } }
                }
            }
        }
        .padding(DS.Space.lg)
        .background(DS.Color.bgElevated)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                .stroke(DS.Color.borderSubtle, lineWidth: 1)
        )
        .dsShadow(DS.Shadow.sm)
    }
}

struct GuideLineButton: View {
    let type: TextConfiguration.GuideLineType
    let selectedType: TextConfiguration.GuideLineType
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: DS.Space.xs) {
                Image(systemName: type.iconName)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundColor(selectedType == type ? DS.Color.textOnAccent : DS.Color.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                            .fill(selectedType == type ? DS.Color.accent : DS.Color.bgSubtle)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                            .stroke(selectedType == type ? DS.Color.accent : DS.Color.borderSubtle, lineWidth: 1)
                    )
                Text(type.displayName)
                    .font(DS.Font.caption)
                    .foregroundColor(selectedType == type ? DS.Color.accent : DS.Color.textPrimary)
            }
        }
    }
}

struct FontFamilyButton: View {
    let family: TextConfiguration.FontFamily
    let isSelected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: DS.Space.xs) {
                Text("Aa")
                    .font(family.font)
                    .foregroundColor(isSelected ? DS.Color.textOnAccent : DS.Color.textPrimary)
                    .frame(width: 60, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                            .fill(isSelected ? DS.Color.accent : DS.Color.bgSubtle)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                            .stroke(isSelected ? DS.Color.accent : DS.Color.borderSubtle, lineWidth: 1)
                    )
                Text(family.displayName)
                    .font(DS.Font.caption)
                    .foregroundColor(isSelected ? DS.Color.accent : DS.Color.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(width: 70)
            }
        }
    }
}

struct BookStyleOption: View {
    let title: String
    let description: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Space.lg) {
                Image(systemName: systemImage)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundColor(isSelected ? DS.Color.textOnAccent : DS.Color.accent)
                    .frame(width: 44, height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                            .fill(isSelected ? DS.Color.accent : DS.Color.accentMuted)
                    )
                VStack(alignment: .leading, spacing: DS.Space.xs) {
                    Text(title)
                        .font(DS.Font.headline)
                        .foregroundColor(DS.Color.textPrimary)
                    Text(description)
                        .font(DS.Font.caption)
                        .foregroundColor(DS.Color.textSecondary)
                        .lineLimit(2)
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(DS.Color.accent)
                        .font(.system(size: 20, weight: .regular))
                }
            }
            .padding(DS.Space.md)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                    .fill(isSelected ? DS.Color.accentMuted : DS.Color.bgSubtle)
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                            .stroke(isSelected ? DS.Color.accent : DS.Color.borderSubtle, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}