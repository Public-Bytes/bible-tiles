import Foundation
import SwiftUI
import OSLog
import CoreData
import PencilKit

// MARK: - Backup Manager

struct BackupMetadata: Codable {
    let id: String
    let bibleName: String
    let timestamp: Date
    let annotatedChaptersCount: Int
    let notesChaptersCount: Int
    let userNote: String
    let appVersion: String
    let translationCode: String

    init(id: String, bibleName: String, timestamp: Date, annotatedChaptersCount: Int, notesChaptersCount: Int, userNote: String, translationCode: String) {
        self.id = id
        self.bibleName = bibleName
        self.timestamp = timestamp
        self.annotatedChaptersCount = annotatedChaptersCount
        self.notesChaptersCount = notesChaptersCount
        self.userNote = userNote
        self.translationCode = translationCode

        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown"
        self.appVersion = "\(appVersion) (\(buildNumber))"
    }
}

struct BibleVersionEntry: Identifiable, Codable, Equatable {
    let id: String
    let timestamp: Date
    let annotatedChaptersCount: Int
    let notesChaptersCount: Int
    let userNote: String
    let directoryPath: String

    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: timestamp)
    }

    var relativeTimeDescription: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: timestamp, relativeTo: Date())
    }
}

class BibleBackupManager: ObservableObject {
    @Published var backupVersions: [String: [BibleVersionEntry]] = [:]
    @Published var isBackupInProgress = false
    @Published var isRestoreInProgress = false

