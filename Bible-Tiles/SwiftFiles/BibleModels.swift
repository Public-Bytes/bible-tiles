import Foundation
import SwiftUI
import CoreGraphics

// MARK: - Models

// Bible model
struct Bible: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let translation: String
    var lastViewedBook: String = "Genesis"
    var lastViewedChapter: Int = 1

    init(name: String, translation: String) {
        self.name = name
        self.translation = translation
    }
}

// Verse model
struct Verse: Identifiable, Equatable, Codable {
    let book: String
    let chapter: Int
    let verseNumber: Int
    let text: String

    var id: String {
        return "\(book):\(chapter):\(verseNumber)"
    }

    init(book: String, chapter: Int, verseNumber: Int, text: String) {
        self.book = book
        self.chapter = chapter
        self.verseNumber = verseNumber
        self.text = text
    }

    var reference: String {
        return "\(book) \(chapter):\(verseNumber)"
    }

    var bookChapterKey: String {
        return "\(book):\(chapter)"
    }

    var fullReferenceKey: String {
        return "\(book):\(chapter):\(verseNumber)"
    }

    static func == (lhs: Verse, rhs: Verse) -> Bool {
        return lhs.book == rhs.book &&
               lhs.chapter == rhs.chapter &&
               lhs.verseNumber == rhs.verseNumber
    }
}