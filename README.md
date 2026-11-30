# Bible Tiles iOS App - README

## Getting started

Open `Bible-Tiles.xcodeproj` in Xcode and run. The app builds and runs out of the box with the public-domain translations in `Bible-Tiles/Bibles/` (KJV, ASV, WEB, YLT, Darby, Luther, Louis Segond, Russian Synodal, Vulgate, and others).

### Licensed translations (maintainers only)

NIV, ESV, the Easy-to-Read Version editions, RSV and other translations that are not in the public domain are **not** in this repository. They live in the private repo `Public-Bytes/bible-tiles-texts` and are used under permission from their publishers.

To build with them (required for App Store releases):

```bash
git clone https://github.com/Public-Bytes/bible-tiles-texts.git Bible-Tiles/Bibles/Licensed
```

That folder is gitignored. A "Bundle Licensed Translations" build phase copies any `*.xml` files in it into the app bundle; without it the build simply skips them and the app only lists the public-domain translations.

Note: KJV is under Crown copyright in the United Kingdom, and the Bible in Basic English is public domain in the United States only.

---

## Overview

This document provides a technical overview of the Bible Tiles iOS application codebase. It is intended to assist future developers (including AI assistants) in understanding the architecture, key components, and data flow, facilitating efficient and error-free modifications and feature additions. This README is designed to be iteratively updated as the codebase evolves.

The application allows users to manage multiple Bible translations, read scripture chapter by chapter, add drawings (using Apple Pencil or finger) and text notes directly onto the chapter view, bookmark chapters, and search the text. Data (annotations, settings, bookmarks) is persisted using Core Data and synced across devices via CloudKit.

## Core Architecture

*   **UI:** Primarily SwiftUI, with key UIKit integration for the drawing canvas (`UIViewControllerRepresentable` hosting `BibleCanvasViewController_Main`).
*   **State Management:** Leverages SwiftUI's state management tools (`@State`, `@Binding`, `@StateObject`, `@EnvironmentObject`, `@AppStorage`). EnvironmentObjects are used extensively for shared managers (`BibleNoteManager`, `BibleBackupManager`, `BookmarkManager`, `PersistenceController`, `AppMeasurements`).
*   **Persistence:** Core Data (`Bible_Tiles.xcdatamodel`) manages structured data.
*   **Syncing:** `NSPersistentCloudKitContainer` handles syncing Core Data entities (`BibleSettings`, `DrawingData`, `TextNote`, `BookmarkData`, `SyncMarker`) via iCloud.
*   **Drawing:** `PencilKit` is used for the drawing experience, implemented within `BibleCanvasViewController_Main` using a tiled approach (`InteractableTileView`) for performance.
*   **Bible Data:** Zefania XML files included in the app bundle are parsed on demand (`BibleLoader`, `ZefaniaXMLParserDelegate`) with caching.

## Modules & Components

### 1. Persistence & Data Management (`CoreData`, `CloudKit`)

*   **`Persistence.swift`**:
    *   **Role:** Manages the Core Data stack via `NSPersistentCloudKitContainer`.
    *   **Key Features:** Initializes Core Data, configures CloudKit schema and options (`.private` database scope), enables history tracking and remote change notifications, handles merging remote changes, provides the shared `PersistenceController` singleton. Includes CloudKit reset functionality (use with extreme caution).
    *   **Entities:**
        *   `BibleSettings`: Stores user preferences (`TextConfiguration`) and last viewed position per Bible.
        *   `DrawingData`: Stores `PKDrawing` data (as `Data`) for each annotated chapter.
        *   `TextNote`: Stores text notes, including content and position (`positionX`, `positionY`).
        *   `BookmarkData`: Stores bookmark information (Bible, book, chapter).
        *   `SyncMarker`: Internal entity used to help trigger and track CloudKit sync status.
