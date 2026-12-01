import SwiftUI
import PencilKit
import CoreData


extension View {
    func placeholder<Content: View>(
        when shouldShow: Bool,
        alignment: Alignment = .leading,
        @ViewBuilder placeholder: () -> Content) -> some View {
        ZStack(alignment: alignment) {
            placeholder().opacity(shouldShow ? 1 : 0)
            self
        }
    }
}

func extractTranslationCode(from bibleName: String) -> String {
    return bibleName.components(separatedBy: " ").last ?? bibleName
}

func getFullTranslationName(from translationCode: String) -> String {
    switch translationCode.uppercased() {
    case "ASV": return "American Standard Version"
    case "AKJV": return "Authorized King James Version"
    case "BSB": return "Berean Study Bible"
    case "DBT": return "Darby Bible Translation"
    case "ERV": return "English Revised Version"
    default: return translationCode
    }
}

func cardGradient(from translationCode: String) -> LinearGradient {
    return LinearGradient(
        gradient: Gradient(colors: [Color.blue, Color.purple]),
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

struct EmptyStateView: View {
    let searchText: String
    var body: some View {
        VStack {
            Text("No results for \"\(searchText)\"")
                .foregroundColor(.gray)
                .padding()
        }
    }
}

struct FloatingActionButton: View {
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 24))
                .foregroundColor(.white)
                .padding()
                .background(Circle().fill(Color.black))
                .shadow(radius: 4)
        }
    }
}


extension BibleNoteManager {
    func createNewBible(named name: String, translation: String) {
        print("Created new Bible: \(name) with translation: \(translation)")
    }
}


extension BibleBackupManager {
    func getAnnotatedChaptersCount(for bibleName: String) -> Int {
        let context = PersistenceController.shared.container.viewContext
        let fetchRequest: NSFetchRequest<DrawingData> = DrawingData.fetchRequest()
        fetchRequest.predicate = NSPredicate(format: "bibleName == %@", bibleName)
        
        do {
            let drawingEntities = try context.fetch(fetchRequest)
            // Only count drawings that actually have content
            let validDrawings = drawingEntities.filter { entity in
                guard let drawingData = entity.drawing else { return false }
                return !drawingData.isEmpty
            }
            return validDrawings.count
        } catch {
            print("Error counting annotated chapters from Core Data: \(error)")
            return 0
        }
    }
}

struct BackupHistoryView: View {
    @EnvironmentObject var backupManager: BibleBackupManager
    @Environment(\.dismiss) var dismiss
    
    @Binding var selectedBible: String
    @State private var currentBible: String
    @State private var backupNote = ""
    @State private var showBackupDialog = false
    @State private var showRestoreConfirmation = false
    @State private var versionToRestore: String? = nil
    @State private var showDeleteConfirmation = false
    @State private var versionToDelete: String? = nil
    @State private var restoringInProgress = false
    @State private var showRestoreSuccess = false
    @State private var showRestoreFailure = false
    
    init(selectedBible: Binding<String>) {
        self._selectedBible = selectedBible
        self._currentBible = State(initialValue: selectedBible.wrappedValue)
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.canvasPrimaryBackground.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    headerSection
                    
                    if let versions = backupManager.backupVersions[currentBible], !versions.isEmpty {
                        List(versions) { version in
                            backupVersionCard(version)
                                .listRowBackground(Color.canvasPrimaryBackground)
                                .listRowSeparator(.hidden)
                                .padding(.vertical, 8)
                        }
                        .listStyle(.plain)
                    } else {
                        noBackupsView
                    }
                }
                .navigationTitle("Backups")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
                .onAppear {
                    self.currentBible = selectedBible
                }
                
