import Foundation
import SwiftUI
import PencilKit
import OSLog

// MARK: - Global Definitions

// MARK: - Notification Names
extension Notification.Name {
    static let chapterNoteSaved = Notification.Name("chapterNoteSaved")
    static let requestEditNote = Notification.Name("requestEditNote")
    static let chapterNoteEdited = Notification.Name("chapterNoteEdited")
    static let bibleBackupCreated = Notification.Name("BibleBackupCreated")
    static let bibleBackupFailed = Notification.Name("BibleBackupFailed")
    static let bibleBackupRestored = Notification.Name("BibleBackupRestored")
    static let bibleBackupRestoreFailed = Notification.Name("BibleBackupRestoreFailed")
    static let bibleBackupFullRestoreCompleted = Notification.Name("BibleBackupFullRestoreCompleted")
    static let bibleBackupDeleted = Notification.Name("BibleBackupDeleted")
    static let cloudKitSyncCompleted = Notification.Name("CloudKitSyncCompleted")
}

// MARK: - Shared Logger
let sharedLogger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.CanvasBible", category: "Shared")