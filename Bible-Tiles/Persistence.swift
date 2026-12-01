//
//  Persistence.swift
//  Bible-Tiles
//
//  Created by Joseph Yaksich on 4/10/25.
//

import CoreData
import CloudKit
import Combine

class PersistenceController: ObservableObject { // Changed struct to class and added ObservableObject
    static let shared = PersistenceController()
    
    // Queue for sync operations
    private let syncQueue = DispatchQueue(label: "com.bibletiles.syncQueue", qos: .utility)
    
    // Publish sync state for UI feedback
    private var isSyncing: Bool = false // Changed from @Published
    @Published var lastSyncError: Error? = nil
    @Published var lastSyncDate: Date? = nil

    /// True when the on-disk store could not be opened at launch and the app is running on a
    /// temporary in-memory store for this session. The user's store file and iCloud data are
    /// left untouched and are opened again on the next launch.
    private(set) var isUsingTemporaryStore = false

    @MainActor
    static let preview: PersistenceController = {
        let result = PersistenceController(inMemory: true)
        let viewContext = result.container.viewContext
        // Removed preview Item creation code as Item entity is no longer used
        // You can add preview code for your actual entities here if needed
        return result
    }()

    let container: NSPersistentCloudKitContainer

    init(inMemory: Bool = false) {
        container = NSPersistentCloudKitContainer(name: "Bible_Tiles")
        
        // Configure the CloudKit integration
        if !inMemory {
            guard let description = container.persistentStoreDescriptions.first else {
                fatalError("Failed to retrieve a persistent store description.")
            }
            
            // Enable history tracking and remote change notifications
            description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
            description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
            
            // Configure CloudKit container
            let cloudKitOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: "iCloud.com.bibletiles.Bible-Tiles")
            // Make sure our CloudKit schema matches our CoreData schema
            cloudKitOptions.databaseScope = .private
            description.cloudKitContainerOptions = cloudKitOptions
            
            print("📱 CloudKit Integration: Configured persistent store with CloudKit options")
        } else {
            container.persistentStoreDescriptions.first!.url = URL(fileURLWithPath: "/dev/null")
        }
        
        var storeLoadError: NSError?
        container.loadPersistentStores(completionHandler: { (storeDescription, error) in
            if let error = error as NSError? {
                print("📱 CloudKit Integration ERROR: Failed to load persistent stores: \(error), \(error.userInfo)")
                storeLoadError = error
            } else {
                print("📱 CloudKit Integration: Successfully loaded persistent store: \(storeDescription)")
            }
        })

        // Previously this called fatalError, which crashed the app at launch (white screen).
        // Never delete or replace the store file here: it holds the user's Bibles and notes.
        if storeLoadError != nil, !inMemory, let original = container.persistentStoreDescriptions.first {
            // 1) Open the same on-disk store without CloudKit mirroring for this session, so the
            //    user's local Bibles and notes are still available. The iCloud container setting is
            //    unchanged and mirroring resumes on the next launch.
            storeLoadError = nil
            if let localOnly = original.copy() as? NSPersistentStoreDescription {
                localOnly.cloudKitContainerOptions = nil
                container.persistentStoreDescriptions = [localOnly]
                container.loadPersistentStores { storeDescription, error in
                    if let error = error as NSError? {
                        print("📱 CoreData ERROR: Local-only retry failed: \(error), \(error.userInfo)")
                        storeLoadError = error
                    } else {
                        print("📱 CoreData: Opened local store without iCloud mirroring for this session: \(storeDescription)")
                    }
                }
            }

            // 2) Last resort: a temporary in-memory store so the app opens instead of crashing.
            if storeLoadError != nil || container.persistentStoreCoordinator.persistentStores.isEmpty {
                let temporary = NSPersistentStoreDescription()
                temporary.type = NSInMemoryStoreType
                container.persistentStoreDescriptions = [temporary]
                container.loadPersistentStores { _, error in
                    if let error = error {
                        print("📱 CoreData ERROR: Temporary in-memory store failed: \(error)")
                    } else {
                        print("📱 CoreData: Using a temporary in-memory store for this session")
                    }
                }
                isUsingTemporaryStore = true
            }
        }

