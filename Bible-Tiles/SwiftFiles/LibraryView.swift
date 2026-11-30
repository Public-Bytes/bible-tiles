import SwiftUI
import PencilKit
import SafariServices
import CoreData
import PassKit

struct LibraryView: View {
    // MARK: - Environment Objects
    @EnvironmentObject var noteManager: BibleNoteManager
    @EnvironmentObject var backupManager: BibleBackupManager
    @EnvironmentObject var bookmarkManager: BookmarkManager
    @EnvironmentObject var persistenceController: PersistenceController
    @ObservedObject var measurements = AppMeasurements.shared
    
    // Access the app-level flag to determine if this is first launch
    @AppStorage("hasLaunchedBefore") private var hasLaunchedBefore = false

    // MARK: - Bindings
    @Binding var bibles: [String]
    @Binding var selectedBible: String

    // MARK: - State Variables
    @State private var expandedTranslation: String?
    @State private var showRenameSheet = false
    @State private var showNewBibleSheet = false
    @State private var bibleToRename: String = ""
    @State private var showDeleteConfirmation = false
    @State private var bibleToDelete: String? = nil
    @State private var showBackupHistory = false
    @State private var bibleForBackup: String = ""
    @State private var navigateToReader = false
    @State private var showManageBackupsSheet = false
    @State private var showingBibleImport = false
    
    // ADD: New state variables for help menu
    @State private var showHelpMenu = false
    @State private var showSupportEmail = false
    @State private var showDedicationMessage = false
    @State private var dedicationTapCount = 0
    @State private var showAboutMessage = false // ADD: separate state for about message
    @State private var showDonationSheet = false // ADD: New state for donation sheet
    @State private var showPermissionsSheet = false // ADD: New state for permissions sheet
    @State private var permissionSheetContent: String? = nil // ADD: New state for permission content
        
        // ADD: New state variables for donation
        @StateObject private var paymentHandler = PaymentHandler()
        @State private var selectedDonationAmount: DonationAmount = .ten
        @State private var customDonationAmount: String = ""
        @State private var showDonationSuccessAlert = false
        @FocusState private var isCustomAmountFieldFocused: Bool
    
    // ADD: State for help sheet
    @State private var showHelpSheet = false
    
    
    // MARK: - Grid Layout
    let columns: [GridItem] = Array(repeating: .init(.flexible(), spacing: 16), count: 3)

    private var groupedBibles: [String: [String]] {
        Dictionary(grouping: bibles) { bibleName in
            let defaults = UserDefaults.standard
            return defaults.string(forKey: "translation_\(bibleName)") ?? "Unknown"
        }
    }

