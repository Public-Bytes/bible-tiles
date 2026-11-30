import Foundation
import SwiftUI
import CoreData

// MARK: - Bookmark Model (for UI)

struct Bookmark: Identifiable, Equatable {
    var id: UUID
    let bibleName: String
    let book: String
    let chapter: Int
    let dateAdded: Date

    var displayName: String {
        return "\(book) \(chapter)"
    }

    init(from entity: BookmarkData) {
        self.id = entity.id ?? UUID()
        self.bibleName = entity.bibleName ?? ""
        self.book = entity.book ?? ""
        self.chapter = Int(entity.chapter)
        self.dateAdded = entity.dateAdded ?? Date()
    }

    init(id: UUID = UUID(), bibleName: String, book: String, chapter: Int, dateAdded: Date) {
        self.id = id
        self.bibleName = bibleName
        self.book = book
        self.chapter = chapter
        self.dateAdded = dateAdded
    }
}

// MARK: - Bookmark Manager

class BookmarkManager: ObservableObject {
    @Published var bookmarks: [Bookmark] = []

    private let viewContext = PersistenceController.shared.container.viewContext

    init() {
        loadBookmarksFromCoreData()
    }

    func addBookmark(bibleName: String, book: String, chapter: Int) {
        let context = viewContext
        let bookmarkID = UUID()

        context.perform {
            let fetchRequest: NSFetchRequest<BookmarkData> = BookmarkData.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "bibleName == %@ AND book == %@ AND chapter == %lld",
                                                 bibleName, book, Int64(chapter))
            fetchRequest.fetchLimit = 1

            do {
                let existing = try context.fetch(fetchRequest)
                guard existing.isEmpty else {
                    print("⚠️ Bookmark already exists in Core Data for: \(bibleName) - \(book) \(chapter)")
                    return
                }

                let newBookmarkEntity = BookmarkData(context: context)
                newBookmarkEntity.id = bookmarkID
                newBookmarkEntity.bibleName = bibleName
                newBookmarkEntity.book = book
                newBookmarkEntity.chapter = Int64(chapter)
                newBookmarkEntity.dateAdded = Date()

                try context.save()
                print("🔖 CoreData: Bookmark added: \(bibleName) - \(book) \(chapter)")

                let newBookmarkUI = Bookmark(from: newBookmarkEntity)
                DispatchQueue.main.async {
                    self.bookmarks.append(newBookmarkUI)
                    self.bookmarks.sort { $0.dateAdded > $1.dateAdded }
                }

            } catch {
                print("❌ CoreData: Error checking or adding bookmark: \(error)")
            }
        }
    }

    func removeBookmark(at indexSet: IndexSet) {
        let context = viewContext
        var bookmarksToDelete: [Bookmark] = []
        indexSet.forEach { index in
            if index < bookmarks.count {
                bookmarksToDelete.append(bookmarks[index])
            }
        }

        guard !bookmarksToDelete.isEmpty else { return }

        let idsToDelete = bookmarksToDelete.map { $0.id }

        context.perform {
            let fetchRequest: NSFetchRequest<BookmarkData> = BookmarkData.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "id IN %@", idsToDelete)

            do {
                let entitiesToDelete = try context.fetch(fetchRequest)
                print("🔖 CoreData: Found \(entitiesToDelete.count) entities to delete.")
                for entity in entitiesToDelete {
                    context.delete(entity)
                }
                try context.save()
                print("🔖 CoreData: Bookmarks removed.")

                DispatchQueue.main.async {
                    self.bookmarks.remove(atOffsets: indexSet)
                }
            } catch {
                print("❌ CoreData: Error removing bookmarks by IndexSet: \(error)")
            }
        }
    }

    func removeBookmark(for bibleName: String, book: String, chapter: Int) {
        let context = viewContext
        context.perform {
            let fetchRequest: NSFetchRequest<BookmarkData> = BookmarkData.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "bibleName == %@ AND book == %@ AND chapter == %lld",
                                                 bibleName, book, Int64(chapter))
            fetchRequest.fetchLimit = 1

            do {
                let results = try context.fetch(fetchRequest)
                if let entityToDelete = results.first {
                    let bookmarkID = entityToDelete.id
                    context.delete(entityToDelete)
                    try context.save()
                    print("🔖 CoreData: Bookmark removed: \(bibleName) - \(book) \(chapter)")

                    DispatchQueue.main.async {
                        self.bookmarks.removeAll { $0.id == bookmarkID }
                    }
                } else {
                    print("⚠️ Bookmark not found in Core Data for removal: \(bibleName) - \(book) \(chapter)")
                }
            } catch {
                print("❌ CoreData: Error removing bookmark: \(error)")
            }
        }
    }

    func isBookmarked(bibleName: String, book: String, chapter: Int) -> Bool {
        if bookmarks.contains(where: { $0.bibleName == bibleName && $0.book == book && $0.chapter == chapter }) {
            return true
        }

        let context = viewContext
        var exists = false
        context.performAndWait {
            let fetchRequest: NSFetchRequest<BookmarkData> = BookmarkData.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "bibleName == %@ AND book == %@ AND chapter == %lld",
                                                 bibleName, book, Int64(chapter))
            fetchRequest.fetchLimit = 1
            do {
                let count = try context.count(for: fetchRequest)
                exists = count > 0
            } catch {
                print("❌ CoreData: Error checking if bookmark exists: \(error)")
            }
        }
        return exists
    }

    private func loadBookmarksFromCoreData() {
        let context = viewContext
        context.perform {
            let fetchRequest: NSFetchRequest<BookmarkData> = BookmarkData.fetchRequest()
            fetchRequest.sortDescriptors = [NSSortDescriptor(keyPath: \BookmarkData.dateAdded, ascending: false)]

            do {
                let results = try context.fetch(fetchRequest)
                DispatchQueue.main.async {
                    self.bookmarks = results.map { Bookmark(from: $0) }
                    print("📊 CoreData: Loaded \(self.bookmarks.count) bookmarks.")
                }
            } catch {
                print("❌ CoreData: Error loading bookmarks: \(error)")
                DispatchQueue.main.async {
                    self.bookmarks = []
                }
            }
        }
    }
}