                if restoringInProgress {
                    ProgressOverlay(text: "Restoring...")
                }
            }
            .sheet(isPresented: $showBackupDialog) { createBackupView }
            .alert("Restore this version?", isPresented: $showRestoreConfirmation, presenting: versionToRestore) { versionID in
                Button("Restore", role: .destructive) { restoreVersion(versionID) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("This will replace your current Bible with the selected version. This action cannot be undone.")
            }
            .alert("Delete this backup?", isPresented: $showDeleteConfirmation, presenting: versionToDelete) { versionID in
                Button("Delete", role: .destructive) { backupManager.deleteBackup(bibleName: currentBible, versionID: versionID) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("Are you sure you want to delete this backup? This action cannot be undone.")
            }
            .alert("Restore Successful", isPresented: $showRestoreSuccess) { Button("OK") {} } message: { Text("Your Bible has been restored.") }
            .alert("Restore Failed", isPresented: $showRestoreFailure) { Button("OK") {} } message: { Text("Could not restore backup. Please try again.") }
        }
    }
    
    private var headerSection: some View {
        VStack(spacing: DS.Space.sm) {
            HStack(spacing: DS.Space.md) {
                Text(currentBible)
                    .font(DS.Font.display)
                    .foregroundColor(DS.Color.textPrimary)
                    .lineLimit(2)
                Spacer()
                Button { showBackupDialog = true } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(IconButtonStyle(tint: DS.Color.accent))
            }

            Text("\(backupManager.getAnnotatedChaptersCount(for: currentBible)) chapters with annotations")
                .font(DS.Font.subhead)
                .foregroundColor(DS.Color.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DS.Space.lg)
        .background(DS.Color.bgElevated)
        .hairlineDivider()
    }
    
    private var noBackupsView: some View {
        CalmEmptyStateView(
            systemImage: "shield.checkered",
            title: "No Backups Yet",
            message: "Create a backup to safeguard your notes and drawings.",
            actionTitle: "Create Backup"
        ) {
            showBackupDialog = true
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private func backupVersionCard(_ version: BibleVersionEntry) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.md) {
            HStack(alignment: .top, spacing: DS.Space.md) {
                VStack(alignment: .leading, spacing: DS.Space.xs) {
                    Text(version.formattedDate)
                        .font(DS.Font.headline)
                        .foregroundColor(DS.Color.textPrimary)
                    Text(version.relativeTimeDescription)
                        .font(DS.Font.subhead)
                        .foregroundColor(DS.Color.textSecondary)
                }
                Spacer()
                Menu {
                    Button {
                        versionToRestore = version.id
                        showRestoreConfirmation = true
                    } label: { Label("Restore", systemImage: "arrow.clockwise") }
                    
                    Button(role: .destructive) {
                        versionToDelete = version.id
                        showDeleteConfirmation = true
                    } label: { Label("Delete", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(DS.Color.textSecondary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(DS.Color.bgSubtle))
                }
            }

            if !version.userNote.isEmpty {
                Text(version.userNote)
                    .font(DS.Font.body)
                    .foregroundColor(DS.Color.textSecondary)
                    .lineLimit(2)
            }

            Text("\(version.annotatedChaptersCount) Annotated Chapters")
                .font(DS.Font.caption.weight(.medium))
                .foregroundColor(DS.Color.accent)
                .padding(.vertical, DS.Space.xs)
                .padding(.horizontal, DS.Space.sm)
                .background(DS.Color.accentMuted)
                .clipShape(Capsule(style: .continuous))
        }
        .padding(DS.Space.lg)
        .cardStyle(cornerRadius: DS.Radius.md, shadow: DS.Shadow.sm)
    }

    private var createBackupView: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: DS.Space.lg) {
                CalmSectionHeader(title: "Backup Note", subtitle: "Add a short note to make this version easier to identify later.")

                TextField("Optional note", text: $backupNote)
                    .font(DS.Font.body)
                    .padding(DS.Space.md)
                    .background(DS.Color.bgElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                            .stroke(DS.Color.borderSubtle, lineWidth: 1)
                    )

                Spacer()
            }
            .padding(DS.Space.lg)
            .background(DS.Color.bg.ignoresSafeArea())
            .navigationTitle("New Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showBackupDialog = false } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { createBackup() } }
            }
        }
    }

    private func triggerRandomNavigation() {
        // Original implementation here…
    }

    private func restoreVersion(_ versionID: String) {
        print("BackupHistoryView: restoreVersion(\(versionID)) called.") // DEBUG PRINT
        restoringInProgress = true

        backupManager.restoreBackup(bibleName: currentBible, versionID: versionID) { success in
            restoringInProgress = false
            if success {
                print("BackupHistoryView: Restore reported success.") // DEBUG PRINT
                showRestoreSuccess = true
            } else {
                print("BackupHistoryView: Restore reported failure.") // DEBUG PRINT
                showRestoreFailure = true
            }
        }
    }

    private func createBackup() {
        backupManager.createBackup(for: currentBible, note: backupNote)
        showBackupDialog = false
        backupNote = ""
    }
}

