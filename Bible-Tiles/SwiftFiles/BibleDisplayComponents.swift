import SwiftUI

// MARK: - ProgressBar
struct ProgressBar: View {
    let currentStep: Int
    let totalSteps: Int = 3
    
    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...totalSteps, id: \.self) { step in
                Rectangle()
                    .fill(step <= currentStep ? Color.canvasPrimaryAction : Color.canvasDisabledText)
                    .frame(height: 4)
                    .cornerRadius(2)
            }
        }
    }
}

// MARK: - BibleCardView
struct BibleCardView: View {
    let bibleName: String
    let translationCode: String
    let isSelected: Bool
    
    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? Color.canvasPrimaryAction.opacity(0.15) : Color.canvasBackgroundVariant)
                    .frame(width: 100, height: 100)
                    .shadow(color: isSelected ? Color.canvasPrimaryAction.opacity(0.3) : Color.black.opacity(0.1),
                            radius: 3, x: 0, y: 2)
                Text(translationCode)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(isSelected ? Color.canvasPrimaryAction : Color.canvasPrimaryText)
                    .padding(.horizontal, 15)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .padding(.vertical, 4)
            .padding(.leading, 8)
            
            Spacer()
            
            Text(bibleName)
                .font(.system(size: 18, weight: isSelected ? .bold : .semibold))
                .foregroundColor(Color.canvasPrimaryText)
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
                .frame(alignment: .trailing)
                .padding(.trailing, 16)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isSelected ? Color.canvasPrimaryAction.opacity(0.08) : Color.canvasPrimaryBackground)
                .shadow(color: isSelected ? Color.canvasPrimaryAction.opacity(0.15) : Color.black.opacity(0.05),
                        radius: 3, x: 0, y: 1)
        )
        .padding(.horizontal)
    }
}

// MARK: - BibleIconView
struct BibleIconView: View {
    let bibleName: String
    let isSelected: Bool

    var body: some View {
        VStack {
            Image(systemName: "rectangle.ratio.3.to.4")
                .resizable()
                .scaledToFit()
                .frame(width: 60, height: 60)
                .foregroundColor(.blue)
            Text(bibleName)
                .foregroundColor(.primary)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(width: 80, height: 100)
        .background(isSelected ? Color.gray.opacity(0.3) : Color.clear)
        .cornerRadius(10)
    }
}

// MARK: - ChapterChipView
struct ChapterChipView: View {
    let chapter: Int
    let isSelected: Bool
    let hasNotes: Bool
    let hasDrawings: Bool

    var body: some View {
        VStack(spacing: DS.Space.xs) {
            Text("\(chapter)")
                .font(DS.Font.subhead.weight(isSelected ? .semibold : .regular))
                .foregroundColor(isSelected ? DS.Color.textOnAccent : DS.Color.textPrimary)
                .frame(minWidth: 36, minHeight: 32)
                .padding(.horizontal, DS.Space.xs)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isSelected ? DS.Color.accent : DS.Color.bgElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(isSelected ? DS.Color.accent : DS.Color.borderSubtle, lineWidth: 1)
                        )
                )

            if hasNotes || hasDrawings {
                HStack(spacing: DS.Space.xs) {
                    if hasNotes {
                        Circle()
                            .fill(DS.Color.accent)
                            .frame(width: 5, height: 5)
                    }

                    if hasDrawings {
                        Circle()
                            .fill(DS.Color.highlight)
                            .frame(width: 5, height: 5)
                    }
                }
                .padding(.top, -2)
            }
        }
    }
    
    // Add an initializer with default values for backward compatibility
    init(chapter: Int, isSelected: Bool, hasNotes: Bool = false, hasDrawings: Bool = false) {
        self.chapter = chapter
        self.isSelected = isSelected
        self.hasNotes = hasNotes
        self.hasDrawings = hasDrawings
    }
}