        // Enable automatic merging of changes
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        
        // Set up CloudKit change notifications
        setupCloudKitNotifications()
        
        // Trigger an initial sync when the app launches
        triggerInitialSync()
    }
    
    // MARK: - CloudKit Sync Methods
    
    private func setupCloudKitNotifications() {
        // Listen for remote database changes from CloudKit
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(processRemoteChanges),
            name: .NSPersistentStoreRemoteChange,
            object: container.persistentStoreCoordinator
        )
        print("📱 CloudKit Integration: Set up notifications for remote changes")
    }
    
    @objc private func processRemoteChanges(_ notification: Notification) {
        print("📱 CloudKit Integration: Received remote change notification")
        
        // Process remote changes in background
        // Removed setting isSyncing = true here
        syncQueue.async {
        }
        syncQueue.async {
            
            // Fetch and merge changes
            self.container.performBackgroundTask { context in
                // Ensure we have the latest data
                do {
                    try context.save()
                    print("📱 CloudKit Integration: Background context saved")
                    
                    // Removed setting isSyncing = false here
                    DispatchQueue.main.async {
                        self.lastSyncDate = Date()
                        print("📱 CloudKit Integration: Finished processing remote changes at \(Date())")
                        
                        // Post notification that CloudKit sync completed (for remote changes)
                        NotificationCenter.default.post(name: .cloudKitSyncCompleted, object: nil)
                    }
                } catch {
                    print("📱 CloudKit Integration ERROR: Failed to save context after remote changes: \(error)")
                    // Removed setting isSyncing = false here
                    DispatchQueue.main.async {
                        self.lastSyncError = error
                    }
                }
            }
        }
    }
    
    /// Initiates a full CloudKit sync immediately
    func triggerCloudKitSync(completion: ((Error?) -> Void)? = nil) {
        print("📱 CloudKit Integration: Manual sync requested")
        // Removed setting isSyncing = true here
        syncQueue.async {
        }
        syncQueue.async {
            
            // Save any pending changes in the view context first
            let viewContext = self.container.viewContext
            if viewContext.hasChanges {
                do {
                    try viewContext.save()
                    print("📱 CloudKit Integration: Saved view context changes before sync")
                } catch {
                    print("📱 CloudKit Integration ERROR: Failed to save view context: \(error)")
                    // Removed setting isSyncing = false here
                    DispatchQueue.main.async {
                        self.lastSyncError = error
                        completion?(error)
                    }
                    return
                }
            }
            
            // Perform sync using a background task
            self.container.performBackgroundTask { context in
                // Ensure we're working with the latest data
                context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
                
                // Force a CloudKit sync by modifying and saving a sentinel object
                // This creates a "sync marker" that ensures CloudKit processes all pending changes
                let syncMarker = self.getOrCreateSyncMarker(in: context)
                syncMarker.lastSyncDate = Date()
                
                do {
                    try context.save()
                    print("📱 CloudKit Integration: Background sync completed at \(syncMarker.lastSyncDate!)")
                    
                    // Removed setting isSyncing = false here
                    DispatchQueue.main.async {
                        self.lastSyncDate = syncMarker.lastSyncDate
                        self.lastSyncError = nil
                        print("📱 CloudKit Integration: Manual sync completed successfully")
                        
                        // Post notification that CloudKit sync completed
                        NotificationCenter.default.post(name: .cloudKitSyncCompleted, object: nil)
                        
                        completion?(nil)
                    }
                } catch {
                    print("📱 CloudKit Integration ERROR: Manual sync failed: \(error)")
                    // Removed setting isSyncing = false here
                    DispatchQueue.main.async {
                        self.lastSyncError = error
                        completion?(error)
                    }
                }
            }
        }
    }
    
    private func triggerInitialSync() {
        // Perform a sync when the app launches to ensure we have the latest data
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self = self else { return }
            print("📱 CloudKit Integration: Performing initial sync")
            self.triggerCloudKitSync { error in
                if let error = error {
                    print("📱 CloudKit Integration ERROR: Initial sync failed: \(error)")
                } else {
                    print("📱 CloudKit Integration: Initial sync completed successfully")
                }
            }
        }
    }
    
    /// Gets or creates a SyncMarker entity to track sync status
    private func getOrCreateSyncMarker(in context: NSManagedObjectContext) -> SyncMarker {
        let fetchRequest: NSFetchRequest<SyncMarker> = SyncMarker.fetchRequest()
        fetchRequest.fetchLimit = 1
        
        do {
            let results = try context.fetch(fetchRequest)
            if let existingMarker = results.first {
                return existingMarker
            }
        } catch {
            print("📱 CloudKit Integration: Error fetching sync marker: \(error)")
        }
        
        // Create a new marker if one doesn't exist
        let newMarker = SyncMarker(context: context)
        // Explicitly set required values to avoid validation errors
        newMarker.id = UUID()
        newMarker.lastSyncDate = Date()
        newMarker.syncStatus = "initial"
        
        print("📱 CloudKit Integration: Created new SyncMarker with ID: \(newMarker.id?.uuidString ?? "unknown")")
        return newMarker
    }
    
    // MARK: - Bible Name Retrieval
    
    /// Fetches all unique Bible names from Core Data entities
    func fetchUniqueBibleNames(completion: @escaping ([String]) -> Void) {
        container.performBackgroundTask { context in
            var uniqueBibleNames = Set<String>()
            
            // Fetch from BibleSettings
            let settingsFetch: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
            
            do {
                let settings = try context.fetch(settingsFetch)
                for setting in settings {
                    if let bibleName = setting.bibleName, !bibleName.isEmpty {
                        uniqueBibleNames.insert(bibleName)
                    }
                }
                print("📱 CoreData: Found \(settings.count) unique Bibles in BibleSettings")
            } catch {
                print("📱 CoreData ERROR: Failed to fetch BibleSettings: \(error)")
            }
            
            // Fetch from DrawingData
            let drawingsFetch: NSFetchRequest<DrawingData> = DrawingData.fetchRequest()
            
            do {
                let drawings = try context.fetch(drawingsFetch)
                for drawing in drawings {
                    if let bibleName = drawing.bibleName, !bibleName.isEmpty {
                        uniqueBibleNames.insert(bibleName)
                    }
                }
                print("📱 CoreData: Found \(uniqueBibleNames.count) total unique Bibles after checking DrawingData")
            } catch {
                print("📱 CoreData ERROR: Failed to fetch DrawingData: \(error)")
            }
            
            // Fetch from TextNote
            let notesFetch: NSFetchRequest<TextNote> = TextNote.fetchRequest()
            
            do {
                let notes = try context.fetch(notesFetch)
                for note in notes {
                    if let bibleName = note.bibleName, !bibleName.isEmpty {
                        uniqueBibleNames.insert(bibleName)
                    }
                }
                print("📱 CoreData: Found \(uniqueBibleNames.count) total unique Bibles after checking TextNotes")
            } catch {
                print("📱 CoreData ERROR: Failed to fetch TextNotes: \(error)")
            }
            
            // Sort them alphabetically
            let sortedNames = uniqueBibleNames.sorted()
            
            print("📱 CoreData: Retrieved \(sortedNames.count) unique Bible names from Core Data")
            
            DispatchQueue.main.async {
                completion(sortedNames)
            }
        }
    }
    
    // MARK: - CloudKit Reset Functions
    
    /// Completely resets all CloudKit data for testing purposes
    /// WARNING: This will delete ALL data in CloudKit. Use with caution.
    func resetAllCloudKitData(completion: @escaping (Error?) -> Void) {
        print("📱 CloudKit Integration: Beginning complete data reset")
        
        let allRecordTypes = ["BibleSettings", "DrawingData", "TextNote", "BookmarkData", "SyncMarker"]
        let group = DispatchGroup()
        var resetError: Error?
        
        // First ensure all pending changes are saved
        if container.viewContext.hasChanges {
            do {
                try container.viewContext.save()
            } catch {
                print("📱 CloudKit Integration ERROR: Could not save context before reset: \(error)")
                completion(error)
                return
            }
        }
        
        // Create a CloudKit container
        let cloudContainer = CKContainer(identifier: "iCloud.com.bibletiles.Bible-Tiles")
        let database = cloudContainer.privateCloudDatabase
        
        // Delete each record type
        for recordType in allRecordTypes {
            group.enter()
            
            let query = CKQuery(recordType: recordType, predicate: NSPredicate(value: true))
            
            database.perform(query, inZoneWith: nil) { (records, error) in
                defer { group.leave() }
                
                // Handle the case where the record type doesn't exist yet
                if let ckError = error as? CKError, 
                   ckError.code == .unknownItem || 
                   ckError.code == .zoneNotFound || 
                   ckError.code == .invalidArguments {
                    print("📱 CloudKit Integration: Record type \(recordType) doesn't exist yet - nothing to delete")
                    return
                }
                
                if let error = error {
                    print("📱 CloudKit Integration ERROR: Failed to query \(recordType): \(error)")
                    resetError = error
                    return
                }
                
                guard let records = records, !records.isEmpty else {
                    print("📱 CloudKit Integration: No \(recordType) records found to delete")
                    return
                }
                
                print("📱 CloudKit Integration: Found \(records.count) \(recordType) records to delete")
                
                let deleteGroup = DispatchGroup()
                
                for record in records {
                    deleteGroup.enter()
                    
                    database.delete(withRecordID: record.recordID) { (recordID, error) in
                        defer { deleteGroup.leave() }
                        
                        if let error = error {
                            print("📱 CloudKit Integration ERROR: Failed to delete \(recordType) record: \(error)")
                            resetError = error
                        } else {
                            print("📱 CloudKit Integration: Successfully deleted \(recordType) record")
                        }
                    }
                }
                
                deleteGroup.wait()
            }
        }
        
        group.notify(queue: .main) {
            // Now also clear local Core Data store
            self.resetLocalCoreData { localError in
                if let localError = localError {
                    print("📱 CloudKit Integration ERROR: Failed to reset local Core Data: \(localError)")
                    completion(localError)
                } else if let resetError = resetError {
                    completion(resetError)
                } else {
                    print("📱 CloudKit Integration: Complete data reset successful")
                    completion(nil)
                }
            }
        }
    }
    
    /// Resets the local Core Data store
    private func resetLocalCoreData(completion: @escaping (Error?) -> Void) {
        print("📱 CoreData: Beginning local data reset")
        
        // Perform batch deletes for each entity type
        let entityNames = ["BibleSettings", "DrawingData", "TextNote", "BookmarkData", "SyncMarker"]
        let context = container.viewContext
        
        do {
            for entityName in entityNames {
                let fetchRequest = NSFetchRequest<NSFetchRequestResult>(entityName: entityName)
                let batchDeleteRequest = NSBatchDeleteRequest(fetchRequest: fetchRequest)
                batchDeleteRequest.resultType = .resultTypeObjectIDs
                
                let result = try context.execute(batchDeleteRequest) as? NSBatchDeleteResult
                if let objectIDs = result?.result as? [NSManagedObjectID] {
                    NSManagedObjectContext.mergeChanges(fromRemoteContextSave: [NSDeletedObjectsKey: objectIDs], into: [context])
                    print("📱 CoreData: Deleted all \(entityName) objects")
                }
            }
            
            try context.save()
            print("📱 CoreData: Local data reset successful")
            completion(nil)
        } catch {
            print("📱 CoreData ERROR: Failed to reset local data: \(error)")
            completion(error)
        }
    }
    
    // MARK: - Bible Data Models
    
    /// Bible data structure for syncing
    struct BibleData {
        let bibleName: String
        let translationCode: String?
        var coverIndex: Int? = nil
    }

    /// Returns the code only if it is a real translation code. The model's default value for
    /// `translationCode` is the literal two-character string `""`, which must not be treated as a code.
    static func validTranslationCode(_ code: String?) -> String? {
        guard let trimmed = code?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty, trimmed != "\"\"" else { return nil }
        return trimmed
    }

    // MARK: - Library Records (Bible list stored in Core Data / iCloud)

    /// Saves (or updates) the BibleSettings record that represents a Bible in the library, so the
    /// Bible list is kept in Core Data and iCloud and not only in UserDefaults on this device.
    func recordBibleInLibrary(name bibleName: String, translationCode: String?, coverIndex: Int?) {
        guard !bibleName.isEmpty, !isUsingTemporaryStore else { return }
        container.performBackgroundTask { context in
            context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
            let fetch: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
            fetch.predicate = NSPredicate(format: "bibleName == %@", bibleName)
            do {
                let existing = try context.fetch(fetch)
                var records = existing
                if records.isEmpty {
                    // A new record gets the same default reading settings the reader would save
                    // on first open, so creating it here doesn't change how the Bible looks.
                    let defaults = TextConfiguration()
                    let record = BibleSettings(context: context)
                    record.guideLinesRaw = Int64(defaults.guideLines.rawValue)
                    record.showVerseNumbers = defaults.showVerseNumbers
                    record.organizedBooks = defaults.organizedBooks
                    record.fontSizeRaw = Int64(defaults.fontSize.rawValue)
                    record.fontFamilyRaw = defaults.fontFamily.rawValue
                    record.redLetterText = defaults.redLetterText
                    record.canvasMovementRaw = defaults.canvasMovement.rawValue
                    record.drawWithFinger = defaults.drawWithFinger
                    records = [record]
                }
                for record in records {
                    // Only write values that changed, so launches don't upload unchanged records.
                    if record.bibleName != bibleName {
                        record.bibleName = bibleName
                    }
                    if let code = PersistenceController.validTranslationCode(translationCode), record.translationCode != code {
                        record.translationCode = code
                    }
                    if let coverIndex = coverIndex, record.coverIndex != Int64(coverIndex) {
                        record.coverIndex = Int64(coverIndex)
                    }
                }
                if context.hasChanges { try context.save() }
                print("📱 CoreData: Recorded Bible '\(bibleName)' in library (\(existing.isEmpty ? "new" : "updated") record)")
            } catch {
                print("📱 CoreData ERROR: Failed to record Bible '\(bibleName)' in library: \(error)")
            }
        }
    }

    /// Moves the library record(s) of a renamed Bible to its new name, so the old name is not
    /// restored into the list and the new name is kept in Core Data / iCloud.
    func renameBibleInLibrary(from oldName: String, to newName: String, translationCode: String?, coverIndex: Int?) {
        guard !oldName.isEmpty, !newName.isEmpty, !isUsingTemporaryStore else { return }
        container.performBackgroundTask { context in
            context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
            // The library list is rebuilt from these records at launch, so every record still
            // carrying the old name would bring the old name back as a separate Bible.
            let predicate = NSPredicate(format: "bibleName == %@", oldName)
            do {
                let settingsFetch: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
                settingsFetch.predicate = predicate
                for record in try context.fetch(settingsFetch) { record.bibleName = newName }
                let notesFetch: NSFetchRequest<TextNote> = TextNote.fetchRequest()
                notesFetch.predicate = predicate
                for record in try context.fetch(notesFetch) { record.bibleName = newName }
                let bookmarksFetch: NSFetchRequest<BookmarkData> = BookmarkData.fetchRequest()
                bookmarksFetch.predicate = predicate
                for record in try context.fetch(bookmarksFetch) { record.bibleName = newName }
                if context.hasChanges { try context.save() }
            } catch {
                print("📱 CoreData ERROR: Failed to rename library record '\(oldName)': \(error)")
            }
            self.recordBibleInLibrary(name: newName, translationCode: translationCode, coverIndex: coverIndex)
        }
    }

    /// Makes sure every Bible in this device's list has a BibleSettings record holding its
    /// translation and cover, so the list can be restored after a reinstall, offload or new device.
    func ensureLibraryRecords(for bibleNames: [String]) {
        guard !isUsingTemporaryStore else { return }
        let defaults = UserDefaults.standard
        for name in bibleNames where !name.isEmpty {
            let code = PersistenceController.validTranslationCode(defaults.string(forKey: "translation_\(name)"))
            let cover = defaults.object(forKey: "coverIndex_\(name)") as? Int
            recordBibleInLibrary(name: name, translationCode: code, coverIndex: cover)
        }
    }
    
    /// Fetches unique Bible names with their translation codes from Core Data entities
    func fetchUniqueBiblesWithTranslations(completion: @escaping ([BibleData]) -> Void) {
        container.performBackgroundTask { context in
            var bibleDataMap = [String: String?]() // [bibleName: translationCode]
            var coverIndexMap = [String: Int]()
            
            // Fetch from BibleSettings
            let settingsFetch: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
            
            do {
                let settings = try context.fetch(settingsFetch)
                for setting in settings {
                    if let bibleName = setting.bibleName, !bibleName.isEmpty {
                        // Keep a valid code if another record for the same Bible already gave one.
                        let code = PersistenceController.validTranslationCode(setting.translationCode)
                        if code != nil || bibleDataMap[bibleName] == nil {
                            // updateValue keeps the Bible in the map even when it has no valid code
                            // (assigning nil through the subscript would remove the entry).
                            bibleDataMap.updateValue(code, forKey: bibleName)
                        }
                        if coverIndexMap[bibleName] == nil || setting.coverIndex != 0 {
                            coverIndexMap[bibleName] = Int(setting.coverIndex)
                        }
                    }
                }
                print("📱 CoreData: Found \(settings.count) unique Bibles in BibleSettings")
            } catch {
                print("📱 CoreData ERROR: Failed to fetch BibleSettings: \(error)")
            }
            
            // Fetch from DrawingData for any missing translation codes
            let drawingsFetch: NSFetchRequest<DrawingData> = DrawingData.fetchRequest()
            
            do {
                let drawings = try context.fetch(drawingsFetch)
                for drawing in drawings {
                    if let bibleName = drawing.bibleName, !bibleName.isEmpty {
                        // Only add if we don't already have a translation code for this Bible
                        if bibleDataMap[bibleName] == nil || bibleDataMap[bibleName]!?.isEmpty == true {
                            // We don't store translationCode in DrawingData, so we use UserDefaults as fallback
                            // This will help with the migration
                            let translationCode = UserDefaults.standard.string(forKey: "translation_\(bibleName)")
                            bibleDataMap[bibleName] = translationCode
                        }
                    }
                }
                print("📱 CoreData: Found \(bibleDataMap.count) total unique Bibles after checking DrawingData")
            } catch {
                print("📱 CoreData ERROR: Failed to fetch DrawingData: \(error)")
            }
            
            // Fetch from TextNote for any still missing translation codes
            let notesFetch: NSFetchRequest<TextNote> = TextNote.fetchRequest()
            
            do {
                let notes = try context.fetch(notesFetch)
                for note in notes {
                    if let bibleName = note.bibleName, !bibleName.isEmpty {
                        // Only add if we don't already have a translation code for this Bible
                        if bibleDataMap[bibleName] == nil || bibleDataMap[bibleName]!?.isEmpty == true {
                            // We don't store translationCode in TextNote, so we use UserDefaults as fallback
                            let translationCode = UserDefaults.standard.string(forKey: "translation_\(bibleName)")
                            bibleDataMap[bibleName] = translationCode
                        }
                    }
                }
                print("📱 CoreData: Found \(bibleDataMap.count) total unique Bibles after checking TextNotes")
            } catch {
                print("📱 CoreData ERROR: Failed to fetch TextNotes: \(error)")
            }
            
            // Convert the map to an array of BibleData
            let bibleDataArray = bibleDataMap.map { BibleData(bibleName: $0.key, translationCode: $0.value ?? "", coverIndex: coverIndexMap[$0.key]) }
            let sortedBibleData = bibleDataArray.sorted { $0.bibleName < $1.bibleName }
            
            print("📱 CoreData: Retrieved \(sortedBibleData.count) unique Bible names with translation codes")
            
            DispatchQueue.main.async {
                completion(sortedBibleData)
            }
        }
    }
}
