import Foundation
import PencilKit

// MARK: - Utilities

struct DirectFileUtil {
    static let documentsDirectory: URL? = {
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
    }()

    static func copyFile(from source: URL, to destination: URL) throws {
        guard FileManager.default.fileExists(atPath: source.path) else {
            print("❌ Source file doesn't exist: \(source.path)")
            throw NSError(domain: "DirectFileUtil", code: 102,
                          userInfo: [NSLocalizedDescriptionKey: "Source file does not exist: \(source.lastPathComponent)"])
        }
        
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                               withIntermediateDirectories: true)

        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        
        try FileManager.default.copyItem(at: source, to: destination)

        guard FileManager.default.fileExists(atPath: destination.path) else {
            throw NSError(domain: "DirectFileUtil", code: 100,
                          userInfo: [NSLocalizedDescriptionKey: "File copy verification failed for \(destination.lastPathComponent)"])
        }

        let sourceSize = try FileManager.default.attributesOfItem(atPath: source.path)[.size] as? UInt64 ?? 0
        let destSize = try FileManager.default.attributesOfItem(atPath: destination.path)[.size] as? UInt64 ?? 0

        guard sourceSize == destSize else {
            print("⚠️ File size mismatch after copy: \(destination.lastPathComponent) | Source: \(sourceSize) bytes, Dest: \(destSize) bytes")
            throw NSError(domain: "DirectFileUtil", code: 101,
                          userInfo: [NSLocalizedDescriptionKey: "File size mismatch after copy for \(destination.lastPathComponent)"])
        }
        
        if sourceSize == 0 && destSize == 0 {
             print("⚠️ Copied zero-byte file: \(destination.lastPathComponent)")
        } else if destSize == 0 {
             print("❌ Zero-byte file detected after copy (source was non-zero): \(destination.lastPathComponent)")
             try? FileManager.default.removeItem(at: destination)
             throw NSError(domain: "DirectFileUtil", code: 101,
                           userInfo: [NSLocalizedDescriptionKey: "Zero-byte file detected after copy for \(destination.lastPathComponent)"])
        }

