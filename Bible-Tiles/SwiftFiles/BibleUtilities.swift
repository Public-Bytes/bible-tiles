import SwiftUI
import PencilKit
import UIKit

// MARK: - Common Utilities & Helpers

struct NoteDisplayData: Identifiable {
    let id: String
    let text: String
    let position: CGPoint
}

extension Color {
    func toUIColor() -> UIColor {
        return UIColor(self)
    }
}

func strokesAreEqual(_ lhs: PKStroke, _ rhs: PKStroke) -> Bool {
    let inkAreEqual = lhs.ink.inkType == rhs.ink.inkType && lhs.ink.color == rhs.ink.color
    return lhs.transform == rhs.transform &&
           lhs.renderBounds == rhs.renderBounds &&
           inkAreEqual &&
           lhs.path.creationDate == rhs.path.creationDate
}

extension Notification.Name {
    static let requestEditNoteNotification = Notification.Name("requestEditNoteNotification")
}