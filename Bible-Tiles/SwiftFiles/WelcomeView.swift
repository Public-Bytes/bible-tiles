import SwiftUI

struct WelcomeView: View {
    @Binding var hasLaunchedBefore: Bool
    @Binding var bibles: [String]
    @Binding var selectedBible: String
    @State private var showCreateSheet = false

    // Environment objects needed by NewBibleCreationView
    @EnvironmentObject var noteManager: BibleNoteManager
    @EnvironmentObject var backupManager: BibleBackupManager
    @EnvironmentObject var bookmarkManager: BookmarkManager

    var body: some View {
        ZStack {
            DS.Color.bg.ignoresSafeArea()

            VStack(spacing: DS.Space.xxl) {
                Spacer()

                VStack(spacing: DS.Space.xl) {
                    Image("CanvasBibleLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous))
                        .dsShadow(DS.Shadow.md)

                    VStack(spacing: DS.Space.md) {
                        Text("Welcome to Bible Tiles")
                            .font(DS.Font.display)
                            .foregroundColor(DS.Color.textPrimary)
                            .multilineTextAlignment(.center)

                        Text("A calm, focused space to read Scripture, mark passages, and build your study library.")
                            .font(DS.Font.bodySerif)
                            .foregroundColor(DS.Color.textSecondary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(4)
                            .padding(.horizontal, DS.Space.xxl)
                    }
                }

                Spacer()

                Button(action: { showCreateSheet = true }) {
                    Text("Create Your First Bible")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DS.Space.md)
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, DS.Space.xxl)
                .padding(.bottom, DS.Space.xxxl)
            }
        }
        .sheet(isPresented: $showCreateSheet) {
            NewBibleCreationView(
                bibles: $bibles,
                selectedBible: $selectedBible,
                isPresented: $showCreateSheet,
                hasLaunchedBefore: $hasLaunchedBefore
            )
            .environmentObject(noteManager)
            .environmentObject(backupManager)
            .environmentObject(bookmarkManager)
        }
    }
}

struct WelcomeView_Previews: PreviewProvider {
    static var previews: some View {
        WelcomeView(
            hasLaunchedBefore: .constant(false),
            bibles: .constant(["Preview Bible 1", "Preview Bible 2"]),
            selectedBible: .constant("Preview Bible 1")
        )
            .environmentObject(BibleNoteManager())
            .environmentObject(BibleBackupManager())
            .environmentObject(BookmarkManager())
    }
}