struct ProgressOverlay: View {
    let text: String

    var body: some View {
        Color.black.opacity(0.24)
            .ignoresSafeArea()
            .overlay(
                VStack(spacing: DS.Space.lg) {
                    ProgressView().tint(DS.Color.accent)
                    Text(text)
                        .font(DS.Font.headline)
                        .foregroundColor(DS.Color.textPrimary)
                }
                .padding(DS.Space.xxl)
                .cardStyle(cornerRadius: DS.Radius.lg, shadow: DS.Shadow.lg)
            )
    }
}

struct BackgroundImageOverlay: View {
    private var backgroundBookImage: some View {
        Image(systemName: "book")
            .font(.system(size: 200))
            .foregroundColor(Color.canvasDisabledText.opacity(0.05))
            .rotationEffect(.degrees(-10))
            .offset(x: 50, y: 50)
    }

    var body: some View {
        Color.canvasPrimaryBackground
            .ignoresSafeArea()
            .overlay(backgroundBookImage)
    }
}


struct NewBibleCreationView: View {
    @Binding var bibles: [String]
    @Binding var selectedBible: String
    @Binding var isPresented: Bool
    @Binding var hasLaunchedBefore: Bool

    @EnvironmentObject var noteManager: BibleNoteManager
    @EnvironmentObject var backupManager: BibleBackupManager
    @EnvironmentObject var bookmarkManager: BookmarkManager

    @State private var bibleName: String = ""
    @State private var selectedCoverIndex: Int = 0
    @State private var showAllBiblesList = false