*   **`BibleNoteManager.swift`**:
    *   **Role:** Provides an interface for saving and loading `PKDrawing` data to/from the `DrawingData` entity. Also handles saving/loading the last reading position using `BibleSettings`. Includes logic for renaming/deleting Bible-related data within Core Data (partially implemented for rename).
*   **`BookmarkManager.swift`**:
    *   **Role:** Manages user bookmarks via the `BookmarkData` entity.
    *   **Key Features:** Provides functions to add, remove, and check bookmark status. Publishes an array of `Bookmark` structs (UI model) for views like `BibleBookmarkViews`.
*   **`BibleBackupManager.swift`**:
    *   **Role:** Handles manual backup and restore operations.
    *   **Mechanism:** Creates timestamped backup folders within the app's Documents directory (`Backups/`). Reads data from Core Data (`DrawingData`, `TextNote`, `BibleSettings`) and writes it to files (PencilKit data, JSON) within the backup folder. Restores data by deleting existing Core Data entries for the Bible and importing from the selected backup files. Defines `BackupMetadata` and `BibleVersionEntry` for managing backup information.

### 2. Bible Data Loading & Handling

*   **`BibleLoader.swift`**:
    *   **Role:** Responsible for loading and parsing Bible text (`Verse` structs) from Zefania XML files included in the app bundle.
    *   **Mechanism:** Uses `ZefaniaXMLParserDelegate` for XML parsing. Implements two layers of caching: an in-memory `NSCache` and a file-based cache (`Caches/VerseCache/`) to store decoded `Verse` arrays, significantly speeding up subsequent loads of the same translation.
*   **`ZefaniaXMLParserDelegate.swift`**:
    *   **Role:** Custom `XMLParserDelegate` tailored to the Zefania XML structure (typically conforming to `zef2005.xsd`). It parses the XML document, navigating through elements like `<XMLBIBLE>`, `<BIBLEBOOK>`, `<CHAPTER>`, and `<VERS>`.
    *   **Key Tasks:** Extracts book number (`bnumber`), book name (`bname`, `bsname`), chapter number (`cnumber`), verse number (`vnumber`), and the verse text content. It standardizes book names/numbers (e.g., mapping "Génesis" or "Gn" to a consistent internal representation for "Genesis"). It needs to be robust to variations in attribute presence and naming conventions across different source files. It also extracts metadata from the `<INFORMATION>` block (like `<title>`, `<identifier>`, `<language>`).
*   **`BibleMetadataManager.swift`**:
    *   **Role:** Discovers available Bible translations (`TranslationInfo`) by parsing the filenames of the XML files in the bundle (expects `[NumBooks]-[Title]-[Identifier]-[Language].xml` format).
    *   **Mechanism:** Caches the discovered `TranslationInfo` list using `UserDefaults` to avoid redundant bundle scanning. Provides the list asynchronously.
*   **`BibleModels.swift`**:
    *   **Role:** Defines the core `Verse` struct used throughout the app to represent a single Bible verse. (Note: The `Bible` struct defined here seems less integrated compared to managing Bible names as `String`s elsewhere).
*   **`RedLetterVerses.swift`**:
    *   **Role:** Contains a hardcoded dictionary mapping specific chapters (e.g., "Matthew 5") to sets of verse numbers considered "red letter" (words of Jesus). Provides utility functions to check and format `NSAttributedString` accordingly based on `TextConfiguration`.

### 3. UI Layer (SwiftUI Views & UIKit Integration)

*   **`Canvas_BibleApp.swift`**:
    *   **Role:** Main application entry point (`@main`). Sets up the root view (`LibraryView` or `WelcomeView` based on `hasLaunchedBefore`), initializes and injects shared environment objects. Handles `scenePhase` changes for background saving/syncing. Includes `LaunchScreenView`.
*   **`LibraryView.swift`**:
    *   **Role:** The main library screen displaying Bible covers (`BibleCoverView`) in a grid. Handles Bible creation flow (showing `NewBibleCreationView`), selection (navigating to `BibleReaderView`), deletion (with confirmation), and context menus for accessing backup management (`ManageBackupsView`). Contains the top-level Help/Support menu.
