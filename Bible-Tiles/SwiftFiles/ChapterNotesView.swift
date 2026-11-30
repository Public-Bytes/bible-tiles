import SwiftUI
import CoreData

struct ChapterNotesView: View {
    let bibleName: String
    let book: String
    let chapter: Int

    @State private var noteText: String = ""
    @Environment(\.dismiss) var dismiss

    @Environment(\.managedObjectContext) private var viewContext
    @State private var animateBackground = false
    @FocusState private var isTextFieldFocused: Bool
    @EnvironmentObject private var persistenceController: PersistenceController
    @State private var isSyncing = false

    var body: some View {
        NavigationView {
            ZStack {
                DS.Color.bg.ignoresSafeArea()

                VStack(spacing: DS.Space.xl) {
                    HStack(spacing: DS.Space.md) {
                        Image(systemName: "book.closed.fill")
                            .font(.system(size: 22, weight: .regular))
                            .foregroundColor(DS.Color.accent)
                            .frame(width: 44, height: 44)
                            .background(DS.Color.accentMuted)
                            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))

                        VStack(alignment: .leading, spacing: DS.Space.xs) {
                            Text(book)
                                .font(DS.Font.title)
                                .foregroundColor(DS.Color.textPrimary)

                            Text("Chapter \(chapter)")
                                .font(DS.Font.subhead)
                                .foregroundColor(DS.Color.textSecondary)
                        }

                        Spacer()
                    }
                    .padding(DS.Space.lg)
                    .background(DS.Color.bgElevated)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                            .stroke(DS.Color.borderSubtle, lineWidth: 1)
                    )
                    .dsShadow(DS.Shadow.sm)
                    .padding(.horizontal, DS.Space.lg)
                    .padding(.top, DS.Space.md)

                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
                            .fill(DS.Color.bgElevated)
                            .overlay(
                                RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
                                    .stroke(DS.Color.borderSubtle, lineWidth: 1)
                            )
                            .dsShadow(DS.Shadow.md)

                        VStack(spacing: 24) {
                            ForEach(0..<15, id: \.self) { _ in
                                Rectangle()
                                    .fill(DS.Color.borderSubtle)
                                    .frame(height: 1)
                            }
                            Spacer()
                        }
                        .padding(.top, 52)
                        .padding(.horizontal, DS.Space.xl)

                        VStack {
                            TextEditor(text: $noteText)
                                .font(DS.Font.bodySerif)
                                .foregroundColor(DS.Color.textPrimary)
                                .lineSpacing(10)
                                .scrollContentBackground(.hidden)
                                .background(Color.clear)
                                .padding(.top, DS.Space.sm)
                                .focused($isTextFieldFocused)
                                .frame(maxHeight: .infinity)
                                .overlay(
                                    Group {
                                        if noteText.isEmpty && !isTextFieldFocused {
                                            VStack(alignment: .leading) {
                                                Text("Start writing your thoughts...")
                                                    .font(DS.Font.bodySerif)
                                                    .foregroundColor(DS.Color.textTertiary)
                                                    .padding(.top, DS.Space.lg)
                                                    .padding(.leading, DS.Space.xs)
                                                Spacer()
                                            }
                                        }
                                    }
                                )

                            HStack {
                                Spacer()
                                HStack(spacing: DS.Space.xs) {
                                    Image(systemName: "clock")
                                        .font(DS.Font.caption)
                                    Text("Last edited: \(Date().formatted(.dateTime.day().month().year()))")
                                        .font(DS.Font.caption)
                                }
                                .foregroundColor(DS.Color.textSecondary)
                                .padding(.horizontal, DS.Space.md)
                                .padding(.vertical, DS.Space.xs)
                                .background(Capsule(style: .continuous).fill(DS.Color.bgSubtle))
                            }
                        }
                        .padding(.horizontal, DS.Space.xl)
                        .padding(.vertical, DS.Space.lg)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, DS.Space.lg)
                }
                .padding(.bottom, 16)
                
                if isSyncing {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            VStack(spacing: DS.Space.md) {
                                ProgressView()
                                    .tint(DS.Color.accent)
                                Text("Syncing...")
                                    .font(DS.Font.subhead.weight(.medium))
                                    .foregroundColor(DS.Color.textPrimary)
                            }
                            .padding(DS.Space.lg)
                            .background(DS.Color.bgElevated)
                            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
                            .dsShadow(DS.Shadow.md)
                            .padding(.bottom, DS.Space.xl)
                            Spacer()
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        withAnimation(.easeOut(duration: 0.2)) {
                            dismiss()
                        }
                    }) {
                        HStack(spacing: DS.Space.xs) {
                            Image(systemName: "chevron.left")
                            Text("Back")
                        }
                        .font(DS.Font.subhead.weight(.medium))
                        .foregroundColor(DS.Color.accent)
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        withAnimation {
                            saveNote()
                            dismiss()
                        }
                    }) {
                        HStack(spacing: DS.Space.xs) {
                            Text("Save")
                            Image(systemName: "checkmark")
                        }
                        .font(DS.Font.subhead.weight(.semibold))
                        .padding(.horizontal, DS.Space.md)
                        .padding(.vertical, DS.Space.sm)
                        .background(Capsule(style: .continuous).fill(DS.Color.accent))
                        .foregroundColor(DS.Color.textOnAccent)
                    }
                }
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self.isTextFieldFocused = true
                }
            }
            .onTapGesture {
                if isTextFieldFocused {
                    isTextFieldFocused = false
                }
            }
        }
        .navigationViewStyle(.stack)
        .accentColor(.canvasPrimaryAction)
    }

    private func saveNote() {
        let trimmedText = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else {
            print("ChapterNotesView: Note is empty, not saving.")
            return
        }

        isSyncing = true
        
        let newNote = TextNote(context: viewContext)
        newNote.id = UUID()
        newNote.bibleName = bibleName
        newNote.book = book
        newNote.chapter = Int64(chapter)
        newNote.text = trimmedText
        newNote.timestamp = Date()
        newNote.positionX = 0
        newNote.positionY = 0

        do {
            try viewContext.save()
            print("ChapterNotesView: Created new TextNote with ID: \(newNote.id?.uuidString ?? "unknown")")
            
            let noteObjectID = newNote.objectID
            let noteID = newNote.id?.uuidString ?? UUID().uuidString
            
            let userInfo: [String: Any] = [
                "bibleName": bibleName,
                "book": book,
                "chapter": chapter,
                "noteObjectID": noteObjectID,
                "noteID": noteID,
                "noteText": trimmedText
            ]
            
            NotificationCenter.default.post(name: Notification.Name.chapterNoteSaved, object: nil, userInfo: userInfo)
            print("ChapterNotesView: Posted notification for saved note.")
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.isSyncing = false
            }
        } catch {
            print("ChapterNotesView: Failed to save note: \(error)")
            isSyncing = false
        }
    }
    
    private func triggerSync() {
        persistenceController.triggerCloudKitSync { error in
            DispatchQueue.main.async {
                self.isSyncing = false
                
                if let error = error {
                    print("ChapterNotesView: Sync failed: \(error)")
                } else {
                    print("ChapterNotesView: Sync completed successfully")
                }
            }
        }
    }

    struct ChapterNotesView_Previews: PreviewProvider {
        static var previews: some View {
            ChapterNotesView(
                bibleName: "PreviewBible",
                book: "Genesis",
                chapter: 1
            )
        }
    }
}

