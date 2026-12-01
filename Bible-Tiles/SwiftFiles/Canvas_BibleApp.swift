import SwiftUI
import PencilKit
import Combine

@main
struct Canvas_BibleApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("hasLaunchedBefore") private var hasLaunchedBefore = false
    @StateObject private var persistenceController = PersistenceController.shared

    @StateObject var noteManager = BibleNoteManager()
    @StateObject var backupManager = BibleBackupManager()
    @StateObject var bookmarkManager = BookmarkManager()
    @StateObject var measurements = AppMeasurements.shared

    @State private var bibles: [String]
    @AppStorage("selectedBible") private var selectedBible: String = ""
    @State private var refreshTimer: Timer?

    @State private var showLaunchScreen = true

    init() {
        if let loadedBibles = UserDefaults.standard.array(forKey: "bibles") as? [String] {
             _bibles = State(initialValue: loadedBibles)
             print("App Init: Initialized bibles from UserDefaults: \(loadedBibles)")
        } else {
             _bibles = State(initialValue: [])
             print("App Init: 'bibles' key not found in UserDefaults or is not a [String]. Initializing as empty [].")
        }

        // Initialize measurements without clearing cache
        measurements.initializeMeasurements()
        migrateOldBibleReferences()
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if hasLaunchedBefore {
                    LibraryView(bibles: $bibles, selectedBible: $selectedBible)
                        .environmentObject(noteManager)
                        .environmentObject(backupManager)
                        .environmentObject(bookmarkManager)
                        .environmentObject(persistenceController)
                        .environment(\.managedObjectContext, persistenceController.container.viewContext)
                } else {
                    WelcomeView(
                        hasLaunchedBefore: $hasLaunchedBefore,
                        bibles: $bibles,
                        selectedBible: $selectedBible
                    )
                    .environmentObject(noteManager)
                    .environmentObject(backupManager)
                    .environmentObject(bookmarkManager)
                    .environmentObject(persistenceController)
                    .environment(\.managedObjectContext, persistenceController.container.viewContext)
                }

                // Launch screen
                if showLaunchScreen {
                    LaunchScreenView()
                        .transition(.opacity)
                        .zIndex(2)
                        .onAppear {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                withAnimation(.easeOut(duration: 0.5)) {
                                    showLaunchScreen = false
                                }
                            }
                        }
                }
            }
            .onAppear(perform: setupApp)
            .onChange(of: bibles) { UserDefaults.standard.set($0, forKey: "bibles") }
            .onChange(of: scenePhase, perform: handleScenePhaseChange)
        }
    }

    private func setupApp() {
        validateSelectedBible()
        setupCloudKitSyncObserver()
        // Keep the Bible list in Core Data / iCloud too (it used to live only in UserDefaults),
        // then rebuild the list from Core Data right away instead of waiting for a sync event.
        persistenceController.ensureLibraryRecords(for: bibles)
        refreshBiblesFromCoreData()
    }

    private func validateSelectedBible() {
        if !bibles.isEmpty && !bibles.contains(selectedBible) {
            selectedBible = bibles.first ?? ""
        } else if bibles.isEmpty && !selectedBible.isEmpty {
            selectedBible = ""
        }
    }
    
    private func handleScenePhaseChange(_ newPhase: ScenePhase) {
        if newPhase == .background {
            persistenceController.triggerCloudKitSync { error in
                if let error = error {
                    print("App State: Failed to sync on background: \(error.localizedDescription)")
                } else {
                    print("App State: Successfully synced on background")
                }
            }
        }
    }

    private func migrateOldBibleReferences() {
        let defaults = UserDefaults.standard
        let keys = defaults.dictionaryRepresentation().keys
        
        keys.forEach { key in
            if key.hasPrefix("translation_") {
                let bibleName = String(key.dropFirst("translation_".count))
                if defaults.object(forKey: "coverIndex_\(bibleName)") == nil {
                    defaults.set(0, forKey: "coverIndex_\(bibleName)")
                }
                if defaults.string(forKey: key) == "bible" {
                    defaults.set("ASV", forKey: key)
                }
            }
        }
    }
    
    private func setupCloudKitSyncObserver() {
        NotificationCenter.default.removeObserver(self, name: .cloudKitSyncCompleted, object: nil)
        
        NotificationCenter.default.addObserver(
            forName: .cloudKitSyncCompleted,
            object: nil,
            queue: .main
        ) { [self] _ in
            print("🔄 App State: Received CloudKit sync completion notification")
            
            self.refreshTimer?.invalidate()
            self.refreshTimer = Timer.scheduledTimer(withTimeInterval: 8.0, repeats: false) { _ in
                print("🔄 Debounced Timer Fired: Refreshing Bibles from Core Data...")
                self.refreshBiblesFromCoreData()
            }
        }
        
        print("🔄 App State: Set up CloudKit sync completion observer")
    }
    
    private func refreshBiblesFromCoreData() {
        persistenceController.fetchUniqueBiblesWithTranslations { bibleData in
            if bibleData.isEmpty {
                print("🔄 App State: No Bibles found in Core Data after sync")
                return
            }
            
            print("🔄 App State: Found \(bibleData.count) Bibles in Core Data after sync")

            // Existing Bibles were found (e.g. after a reinstall, offload or on a new device):
            // show the library with them instead of the "create your first Bible" welcome screen.
            if !self.hasLaunchedBefore {
                self.hasLaunchedBefore = true
                print("🔄 App State: Restored existing Bibles; showing library")
            }
            
            var mergedBibles = Set<String>(self.bibles)
            let syncedBibleNames = bibleData.map { $0.bibleName }
            mergedBibles.formUnion(syncedBibleNames)
            
            let sortedBibles = Array(mergedBibles).sorted()
            
            let hasNewBibles = Set(sortedBibles) != Set(self.bibles)
            
            if hasNewBibles {
                print("🔄 App State: Updating bibles array with synced data: \(sortedBibles)")
                self.bibles = sortedBibles
                UserDefaults.standard.set(sortedBibles, forKey: "bibles")
                
                for bible in bibleData {
                    let translationKey = "translation_\(bible.bibleName)"
                    // Fill in only missing codes; never replace the translation this device already uses.
                    if UserDefaults.standard.string(forKey: translationKey) == nil,
                       let translationCode = PersistenceController.validTranslationCode(bible.translationCode) {
                        UserDefaults.standard.set(translationCode, forKey: translationKey)
                        print("🔄 App State: Saved translation code '\(translationCode)' for Bible '\(bible.bibleName)'")
                    }
                    let coverKey = "coverIndex_\(bible.bibleName)"
                    if UserDefaults.standard.object(forKey: coverKey) == nil, let coverIndex = bible.coverIndex {
                        UserDefaults.standard.set(coverIndex, forKey: coverKey)
                    }
                }
                
                UserDefaults.standard.synchronize()
                
                if self.selectedBible.isEmpty && !sortedBibles.isEmpty {
                    self.selectedBible = sortedBibles.first!
                    print("🔄 App State: Set selectedBible to first available: \(self.selectedBible)")
                }
            } else {
                print("🔄 App State: No new Bibles found in sync")
            }
        }
    }
}

struct LaunchScreenView: View {
    @State private var isAnimating = false
    
    var body: some View {
        ZStack {
            DS.Color.bg.ignoresSafeArea()

            Image("CanvasBibleLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 112, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous))
                .opacity(isAnimating ? 1.0 : 0.0)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.45)) {
                isAnimating = true
            }
        }
    }
}