*   **`WelcomeView.swift`**:
    *   **Role:** Displayed only on the very first app launch (`hasLaunchedBefore` is false). Guides the user to create their first Bible by presenting `NewBibleCreationView`.
*   **`BibleReaderView.swift`**:
    *   **Role:** The primary view for reading a selected Bible. Hosts the `BibleChapterView`. Manages the top toolbar (book/chapter display, navigation buttons, search, bookmarks, notes, settings) and the horizontal chapter selection scroll view (`ChapterChipView`). Orchestrates loading of verses, notes, configuration, and drawing data based on the current `selectedBible`, `currentBook`, and `currentChapter`. Saves reading position.
*   **`BibleChapterView.swift`**:
    *   **Role:** SwiftUI view wrapper responsible for displaying a single chapter's content. Uses `SimpleCanvasChapterViewRepresentable` to embed the UIKit-based `BibleCanvasViewController_Main`. Passes necessary data like verses, configuration, and calculated canvas size from `AppMeasurements`.
*   **`BibleCanvasViewController_Main.swift` & `BibleCanvasViewController_Notes.swift`**:
    *   **Role:** A crucial `UIViewController` managing the interactive reading canvas. Renders chapter text using `UITextView`. Implements the `PencilKit` drawing canvas using a tiled approach (`InteractableTileView`) overlaid by a temporary drawing canvas (`overlayCanvas`). Handles scrolling, zooming, drawing input (Pencil/finger based on `TextConfiguration`), stroke merging (`DrawingCoordinator`), note rendering/placement/interaction (tap, drag), undo/redo for drawing, and loading/saving drawings via `BibleNoteManager`. Interacts heavily with `CoreData` for notes (`TextNote`) and position (`BibleSettings`).
*   **`BibleBookSelectionViews.swift`**:
    *   **Role:** Contains various views for navigating Bible books and chapters: `ChapterListView` (grid of chapter numbers), `BookTabsView` (side panel with book lists, supporting "Organized" and "Classic" styles), `PickBookSheet` (full-screen book/chapter picker with search).
*   **`BibleManagementViews.swift`**:
    *   **Role:** Views for the Bible creation/management flow: `NewBibleCreationView` (name/cover selection), `AllBiblesListView` (translation selection), `RenameBibleSheet`, `BackupHistoryView`, `ManageBackupsView`. Interact with `BibleMetadataManager`, `UserDefaults`, `BibleNoteManager`, `BibleBackupManager`.
*   **`BibleBookmarkViews.swift`**:
    *   **Role:** Views for displaying and managing bookmarks (`BookmarkListView`, `BookmarkCard`). Interacts with `BookmarkManager`.
*   **`BibleSearchView.swift`**:
    *   **Role:** Views supporting Bible text search: `SearchSheetView` (main search interface), `SearchBar`, `ResultsList`, `RecentSearchesView`. Includes reference parsing logic (e.g., "John 3:16").
*   **`ChapterNotesView.swift` & `EditNoteView.swift`**:
    *   **Role:** Dedicated views for creating new text notes (`ChapterNotesView`) and editing existing ones (`EditNoteView`). Interact directly with `CoreData` (`TextNote`) and post notifications (`.chapterNoteSaved`, `.chapterNoteEdited`).
*   **`BibleTextConfigurationView.swift`**:
    *   **Role:** View containing controls (pickers, toggles, buttons) to modify the `TextConfiguration` settings, presented within `BibleReaderView`.
*   **`BibleDisplayComponents.swift`, `BibleUIComponents.swift`, `ColorExtensions.swift`**:
    *   **Role:** Define reusable UI elements like `BibleCardView`, `ChapterChipView`, `BibleCoverView`, custom `ButtonStyle`s, and `Color` constants/extensions used across the app.
