import Foundation
import SwiftUI
import PencilKit
import UIKit
import CoreData

// MARK: - Note Manager

class BibleNoteManager: ObservableObject {

    private let viewContext = PersistenceController.shared.container.viewContext

    // MARK: - Drawing Data (Core Data)

    func saveDrawing(_ drawing: PKDrawing, bibleName: String, book: String, chapter: Int, completion: ((Bool) -> Void)? = nil) {
        print("💾 CoreData: Attempting to save drawing for \(bibleName) \(book) \(chapter)")
        let context = viewContext
        let uniqueIdentifier = "\(bibleName)_\(book)_\(chapter)"

        context.perform {
            let fetchRequest: NSFetchRequest<DrawingData> = DrawingData.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "uniqueIdentifier == %@", uniqueIdentifier)
            fetchRequest.fetchLimit = 1

            do {
                let results = try context.fetch(fetchRequest)
                let drawingDataEntity: DrawingData

                if let existingEntity = results.first {
                    drawingDataEntity = existingEntity
                    print("   Updating existing DrawingData entity.")
                } else {
                    drawingDataEntity = DrawingData(context: context)
                    drawingDataEntity.uniqueIdentifier = uniqueIdentifier
                    drawingDataEntity.bibleName = bibleName
                    drawingDataEntity.book = book
                    drawingDataEntity.chapter = Int64(chapter)
                    print("   Creating new DrawingData entity.")
                }

                drawingDataEntity.drawing = drawing.dataRepresentation()
                drawingDataEntity.timestamp = Date()

                try context.save()
                print("   ✅ Successfully saved drawing to Core Data.")

                let hasStrokes = !drawing.strokes.isEmpty
                DispatchQueue.main.async {
                    NotificationCenter.default.post(
                        name: NSNotification.Name("DrawingUpdated"),
                        object: nil,
                        userInfo: [
                            "bibleName": bibleName,
                            "book": book,
                            "chapter": chapter,
                            "hasStrokes": hasStrokes
                        ]
                    )
                    completion?(true)
                }

            } catch {
                print("❌ CoreData: Error saving drawing \(uniqueIdentifier): \(error)")
                DispatchQueue.main.async {
                    completion?(false)
                }
            }
        }
    }

    func loadDrawing(bibleName: String, book: String, chapter: Int) -> PKDrawing? {
        print("💾 CoreData: Attempting to load drawing for \(bibleName) \(book) \(chapter)")
        let context = viewContext
        let uniqueIdentifier = "\(bibleName)_\(book)_\(chapter)"
        var loadedDrawing: PKDrawing? = nil

        context.performAndWait {
            let fetchRequest: NSFetchRequest<DrawingData> = DrawingData.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "uniqueIdentifier == %@", uniqueIdentifier)
            fetchRequest.fetchLimit = 1

            do {
                let results = try context.fetch(fetchRequest)
                if let entity = results.first, let drawingData = entity.drawing {
                    if !drawingData.isEmpty {
                        loadedDrawing = try PKDrawing(data: drawingData)
                        print("   ✅ Successfully loaded drawing from Core Data (\(drawingData.count) bytes, \(loadedDrawing?.strokes.count ?? 0) strokes).")
                    } else {
                        print("   Drawing data is empty in Core Data. Returning empty drawing.")
                        loadedDrawing = PKDrawing()
                    }
                } else {
                    print("   No drawing entity found in Core Data.")
                }
            } catch {
                print("❌ CoreData: Error fetching or decoding drawing \(uniqueIdentifier): \(error)")
            }
        }
        return loadedDrawing
    }

     func drawingExists(bibleName: String, book: String, chapter: Int) -> Bool {
         let context = viewContext
         let uniqueIdentifier = "\(bibleName)_\(book)_\(chapter)"
         var exists = false

         context.performAndWait {
             let fetchRequest: NSFetchRequest<DrawingData> = DrawingData.fetchRequest()
             fetchRequest.predicate = NSPredicate(format: "uniqueIdentifier == %@", uniqueIdentifier)
             fetchRequest.fetchLimit = 1

             do {
                 let results = try context.fetch(fetchRequest)
                 if let entity = results.first, let drawingData = entity.drawing, !drawingData.isEmpty {
                     let drawing = try? PKDrawing(data: drawingData)
                     exists = !(drawing?.strokes.isEmpty ?? true)
                 }
             } catch {
                 print("❌ CoreData: Error checking if drawing exists \(uniqueIdentifier): \(error)")
             }
         }
         return exists
     }


     func renameBible(from oldName: String, to newName: String) {
         print("🔄 CoreData: Renaming Bible drawings from '\(oldName)' to '\(newName)'")
         let context = viewContext
         context.perform {
             let fetchRequest: NSFetchRequest<DrawingData> = DrawingData.fetchRequest()
             fetchRequest.predicate = NSPredicate(format: "bibleName == %@", oldName)

             do {
                 let results = try context.fetch(fetchRequest)
                 print("   Found \(results.count) drawing entities to rename.")
                 for entity in results {
                     entity.bibleName = newName
                     entity.uniqueIdentifier = "\(newName)_\(entity.book ?? "")_\(entity.chapter)"
                 }
                 try context.save()
                 print("   ✅ Successfully renamed \(results.count) drawing entities in Core Data.")
             } catch {
                 print("❌ CoreData: Error renaming drawings for Bible \(oldName): \(error)")
             }
         }

         print("⚠️ Reminder: Renaming logic for TextNote, BookmarkData, BibleSettings still needs implementation.")

         let migratedNotesCount = DirectFileUtil.migrateChapterNotes(from: oldName, to: newName)
         print("Migrated \(migratedNotesCount) chapter notes from '\(oldName)' to '\(newName)'")
     }

     func deleteDrawingData(forBible bibleName: String) {
         print("🗑️ CoreData: Deleting all drawing data for Bible '\(bibleName)'")
         let context = viewContext
         context.perform {
             let fetchRequest: NSFetchRequest<NSFetchRequestResult> = DrawingData.fetchRequest()
             fetchRequest.predicate = NSPredicate(format: "bibleName == %@", bibleName)
             let batchDeleteRequest = NSBatchDeleteRequest(fetchRequest: fetchRequest)
             batchDeleteRequest.resultType = .resultTypeCount

             do {
                 let result = try context.execute(batchDeleteRequest) as? NSBatchDeleteResult
                 let deletedCount = result?.result as? Int ?? 0
                 try context.save()
                 print("   ✅ Successfully deleted \(deletedCount) drawing entities from Core Data.")
             } catch {
                 print("❌ CoreData: Error deleting drawings for Bible \(bibleName): \(error)")
             }
         }
     }

    // MARK: - Position Saving/Loading (Using BibleSettings)

    private func fetchOrCreateBibleSettings(for bibleName: String, context: NSManagedObjectContext) -> BibleSettings? {
        let fetchRequest: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
        fetchRequest.predicate = NSPredicate(format: "bibleName == %@", bibleName)
        fetchRequest.fetchLimit = 1

        do {
            let results = try context.fetch(fetchRequest)
            if let existingSettings = results.first {
                return existingSettings
            } else {
                print("   No BibleSettings found for \(bibleName), creating new one.")
                let newSettings = BibleSettings(context: context)
                newSettings.bibleName = bibleName
                newSettings.translationCode = UserDefaults.standard.string(forKey: "translation_\(bibleName)") ?? "BBE"
                return newSettings
            }
        } catch {
            print("❌ CoreData: Error fetching BibleSettings for \(bibleName): \(error)")
            return nil
        }
    }

    func savePosition(for bibleName: String, book: String, chapter: Int) {
        guard !bibleName.isEmpty else { return }
        print("💾 CoreData: Saving position for \(bibleName): \(book) \(chapter)")
        let context = viewContext

        context.perform {
            guard let settings = self.fetchOrCreateBibleSettings(for: bibleName, context: context) else {
                print("   Failed to fetch or create BibleSettings.")
                return
            }
            settings.lastViewedBook = book
            settings.lastViewedChapter = Int64(chapter)

            do {
                try context.save()
                print("   ✅ Successfully saved position to Core Data.")
            } catch {
                print("❌ CoreData: Error saving position for \(bibleName): \(error)")
            }
        }
    }

    func loadPosition(for bibleName: String) -> (book: String, chapter: Int)? {
        guard !bibleName.isEmpty else { return nil }
        print("💾 CoreData: Loading position for \(bibleName)")
        let context = viewContext
        var position: (book: String, chapter: Int)? = nil

        context.performAndWait {
            let fetchRequest: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "bibleName == %@", bibleName)
            fetchRequest.fetchLimit = 1

            do {
                let results = try context.fetch(fetchRequest)
                if let settings = results.first, let book = settings.lastViewedBook, !book.isEmpty {
                    position = (book: book, chapter: Int(settings.lastViewedChapter))
                    print("   ✅ Loaded position from Core Data: \(book) \(Int(settings.lastViewedChapter))")
                } else {
                    print("   No position found in Core Data for \(bibleName).")
                }
            } catch {
                print("❌ CoreData: Error fetching position for \(bibleName): \(error)")
            }
        }
        return position
    }

    func clearPositionData(for bibleName: String) {
        guard !bibleName.isEmpty else { return }
        print("🗑️ CoreData: Clearing position data for \(bibleName)")
        let context = viewContext

        context.perform {
            guard let settings = self.fetchOrCreateBibleSettings(for: bibleName, context: context) else {
                print("   Failed to fetch or create BibleSettings for clearing position.")
                return
            }
            settings.lastViewedBook = "Genesis"
            settings.lastViewedChapter = 1

            do {
                try context.save()
                print("   ✅ Successfully cleared position in Core Data.")
            } catch {
                print("❌ CoreData: Error clearing position for \(bibleName): \(error)")
            }
        }
    }

    // MARK: - Helper for UserDefaults Key Migration (Temporary)
    private func updateUserDefaultsKeysForBibleRename(from oldName: String, to newName: String) {
        let defaults = UserDefaults.standard
        if let translation = defaults.string(forKey: "translation_\(oldName)") {
            defaults.set(translation, forKey: "translation_\(newName)")
            defaults.removeObject(forKey: "translation_\(oldName)")
            print("Updated translation from 'translation_\(oldName)' to 'translation_\(newName)'")
        }
        if let coverIndex = defaults.object(forKey: "coverIndex_\(oldName)") {
            defaults.set(coverIndex, forKey: "coverIndex_\(newName)")
            defaults.removeObject(forKey: "coverIndex_\(oldName)")
            print("Updated cover index from 'coverIndex_\(oldName)' to 'coverIndex_\(newName)'")
        }
        let textConfigPrefix = "textConfig_"
        let textConfigKeys = ["guideLines", "showVerseNumbers", "organizedBooks",
                             "fontSize", "fontFamily", "redLetterText", "canvasMovement"]
        for key in textConfigKeys {
            let oldKey = "\(textConfigPrefix)\(oldName)_\(key)"
            let newKey = "\(textConfigPrefix)\(newName)_\(key)"
            if let value = defaults.object(forKey: oldKey) {
                defaults.set(value, forKey: newKey)
                defaults.removeObject(forKey: oldKey)
                print("Updated text config from '\(oldKey)' to '\(newKey)'")
            }
        }

        if let selectedBible = defaults.string(forKey: "selectedBible"), selectedBible == oldName {
            defaults.set(newName, forKey: "selectedBible")
            print("Updated selectedBible from '\(oldName)' to '\(newName)'")
        }
        defaults.synchronize()
    }
}