    private let fileManager = FileManager.default
    private var documentsDirectory: URL? {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
    }
    private var backupsRoot: URL? {
        guard let docs = documentsDirectory else { return nil }
        let url = docs.appendingPathComponent("Backups")
        if (!fileManager.fileExists(atPath: url.path)) {
            try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    private let viewContext = PersistenceController.shared.container.viewContext

    init() {
        loadBackupHistory()
    }

    func createBackup(for bibleName: String, note: String = "") {
        guard !bibleName.isEmpty else {
            print("❌ Cannot create backup - Bible name is empty")
            return
        }

        guard let docsDir = documentsDirectory, let backupsDir = backupsRoot else {
            print("❌ Could not locate documents or backups directory")
            return
        }

        DispatchQueue.main.async {
            self.isBackupInProgress = true
        }

        DispatchQueue.global(qos: .userInitiated).async {
            let backupID = UUID().uuidString
            let backupFolderName = "\(bibleName)_\(backupID)"
            let backupFolder = backupsDir.appendingPathComponent(backupFolderName)
            let drawingsFolder = backupFolder.appendingPathComponent("drawings")
            let notesFolder = backupFolder.appendingPathComponent("notes")

            do {
                try self.fileManager.createDirectory(at: backupFolder, withIntermediateDirectories: true)
                try self.fileManager.createDirectory(at: drawingsFolder, withIntermediateDirectories: true)
                try self.fileManager.createDirectory(at: notesFolder, withIntermediateDirectories: true)

                var annotatedCount = 0
                let context = self.viewContext
                let fetchRequest: NSFetchRequest<DrawingData> = DrawingData.fetchRequest()
                fetchRequest.predicate = NSPredicate(format: "bibleName == %@", bibleName)

                let drawingEntities = try context.fetch(fetchRequest)
                if drawingEntities.isEmpty {
                     print("ℹ️ No drawing entities found in Core Data for Bible '\(bibleName)'.")
                } else {
                    for entity in drawingEntities {
                         guard let drawingData = entity.drawing, !drawingData.isEmpty,
                               let uniqueId = entity.uniqueIdentifier else { continue }
                         let destURL = drawingsFolder.appendingPathComponent("\(uniqueId).drawing")
                         try drawingData.write(to: destURL)
                         annotatedCount += 1
                    }
                     print("✅ Backed up \(annotatedCount) drawings from Core Data.")
                }

                var notesChaptersCount = 0
                let notesFetchRequest: NSFetchRequest<TextNote> = TextNote.fetchRequest()
                notesFetchRequest.predicate = NSPredicate(format: "bibleName == %@", bibleName)
                let noteEntities = try context.fetch(notesFetchRequest)

                let notesByChapter = Dictionary(grouping: noteEntities) { "\($0.book ?? "Unknown")_\($0.chapter)" }

                for (chapterKey, notesInChapter) in notesByChapter {
                     guard !notesInChapter.isEmpty else { continue }
                     let notesArray = notesInChapter.map { note -> [String: Any] in
                         return [
                             "id": note.id?.uuidString ?? UUID().uuidString,
                             "text": note.text ?? "",
                             "x": note.positionX,
                             "y": note.positionY,
                             "timestamp": note.timestamp?.timeIntervalSince1970 ?? Date().timeIntervalSince1970
                         ]
                     }
                     let noteFileName = "notesArray_\(bibleName)_\(chapterKey).json"
                     let noteFileURL = notesFolder.appendingPathComponent(noteFileName)
                     do {
                         let jsonData = try JSONSerialization.data(withJSONObject: notesArray, options: [.prettyPrinted])
                         try jsonData.write(to: noteFileURL)
                         notesChaptersCount += 1
                     } catch {
                         print("⚠️ Error backing up notes for chapter \(chapterKey): \(error.localizedDescription)")
                     }
                }
                 print("✅ Backed up notes data for \(notesChaptersCount) chapters from Core Data.")

                if let textConfig = self.loadTextConfiguration(for: bibleName) {
                    let configURL = backupFolder.appendingPathComponent("textConfig.json")
                    do {
                        let configData = try JSONEncoder().encode(textConfig)
                        try configData.write(to: configURL)
                         print("✅ Backed up text configuration.")
                    } catch {
                         print("⚠️ Error backing up text configuration: \(error.localizedDescription)")
                    }
                } else {
                     print("⚠️ Could not load text configuration to back up for \(bibleName).")
                }

                let translationCode = UserDefaults.standard.string(forKey: "translation_\(bibleName)") ?? "ASV"

                let metadata = BackupMetadata(
                    id: backupID,
                    bibleName: bibleName,
                    timestamp: Date(),
                    annotatedChaptersCount: annotatedCount,
                    notesChaptersCount: notesChaptersCount,
                    userNote: note,
                    translationCode: translationCode
                )
                let metadataURL = backupFolder.appendingPathComponent("metadata.json")
                let metadataData = try JSONEncoder().encode(metadata)
                try metadataData.write(to: metadataURL)

                print("✅ Backup \(backupFolderName) created with \(annotatedCount) drawing files and \(notesChaptersCount) chapters with notes.")

                DispatchQueue.main.async {
                    self.isBackupInProgress = false
                    self.loadBackupHistory()

                    NotificationCenter.default.post(
                        name: NSNotification.Name("BibleBackupCreated"),
                        object: nil,
                        userInfo: ["bibleName": bibleName, "backupID": backupID]
                    )
                }
            } catch {
                print("❌ Error creating backup: \(error)")
                try? self.fileManager.removeItem(at: backupFolder)

                DispatchQueue.main.async {
                    self.isBackupInProgress = false

                    NotificationCenter.default.post(
                        name: NSNotification.Name("BibleBackupFailed"),
                        object: nil,
                        userInfo: ["bibleName": bibleName, "error": error.localizedDescription]
                    )
                }
            }
        }
    }

    func restoreBackup(bibleName: String, versionID: String, completion: @escaping (Bool) -> Void) {
        guard !bibleName.isEmpty else {
            print("❌ Cannot restore - Bible name is empty")
            completion(false)
            return
        }

        guard let versions = backupVersions[bibleName],
              let selectedVersion = versions.first(where: { $0.id == versionID }) else {
            print("❌ Backup version \(versionID) not found for Bible '\(bibleName)'")
            completion(false)
            return
        }

        DispatchQueue.main.async {
            self.isRestoreInProgress = true
        }
        print("⚙️ Starting restore for Bible: '\(bibleName)', version: \(versionID)")

        let backupFolder = URL(fileURLWithPath: selectedVersion.directoryPath)
        let drawingsFolder = backupFolder.appendingPathComponent("drawings")
        let notesFolder = backupFolder.appendingPathComponent("notes")

        guard fileManager.fileExists(atPath: drawingsFolder.path) || fileManager.fileExists(atPath: notesFolder.path) else {
            print("❌ Backup is corrupt - drawings and notes folders not found at: \(backupFolder.path)")
            DispatchQueue.main.async { self.isRestoreInProgress = false; completion(false) }
            return
        }

        let context = self.viewContext
        let fileOperationGroup = DispatchGroup()

        DispatchQueue.global(qos: .userInitiated).async {
            var restoreError: Error? = nil

            fileOperationGroup.enter()
            context.perform {
                do {
                    print("🗑️ Deleting existing Core Data drawings for Bible '\(bibleName)'")
                    let drawingFetch: NSFetchRequest<NSFetchRequestResult> = DrawingData.fetchRequest()
                    drawingFetch.predicate = NSPredicate(format: "bibleName == %@", bibleName)
                    let deleteDrawings = NSBatchDeleteRequest(fetchRequest: drawingFetch)
                    _ = try context.execute(deleteDrawings)

                    print("🗑️ Deleting existing Core Data notes for Bible '\(bibleName)'")
                    let notesFetch: NSFetchRequest<NSFetchRequestResult> = TextNote.fetchRequest()
                    notesFetch.predicate = NSPredicate(format: "bibleName == %@", bibleName)
                    let deleteNotes = NSBatchDeleteRequest(fetchRequest: notesFetch)
                    _ = try context.execute(deleteNotes)

                    try context.save()
                    print("   Deleted existing data from Core Data.")
                    fileOperationGroup.leave()
                } catch {
                    print("❌ Restore failed during Core Data deletion: \(error.localizedDescription)")
                    restoreError = error
                    context.rollback()
                    fileOperationGroup.leave()
                }
            }
            fileOperationGroup.wait()

            if restoreError == nil {
                fileOperationGroup.enter()
                context.perform {
                    var restoredDrawingsCount = 0
                    var restoredNotesCount = 0
                     do {
                         if self.fileManager.fileExists(atPath: drawingsFolder.path) {
                             let drawingFiles = try self.fileManager.contentsOfDirectory(at: drawingsFolder, includingPropertiesForKeys: nil)
                                 .filter { $0.pathExtension == "drawing" }
                             print("📋 Restoring \(drawingFiles.count) drawings to Core Data...")
                             for fileURL in drawingFiles {
                                 let drawingData = try Data(contentsOf: fileURL)
                                 let _ = try PKDrawing(data: drawingData)
                                 let uniqueId = fileURL.deletingPathExtension().lastPathComponent
 
                                 let parts = uniqueId.split(separator: "_")
                                 let book = parts.count > 1 ? String(parts[1]) : "Unknown"
                                 let chapter = parts.count > 2 ? Int64(parts[2]) ?? 1 : 1
 
                                 let newEntity = DrawingData(context: context)
                                 newEntity.uniqueIdentifier = uniqueId
                                 newEntity.bibleName = bibleName
                                 newEntity.book = book
                                 newEntity.chapter = chapter
                                 newEntity.drawing = drawingData
                                 newEntity.timestamp = Date()
                                 restoredDrawingsCount += 1
                             }
                             print("   Restored \(restoredDrawingsCount) drawings.")
                         } else {
                              print("ℹ️ No drawings folder found in backup.")
                         }
 
                         if self.fileManager.fileExists(atPath: notesFolder.path) {
                             let noteFiles = try self.fileManager.contentsOfDirectory(at: notesFolder, includingPropertiesForKeys: nil)
                                 .filter { $0.pathExtension == "json" && $0.lastPathComponent.starts(with: "notesArray_\(bibleName)_") }
                              print("📋 Restoring notes from \(noteFiles.count) files to Core Data...")
                             var chapterNoteCount = 0
                             for fileURL in noteFiles {
                                  let jsonData = try Data(contentsOf: fileURL)
                                  if let notesArray = try JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]] {
                                      for noteData in notesArray {
                                          guard let idString = noteData["id"] as? String,
                                                let id = UUID(uuidString: idString),
                                                let text = noteData["text"] as? String,
                                                let x = noteData["x"] as? Double,
                                                let y = noteData["y"] as? Double else {
                                                    print("⚠️ Skipping invalid note data in file \(fileURL.lastPathComponent)")
                                                    continue
                                                }
 
                                          let key = fileURL.deletingPathExtension().lastPathComponent
                                          let keyParts = key.split(separator: "_")
                                          let book = keyParts.count > 2 ? String(keyParts[2]) : "Unknown"
                                          let chapter = keyParts.count > 3 ? Int64(keyParts[3]) ?? 1 : 1
 
                                          let newNoteEntity = TextNote(context: context)
                                          newNoteEntity.id = id
                                          newNoteEntity.bibleName = bibleName
                                          newNoteEntity.book = book
                                          newNoteEntity.chapter = chapter
                                          newNoteEntity.text = text
                                          newNoteEntity.positionX = x
                                          newNoteEntity.positionY = y
                                          newNoteEntity.timestamp = (noteData["timestamp"] as? TimeInterval).map { Date(timeIntervalSince1970: $0) } ?? Date()
                                      }
                                      chapterNoteCount += 1
                                  }
                             }
                              restoredNotesCount = chapterNoteCount
                              print("   Restored notes for \(restoredNotesCount) chapters.")
                         } else {
                              print("ℹ️ No notes folder found in backup.")
                         }

                        let configURL = backupFolder.appendingPathComponent("textConfig.json")
                        if let configData = try? Data(contentsOf: configURL),
                           let textConfig = try? JSONDecoder().decode(TextConfiguration.self, from: configData) {
                            self.saveTextConfiguration(textConfig, for: bibleName)
                            print("✅ Restored text configuration settings to Core Data.")
                        } else { print("⚠️ Could not restore text configuration settings from backup file.") }

                        let metadataURL = backupFolder.appendingPathComponent("metadata.json")
                        if self.fileManager.fileExists(atPath: metadataURL.path),
                           let metadataData = try? Data(contentsOf: metadataURL),
                           let metadata = try? JSONDecoder().decode(BackupMetadata.self, from: metadataData) {
                            UserDefaults.standard.set(metadata.translationCode, forKey: "translation_\(bibleName)")
                            print("✅ Restored translation setting from metadata: \(metadata.translationCode)")
                        } else { print("⚠️ Could not restore translation setting from metadata.") }

                        try context.save()
                        print("   Saved restored data to Core Data.")
                        fileOperationGroup.leave()
                    } catch {
                        print("❌ Restore failed during Core Data insertion/saving: \(error.localizedDescription)")
                        restoreError = error
                        context.rollback()
                        fileOperationGroup.leave()
                    }
                }
            }
            fileOperationGroup.wait()

            DispatchQueue.main.async {
                self.isRestoreInProgress = false
                if let error = restoreError {
                    NotificationCenter.default.post(name: NSNotification.Name("BibleBackupRestoreFailed"), object: nil, userInfo: ["bibleName": bibleName, "error": error.localizedDescription])
                    completion(false)
                } else {
                    print("✅ Restore background operations complete for \(bibleName). Posting notifications.")
                    NotificationCenter.default.post(name: NSNotification.Name("BibleBackupRestored"), object: nil, userInfo: ["bibleName": bibleName, "versionID": versionID])
                    NotificationCenter.default.post(name: NSNotification.Name("BibleBackupFullRestoreCompleted"), object: nil, userInfo: ["bibleName": bibleName])
                    completion(true)
                }
            }
        }
    }