        print("✅ Verified \(destination.lastPathComponent): \(destSize) bytes")
    }

    static func copyBibleDrawingFiles(from sourceDirectory: URL, to destinationDirectory: URL, bibleName: String) throws -> Int {
        guard !bibleName.isEmpty else {
            print("❌ Cannot copy files - Bible name is empty")
            throw NSError(domain: "DirectFileUtil", code: 100,
                         userInfo: [NSLocalizedDescriptionKey: "Empty Bible name provided for copy operation"])
        }

        print("📂 Starting file copy for Bible '\(bibleName)'")
        print("   From: \(sourceDirectory.path)")
        print("   To: \(destinationDirectory.path)")

        guard FileManager.default.fileExists(atPath: sourceDirectory.path) else {
            print("❌ Source directory doesn't exist: \(sourceDirectory.path)")
            throw NSError(domain: "DirectFileUtil", code: 103,
                          userInfo: [NSLocalizedDescriptionKey: "Source directory doesn't exist: \(sourceDirectory.path)"])
        }

        var copiedCount = 0
        var errors: [String] = []

        do {
            let files = try FileManager.default.contentsOfDirectory(at: sourceDirectory, includingPropertiesForKeys: nil)
            let drawingFiles = files.filter { $0.pathExtension == "drawing" }

            if drawingFiles.isEmpty {
                print("⚠️ No drawing files found in source directory: \(sourceDirectory.path)")
                return 0
            }

            for file in drawingFiles {
                let filename = file.lastPathComponent
                guard filename.starts(with: "\(bibleName)_") else {
                    print("⚠️ Skipping file from different Bible in backup: \(filename)")
                    continue
                }

                let destination = destinationDirectory.appendingPathComponent(filename)

                do {
                    try copyFile(from: file, to: destination)

                    let data = try Data(contentsOf: destination)
                    _ = try PKDrawing(data: data)

                    copiedCount += 1
                } catch {
                    let errorDesc = "Failed to copy or verify \(filename): \(error.localizedDescription)"
                    errors.append(errorDesc)
                    print("❌ \(errorDesc)")
                    try? FileManager.default.removeItem(at: destination)
                }
            }
        } catch {
            print("❌ Error accessing source directory contents: \(error.localizedDescription)")
            throw error
        }

        print("📊 Copy complete: \(copiedCount) files copied, \(errors.count) errors")
        if !errors.isEmpty {
            print("⚠️ Errors encountered during copy:")
            errors.forEach { print("   - \($0)") }
            if copiedCount == 0 {
                throw NSError(domain: "DirectFileUtil", code: 104,
                             userInfo: [NSLocalizedDescriptionKey: "Failed to copy any files successfully. Errors: \(errors.joined(separator: "; "))"])
            }
        }

        return copiedCount
    }

    static func readDrawingDirectly(bibleName: String, book: String, chapter: Int) -> PKDrawing? {
        guard let docsDir = documentsDirectory else {
             print("❌ Cannot access documents directory for reading.")
             return nil
        }

        if bibleName.isEmpty {
            print("⚠️ Cannot read drawing with empty Bible name")
            return nil
        }

        let key = "\(bibleName)_\(book)_\(chapter)"
        let fileURL = docsDir.appendingPathComponent("\(key).drawing")

        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return nil
        }

        do {
            let fileAttributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
            let fileSize = fileAttributes[.size] as? UInt64 ?? 0

            if fileSize == 0 {
                print("⚠️ Zero-byte drawing file found: \(fileURL.lastPathComponent). Returning nil.")
                return nil
            }

            let data = try Data(contentsOf: fileURL)
            let drawing = try PKDrawing(data: data)
            print("📤 Read drawing directly: \(fileURL.lastPathComponent) - strokes: \(drawing.strokes.count), size: \(data.count) bytes")
            return drawing
        } catch {
            print("❌ Error reading drawing directly \(fileURL.lastPathComponent): \(error.localizedDescription)")
            return nil
        }
    }

    static func deleteAllDrawings(for bibleName: String) throws -> Int {
        guard let docsDir = documentsDirectory else {
             print("❌ Cannot access documents directory for deletion.")
             return 0
        }

        if bibleName.isEmpty {
            print("⚠️ Cannot delete drawings with empty Bible name")
            return 0
        }

        var deletedCount = 0
        var failedFiles: [String] = []

        do {
            let files = try FileManager.default.contentsOfDirectory(at: docsDir, includingPropertiesForKeys: [.isRegularFileKey])

            let prefix = "\(bibleName)_"
            print("🔍 Looking for files with prefix: '\(prefix)' in \(docsDir.path)")

            let filesToDelete = files.filter {
                $0.lastPathComponent.starts(with: prefix) && $0.pathExtension == "drawing"
            }

            print("   Found \(filesToDelete.count) potential files to delete.")

            for file in filesToDelete {
                do {
                    try FileManager.default.removeItem(at: file)
                    deletedCount += 1
                    print("🗑 Deleted: \(file.lastPathComponent)")
                    let key = file.deletingPathExtension().lastPathComponent
                    UserDefaults.standard.removeObject(forKey: "\(key)_orientation")

                } catch {
                    failedFiles.append(file.lastPathComponent)
                    print("❌ Failed to delete: \(file.lastPathComponent) - \(error.localizedDescription)")
                }
            }

            if !failedFiles.isEmpty {
                print("⚠️ Warning: Failed to delete \(failedFiles.count) files: \(failedFiles.joined(separator: ", "))")
                 throw NSError(domain: "DirectFileUtil", code: 105,
                               userInfo: [NSLocalizedDescriptionKey: "Failed to delete some files: \(failedFiles.joined(separator: ", "))"])
            }

            print("✅ Deleted \(deletedCount) drawing files for Bible '\(bibleName)'.")
            return deletedCount
        } catch {
            print("❌ Error listing directory contents during deletion: \(error.localizedDescription)")
            throw error
        }
    }

    static func hasDrawings(for bibleName: String) -> Bool {
        guard let docsDir = documentsDirectory else { return false }

        if bibleName.isEmpty {
            print("⚠️ Cannot check drawings with empty Bible name")
            return false
        }

        do {
            guard let enumerator = FileManager.default.enumerator(at: docsDir, includingPropertiesForKeys: nil, options: [.skipsSubdirectoryDescendants, .skipsPackageDescendants]) else {
                 print("❌ Could not create directory enumerator for checking drawings.")
                 return false
            }

            let prefix = "\(bibleName)_"
            for case let fileURL as URL in enumerator {
                if fileURL.lastPathComponent.starts(with: prefix) && fileURL.pathExtension == "drawing" {
                    return true
                }
            }
            return false
        } catch {
            print("❌ Error checking drawings: \(error.localizedDescription)")
            return false
        }
    }

    static func getAllDrawingFiles(for bibleName: String) -> [URL] {
        guard let docsDir = documentsDirectory else { return [] }

        if bibleName.isEmpty {
            print("⚠️ Cannot get drawings with empty Bible name")
            return []
        }

        do {
            let files = try FileManager.default.contentsOfDirectory(at: docsDir, includingPropertiesForKeys: nil)
            let prefix = "\(bibleName)_"
            return files.filter { file in
                file.lastPathComponent.starts(with: prefix) && file.pathExtension == "drawing"
            }
        } catch {
            print("❌ Error getting drawing file list: \(error.localizedDescription)")
            return []
        }
    }

    static func copyBibleNotesData(from sourceDirectory: URL, to destinationDirectory: URL, bibleName: String) throws -> Int {
        guard !bibleName.isEmpty else {
            print("❌ Cannot copy notes - Bible name is empty")
            throw NSError(domain: "DirectFileUtil", code: 100,
                         userInfo: [NSLocalizedDescriptionKey: "Empty Bible name provided for notes copy operation"])
        }

        print("📂 Starting notes copy for Bible '\(bibleName)'")
        print("   From: \(sourceDirectory.path)")
        print("   To: \(destinationDirectory.path)")

        guard FileManager.default.fileExists(atPath: sourceDirectory.path) else {
            print("❌ Source directory doesn't exist: \(sourceDirectory.path)")
            throw NSError(domain: "DirectFileUtil", code: 103,
                          userInfo: [NSLocalizedDescriptionKey: "Source directory doesn't exist: \(sourceDirectory.path)"])
        }

        var copiedCount = 0
        let defaults = UserDefaults.standard
        let noteKeys = defaults.dictionaryRepresentation().keys.filter { $0.starts(with: "notesArray_\(bibleName)_") }
        
        print("🔍 Found \(noteKeys.count) note arrays to backup for Bible '\(bibleName)'")
        
        for key in noteKeys {
            if let notesArray = defaults.array(forKey: key) as? [[String: Any]] {
                let keyComponents = key.split(separator: "_")
                if keyComponents.count >= 3 {
                    let book = String(keyComponents[2])
                    let chapter = keyComponents.count >= 4 ? String(keyComponents[3]) : "1"
                    
                    let noteFileName = "\(key).json"
                    let noteFileURL = sourceDirectory.appendingPathComponent(noteFileName)
                    
                    do {
                        let jsonData = try JSONSerialization.data(withJSONObject: notesArray, options: [.prettyPrinted])
                        try jsonData.write(to: noteFileURL)
                        
                        let destination = destinationDirectory.appendingPathComponent(noteFileName)
                        try copyFile(from: noteFileURL, to: destination)
                        
                        copiedCount += 1
                        print("✅ Backed up notes for \(book) \(chapter): \(notesArray.count) notes")
                    } catch {
                        print("❌ Failed to save or copy notes for \(book) \(chapter): \(error.localizedDescription)")
                    }
                }
            }
        }
        
        print("📊 Notes backup complete: \(copiedCount) chapters with notes")
        return copiedCount
    }
    
    static func restoreNotesData(from sourceDirectory: URL, bibleName: String) throws -> Int {
        guard !bibleName.isEmpty else {
            print("❌ Cannot restore notes - Bible name is empty")
            throw NSError(domain: "DirectFileUtil", code: 100,
                         userInfo: [NSLocalizedDescriptionKey: "Empty Bible name provided for notes restore operation"])
        }
        
        print("📂 Starting notes restore for Bible '\(bibleName)'")
        print("   From: \(sourceDirectory.path)")
        
        guard FileManager.default.fileExists(atPath: sourceDirectory.path) else {
            print("❌ Source directory doesn't exist: \(sourceDirectory.path)")
            throw NSError(domain: "DirectFileUtil", code: 103,
                          userInfo: [NSLocalizedDescriptionKey: "Source directory doesn't exist: \(sourceDirectory.path)"])
        }
        
        let defaults = UserDefaults.standard
        
        let existingNoteKeys = defaults.dictionaryRepresentation().keys.filter { $0.starts(with: "notesArray_\(bibleName)_") }
        for key in existingNoteKeys {
            defaults.removeObject(forKey: key)
            print("🗑️ Removed existing notes for key: \(key)")
        }
        
        var restoredCount = 0
        
        do {
            let files = try FileManager.default.contentsOfDirectory(at: sourceDirectory, includingPropertiesForKeys: nil)
            let noteFiles = files.filter { $0.lastPathComponent.starts(with: "notesArray_\(bibleName)_") && $0.pathExtension == "json" }
            
            for file in noteFiles {
                let key = file.deletingPathExtension().lastPathComponent
                
                do {
                    let data = try Data(contentsOf: file)
                    if let notesArray = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                        defaults.set(notesArray, forKey: key)
                        restoredCount += 1
                        print("✅ Restored notes for key: \(key) - \(notesArray.count) notes")
                    }
                } catch {
                    print("❌ Failed to read or restore notes from \(file.lastPathComponent): \(error.localizedDescription)")
                }
            }
        } catch {
            print("❌ Error accessing source directory contents: \(error.localizedDescription)")
            throw error
        }
        
        print("📊 Notes restore complete: \(restoredCount) chapters with notes")
        return restoredCount
    }

    static func deleteAllNotes(for bibleName: String) throws -> Int {
        guard !bibleName.isEmpty else {
            print("⚠️ Cannot delete notes with empty Bible name")
            return 0
        }
        
        let defaults = UserDefaults.standard
        let noteKeys = defaults.dictionaryRepresentation().keys.filter { $0.starts(with: "notesArray_\(bibleName)_") }
        
        print("🔍 Found \(noteKeys.count) note arrays to delete for Bible '\(bibleName)'")
        
        var deletedCount = 0
        for key in noteKeys {
            defaults.removeObject(forKey: key)
            deletedCount += 1
            print("🗑️ Deleted notes for key: \(key)")
        }
        
        print("✅ Deleted \(deletedCount) chapter note arrays for Bible '\(bibleName)'.")
        return deletedCount
    }

    static func hasNotes(for bibleName: String) -> Bool {
        guard !bibleName.isEmpty else {
            print("⚠️ Cannot check notes with empty Bible name")
            return false
        }
        
        let defaults = UserDefaults.standard
        let noteKeys = defaults.dictionaryRepresentation().keys.filter { $0.starts(with: "notesArray_\(bibleName)_") }
        
        for key in noteKeys {
            if let notesArray = defaults.array(forKey: key) as? [[String: Any]], !notesArray.isEmpty {
                return true
            }
        }
        
        return false
    }

    static func migrateChapterNotes(from oldBibleName: String, to newBibleName: String) -> Int {
        guard !oldBibleName.isEmpty && !newBibleName.isEmpty else {
            print("⚠️ Cannot migrate notes with empty Bible name(s)")
            return 0
        }
        
        print("🔄 Starting migration of chapter notes from Bible '\(oldBibleName)' to '\(newBibleName)'")
        
        let defaults = UserDefaults.standard
        let oldNotePrefix = "notesArray_\(oldBibleName)_"
        let newNotePrefix = "notesArray_\(newBibleName)_"
        
        var migratedCount = 0
        
        let noteKeys = defaults.dictionaryRepresentation().keys.filter { $0.starts(with: oldNotePrefix) }
        
        for oldKey in noteKeys {
            if let notesArray = defaults.array(forKey: oldKey) as? [[String: Any]], !notesArray.isEmpty {
                let newKey = oldKey.replacingOccurrences(of: oldNotePrefix, with: newNotePrefix)
                
                defaults.set(notesArray, forKey: newKey)
                
                let bookChapter = oldKey.replacingOccurrences(of: oldNotePrefix, with: "")
                print("✓ Migrated \(notesArray.count) notes from '\(oldKey)' to '\(newKey)'")
                
                defaults.removeObject(forKey: oldKey)
                
                migratedCount += 1
            }
        }
        
        print("📊 Notes migration complete: \(migratedCount) chapters with notes migrated")
        return migratedCount
    }
}