*   **`LoadingView.swift`**:
    *   **Role:** Simple view displaying a progress indicator, used by `LibraryView` and potentially `BibleReaderView` during loading states (e.g., `AppMeasurements` calculation).

### 4. Drawing & Annotation System

*   **`PencilKit`**: The core Apple framework enabling the drawing functionality.
*   **`BibleCanvasViewController_Main.swift`**: Orchestrates the drawing setup. Manages an `overlayCanvas` (where drawing initially occurs) and multiple background `InteractableTileView` instances (where drawing is permanently stored).
*   **`InteractableTileView.swift`**:
    *   **Role:** A subclass of `PKCanvasView`. Multiple instances are tiled vertically to form the complete drawing surface for a chapter. Each tile holds a portion of the chapter's drawing. It's responsible for drawing guidelines and notifying its delegate (`TileDrawingResponder`) when its `drawing` property changes (e.g., due to eraser/lasso). User interaction is typically disabled, except when erasing/lassoing.
*   **`BibleDrawingCoordinator.swift`**:
    *   **Role:** Acts as the `PKCanvasViewDelegate` for the `overlayCanvas`. When a stroke is completed on the overlay, this coordinator calculates which underlying `InteractableTileView`(s) the stroke intersects with, transforms the stroke coordinates, and appends it to the `drawing` property of the relevant tile(s). It also manages the undo stack (`UndoGroup`, `UndoEntry`) for drawing actions.
*   **`DrawingData` (Core Data Entity)**: Persists the `PKDrawing` for each chapter, stored as `Data`. `BibleNoteManager` handles saving/loading.
*   **`TextNote` (Core Data Entity)**: Persists text notes, including their content (`text`) and position (`positionX`, `positionY`) relative to the chapter canvas. Managed via `ChapterNotesView`, `EditNoteView`, and `BibleCanvasViewController_Notes`.

### 5. Configuration & Measurement

*   **`TextConfiguration.swift`**:
    *   **Role:** Defines the `TextConfiguration` struct holding user preferences for text display (font, size, verse numbers, red letter), layout (guidelines, canvas movement), book organization, and drawing behavior (draw with finger).
    *   **Key Features:** Includes a static `measurementSize` property in the `FontSize` enum that ensures consistent and generous measurement for all canvas heights regardless of user's font size preference.
*   **`BibleSettings` (Core Data Entity)**: The persistent storage for `TextConfiguration` values and the last viewed book/chapter for each Bible instance. Managed primarily by `BibleReaderView` and `BibleNoteManager`.
*   **`AppMeasurements.swift`**:
    *   **Role:** A singleton (`.shared`) responsible for calculating and caching the required vertical canvas size (`CGSize`) for each chapter.
    *   **Mechanism:** It measures the text height using the user's selected font settings, ensuring consistent display for all canvas content. Results are cached in memory (`chapterCanvasSizes`) and persisted in `UserDefaults` (`chapterCanvasSizesCache_translation_...`). Cache is automatically invalidated on fresh app launches to ensure measurements stay accurate. It tracks unique font family + size + translation combinations, and displays a reload prompt for new combinations to ensure proper measurement. This is crucial for setting the `contentSize` of the scroll view in `BibleCanvasViewController_Main`. Publishes an `isLoading` state during calculation.
    *   **Config Tracking**: Maintains a record of previously measured font + size + translation combinations and can detect when a user selects a new combination that requires remeasurement. Clear caching functions allow for both global and targeted cache clearing by configuration.

### 6. Utilities

*   **`BibleUtilities.swift`**: Contains general helper functions (`strokesAreEqual`), extensions (`Color.toUIColor`), the `NoteDisplayData` struct (UI model for notes), and some notification definitions.
*   **`GlobalDefinitions.swift`**: Centralizes `Notification.Name` extensions and potentially a shared `Logger`.
*   **`DirectFileUtil.swift`**: Provides static functions for direct file system operations, primarily focused on copying/reading/deleting `.drawing` files and migrating old `UserDefaults`-based chapter notes. Seems potentially related to backup/restore or older data structures.
*   **`DebugUtility.swift`**: Contains static functions for printing debug information (environment details, directory scans). Likely intended only for development builds.
*   **`SafariServices.swift`**: Simple `View` extension for opening URLs.