    func loadBackupHistory() {
        guard let backupsDir = backupsRoot else { return }
        do {
            let backupFolders = try fileManager.contentsOfDirectory(at: backupsDir, includingPropertiesForKeys: nil)
            var newHistory: [String: [BibleVersionEntry]] = [:]

            for folder in backupFolders {
                let metaURL = folder.appendingPathComponent("metadata.json")
                if fileManager.fileExists(atPath: metaURL.path) {
                    do {
                        let data = try Data(contentsOf: metaURL)
                        let meta = try JSONDecoder().decode(BackupMetadata.self, from: data)

                        let entry = BibleVersionEntry(
                            id: meta.id,
                            timestamp: meta.timestamp,
                            annotatedChaptersCount: meta.annotatedChaptersCount,
                            notesChaptersCount: meta.notesChaptersCount,
                            userNote: meta.userNote,
                            directoryPath: folder.path
                        )
                        newHistory[meta.bibleName, default: []].append(entry)
                    } catch {
                        print("⚠️ Error reading metadata from \(folder.lastPathComponent): \(error.localizedDescription)")
                        if let bibleName = extractBibleNameFromFolder(folder: folder.lastPathComponent) {
                            let entry = BibleVersionEntry(
                                id: extractIDFromFolder(folder: folder.lastPathComponent) ?? UUID().uuidString,
                                timestamp: Date(timeIntervalSince1970: 0),
                                annotatedChaptersCount: -1,
                                notesChaptersCount: -1,
                                userNote: "Error reading metadata",
                                directoryPath: folder.path
                            )
                            newHistory[bibleName, default: []].append(entry)
                        }
                    }
                } else {
                    print("⚠️ Missing metadata.json in folder: \(folder.lastPathComponent)")
                     if let bibleName = extractBibleNameFromFolder(folder: folder.lastPathComponent) {
                         let entry = BibleVersionEntry(
                             id: extractIDFromFolder(folder: folder.lastPathComponent) ?? UUID().uuidString,
                             timestamp: Date(timeIntervalSince1970: 0),
                             annotatedChaptersCount: -1,
                             notesChaptersCount: -1,
                             userNote: "Missing metadata file",
                             directoryPath: folder.path
                         )
                         newHistory[bibleName, default: []].append(entry)
                     }
                }
            }

            for (bible, versions) in newHistory {
                newHistory[bible] = versions.sorted { $0.timestamp > $1.timestamp }
            }

            DispatchQueue.main.async {
                self.backupVersions = newHistory
                print("📊 Loaded backup history: \(newHistory.count) bibles with backups")
            }
        } catch {
            print("❌ Error loading backup history: \(error)")
        }
    }