    private let previewColorPairs: [(Color, Color)] = [
        (Color(hex: 0x6D6875), Color(hex: 0x4E4A56)), (Color(hex: 0xB5838D), Color(hex: 0x8C636B)),
        (Color(hex: 0xE5989B), Color(hex: 0xB27779)), (Color(hex: 0xFFB4A2), Color(hex: 0xC68D7F)),
        (Color(hex: 0xFFCDB2), Color(hex: 0xC9A48E)), (Color(hex: 0x9A8C98), Color(hex: 0x6F6370))
    ]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xl) {
                    VStack(alignment: .leading, spacing: DS.Space.md) {
                        CalmSectionHeader(title: "Bible Name")
                        TextField("E.g., My Study Bible", text: $bibleName)
                            .font(DS.Font.body)
                            .padding(DS.Space.md)
                            .background(DS.Color.bgElevated)
                            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                                    .stroke(DS.Color.borderSubtle, lineWidth: 1)
                            )
                    }

                    VStack(alignment: .leading, spacing: DS.Space.md) {
                        CalmSectionHeader(title: "Cover Style")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: DS.Space.lg) {
                                ForEach(0..<previewColorPairs.count, id: \.self) { index in
                                    CoverPreview(
                                        colors: previewColorPairs[index],
                                        isSelected: selectedCoverIndex == index
                                    )
                                    .frame(width: 86, height: 128)
                                    .onTapGesture { selectedCoverIndex = index }
                                }
                            }
                            .padding(.vertical, DS.Space.sm)
                        }
                    }
                }
                .padding(DS.Space.lg)
            }
            .background(DS.Color.bg.ignoresSafeArea())
            .navigationTitle("New Bible")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { isPresented = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Next") { showAllBiblesList = true }
                    .disabled(bibleName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .sheet(isPresented: $showAllBiblesList) {
                AllBiblesListView(
                    bibleName: bibleName,
                    selectedCoverIndex: selectedCoverIndex,
                    bibles: $bibles,
                    selectedBible: $selectedBible,
                    parentIsPresented: $isPresented,
                    hasLaunchedBefore: $hasLaunchedBefore
                )
                .environmentObject(noteManager)
                .environmentObject(backupManager)
                .environmentObject(bookmarkManager)
            }
        }
    }

    struct CoverPreview: View {
        let colors: (main: Color, bottom: Color)
        let isSelected: Bool

        var body: some View {
            HStack(spacing: 0) {
                colors.main
                    .frame(width: 8)
                VStack(alignment: .leading) {
                    Text("Bible")
                        .font(DS.Font.headline)
                        .foregroundColor(DS.Color.textPrimary)
                    Spacer()
                    Text("ASV")
                        .font(DS.Font.caption.weight(.medium))
                        .foregroundColor(DS.Color.textSecondary)
                        .padding(.horizontal, DS.Space.xs)
                        .padding(.vertical, DS.Space.xs)
                        .background(Capsule().fill(DS.Color.bgSubtle))
                }
                .padding(DS.Space.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.Color.bgElevated)
            }
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                    .stroke(isSelected ? DS.Color.accent : DS.Color.borderSubtle, lineWidth: isSelected ? 2 : 1)
            )
            .dsShadow(isSelected ? DS.Shadow.md : DS.Shadow.sm)
            .scaleEffect(isSelected ? 1.04 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isSelected)
        }
    }
}

struct RenameBibleSheet: View {
    @Binding var bibles: [String]
    @Binding var selectedBible: String
    @State private var newName: String = ""
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var noteManager: BibleNoteManager
    @State private var showConfirmation = false

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: DS.Space.lg) {
                CalmSectionHeader(title: "New Bible Name")
                TextField("Enter new name", text: $newName)
                    .font(DS.Font.body)
                    .padding(DS.Space.md)
                    .background(DS.Color.bgElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                            .stroke(DS.Color.borderSubtle, lineWidth: 1)
                    )
                    .onAppear { newName = selectedBible }
                Spacer()
            }
            .padding(DS.Space.lg)
            .background(DS.Color.bg.ignoresSafeArea())
            .navigationTitle("Rename Bible")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Rename") {
                        if !newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !bibles.contains(newName) {
                            showConfirmation = true
                        }
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || newName == selectedBible)
                }
            }
            .alert("Confirm Rename", isPresented: $showConfirmation) {
                Button("Rename", role: .destructive) {
                    if let index = bibles.firstIndex(of: selectedBible) {
                        bibles[index] = newName
                        noteManager.renameBible(from: selectedBible, to: newName)
                        PersistenceController.shared.renameBibleInLibrary(
                            from: selectedBible,
                            to: newName,
                            translationCode: UserDefaults.standard.string(forKey: "translation_\(selectedBible)"),
                            coverIndex: UserDefaults.standard.object(forKey: "coverIndex_\(selectedBible)") as? Int
                        )
                        selectedBible = newName
                        UserDefaults.standard.set(bibles, forKey: "bibles")
                        dismiss()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This action will PERMANENTLY delete all previous backups for this Bible.")
            }
        }
    }
}

struct AllBiblesListView: View {
    let bibleName: String
    let selectedCoverIndex: Int
    @Binding var bibles: [String]
    @Binding var selectedBible: String
    @Binding var parentIsPresented: Bool
    @Binding var hasLaunchedBefore: Bool