## Data Flow Highlights

*   **App Launch**: `Canvas_BibleApp` initializes managers, loads `bibles` and `selectedBible` from `UserDefaults`. Shows `WelcomeView` if first launch, otherwise `LibraryView`. Triggers initial CloudKit sync via `PersistenceController`.
*   **Bible Selection**: User taps `BibleCoverView` in `LibraryView` -> `selectedBible` state updates -> `navigateToReader` becomes true -> `NavigationLink` pushes `BibleReaderView`.
*   **Reader View Load**: `BibleReaderView.onAppear` loads `TextConfiguration` (Core Data), verses (`BibleLoader`), notes (`CoreData`), and triggers `AppMeasurements` calculation if needed.
*   **Chapter Navigation**: User taps `ChapterChipView` or selects book/chapter via `BookTabsSidePanel`/`PickBookSheet` -> `currentBook`/`currentChapter` state updates in `BibleReaderView` -> `BibleChapterView` receives new props -> `SimpleCanvasChapterViewRepresentable.updateUIViewController` calls `BibleCanvasViewController_Main.updateData` -> Controller reconfigures text view, loads new drawing, loads new notes. Position is saved to `BibleSettings` (Core Data).
*   **Drawing**: User draws on `overlayCanvas` -> `BibleDrawingCoordinator` merges stroke to `InteractableTileView`(s) -> `BibleCanvasViewController_Main` detects change via delegate -> `markDrawingChanged` sets `needsSave` flag -> `saveDrawingIfNecessary` (triggered by timer or view disappear) calls `BibleNoteManager.saveDrawing` -> Saves to `DrawingData` (Core Data) -> CloudKit syncs changes.
*   **Text Notes**: User taps "Add Note" in `BibleReaderView` -> `ChapterNotesView` presented -> User types and saves -> `saveNote` creates `TextNote` (Core Data) -> Posts `.chapterNoteSaved` -> `BibleCanvasViewController_Notes` receives notification -> `autoPlaceNoteInCenter` calculates position, updates `TextNote` (Core Data), calls `addNoteImageToCanvas` -> Note appears. Editing uses `EditNoteView` and `.chapterNoteEdited`. Dragging updates `positionX`/`positionY` in `TextNote` (Core Data).
*   **Configuration Change**: User interacts with `BibleTextConfigurationView` -> `textConfig` state changes in `BibleReaderView` -> `saveTextConfiguration` updates `BibleSettings` (Core Data) -> `BibleChapterView` receives new `textConfig` -> `BibleCanvasViewController_Main.updateData` re-renders text, updates guidelines, adjusts drawing policies -> `AppMeasurements` recalculates canvas sizes.
*   **Backup**: User initiates backup via `LibraryView` context menu -> `BackupHistoryView` -> `BibleBackupManager.createBackup` -> Reads `DrawingData`, `TextNote`, `BibleSettings` from Core Data -> Writes to files in `Documents/Backups/[BibleName]_[UUID]/`.
*   **Restore**: User selects backup in `BackupHistoryView` -> `BibleBackupManager.restoreBackup` -> Deletes existing `DrawingData`, `TextNote`, `BibleSettings` for the Bible in Core Data -> Reads data from backup files -> Creates new Core Data entities -> Posts `.bibleBackupFullRestoreCompleted` -> `BibleReaderView` observes notification and reloads data if the restored Bible is the currently selected one.
*   **CloudKit Sync**: Changes made locally to Core Data entities are automatically pushed by `NSPersistentCloudKitContainer`. Remote changes trigger `.NSPersistentStoreRemoteChange` -> `PersistenceController.processRemoteChanges` merges data into the local store -> Posts `.cloudKitSyncCompleted` -> `Canvas_BibleApp` observes this and triggers `refreshBiblesFromCoreData` to update the `bibles` list if necessary.