    private func extractBibleNameFromFolder(folder: String) -> String? {
        let components = folder.split(separator: "_")
        if components.count >= 2 {
            return String(components[0])
        }
        return nil
    }

    private func extractIDFromFolder(folder: String) -> String? {
        let components = folder.split(separator: "_")
        if components.count >= 2 {
            return folder.suffix(from: folder.index(after: folder.firstIndex(of: "_")!)).description
        }
        return nil
    }

    private func loadTextConfiguration(for bibleName: String) -> TextConfiguration? {
        print("💾 CoreData (BackupManager): Loading settings for \(bibleName)")
        let context = viewContext
        var loadedConfig: TextConfiguration? = nil

        context.performAndWait {
            let fetchRequest: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "bibleName == %@", bibleName)
            fetchRequest.fetchLimit = 1

            do {
                let results = try context.fetch(fetchRequest)
                if let settings = results.first {
                    var config = TextConfiguration()
                    config.guideLines = TextConfiguration.GuideLineType(rawValue: Int(settings.guideLinesRaw)) ?? .none
                    config.showVerseNumbers = settings.showVerseNumbers
                    config.organizedBooks = settings.organizedBooks
                    config.fontSize = TextConfiguration.FontSize(rawValue: Int(settings.fontSizeRaw)) ?? .large
                    config.fontFamily = TextConfiguration.FontFamily(rawValue: settings.fontFamilyRaw ?? "Georgia") ?? .georgia
                    config.redLetterText = settings.redLetterText
                    config.canvasMovement = CanvasMovement(rawValue: settings.canvasMovementRaw ?? "left") ?? .left
                    config.drawWithFinger = settings.drawWithFinger // Load the new setting
                    loadedConfig = config
                    print("   ✅ Loaded settings from Core Data.")
                } else {
                    print("   No settings found in Core Data for \(bibleName).")
                }
            } catch {
                print("❌ CoreData (BackupManager): Error fetching settings for \(bibleName): \(error).")
            }
        }
        return loadedConfig
    }

    private func saveTextConfiguration(_ textConfig: TextConfiguration, for bibleName: String) {
        guard !bibleName.isEmpty else {
            print("CoreData (BackupManager): Cannot save settings, bibleName is empty.")
            return
        }
        print("💾 CoreData (BackupManager): Saving settings for \(bibleName)")
        let context = viewContext

        context.perform {
            let fetchRequest: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "bibleName == %@", bibleName)
            fetchRequest.fetchLimit = 1

            do {
                let results = try context.fetch(fetchRequest)
                let settingsEntity: BibleSettings

                if let existingEntity = results.first {
                    settingsEntity = existingEntity
                    print("   Updating existing BibleSettings entity.")
                } else {
                    settingsEntity = BibleSettings(context: context)
                    settingsEntity.bibleName = bibleName
                    settingsEntity.translationCode = UserDefaults.standard.string(forKey: "translation_\(bibleName)") ?? "BBE"
                    print("   Creating new BibleSettings entity.")
                }

                settingsEntity.guideLinesRaw = Int64(textConfig.guideLines.rawValue)
                settingsEntity.showVerseNumbers = textConfig.showVerseNumbers
                settingsEntity.organizedBooks = textConfig.organizedBooks
                settingsEntity.fontSizeRaw = Int64(textConfig.fontSize.rawValue)
                settingsEntity.fontFamilyRaw = textConfig.fontFamily.rawValue
                settingsEntity.redLetterText = textConfig.redLetterText
                settingsEntity.canvasMovementRaw = textConfig.canvasMovement.rawValue
                settingsEntity.drawWithFinger = textConfig.drawWithFinger // Save the new setting

                try context.save()
                print("   ✅ Successfully saved settings to Core Data.")
            } catch {
                print("❌ CoreData (BackupManager): Error saving settings for \(bibleName): \(error)")
            }
        }
    }

    func deleteBackup(bibleName: String, versionID: String) {
        guard let versions = backupVersions[bibleName],
              let versionToDelete = versions.first(where: { $0.id == versionID })
        else { return }

        do {
            let backupDir = URL(fileURLWithPath: versionToDelete.directoryPath)
            try fileManager.removeItem(at: backupDir)

            DispatchQueue.main.async {
                self.backupVersions[bibleName]?.removeAll(where: { $0.id == versionID })
                print("🗑 Deleted backup from \(versionToDelete.formattedDate)")

                NotificationCenter.default.post(
                    name: NSNotification.Name("BibleBackupDeleted"),
                    object: nil,
                    userInfo: ["bibleName": bibleName, "backupID": versionID]
                )
            }

        } catch {
            print("❌ Error deleting backup: \(error)")
        }
    }
}