    // MARK: - Body
    var body: some View {
        NavigationView {
            ZStack(alignment: .bottomTrailing) {
                VStack(spacing: 0) {
                    
                    if bibles.isEmpty {
                        emptyLibraryView
                    } else {
                        libraryGridView
                    }
                }
                .background(Color.canvasPrimaryBackground.ignoresSafeArea())
                
                floatingActionButtons
                
            }
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showHelpMenu = true
                    } label: {
                        Image(systemName: "questionmark.circle")
                    }
                }
            }
            .sheet(isPresented: $showHelpMenu, onDismiss: {
                dedicationTapCount = 0
            }) {
                VStack(spacing: 24) {
                    Text("Help & Support")
                        .font(.system(.title2, design: .serif).bold())
                        .padding(.top)

                    // Help Options Grid
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 20) {
                        HelpButton(icon: "exclamationmark.bubble.fill", title: "Report Bug", color: .red) {
                            if let url = URL(string: "https://bibletiles.org/#contact") {
                                UIApplication.shared.open(url)
                            }
                        }
                        HelpButton(icon: "lock.shield.fill", title: "Privacy") {
                            if let url = URL(string: "https://bibletiles.org/#privacy") {
                                UIApplication.shared.open(url)
                            }
                        }
                        HelpButton(icon: "doc.text.fill", title: "Terms") {
                            if let url = URL(string: "https://bibletiles.org/#tos") {
                                UIApplication.shared.open(url)
                            }
                        }
                        HelpButton(icon: "info.circle.fill", title: "About") {
                            showAboutMessage = true
                            showHelpMenu = false
                        }
                        HelpButton(icon: "hand.raised.fill", title: "Permissions") {
                            showPermissionsSheet = true
                            showHelpMenu = false
                        }
                        /*
                        HelpButton(icon: "giftcard.fill", title: "Donate", color: .blue) {
                            showDonationSheet = true
                            showHelpMenu = false
                        }
                        */
                    }
                    
                    Spacer()

                    // Footer with Dedication and Donation
                    HStack(spacing: 20) {
                        Button {
                            dedicationTapCount += 1
                            if dedicationTapCount >= 5 {
                                showDedicationMessage = true
                                showHelpMenu = false
                            }
                        } label: {
                            Text("John 14:6 ♥️")
                                .font(.footnote)
                                .foregroundColor(.canvasSecondaryText)
                        }
                        
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .background(Color.canvasSecondaryBackground.ignoresSafeArea())
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(20)
            }
            .sheet(isPresented: $showPermissionsSheet) {
                VStack(spacing: 24) {
                    Text("Permissions")
                        .font(.system(.title2, design: .serif).bold())
                        .padding(.top)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 20) {
                        HelpButton(icon: "doc.text", title: "NIV") {
                            showPermissionsSheet = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                permissionSheetContent = """
Copyright Notice

Holy Bible, New International Version™, NIV™
Copyright © 1973, 1978, 1984, 2011 by Biblica, Inc.
Used with permission. All rights reserved worldwide.

Trademark Notice

NIV™ is a registered trademark of Biblica, Inc. The “New International Version” is a trademark registered in the European Union Intellectual Property Office (EUIPO) and United States Patent and Trademark Office by Biblica, Inc. The “NIV”, “Biblica” and the Biblica Logo are trademarks registered in the United States Patent and Trademark Office by Biblica, Inc.  Used with permission.

General Use Guidelines
The NIV Bible text may be quoted in any form (written, visual, electronic, or audio) up to and inclusive of 500 verses without express written permission of Biblica, provided the verses quoted do not amount to a complete book of the Bible, nor do the verses quoted account for 25% or more of the total text of the work in which they are quoted.

For such uses, the following notice must appear:

Scripture quotations taken from the Holy Bible, New International Version™, NIV™.
Copyright © Biblica, Inc.
Used with permission. All rights reserved worldwide.

When quotations from the NIV Bible text are used by a local church in non-saleable media such as church newsletters, orders of service, posters, overhead/onscreen displays, or similar materials, a complete copyright notice is not required, but the acronym (NIV) must appear at the end of each quotation.

Permission requests beyond these guidelines must be directed to:
www.biblica.com/permissions

or Biblica, Inc., Attn: Rights and Permissions, 300 General Palmer Drive #4, Palmer Lake, Colorado 80133 USA.

Acknowledgment
Biblica, The International Bible Society, provides God’s Word through Bible translation, publishing, and engagement worldwide so lives are transformed through a relationship with Jesus Christ. Learn more at www.biblica.com
.
"""
                            }
                        }
                        HelpButton(icon: "doc.text", title: "ESV") {
                            showPermissionsSheet = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                permissionSheetContent = """
Copyright Notice

Scripture quotations are from the ESV® Bible (The Holy Bible, English Standard Version®), © 2001 by Crossway, a publishing ministry of Good News Publishers.
ESV Text Edition: 2025. Used by permission. All rights reserved.

The Holy Bible, English Standard Version®, is adapted from the Revised Standard Version of the Bible, copyright Division of Christian Education of the National Council of the Churches of Christ in the U.S.A. All rights reserved.

Trademark Notice

English Standard Version, ESV, and the ESV logo are registered trademarks of Good News Publishers. Used by permission.

Use Guidelines
End users are prohibited from copying or downloading more than 500 verses or more than 50% of any one book of the Bible (measured in bytes).
The ESV text may not be translated in whole or in part into any other language.
The ESV text may not be quoted in any publication made available under a Creative Commons license.

For more information, visit: www.crossway.org/permissions
"""
                            }
                        }
                        HelpButton(icon: "doc.text", title: "ERV") {
                            showPermissionsSheet = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                permissionSheetContent = """
Copyright Notice

Scripture text is from the Easy-to-Read Version (ERV), © Bible League International.
Used by permission. All rights reserved worldwide.

License Statement
This app is licensed by Bible League International (BLI) to display the ERV text for personal study, journaling, and note-taking within Bible Tiles.
All use is non-commercial, display-only, and limited to in-app engagement.

Restrictions

The ERV text may not be altered, abridged, or adapted.

No derivative works may be created.

The text may not be distributed outside of the Bible Tiles app.

Files provided by BLI remain the sole property of BLI and may not be shared with third parties.

Acknowledgment
Bible League International, 3801 Eagle Nest Drive, Crete, IL 60417 USA.
permissions@bibleleague.org
"""
                            }
                        }
                        HelpButton(icon: "doc.text", title: "Others") {
                            showPermissionsSheet = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                permissionSheetContent = """
Public Domain Notice

All Bible translations not mentioned in the previous menu and available in Bible Tiles are in the public domain. These texts may be freely used, copied, quoted, and shared without restriction.
"""
                            }
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .background(Color.canvasSecondaryBackground.ignoresSafeArea())
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(20)
            }
            .sheet(item: $permissionSheetContent) { content in
                VStack(spacing: 20) {
                    Text(content.components(separatedBy: " ").first ?? "Permission")
                        .font(.system(.title2, design: .serif).bold())
                        .padding(.top)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 15) {
                            Text(content)
                                .font(.body)
                                .foregroundColor(.canvasPrimaryText)
                        }
                        .padding(.horizontal)
                    }

                    if !content.contains("Public Domain") {
                        Button(action: {
                            if content.contains("ESV") {
                                if let url = URL(string: "https://www.crossway.org/permissions") {
                                    UIApplication.shared.open(url)
                                }
                            } else if content.contains("ERV") {
                                if let url = URL(string: "https://www.bibleleague.org/about/?id=MissionandVision") {
                                    UIApplication.shared.open(url)
                                }
                            } else if content.contains("NIV") {
                                if let url = URL(string: "https://www.biblica.com") {
                                    UIApplication.shared.open(url)
                                }
                            }
                        }) {
                            Text("Learn More")
                                .font(.headline.weight(.semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.blue)
                                .cornerRadius(12)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .background(Color.canvasSecondaryBackground.ignoresSafeArea())
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(20)
            }
            // About alert
            .alert("About Bible Tiles", isPresented: $showAboutMessage) {
                Button("Close", role: .cancel) { }
            } message: {
                Text("Thank you for being a part of Bible Tiles! We are a non-profit organization in California with Federal 501(c)(3) status dedicated to helping users engage with scripture in a deep and impactful way. If you have any questions please reach us at hello@bibletiles.org")
            }
            // Dedication alert
            .alert("To Lilly", isPresented: $showDedicationMessage) {
                Button("Close", role: .cancel) { }
            } message: {
                Text("This app is dedicated to my loving wife, my best friend, and the person who has supported this more than anyone could ask for. Thank you, Lilly.")
                    .font(.system(size: 14))
                    .italic()
            }
            // Donation sheet
            .sheet(isPresented: $showDonationSheet) {
                VStack(spacing: 20) {
                    Text("Support Bible Tiles")
                        .font(.system(.title2, design: .serif).bold())
                        .padding(.top)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 15) {
                            Text("*Donations are tax deductible*")
                                .font(.footnote.italic())
                                .foregroundColor(.canvasSecondaryText)
                                .frame(maxWidth: .infinity, alignment: .center)

                            Text("Bible Tiles is a California-based nonprofit with Federal 501(c)(3) tax-exempt status (EIN 33-4431635). Your support fuels our mission: making the Bible beautifully accessible—digitally, freely, and intuitively. Every dollar advances development, adds more translations, and helps us reach more people with the Gospel. Thank you for considering a gift to support this vision.")
                                .font(.body)
                                .foregroundColor(.canvasPrimaryText)
                        }
                        .padding(.horizontal)
                    }

                    // Donation Amount Picker
                    Picker("Donation Amount", selection: $selectedDonationAmount) {
                        ForEach(DonationAmount.allCases, id: \.self) { amount in
                            Text(amount.description).tag(amount)
                        }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .padding(.horizontal)

                    if selectedDonationAmount == .other {
                        TextField("Enter Amount", text: $customDonationAmount)
                            .keyboardType(.decimalPad)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .padding(.horizontal)
                            .focused($isCustomAmountFieldFocused)
                    }

                    // Web Donation Button
                    Link(destination: URL(string: "https://collect.crowded.me/collection/60a40a12-4c35-48a8-811b-aae0e7eca0d3")!) {
                        Text("Donate through the web")
                            .font(.headline.weight(.semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.gray)
                            .cornerRadius(12)
                    }
                    .padding(.horizontal)

                    // Apple Pay Button
                    if PaymentHandler.applePayStatus().canMakePayments {
                        ApplePayButton {
                            let amount = selectedDonationAmount == .other ? customDonationAmount : selectedDonationAmount.rawValue
                            paymentHandler.startPayment(amount: amount) { success in
                                if success {
                                    showDonationSheet = false
                                    // Use a small delay to allow the sheet to dismiss before showing the alert
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                        showDonationSuccessAlert = true
                                    }
                                }
                            }
                        }
                        .frame(height: 45)
                        .padding(.horizontal)
                        .disabled(selectedDonationAmount == .other && (Double(customDonationAmount) ?? 0) <= 0)
                    } else {
                        Text("Apple Pay is not available on this device.")
                            .font(.caption)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .background(Color.canvasSecondaryBackground.ignoresSafeArea())
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(20)
            }
            // Donation success alert
            .alert("Thank You!", isPresented: $showDonationSuccessAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Your generous donation will help us continue our mission. We are deeply grateful for your support.")
            }
            .sheet(isPresented: $showRenameSheet) {
                RenameBibleSheet(bibles: $bibles, selectedBible: $bibleToRename)
                    .environmentObject(noteManager)
            }
            .sheet(isPresented: $showNewBibleSheet) {
                NewBibleCreationView(
                    bibles: $bibles,
                    selectedBible: $selectedBible,
                    isPresented: $showNewBibleSheet,
                    hasLaunchedBefore: .constant(true)
                )
                .environmentObject(noteManager)
                .environmentObject(backupManager)
                .environmentObject(bookmarkManager)
            }
            .sheet(isPresented: $showBackupHistory) {
                BackupHistoryView(selectedBible: $bibleForBackup)
                    .environmentObject(backupManager)
            }
            .sheet(isPresented: $showManageBackupsSheet) {
                ManageBackupsView(bibles: bibles, showBackupHistory: $showBackupHistory, bibleForBackup: $bibleForBackup)
                    .environmentObject(backupManager)
                    .environmentObject(persistenceController)
            }
            .alert("Delete Bible?", isPresented: $showDeleteConfirmation, presenting: bibleToDelete) { bible in
                Button("Delete", role: .destructive) { deleteBible(bibleName: bible) }
                Button("Cancel", role: .cancel) { }
            } message: { bible in
                Text("Are you sure you want to delete '\(bible)'? This action cannot be undone.")
            }
            .background(
                NavigationLink(
                    destination: BibleReaderView(bibles: $bibles, selectedBible: $selectedBible)
                        .environmentObject(noteManager)
                        .environmentObject(backupManager)
                        .environmentObject(bookmarkManager)
                        .navigationBarBackButtonHidden(true),
                    isActive: $navigateToReader
                ) { EmptyView() }
                .hidden()
            )
        }
        .navigationViewStyle(.stack)
        .accentColor(.canvasPrimaryAction)
        .onAppear {
            forceCloudKitSync()
        }
    }

    // MARK: - Subviews

    private var libraryGridView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.xxl) {
                ForEach(groupedBibles.keys.sorted(), id: \.self) { translation in
                    VStack(alignment: .leading, spacing: DS.Space.md) {
                        Text(translation)
                            .font(DS.Font.display)
                            .foregroundColor(DS.Color.textPrimary)
                            .padding(.horizontal, DS.Space.lg)

                        BibleStackView(
                            bibles: groupedBibles[translation] ?? [],
                            selectedBible: $selectedBible,
                            navigateToReader: $navigateToReader,
                            isExpanded: expandedTranslation == translation,
                            onTap: {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    if expandedTranslation == translation {
                                        expandedTranslation = nil
                                    } else {
                                        expandedTranslation = translation
                                    }
                                }
                            },
                            onManageBackups: { bibleName in
                                bibleForBackup = bibleName
                                showBackupHistory = true
                            },
                            onDelete: { bibleName in
                                bibleToDelete = bibleName
                                showDeleteConfirmation = true
                            }
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical)
        }
    }

    private var emptyLibraryView: some View {
        CalmEmptyStateView(
            systemImage: "book.closed.fill",
            title: "Your Library is Empty",
            message: "Create your first Bible to begin reading, marking, and organizing your study.",
            actionTitle: "Create Bible"
        ) {
            showNewBibleSheet = true
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DS.Color.bg.ignoresSafeArea())
    }

    private var floatingActionButtons: some View {
        HStack(spacing: DS.Space.md) {
            Button {
                showManageBackupsSheet = true
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 20, weight: .regular))
                    .frame(width: 48, height: 48)
            }
            .foregroundColor(DS.Color.textPrimary)
            .background(Circle().fill(DS.Color.bgElevated))
            .overlay(Circle().stroke(DS.Color.borderSubtle, lineWidth: 1))
            .dsShadow(DS.Shadow.md)

            Button {
                showNewBibleSheet = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .regular))
                    .frame(width: 56, height: 56)
            }
            .foregroundColor(DS.Color.textOnAccent)
            .background(Circle().fill(DS.Color.accent))
            .dsShadow(DS.Shadow.lg)
        }
        .padding(.bottom, DS.Space.xxl)
        .padding(.trailing, DS.Space.xl)
    }


    // MARK: - Helper Views

    struct HelpButton: View {
        let icon: String
        let title: String
        var color: Color = .canvasPrimaryAction
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                VStack(spacing: DS.Space.sm) {
                    Image(systemName: icon)
                        .font(.system(size: 26, weight: .regular))
                        .foregroundColor(color)
                    Text(title)
                        .font(DS.Font.caption.weight(.medium))
                        .foregroundColor(DS.Color.textPrimary)
                }
                .frame(maxWidth: .infinity, minHeight: 88)
                .cardStyle(cornerRadius: DS.Radius.lg, shadow: DS.Shadow.none)
            }
            .buttonStyle(ScaleButtonStyle())
        }
    }

    // MARK: - Apple Pay Button Wrapper
    struct ApplePayButton: UIViewRepresentable {
        var action: () -> Void

        func makeCoordinator() -> Coordinator {
            Coordinator(action: action)
        }

        func makeUIView(context: Context) -> PKPaymentButton {
            let button = PKPaymentButton(paymentButtonType: .donate, paymentButtonStyle: .automatic)
            button.addTarget(context.coordinator, action: #selector(Coordinator.callAction), for: .touchUpInside)
            return button
        }

        func updateUIView(_ uiView: PKPaymentButton, context: Context) {
            // No update needed
        }

        class Coordinator: NSObject {
            var action: () -> Void

            init(action: @escaping () -> Void) {
                self.action = action
            }

            @objc func callAction() {
                action()
            }
        }
    }

    // MARK: - Action Functions

    private func deleteBible(bibleName: String) {
        print("LibraryView: Attempting to delete Bible '\(bibleName)'...")

        // --- Core Data Deletion ---
        // Delete all associated Core Data entities FIRST
        deleteAllCoreData(for: bibleName)

        // --- UI State & UserDefaults Update ---
        // Now update the UI state and UserDefaults
        if let index = bibles.firstIndex(of: bibleName) {
            bibles.remove(at: index)
            UserDefaults.standard.set(bibles, forKey: "bibles")
            print("   Removed '\(bibleName)' from bibles array and UserDefaults.")

            // Clear other related UserDefaults data
            UserDefaults.standard.removeObject(forKey: "translation_\(bibleName)")
            UserDefaults.standard.removeObject(forKey: "coverIndex_\(bibleName)") // Ensure cover index is removed too
            let defaults = UserDefaults.standard
            let prefix = "textConfig_\(bibleName)"
            defaults.dictionaryRepresentation().keys.forEach { key in
                if key.starts(with: prefix) {
                    defaults.removeObject(forKey: key)
                }
            }
            print("   Cleared associated UserDefaults keys (translation, coverIndex, textConfig).")

            // Update selection if the deleted Bible was selected
            if bibleName == selectedBible {
                if let newSelection = bibles.first {
                    selectedBible = newSelection
                    print("   Updated selectedBible to '\(newSelection)'.")
                } else {
                    selectedBible = ""
                    print("   Last Bible deleted. Selection cleared.")
                }
                UserDefaults.standard.set(selectedBible, forKey: "selectedBible") // Save new selection
            }

            // Synchronize UserDefaults changes
            UserDefaults.standard.synchronize()
            print("   Synchronized UserDefaults.")

            print("LibraryView: Finished deletion process for Bible '\(bibleName)'.")

        } else {
            print("LibraryView Error: Could not find Bible '\(bibleName)' in the bibles array to remove.")
        }
    }

    // Helper function to delete all Core Data for a Bible
    private func deleteAllCoreData(for bibleName: String) {
        let context = persistenceController.container.viewContext
        let entityNames = ["BibleSettings", "DrawingData", "TextNote", "BookmarkData"]
        var deletedCount = 0
        var errorOccurred: Error?

        print("   Starting Core Data deletion for '\(bibleName)'...")
        context.performAndWait { // Use performAndWait for immediate deletion before UI updates
            for entityName in entityNames {
                let fetchRequest = NSFetchRequest<NSFetchRequestResult>(entityName: entityName)
                fetchRequest.predicate = NSPredicate(format: "bibleName == %@", bibleName)
                let batchDeleteRequest = NSBatchDeleteRequest(fetchRequest: fetchRequest)
                batchDeleteRequest.resultType = .resultTypeCount // Get count of deleted items

                do {
                    let result = try context.execute(batchDeleteRequest) as? NSBatchDeleteResult
                    let count = result?.result as? Int ?? 0
                    deletedCount += count
                    if count > 0 {
                        print("   Deleted \(count) \(entityName) entities.")
                    }
                } catch {
                    print("   ❌ Error deleting \(entityName) for Bible \(bibleName): \(error)")
                    errorOccurred = error // Store the first error encountered
                }
            }

            // Save the context after attempting all deletions
            if context.hasChanges {
                do {
                    try context.save()
                    print("   Saved context after batch deletions.")
                } catch {
                    print("   ❌ Error saving context after batch deletions: \(error)")
                    if errorOccurred == nil { errorOccurred = error } // Store save error if no delete error occurred
                }
            } else if errorOccurred == nil {
                 print("   No Core Data changes needed saving after deletion attempt.")
            }
        }
        if let error = errorOccurred {
             print("   Core Data deletion finished with error: \(error.localizedDescription)")
        } else {
             print("   Core Data deletion finished successfully.")
        }
        // Optionally handle errorOccurred if needed (e.g., show alert)
    }


    private func getBibleDetails(for bibleName: String) -> (translationCode: String, coverIndex: Int?) {
        let defaults = UserDefaults.standard
        let translationCode = defaults.string(forKey: "translation_\(bibleName)") ?? "???"

        let coverIndexObject = defaults.object(forKey: "coverIndex_\(bibleName)")
        let coverIndex = coverIndexObject as? Int

        return (translationCode, coverIndex)
    }

    private func forceCloudKitSync() {
        persistenceController.triggerCloudKitSync { error in
            if let error = error {
                print("LibraryView: CloudKit sync failed: \(error)")
            } else {
                print("LibraryView: CloudKit sync completed successfully")
            }
        }
    }

}