    @EnvironmentObject var noteManager: BibleNoteManager
    @Environment(\.dismiss) var dismiss

    @State private var allTranslations: [TranslationInfo] = []
    @State private var groupedTranslations: [(languageName: String, translations: [TranslationInfo])] = []
    @State private var searchText: String = ""
    @State private var isLoading: Bool = true
    @State private var showTextConfigStep = false
    @State private var newlyCreatedTextConfig = TextConfiguration()
    @State private var expandedLanguage: String?
    @State private var selectedLanguage: String? = "English"

    private func languageName(for code: String) -> String {
        Locale.current.localizedString(forLanguageCode: code) ?? code.uppercased()
    }

    private let popularTranslationCodes = ["NIV", "ESV", "ENGERV", "ASV", "KJV"]

    private var popularTranslations: [TranslationInfo] {
        guard selectedLanguage == "English" else { return [] }
        
        let allEnglishTranslations = groupedTranslations.first(where: { $0.languageName == "English" })?.translations ?? []
        let lowerSearch = searchText.lowercased()

        let popular = popularTranslationCodes.compactMap { code in
            allEnglishTranslations.first { $0.code.uppercased() == code }
        }.filter {
            searchText.isEmpty ||
            $0.name.lowercased().contains(lowerSearch) ||
            $0.code.lowercased().contains(lowerSearch)
        }
        return popular
    }

    private var otherTranslations: [TranslationInfo] {
        let allEnglishTranslations = groupedTranslations.first(where: { $0.languageName == "English" })?.translations ?? []
        let popularCodes = Set(popularTranslationCodes)
        let lowerSearch = searchText.lowercased()

        return allEnglishTranslations.filter {
            !popularCodes.contains($0.code.uppercased()) &&
            (searchText.isEmpty ||
             $0.name.lowercased().contains(lowerSearch) ||
             $0.code.lowercased().contains(lowerSearch))
        }
    }

    private var filteredGroupedTranslations: [(languageName: String, translations: [TranslationInfo])] {
        var result = groupedTranslations

        if let lang = selectedLanguage, lang != "English" {
            result = result.filter { $0.languageName == lang }
        } else if selectedLanguage == nil {
             return []
        }


        if !searchText.isEmpty {
            let lowerSearch = searchText.lowercased()
            result = result.compactMap { group in
                let filteredTranslations = group.translations.filter {
                    $0.name.lowercased().contains(lowerSearch) || $0.code.lowercased().contains(lowerSearch)
                }
                return filteredTranslations.isEmpty ? nil : (languageName: group.languageName, translations: filteredTranslations)
            }
        }
        
        if selectedLanguage == "English" {
            return []
        }

        return result
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                HStack(spacing: DS.Space.sm) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(DS.Color.accent)
                    TextField("Search Translations (e.g., KJV, Basic English)", text: $searchText)
                        .font(DS.Font.body)
                        .foregroundColor(DS.Color.textPrimary)
                    if !searchText.isEmpty {
                        Button(action: { searchText = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(DS.Color.textTertiary)
                        }
                    }
                }
                .padding(DS.Space.md)
                .background(DS.Color.bgElevated)
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                        .stroke(DS.Color.borderSubtle, lineWidth: 1)
                )
                .padding(.horizontal, DS.Space.lg)
                .padding(.top, DS.Space.lg)
                .dsShadow(DS.Shadow.sm)
                
                Picker("Language", selection: $selectedLanguage) {
                    ForEach(groupedTranslations.map { $0.languageName }, id: \.self) { lang in
                        Text(lang).tag(lang as String?)
                    }
                }
                .pickerStyle(MenuPickerStyle())
                .padding(.horizontal)

