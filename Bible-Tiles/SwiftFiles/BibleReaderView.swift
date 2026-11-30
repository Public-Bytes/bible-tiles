import SwiftUI
import PencilKit
import CoreData 

struct NoteEditData: Identifiable {
    var id: String { noteID }
    var noteID: String
    var noteText: String
}

struct BibleReaderView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.managedObjectContext) private var viewContext 
    @EnvironmentObject var noteManager: BibleNoteManager 
    @EnvironmentObject var bookmarkManager: BookmarkManager
    @StateObject private var measurements = AppMeasurements.shared

    @Binding var bibles: [String]
    @Binding var selectedBible: String

    @State private var previousSelectedBible: String

    @State private var currentBook: String
    @State private var currentChapter: Int

    @State private var allVerses: [Verse] = []
    @State private var originalChapters: [Int] = []

    @State private var showSearchSheet = false
    @State private var showBookmarkListSheet = false
    @State private var isTopMenuVisible: Bool = true
    @State private var isTabsExpanded: Bool = false
    @State private var tabDragOffset: CGFloat = 0

    @State private var showTextConfig = false
    @State private var textConfig: TextConfiguration

    @State private var menuHeight: CGFloat = 80
    @State private var forceReloadID = UUID()
    @State private var showNotesSheet: Bool = false
    
    // State for showing the measurement notification
    @State private var showMeasurementNotification: Bool = false

    @State private var currentChapterNotes: [NoteDisplayData] = []

    @State private var editingNoteData: NoteEditData?
    @State private var showEditNoteSheet: Bool = false

    @State private var chaptersWithNotes: Set<Int> = []
    @State private var chaptersWithDrawings: Set<Int> = []

    init(bibles: Binding<[String]>, selectedBible: Binding<String>) {
        self._bibles = bibles
        self._selectedBible = selectedBible

        let initialSelectedBibleValue = selectedBible.wrappedValue
        let defaultBook = "Genesis"
        let defaultChapter = 1

        let context = PersistenceController.shared.container.viewContext 
        let initialPosition = Self.loadPositionFromCoreDataSync(for: initialSelectedBibleValue, context: context)

        _currentBook = State(initialValue: initialPosition?.book ?? defaultBook)
        _currentChapter = State(initialValue: initialPosition?.chapter ?? defaultChapter)
        _previousSelectedBible = State(initialValue: initialSelectedBibleValue)

        _textConfig = State(initialValue: TextConfiguration())
        print("BibleReaderView.init: Initial Book=\(initialPosition?.book ?? defaultBook), Chapter=\(initialPosition?.chapter ?? defaultChapter)")
    }

    @ViewBuilder
    private var mainContentView: some View {
        if #available(iOS 17.0, *) {
            ZStack { // Removed alignment: .bottom
                VStack(spacing: 0) {
                    topMenuView

                    BibleChapterView(
                        bibleName: selectedBible,
                        book: currentBook,
                        chapter: currentChapter,
                        allVerses: allVerses,
                        notes: currentChapterNotes, textConfig: textConfig,
                        isTopMenuVisible: isTopMenuVisible,
                        menuHeight: menuHeight
                    )
                    .id("\(selectedBible)-\(forceReloadID)") // Keep the ID for forcing reloads
                    .background(Color.canvasPrimaryBackground)
                }
                
                // Measurement Notification View
                if showMeasurementNotification {
                    Text("Setting up layout(once per font/size/translation)")
                        .font(.caption)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.6))
                        .foregroundColor(.white)
                        .cornerRadius(10)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                        .allowsHitTesting(false) // Prevent interaction
                }
            }
            .onAppear {
                print(">>> BibleReaderView.onAppear: START - Current bibles state: \(bibles)")

                guard !selectedBible.isEmpty else {
                    print(">>> BibleReaderView.onAppear: selectedBible is empty, cannot load.")
                    return
                }
                if (!bibles.contains(selectedBible)) {
                    selectedBible = bibles.first ?? ""
                    guard !selectedBible.isEmpty else { return } 
                }

                loadTextConfigurationFromCoreData()
                loadAllVerses(forBible: selectedBible) 
                loadNotesForCurrentChapter()
            }
            .onChange(of: currentBook) { oldBook, newBook in
                loadOriginalChapters(forBook: newBook)
                loadNotesForCurrentChapter()
                savePositionToCoreData() 
            }
            .onChange(of: currentChapter) { oldChapter, newChapter in
                loadNotesForCurrentChapter()
                savePositionToCoreData() 
            }
            .onChange(of: selectedBible) { oldBible, newBible in
                savePositionToCoreData(bibleName: oldBible, book: currentBook, chapter: currentChapter)

                if let position = loadPositionFromCoreData(for: newBible) {
                    currentBook = position.book
                    currentChapter = position.chapter
                    print("Loaded position for \(newBible) from Core Data: \(position.book) \(position.chapter)")
                } else {
                    currentBook = "Genesis" 
                    currentChapter = 1
                    print("Defaulting position for \(newBible) to Genesis 1")
                    savePositionToCoreData(bibleName: newBible, book: currentBook, chapter: currentChapter)
                }

                previousSelectedBible = newBible
                loadOriginalChapters(forBook: currentBook) 
                loadTextConfigurationFromCoreData() 
                loadAllVerses(forBible: newBible)
                loadNotesForCurrentChapter() 

                forceReloadID = UUID() 
            }
            .onChange(of: textConfig) { _, newConfig in // Use newConfig
                saveTextConfiguration() 
                let translationKey = "translation_\(selectedBible)"
                let translationCode = UserDefaults.standard.string(forKey: translationKey) ?? "BBE"
                // Trigger calculation immediately when textConfig changes
                measurements.preCalculateChapterSizes(
                    allVerses: allVerses,
                    textConfig: newConfig, // Pass the new config
                    isTopMenuVisible: isTopMenuVisible,
                    translationCode: translationCode
                )
            }
            // Removed onChange(of: showTextConfig) as calculation is now tied to textConfig change
            .onDisappear {
                savePositionToCoreData() 
            }
            // Add listener for automatic reload on new config measurement completion
            .onReceive(NotificationCenter.default.publisher(for: .configMeasurementsUpdated)) { notification in
                guard let userInfo = notification.userInfo,
                      let notifiedTranslationCode = userInfo["translationCode"] as? String,
                      let notifiedConfigKey = userInfo["configKey"] as? String else {
                    print("📏 BibleReaderView: Received configMeasurementsUpdated notification with missing info.")
                    return
                }
                
                let currentTranslationKey = "translation_\(selectedBible)"
                let currentTranslationCode = UserDefaults.standard.string(forKey: currentTranslationKey) ?? "BBE"
                let currentConfigKey = measurements.configCombinationKey(
                    fontFamily: textConfig.fontFamily.rawValue,
                    fontSize: textConfig.fontSize.rawValue,
                    translationCode: currentTranslationCode
                )
                
                // Only reload if the notification is for the currently active bible and config
                if notifiedTranslationCode == currentTranslationCode && notifiedConfigKey == currentConfigKey {
                    print("📏 BibleReaderView: Received relevant configMeasurementsUpdated notification. Forcing view refresh and showing notification.")
                    
                    // Show the notification briefly
                    withAnimation {
                        showMeasurementNotification = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { // Show for 2.5 seconds
                        withAnimation {
                            showMeasurementNotification = false
                        }
                    }
                    
                    // Force UI reload with a UUID change
                    self.forceReloadID = UUID()
                    
                    // Also force canvas recenter to ensure proper position
                    NotificationCenter.default.post(name: NSNotification.Name("RecenterCanvasView"), object: nil)
                    
                    // Post notification that measurements changed to force redraw in BibleChapterView if needed
                    NotificationCenter.default.post(name: NSNotification.Name("MeasurementsUpdated"), object: nil)
                    
                    print("📏 BibleReaderView: Chapter refreshed automatically with new measurements.")
                } else {
                    print("📏 BibleReaderView: Received configMeasurementsUpdated notification for different config/translation. Ignoring. (Notified: \(notifiedConfigKey), Current: \(currentConfigKey))")
                }
            }
        } else {
            Text("iOS 17 or later required.")
        }
    }

    @ViewBuilder
    private var topMenuView: some View {
        VStack(spacing: 0) {
            HStack(spacing: DS.Space.sm) {
                if isTopMenuVisible {
                    Button(action: { showSearchSheet = true }) {
                        Image(systemName: "magnifyingglass")
                    }
                    .buttonStyle(IconButtonStyle(tint: DS.Color.textPrimary))

                    Text(currentBook)
                        .font(DS.Font.headline)
                        .foregroundColor(DS.Color.textPrimary)
                        .lineLimit(1)
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                isTabsExpanded.toggle()
                            }
                        }
                        .contentShape(Rectangle())

                    Spacer()

                    Button {
                        NotificationCenter.default.post(name: NSNotification.Name("RecenterCanvasView"), object: nil)
                    } label: {
                        Image(systemName: "mappin.and.ellipse")
                    }
                    .buttonStyle(IconButtonStyle(tint: DS.Color.textPrimary))

                    Button {
                        textConfig.drawWithFinger.toggle()
                    } label: {
                        Image(systemName: textConfig.drawWithFinger ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle")
                    }
                    .buttonStyle(IconButtonStyle(tint: textConfig.drawWithFinger ? DS.Color.accent : DS.Color.textPrimary))

                    Button {
                        let isBookmarked = bookmarkManager.isBookmarked(bibleName: selectedBible, book: currentBook, chapter: currentChapter)
                        if isBookmarked {
                            bookmarkManager.removeBookmark(for: selectedBible, book: currentBook, chapter: currentChapter)
                        } else {
                            bookmarkManager.addBookmark(bibleName: selectedBible, book: currentBook, chapter: currentChapter)
                        }
                    } label: {
                        Image(systemName: bookmarkManager.isBookmarked(bibleName: selectedBible, book: currentBook, chapter: currentChapter) ? "bookmark.fill" : "bookmark")
                    }
                    .buttonStyle(IconButtonStyle(tint: DS.Color.textPrimary))

                    Button { showBookmarkListSheet = true } label: {
                        Image(systemName: "folder.fill")
                    }
                    .buttonStyle(IconButtonStyle(tint: DS.Color.textPrimary))

                    Button {
                        print("Add text note tapped")
                        showNotesSheet = true
                    } label: {
                        Image(systemName: "note.text.badge.plus")
                    }
                    .buttonStyle(IconButtonStyle(tint: DS.Color.textPrimary))

                    Button { withAnimation { showTextConfig.toggle() } } label: {
                        Image(systemName: "gearshape.fill")
                    }
                    .buttonStyle(IconButtonStyle(tint: showTextConfig ? DS.Color.accent : DS.Color.textPrimary))

                    Button { dismiss() } label: {
                        Image(systemName: "books.vertical.fill")
                    }
                    .buttonStyle(IconButtonStyle(tint: DS.Color.textPrimary))
                }

                Button {
                    withAnimation(.easeInOut) {
                        isTopMenuVisible.toggle()
                    }
                } label: {
                    Image(systemName: isTopMenuVisible ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(IconButtonStyle(tint: DS.Color.textSecondary))
            }
            .frame(height: 56)
            .padding(.horizontal, DS.Space.md)

            if isTopMenuVisible {
                Rectangle()
                    .fill(DS.Color.borderSubtle)
                    .frame(height: 1)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DS.Space.md) {
                        ForEach(originalChapters, id: \.self) { ch in
                            ChapterChipView(
                                chapter: ch,
                                isSelected: ch == currentChapter,
                                hasNotes: chaptersWithNotes.contains(ch),
                                hasDrawings: chaptersWithDrawings.contains(ch)
                            )
                            .onTapGesture {
                                withAnimation(.easeInOut) {
                                    currentChapter = ch
                                    loadNotesForCurrentChapter()
                                }
                            }
                        }
                    }
                    .padding(.vertical, DS.Space.sm)
                    .padding(.horizontal, DS.Space.lg)
                }
            }
        }
        .background(.thinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(DS.Color.borderSubtle)
                .frame(height: 1)
        }
        .background(GeometryReader { menuGeo in
            if #available(iOS 17.0, *) {
                Color.clear
                    .onAppear { menuHeight = menuGeo.size.height }
                    .onChange(of: isTopMenuVisible) { _, _ in menuHeight = menuGeo.size.height }
                    .onChange(of: menuHeight) { _, _ in
                        measurements.preCalculateChapterSizes(
                            allVerses: allVerses,
                            textConfig: textConfig,
                            isTopMenuVisible: isTopMenuVisible
                        )
                    }
            } else {
            }
        })
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topTrailing) {
                mainContentView
                    .background(Color.canvasPrimaryBackground.ignoresSafeArea())

                 .sheet(isPresented: $showSearchSheet) {
                     SearchSheetView(allVerses: allVerses) { book, chapter in
                         currentBook = book
                         currentChapter = chapter
                         loadOriginalChapters(forBook: currentBook)
                         loadNotesForCurrentChapter()
                     }
                 }
                 .sheet(isPresented: $showBookmarkListSheet) {
                     BookmarkListView(onSelect: { book, chapter in
                         currentBook = book
                         currentChapter = chapter
                         loadOriginalChapters(forBook: currentBook)
                         loadNotesForCurrentChapter()
                         showBookmarkListSheet = false
                     }, currentBible: selectedBible)
                     .environmentObject(bookmarkManager)
                 }
                 .sheet(isPresented: $showNotesSheet) {
                     ChapterNotesView(
                         bibleName: selectedBible,
                         book: currentBook,
                         chapter: currentChapter
                     )
                     .environment(\.managedObjectContext, viewContext) 
                 }
                 .sheet(item: $editingNoteData, onDismiss: {
                     print("Edit note sheet dismissed.")
                 }) { data in
                     EditNoteView(
                         noteID: data.noteID,
                         noteText: data.noteText,
                         bibleName: selectedBible,
                         book: currentBook,
                         chapter: currentChapter
                     )
                     .environment(\.managedObjectContext, viewContext) 
                 }

                if isTabsExpanded {
                    Color.black.opacity(0.001)
                        .edgesIgnoringSafeArea(.all)
                        .onTapGesture {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                                isTabsExpanded = false
                            }
                        }
                        .gesture(
                            DragGesture(minimumDistance: 20, coordinateSpace: .local)
                                .onEnded { value in
                                    let horizontalDistance = value.translation.width
                                    let swipeThreshold: CGFloat = 50
                                    if (textConfig.canvasMovement == .right && horizontalDistance < -swipeThreshold) ||
                                       (textConfig.canvasMovement != .right && horizontalDistance > swipeThreshold) {
                                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                                            isTabsExpanded = false
                                        }
                                    }
                                }
                        )
                        .zIndex(1)
                }

                if showTextConfig {
                    Color.black.opacity(0.001)
                        .edgesIgnoringSafeArea(.all)
                        .onTapGesture {
                            withAnimation { showTextConfig = false }
                        }
                        .zIndex(2)

                    let horizontalPadding = DS.Space.md
                    let safeWidth = geo.size.width - geo.safeAreaInsets.leading - geo.safeAreaInsets.trailing
                    let panelWidth = min(280, safeWidth - (horizontalPadding * 2))
                    let panelX = geo.safeAreaInsets.leading + safeWidth - horizontalPadding - (panelWidth / 2)

                    TextConfigurationView(textConfig: $textConfig, isShowing: $showTextConfig)
                        .frame(width: panelWidth)
                        .frame(maxHeight: geo.size.height - menuHeight - 40)
                        .background(DS.Color.bgElevated)
                        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                                .stroke(DS.Color.borderSubtle, lineWidth: 1)
                        )
                        .dsShadow(DS.Shadow.lg)
                        .position(x: panelX, y: menuHeight + ((geo.size.height - menuHeight - 40) / 2))
                        .transition(.opacity)
                        .zIndex(3)
                }

                Group {
                    if textConfig.canvasMovement == .right {
                        BookTabsSidePanel(
                            currentBook: $currentBook,
                            isTabsExpanded: $isTabsExpanded,
                            textConfig: textConfig,
                            tabDragOffset: $tabDragOffset,
                            screenWidth: geo.size.width,
                            screenHeight: geo.size.height,
                            menuHeight: menuHeight,
                            isTopMenuVisible: isTopMenuVisible,
                            onSelectBook: { selectedBook in
                                currentBook = selectedBook
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                     withAnimation(.easeOut(duration: 0.3)) { isTabsExpanded = false }
                                }
                            }
                        )
                    } else {
                        BookTabsSidePanel(
                            currentBook: $currentBook,
                            isTabsExpanded: $isTabsExpanded,
                            textConfig: textConfig,
                            tabDragOffset: $tabDragOffset,
                            screenWidth: geo.size.width,
                            screenHeight: geo.size.height,
                            menuHeight: menuHeight,
                            isTopMenuVisible: isTopMenuVisible,
                            onSelectBook: { selectedBook in
                                currentBook = selectedBook
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                     withAnimation(.easeOut(duration: 0.3)) { isTabsExpanded = false }
                                }
                            }
                        )
                    }
                }
                .zIndex(1)

            }
            .background(Color.canvasPrimaryBackground.ignoresSafeArea())
            .onTapGesture(count: 5) {
                DebugUtility.printEnvironmentInfo()
                DebugUtility.scanDocumentsDirectory()
                DebugUtility.scanBackupsDirectory()
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name.bibleBackupFullRestoreCompleted)) { notification in
                if let restoredBibleName = notification.userInfo?["bibleName"] as? String,
                   !restoredBibleName.isEmpty {

                    print("Notification: BibleBackupFullRestoreCompleted received for \(restoredBibleName)")
                    if restoredBibleName == selectedBible {
                        print("Restored Bible matches current view (\(selectedBible)). Reloading data...")
                        loadAllVerses(forBible: selectedBible)
                        loadTextConfigurationFromCoreData() 
                        loadNotesForCurrentChapter() 
                        print("Data reload triggered for \(selectedBible).")
                        forceReloadID = UUID()
                        print("Updated forceReloadID to trigger view recreation.")
                    } else {
                        print("Restored Bible (\(restoredBibleName)) does not match current view (\(selectedBible)). No immediate reload needed.")
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("BibleRestoreRandomNavigation"))) { notification in
                if let book = notification.userInfo?["book"] as? String,
                   let chapter = notification.userInfo?["chapter"] as? Int,
                   let bibleName = notification.userInfo?["bibleName"] as? String,
                   bibleName == selectedBible {
                    withAnimation(.easeInOut(duration: 0.5)) {
                        currentBook = book
                        currentChapter = chapter
                    }
                    loadOriginalChapters(forBook: book)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name.requestEditNoteNotification)) { notification in
                if let userInfo = notification.userInfo,
                   let noteID = userInfo["noteID"] as? String,
                   let noteText = userInfo["noteText"] as? String {
                    editingNoteData = NoteEditData(noteID: noteID, noteText: noteText)
                    showEditNoteSheet = true
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name.requestEditNote)) { notification in
                if let userInfo = notification.userInfo,
                   let noteID = userInfo["noteID"] as? String,
                   let noteText = userInfo["noteText"] as? String {
                    print("BibleReaderView: Received edit request for note ID: \(noteID) with text (\(noteText.count) chars)")

                    let newEditData = NoteEditData(noteID: noteID, noteText: noteText)

                    self.editingNoteData = newEditData
                    print("BibleReaderView: Set state variables - noteID: \(noteID), text length: \(noteText.count)")

                    DispatchQueue.main.async {
                         if self.editingNoteData?.noteID == noteID {
                             self.showEditNoteSheet = true
                             print("BibleReaderView: Showing edit sheet with data - ID: \(self.editingNoteData?.noteID ?? "nil")")
                         } else {
                             print("BibleReaderView: Data changed before sheet could be shown. Aborting presentation.")
                         }
                    }
                } else {
                    print("BibleReaderView: Received edit request with incomplete data")
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("DrawingUpdated"))) { notification in
                if let bibleName = notification.userInfo?["bibleName"] as? String,
                   let book = notification.userInfo?["book"] as? String,
                   let chapter = notification.userInfo?["chapter"] as? Int,
                   let hasStrokes = notification.userInfo?["hasStrokes"] as? Bool,
                   bibleName == selectedBible && book == currentBook {

                    if hasStrokes {
                        chaptersWithDrawings.insert(chapter)
                    } else {
                        chaptersWithDrawings.remove(chapter)
                    }
                }
            }
        }
    }

    private func loadAllVerses(forBible bibleName: String) {
        let translationKey = "translation_\(bibleName)"
        let translationCode = UserDefaults.standard.string(forKey: translationKey) ?? "BBE"
        print("Helper: Loading verses for '\(bibleName)' using translation code '\(translationCode)'")

        if let verses = BibleLoader.loadBibleText(from: translationCode) {
            allVerses = verses
            print("Helper: Loaded \(allVerses.count) verses for \(translationCode).")
            loadOriginalChapters(forBook: currentBook, checkContent: false)
            scheduleDeferredStartupWork(forBible: bibleName, book: currentBook, translationCode: translationCode)
        } else {
            print("Helper Error: Failed to load bible text for \(translationCode).")
            allVerses = []
            originalChapters = []
        }
    }

    private func loadOriginalChapters(forBook book: String, checkContent: Bool = true) {
        guard !allVerses.isEmpty else {
             print("Helper: Cannot load chapters, allVerses is empty.")
             originalChapters = []
             currentChapter = 1
             return
        }
        let chaptersForBook = allVerses.filter { $0.book == book }.map { $0.chapter }
        originalChapters = Array(Set(chaptersForBook)).sorted()
        print("Helper: Updated chapter list for \(book): \(originalChapters.count) chapters.")
        if (!originalChapters.contains(currentChapter)) {
            let defaultChapter = originalChapters.first ?? 1
            if currentChapter != defaultChapter {
                 currentChapter = defaultChapter
                 print("Helper: Reset currentChapter to \(currentChapter) for \(book).")
            }
        }

        if checkContent {
            checkChaptersWithContent(for: book)
        }
    }

    private func scheduleDeferredStartupWork(forBible bibleName: String, book: String, translationCode: String) {
        let verses = allVerses
        let config = textConfig
        let topMenuVisible = isTopMenuVisible

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            guard selectedBible == bibleName else { return }
            checkChaptersWithContent(for: book)
            measurements.preCalculateChapterSizes(
                allVerses: verses,
                textConfig: config,
                isTopMenuVisible: topMenuVisible,
                translationCode: translationCode
            )
            print("Helper: Triggered deferred pre-calculation after loading verses.")
        }
    }

    private func checkChaptersWithContent(for book: String) {
        chaptersWithNotes.removeAll()
        chaptersWithDrawings.removeAll()

        for chapter in originalChapters {
            let context = viewContext
            let fetchRequest: NSFetchRequest<TextNote> = TextNote.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "bibleName == %@ AND book == %@ AND chapter == %lld",
                                                 selectedBible, book, Int64(chapter))
            fetchRequest.fetchLimit = 1 
            do {
                let count = try context.count(for: fetchRequest)
                if count > 0 {
                    chaptersWithNotes.insert(chapter)
                }
            } catch {
                 print("❌ CoreData: Error checking notes count for \(book) \(chapter): \(error)")
            }

            if noteManager.drawingExists(bibleName: selectedBible, book: book, chapter: chapter) {
                chaptersWithDrawings.insert(chapter)
            }
        }

        print("Content check for \(book): Found \(chaptersWithNotes.count) chapters with notes, \(chaptersWithDrawings.count) with drawings")
    }

    private func loadTextConfiguration() {
        loadTextConfigurationFromCoreData()
    }

    private func loadTextConfigurationFromCoreData() {
        guard !selectedBible.isEmpty else {
            print("CoreData: Cannot load settings, selectedBible is empty.")
            textConfig = TextConfiguration() 
            return
        }
        print("💾 CoreData: Loading settings for \(selectedBible)")
        let context = viewContext

        context.performAndWait { 
            let fetchRequest: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "bibleName == %@", selectedBible)
            fetchRequest.fetchLimit = 1

            do {
                let results = try context.fetch(fetchRequest)
                if let settings = results.first {
                    textConfig.guideLines = TextConfiguration.GuideLineType(rawValue: Int(settings.guideLinesRaw)) ?? .none
                    textConfig.showVerseNumbers = settings.showVerseNumbers
                    textConfig.organizedBooks = settings.organizedBooks
                    textConfig.fontSize = TextConfiguration.FontSize(rawValue: Int(settings.fontSizeRaw)) ?? .large
                    textConfig.fontFamily = TextConfiguration.FontFamily(rawValue: settings.fontFamilyRaw ?? "Georgia") ?? .georgia
                    textConfig.redLetterText = settings.redLetterText
                    textConfig.canvasMovement = CanvasMovement(rawValue: settings.canvasMovementRaw ?? "left") ?? .left
                    textConfig.drawWithFinger = settings.drawWithFinger
                    print("   ✅ Loaded settings from Core Data.")
                } else {
                    print("   No settings found in Core Data for \(selectedBible). Using defaults and creating new entry.")
                    textConfig = TextConfiguration() 
                    saveTextConfiguration() 
                }
            } catch {
                print("❌ CoreData: Error fetching settings for \(selectedBible): \(error). Using defaults.")
                textConfig = TextConfiguration() 
            }
        }
    }

    private func saveTextConfiguration() {
        guard !selectedBible.isEmpty else {
            print("CoreData: Cannot save settings, selectedBible is empty.")
            return
        }
        print("💾 CoreData: Saving settings for \(selectedBible)")
        let context = viewContext

        context.perform { 
            let fetchRequest: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "bibleName == %@", self.selectedBible)
            fetchRequest.fetchLimit = 1

            do {
                let results = try context.fetch(fetchRequest)
                let settingsEntity: BibleSettings

                if let existingEntity = results.first {
                    settingsEntity = existingEntity
                    print("   Updating existing BibleSettings entity.")
                } else {
                    settingsEntity = BibleSettings(context: context)
                    settingsEntity.bibleName = self.selectedBible
                    settingsEntity.translationCode = UserDefaults.standard.string(forKey: "translation_\(self.selectedBible)") ?? "BBE"
                    print("   Creating new BibleSettings entity.")
                }

                settingsEntity.guideLinesRaw = Int64(self.textConfig.guideLines.rawValue)
                settingsEntity.showVerseNumbers = self.textConfig.showVerseNumbers
                settingsEntity.organizedBooks = self.textConfig.organizedBooks
                settingsEntity.fontSizeRaw = Int64(self.textConfig.fontSize.rawValue)
                settingsEntity.fontFamilyRaw = self.textConfig.fontFamily.rawValue
                settingsEntity.redLetterText = self.textConfig.redLetterText
                settingsEntity.canvasMovementRaw = self.textConfig.canvasMovement.rawValue
                settingsEntity.drawWithFinger = self.textConfig.drawWithFinger

                try context.save()
                print("   ✅ Successfully saved settings to Core Data.")
            } catch {
                print("❌ CoreData: Error saving settings for \(self.selectedBible): \(error)")
            }
        }
    }

    private func loadNotesForCurrentChapter() {
        let context = viewContext 
        print("Notes Loader: Loading notes from Core Data for \(selectedBible) \(currentBook) \(currentChapter)")

        let fetchRequest: NSFetchRequest<TextNote> = TextNote.fetchRequest()
        fetchRequest.predicate = NSPredicate(format: "bibleName == %@ AND book == %@ AND chapter == %lld",
                                             selectedBible, currentBook, Int64(currentChapter))

        do {
            let coreDataNotes = try context.fetch(fetchRequest)
            currentChapterNotes = coreDataNotes.compactMap { note -> NoteDisplayData? in
                guard let id = note.id?.uuidString, let text = note.text else { return nil }
                return NoteDisplayData(id: id, text: text, position: CGPoint(x: note.positionX, y: note.positionY))
            }
            print("Notes Loader: Loaded \(currentChapterNotes.count) notes from Core Data.")

            if !currentChapterNotes.isEmpty {
                chaptersWithNotes.insert(currentChapter)
            } else {
                chaptersWithNotes.remove(currentChapter)
            }
        } catch {
            print("Notes Loader Error: Failed to fetch notes from Core Data: \(error)")
            currentChapterNotes = []
            chaptersWithNotes.remove(currentChapter)
        }
    }

    private func fetchOrCreateBibleSettings(for bibleName: String) -> BibleSettings? {
        let context = viewContext
        let fetchRequest: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
        fetchRequest.predicate = NSPredicate(format: "bibleName == %@", bibleName)
        fetchRequest.fetchLimit = 1

        do {
            let results = try context.fetch(fetchRequest)
            if let existingSettings = results.first {
                return existingSettings
            } else {
                print("   Creating new BibleSettings entity for position handling (Bible: \(bibleName)).")
                let newSettings = BibleSettings(context: context)
                newSettings.bibleName = bibleName
                newSettings.translationCode = UserDefaults.standard.string(forKey: "translation_\(bibleName)") ?? "BBE"
                return newSettings
            }
        } catch {
            print("❌ CoreData: Error fetching BibleSettings for \(bibleName) in BibleReaderView: \(error)")
            return nil
        }
    }

    private func savePositionToCoreData(bibleName: String? = nil, book: String? = nil, chapter: Int? = nil) {
        let targetBible = bibleName ?? self.selectedBible
        let targetBook = book ?? self.currentBook
        let targetChapter = chapter ?? self.currentChapter

        guard !targetBible.isEmpty else { return }
        print("💾 CoreData: Saving position for \(targetBible): \(targetBook) \(targetChapter)")
        let context = viewContext

        context.perform { 
            guard let settings = self.fetchOrCreateBibleSettings(for: targetBible) else {
                print("   Failed to fetch or create BibleSettings for saving position.")
                return
            }
            settings.lastViewedBook = targetBook
            settings.lastViewedChapter = Int64(targetChapter)

            do {
                if context.hasChanges { 
                    try context.save()
                    print("   ✅ Successfully saved position to Core Data.")
                }
            } catch {
                print("❌ CoreData: Error saving position for \(targetBible): \(error)")
            }
        }
    }

    static private func loadPositionFromCoreDataSync(for bibleNameToLoad: String, context: NSManagedObjectContext) -> (book: String, chapter: Int)? {
         guard !bibleNameToLoad.isEmpty else { return nil }
         print("💾 CoreData (Sync): Loading position for \(bibleNameToLoad)")
         var position: (book: String, chapter: Int)? = nil

         let fetchRequest: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
         fetchRequest.predicate = NSPredicate(format: "bibleName == %@", bibleNameToLoad)
         fetchRequest.fetchLimit = 1

         do {
             let results = try context.fetch(fetchRequest)
             if let settings = results.first, let book = settings.lastViewedBook, !book.isEmpty, settings.lastViewedChapter > 0 {
                  position = (book: book, chapter: Int(settings.lastViewedChapter))
                  print("   ✅ Loaded position from Core Data: \(book) \(Int(settings.lastViewedChapter))")
             } else {
                 print("   No valid position found in Core Data for \(bibleNameToLoad).")
             }
         } catch {
             print("❌ CoreData: Error fetching position for \(bibleNameToLoad): \(error)")
         }
         return position
     }

    private func loadPositionFromCoreData(for bibleNameToLoad: String? = nil) -> (book: String, chapter: Int)? {
        let targetBible = bibleNameToLoad ?? selectedBible
        return Self.loadPositionFromCoreDataSync(for: targetBible, context: viewContext)
    }
}

struct BibleReaderView_Previews: PreviewProvider {
    @State static var previewBibles = ["King James Version", "Bible in Basic English"]
    @State static var previewSelectedBible = "Bible in Basic English"

    static var previews: some View {
        BibleReaderView(
            bibles: $previewBibles,
            selectedBible: $previewSelectedBible
        )
            .environmentObject(BibleNoteManager())
            .environmentObject(BibleBackupManager())
            .environmentObject(BookmarkManager())
            .environmentObject(AppMeasurements.shared)
            .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
    }
}