// MARK: - ManageBackupsView
struct ManageBackupsView: View {
    let bibles: [String]
    @Binding var showBackupHistory: Bool
    @Binding var bibleForBackup: String
    @EnvironmentObject var backupManager: BibleBackupManager
    @EnvironmentObject var persistenceController: PersistenceController
    @Environment(\.dismiss) var dismiss
    
    @State private var showResetConfirmation = false
    @State private var isResetting = false
    @State private var resetError: Error? = nil
    @State private var showResetError = false
    
    var biblesWithBackups: [String] {
        bibles.filter { bible in
            if let versions = backupManager.backupVersions[bible], !versions.isEmpty {
                return true
            }
            return false
        }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.canvasPrimaryBackground.ignoresSafeArea()
                
                if biblesWithBackups.isEmpty {
                    noBackupsView
                } else {
                    bibleBackupsList
                }
            }
            .navigationTitle("Manage Backups")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundColor(Color.canvasPrimaryAction)
                }
            }
        }
    }
    
    private var noBackupsView: some View {
        VStack {
            Spacer()
            
            VStack(spacing: 20) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 70))
                    .foregroundColor(Color.canvasDisabledText)
                
                Text("No Backups Found")
                    .font(.title2.bold())
                    .foregroundColor(.canvasPrimaryText)
                
                Text("You haven't created any backups yet. To create a backup, long press on a Bible and select 'Manage Backups' from the menu.")
                    .font(.body)
                    .foregroundColor(.canvasSecondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            .padding()
            
            Spacer()
            
            Button {
                showResetConfirmation = true
            } label: {
                HStack {
                    Image(systemName: "exclamationmark.arrow.triangle.2.circlepath")
                        .foregroundColor(.red)
                    Text("Reset iCloud Data")
                        .foregroundColor(.red)
                }
                .padding()
                .background(Color.gray.opacity(0.1))
                .cornerRadius(8)
            }
            .padding(.bottom, 20)
            .disabled(isResetting)
            
            Spacer()
        }
        .overlay(
            Group {
                if isResetting {
                    VStack {
                        ProgressView()
                            .scaleEffect(1.5)
                        Text("Resetting iCloud Data...")
                            .foregroundColor(.canvasPrimaryText)
                            .padding(.top)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.4))
                }
            }
        )
        .alert("Reset iCloud Data?", isPresented: $showResetConfirmation) {
            Button("Reset", role: .destructive) { resetCloudKitData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("WARNING: This will delete ALL data from iCloud. Your Bibles and settings on ALL devices will be reset. This action cannot be undone.")
        }
        .alert("Reset Failed", isPresented: $showResetError, presenting: resetError) { _ in
            Button("OK") {}
        } message: { error in
            Text("Failed to reset iCloud data: \(error.localizedDescription)")
        }
    }
    
    private var bibleBackupsList: some View {
        List {
            Section {
                ForEach(biblesWithBackups, id: \.self) { bible in
                    let backupCount = backupManager.backupVersions[bible]?.count ?? 0
                    
                    Button {
                        bibleForBackup = bible
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            showBackupHistory = true
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(bible)
                                    .font(.headline)
                                    .foregroundColor(.canvasPrimaryText)
                                
                                Text("\(backupCount) \(backupCount == 1 ? "backup" : "backups")")
                                    .font(.subheadline)
                                    .foregroundColor(.canvasSecondaryText)
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .foregroundColor(.canvasDisabledText)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            
            Section(header: Text("Advanced Options")) {
                Button {
                    showResetConfirmation = true
                } label: {
                    HStack {
                        Image(systemName: "exclamationmark.arrow.triangle.2.circlepath")
                            .foregroundColor(.red)
                        Text("Reset iCloud Data")
                            .foregroundColor(.red)
                    }
                }
                .disabled(isResetting)
            }
        }
        .listStyle(InsetGroupedListStyle())
        .overlay(
            Group {
                if isResetting {
                    VStack {
                        ProgressView()
                            .scaleEffect(1.5)
                        Text("Resetting iCloud Data...")
                            .foregroundColor(.canvasPrimaryText)
                            .padding(.top)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.4))
                }
            }
        )
        .alert("Reset iCloud Data?", isPresented: $showResetConfirmation) {
            Button("Reset", role: .destructive) { resetCloudKitData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("WARNING: This will delete ALL data from iCloud. Your Bibles and settings on ALL devices will be reset. This action cannot be undone.")
        }
        .alert("Reset Failed", isPresented: $showResetError, presenting: resetError) { _ in
            Button("OK") {}
        } message: { error in
            Text("Failed to reset iCloud data: \(error.localizedDescription)")
        }
    }
    
    private func resetCloudKitData() {
        isResetting = true
        
        persistenceController.resetAllCloudKitData { error in
            DispatchQueue.main.async {
                isResetting = false
                
                if let error = error {
                    print("ManageBackupsView: Error resetting CloudKit data: \(error)")
                    self.resetError = error
                    self.showResetError = true
                } else {
                    print("ManageBackupsView: Successfully reset CloudKit data")
                    dismiss()
                    
                    // Clear UserDefaults entries for bibles
                    let defaults = UserDefaults.standard
                    let allKeys = defaults.dictionaryRepresentation().keys
                    
                    for key in allKeys {
                        if key.hasPrefix("translation_") ||
                           key.hasPrefix("textConfig_") ||
                           key.hasPrefix("coverIndex_") {
                            defaults.removeObject(forKey: key)
                        }
                    }
                    
                    // Reset Bibles list in UserDefaults
                    defaults.removeObject(forKey: "bibles")
                    defaults.removeObject(forKey: "selectedBible")
                    
                    // Force app restart or navigation back to root
                    // This will utilize our CloudKit sync notification to refresh UI state
                    NotificationCenter.default.post(name: .cloudKitSyncCompleted, object: nil)
                }
            }
        }
    }
}

// MARK: - BibleCoverView
struct BibleCoverView: View {
    let bibleName: String
    let translationCode: String
    let coverIndex: Int?
    
    @State private var isHovered = false
    
    // Modern, more subtle color palette
    private let spineColors: [Color] = [
        Color(hex: 0x2F5D50),
        Color(hex: 0x7A1F1F),
        Color(hex: 0x5A5752),
        Color(hex: 0x8A6F4D),
        Color(hex: 0x546A76),
        Color(hex: 0x6D5A72)
    ]

    private var spineColor: Color {
        let index = coverIndex ?? (abs(bibleName.hashValue) % spineColors.count)
        return spineColors[index % spineColors.count]
    }

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(spineColor)
                .frame(width: 8)

            VStack(alignment: .leading, spacing: DS.Space.md) {
                Text(bibleName)
                    .font(DS.Font.title)
                    .foregroundColor(DS.Color.textPrimary)
                    .minimumScaleFactor(0.65)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: DS.Space.sm)

                Text(translationCode)
                    .font(DS.Font.mono.weight(.medium))
                    .foregroundColor(DS.Color.textSecondary)
                    .lineLimit(1)
                    .padding(.horizontal, DS.Space.sm)
                    .padding(.vertical, DS.Space.xs)
                    .background(
                        Capsule(style: .continuous)
                            .fill(DS.Color.bgSubtle)
                    )
            }
            .padding(DS.Space.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .aspectRatio(2/3, contentMode: .fit)
        .background(DS.Color.bgElevated)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                .stroke(DS.Color.borderSubtle, lineWidth: 1)
        )
        .dsShadow(isHovered ? DS.Shadow.lg : DS.Shadow.md)
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.spring(response: 0.32, dampingFraction: 0.72), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

// MARK: - PreviewProvider
struct LibraryView_Previews: PreviewProvider {
    @State static var previewBibles = ["King James Version", "Bible in Basic English", "My Study Bible"]
    @State static var previewSelectedBible = "Bible in Basic English"
    @State static var emptyBibles: [String] = []
    @State static var emptySelectedBible = ""

    static var previews: some View {
        LibraryView(
            bibles: $previewBibles,
            selectedBible: $previewSelectedBible
        )
        .environmentObject(BibleNoteManager())
        .environmentObject(BibleBackupManager())
        .environmentObject(BookmarkManager())
        .environmentObject(PersistenceController())
        .previewDisplayName("Library with Bibles")

        LibraryView(
            bibles: $emptyBibles,
            selectedBible: $emptySelectedBible
        )
        .environmentObject(BibleNoteManager())
        .environmentObject(BibleBackupManager())
        .environmentObject(BookmarkManager())
        .environmentObject(PersistenceController())
        .previewDisplayName("Empty Library")
    }
}

struct BibleStackView: View {
    let bibles: [String]
    @Binding var selectedBible: String
    @Binding var navigateToReader: Bool
    let isExpanded: Bool
    let onTap: () -> Void
    let onManageBackups: (String) -> Void
    let onDelete: (String) -> Void
    
    private func getBibleDetails(for bibleName: String) -> (translationCode: String, coverIndex: Int?) {
        let defaults = UserDefaults.standard
        let translationCode = defaults.string(forKey: "translation_\(bibleName)") ?? "???"
        let coverIndex = defaults.object(forKey: "coverIndex_\(bibleName)") as? Int
        return (translationCode, coverIndex)
    }

    @ViewBuilder
    private func contextMenuItems(for bibleName: String) -> some View {
        Button {
            onManageBackups(bibleName)
        } label: {
            Label("Manage Backups", systemImage: "clock.arrow.circlepath")
        }

        Divider()

        Button(role: .destructive) {
            onDelete(bibleName)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    var body: some View {
        if bibles.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: isExpanded ? DS.Space.xl : -72) {
                    ForEach(bibles, id: \.self) { bibleName in
                        let (translationCode, coverIndex) = getBibleDetails(for: bibleName)
                        
                        BibleCoverView(
                            bibleName: bibleName,
                            translationCode: translationCode,
                            coverIndex: coverIndex
                        )
                        .frame(width: 120)
                        .contextMenu {
                            contextMenuItems(for: bibleName)
                        }
                        .onTapGesture {
                            if isExpanded {
                                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastUsed_\(bibleName)")
                                selectedBible = bibleName
                                navigateToReader = true
                            } else {
                                onTap()
                            }
                        }
                    }
                }
                .padding(.horizontal)
            }
            .frame(height: 180)
            .onTapGesture {
                onTap()
            }
        } else if let bibleName = bibles.first {
            let (translationCode, coverIndex) = getBibleDetails(for: bibleName)
            
            HStack {
                BibleCoverView(
                    bibleName: bibleName,
                    translationCode: translationCode,
                    coverIndex: coverIndex
                )
                .frame(width: 120)
                .contextMenu {
                    contextMenuItems(for: bibleName)
                }
                .onTapGesture {
                    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastUsed_\(bibleName)")
                    selectedBible = bibleName
                    navigateToReader = true
                }
                Spacer()
            }
            .padding(.horizontal)
        }
    }
}

// In your LibraryView, add this to allow the sheet to work with a String?
extension String: Identifiable {
    public var id: String { self }
}