                if isLoading {
                    VStack(spacing: DS.Space.lg) {
                        ProgressView().tint(DS.Color.accent)
                        Text("Loading Translations...")
                            .font(DS.Font.subhead)
                            .foregroundColor(DS.Color.textSecondary)
                    }
                    .frame(maxHeight: .infinity)
                } else if selectedLanguage == "English" {
                    List {
                        if !popularTranslations.isEmpty {
                            Section(header: Text("Popular Translations").font(.headline)) {
                                ForEach(popularTranslations) { translation in
                                    BibleListItem(translation: translation) {
                                        selectTranslation(translation)
                                    }
                                }
                            }
                        }
                        
                        if !otherTranslations.isEmpty {
                            Section(header: Text("All Translations").font(.headline)) {
                                ForEach(otherTranslations) { translation in
                                    BibleListItem(translation: translation) {
                                        selectTranslation(translation)
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(InsetGroupedListStyle())
                } else if filteredGroupedTranslations.isEmpty {
                     Text(searchText.isEmpty ? "No translations found." : "No results for \"\(searchText)\"")
                         .foregroundColor(.canvasSecondaryText)
                         .frame(maxHeight: .infinity)
                } else {
                    List(filteredGroupedTranslations.flatMap { $0.translations }) { translation in
                        BibleListItem(translation: translation) {
                            selectTranslation(translation)
                        }
                    }
                    .listStyle(PlainListStyle())
                    .scrollContentBackground(.hidden)
                    .background(Color.canvasBackgroundVariant)
                }
            }
            .background(DS.Color.bg.ignoresSafeArea())
            .navigationTitle("Select Translation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundColor(.canvasNewBible)
                }
            }
            .onAppear(perform: loadAndGroupTranslations)
            .sheet(isPresented: $showTextConfigStep) {
                textConfigurationSheetContent
            }
        }
        .accentColor(.canvasPrimaryAction)
    }

    private var textConfigurationSheetContent: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                TextConfigurationView(textConfig: $newlyCreatedTextConfig, isShowing: .constant(true))
                    .padding(.bottom, 80)
            }
            .background(DS.Color.bg.ignoresSafeArea())