## Key Considerations for Future Development

*   **Core Data & CloudKit**: Schema changes require careful planning and testing for CloudKit compatibility. Ensure entities have necessary attributes for CloudKit (like `id: UUID`). Understand the implications of the `NSMergeByPropertyObjectTrumpMergePolicy`. The `resetAllCloudKitData` function is destructive and should only be used in development/testing.
*   **Drawing Performance**: The tiled drawing approach (`InteractableTileView`, `BibleDrawingCoordinator`) is complex but necessary for large chapters. Performance profiling is recommended if modifying this system. Ensure stroke merging and tile updates are efficient.
*   **State Management**: The app relies heavily on shared state via `@EnvironmentObject` and `@StateObject`. Trace data flow carefully when modifying shared managers or views that depend on them. `@AppStorage` and `UserDefaults` are used for simple persistence (like `selectedBible`, `hasLaunchedBefore`, translation codes, cover indexes, recent searches, cached measurements/metadata).
*   **Bible Renaming**: **CRITICAL:** The current implementation for renaming a Bible (`BibleNoteManager.renameBible`) is incomplete. It only updates `DrawingData` entities. It **must** be extended to correctly update `BibleSettings`, `TextNote`, and `BookmarkData` entities as well to maintain data integrity. The `DirectFileUtil.migrateChapterNotes` suggests a previous reliance on `UserDefaults` for notes, which might need consideration if migrating very old data. Renaming currently invalidates all previous backups for that Bible.
*   **Error Handling**: Improve error handling, especially around file operations (`BibleBackupManager`, `DirectFileUtil`), Core Data saves/fetches, and CloudKit syncs. Provide more user-facing feedback on errors.
*   **Code Clarity**: Some areas, particularly `BibleCanvasViewController_Main` and the drawing coordination logic, are complex. Adding more comments and potentially refactoring could improve maintainability.
*   **XML Parsing**: Relies on the Zefania XML structure (generally `zef2005.xsd`). However, observed variations exist across different source files regarding:
    *   The specific elements and attributes present within the `<INFORMATION>` block.
    *   The exact naming used for book names (e.g., `bname="Genesis"` vs `bname="Génesis"`) and short names (`bsname="Gen"` vs `bsname="Gn"`).
    *   Minor differences in XML declaration and schema location attributes.
    The `ZefaniaXMLParserDelegate` must be robust enough to handle these variations gracefully. Changes to Bible sources or adopting significantly different XML structures might require updates to `BibleLoader` and `ZefaniaXMLParserDelegate`. The filename convention (`[NumBooks]-[Title]-[Identifier]-[Language].xml`) used by `BibleMetadataManager` is a separate but related concern for identifying files.

## How to Update This Document

This README is a living document. When making changes to the codebase:

1.  **Identify Affected Components:** Determine which files, modules, or systems are impacted by your changes.
2.  **Update Relevant Sections:** Modify the descriptions in this README to accurately reflect the new functionality, structure, or data flow.
3.  **Add New Components:** If new files or major features are added, create new sections or subsections as needed.
4.  **Verify Interactions:** Ensure descriptions of how components interact (data passing, notifications, dependencies) remain correct.
5.  **Highlight Critical Changes:** Pay special attention to modifications affecting Core Data schema, CloudKit behavior, the drawing system, state management, or critical functions like Bible renaming.
6.  **Maintain Clarity:** Write clearly and concisely, keeping the target audience (developers needing to quickly understand the system) in mind.

---

---

## License

Bible Tiles source code is licensed under the [GNU Affero General Public License v3.0](LICENSE).

This license covers the code only. The public-domain Bible texts in `Bible-Tiles/Bibles/` carry no copyright. The OpenDyslexic font is distributed under the SIL Open Font License. Licensed translations are not part of this repository and are not covered by this license.