            Button(action: saveInitialConfigurationAndDismiss) {
                Text("Done")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.canvasPrimaryAction)
                    .cornerRadius(12)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
            .shadow(radius: 5)
        }
    }

    private func loadAndGroupTranslations() {
        isLoading = true
        BibleMetadataManager.shared.getAvailableTranslations { loadedTranslations in
            let languageSortOrder = ["English": 0, "Portuguese": 1, "German": 2]
            
            let groupedByCode = Dictionary(grouping: loadedTranslations, by: { $0.languageCode.uppercased() })

            let sortedGroupedTranslations = groupedByCode.map { (uppercasedCode, translations) -> (languageName: String, translations: [TranslationInfo]) in
                let name = languageName(for: uppercasedCode)
                let sortedTranslations = translations.sorted { $0.name < $1.name }
                return (languageName: name, translations: sortedTranslations)
            }.sorted {
                let order1 = languageSortOrder[$0.languageName] ?? 3
                let order2 = languageSortOrder[$1.languageName] ?? 3
                if order1 != order2 {
                    return order1 < order2
                }
                return $0.languageName < $1.languageName
            }

            self.groupedTranslations = sortedGroupedTranslations
            self.isLoading = false
            print("AllBiblesListView: Received and grouped \(loadedTranslations.count) translations into \(sortedGroupedTranslations.count) languages from manager.")
        }
    }

    private func selectTranslation(_ translation: TranslationInfo) {
        print(">>> AllBiblesListView.selectTranslation: START - Bible: \(bibleName), Translation: \(translation.code)")
        print("Selected Translation: \(translation.name) (\(translation.code)) for Bible: \(bibleName)")

        UserDefaults.standard.set(translation.code, forKey: "translation_\(bibleName)")
        print("Saved translation code '\(translation.code)' for key 'translation_\(bibleName)'")

        if !bibles.contains(bibleName) {
            bibles.append(bibleName)
            print(">>> AllBiblesListView.selectTranslation: Appended '\(bibleName)' to binding. New list: \(bibles)")

            print(">>> AllBiblesListView.selectTranslation: About to save updated bibles list (from binding) to UserDefaults: \(bibles)")
            UserDefaults.standard.set(bibles, forKey: "bibles")
            print("Saved updated bibles list to UserDefaults.")
        } else {
            print(">>> AllBiblesListView.selectTranslation: '\(bibleName)' already exists in binding list. Not appending.")
        }

        selectedBible = bibleName
        print("Set selectedBible binding to '\(bibleName)'")

        UserDefaults.standard.set(bibleName, forKey: "selectedBible")
        print("Saved selectedBible '\(bibleName)' to UserDefaults.")

        hasLaunchedBefore = true
        
        // CHANGE: Always save the selectedCoverIndex, even if it's 0
        UserDefaults.standard.set(selectedCoverIndex, forKey: "coverIndex_\(bibleName)")
        print("Saved cover index '\(selectedCoverIndex)' for key 'coverIndex_\(bibleName)'")
        
        // Save the creation date
        if UserDefaults.standard.object(forKey: "createdDate_\(bibleName)") == nil {
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "createdDate_\(bibleName)")
        }

        UserDefaults.standard.synchronize()
        print("Set hasLaunchedBefore to true and synchronized.")

        // Also save the new Bible in Core Data / iCloud so it survives a reinstall or offload.
        PersistenceController.shared.recordBibleInLibrary(name: bibleName, translationCode: translation.code, coverIndex: selectedCoverIndex)

        newlyCreatedTextConfig = TextConfiguration()
        print("Reset newlyCreatedTextConfig to defaults.")

        showTextConfigStep = true
        print("Set showTextConfigStep = true.")
    }

    private func saveInitialConfigurationAndDismiss() {
        print("Saving initial configuration for Bible: \(bibleName)")
        let defaults = UserDefaults.standard
        defaults.set(selectedCoverIndex, forKey: "coverIndex_\(bibleName)")
        let prefix = "textConfig_\(bibleName)"
        defaults.set(newlyCreatedTextConfig.guideLines.rawValue, forKey: "\(prefix)_guideLines")
        defaults.set(newlyCreatedTextConfig.showVerseNumbers, forKey: "\(prefix)_showVerseNumbers")
        defaults.set(newlyCreatedTextConfig.organizedBooks, forKey: "\(prefix)_organizedBooks")
        defaults.set(newlyCreatedTextConfig.fontSize.rawValue, forKey: "\(prefix)_fontSize")
        defaults.set(newlyCreatedTextConfig.fontFamily.rawValue, forKey: "\(prefix)_fontFamily")
        defaults.set(newlyCreatedTextConfig.redLetterText, forKey: "\(prefix)_redLetterText")
        defaults.set(newlyCreatedTextConfig.canvasMovement.rawValue, forKey: "\(prefix)_canvasMovement")
        print("Saved config: Movement=\(newlyCreatedTextConfig.canvasMovement.rawValue), Font=\(newlyCreatedTextConfig.fontFamily.rawValue)")

        showTextConfigStep = false
        print("Set showTextConfigStep to false (dismiss config sheet).")

        parentIsPresented = false
        print("Set parentIsPresented to false (dismiss original creation sheet).")
    }
}

struct BibleListItem: View {
    let translation: TranslationInfo
    let action: () -> Void

    var body: some View {
        HStack(spacing: DS.Space.md) {
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                Text(translation.name)
                    .font(DS.Font.headline)
                    .foregroundColor(DS.Color.textPrimary)
                Text(translation.code)
                    .font(DS.Font.subhead)
                    .foregroundColor(DS.Color.textSecondary)
                    .lineLimit(2)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(DS.Font.caption.weight(.semibold))
                .foregroundColor(DS.Color.textTertiary)
        }
        .padding(.vertical, DS.Space.sm)
        .contentShape(Rectangle())
        .onTapGesture {
            action()
        }
    }
}
