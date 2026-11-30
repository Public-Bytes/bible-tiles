import SwiftUI
import CoreData

struct EditNoteView: View {
    @Environment(\.managedObjectContext) private var viewContext
    let noteID: String
    let bibleName: String
    let book: String
    let chapter: Int
    
    @State private var noteText: String
    @Environment(\.dismiss) var dismiss
    @FocusState private var isTextFieldFocused: Bool
    
    init(noteID: String, noteText: String, bibleName: String, book: String, chapter: Int) {
        self.noteID = noteID
        self.bibleName = bibleName
        self.book = book
        self.chapter = chapter
        
        _noteText = State(initialValue: noteText)
        
        print("EditNoteView.init: Initializing with noteID: \"\(noteID)\", text (\(noteText.count) chars): \"\(noteText.prefix(20))...\"")
        print("EditNoteView.init: Bible: \(bibleName), Book: \(book), Chapter: \(chapter)")
        print("EditNoteView.init: State initialized with \(noteText.count) characters")
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                DS.Color.bg.ignoresSafeArea()

                VStack(spacing: DS.Space.xl) {
                    HStack(spacing: DS.Space.md) {
                        Image(systemName: "note.text")
                            .font(.system(size: 22, weight: .regular))
                            .foregroundColor(DS.Color.accent)
                            .frame(width: 44, height: 44)
                            .background(DS.Color.accentMuted)
                            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))

                        VStack(alignment: .leading, spacing: DS.Space.xs) {
                            Text("Edit Note")
                                .font(DS.Font.title)
                                .foregroundColor(DS.Color.textPrimary)

                            Text("\(book) \(chapter)")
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
                                .focused($isTextFieldFocused)

                            HStack {
                                Spacer()
                                Text("Last edited: \(Date().formatted(.dateTime.day().month().year()))")
                                    .font(DS.Font.caption)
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
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { dismiss() }) {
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
                        saveEditedNote()
                        dismiss()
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
                    isTextFieldFocused = true
                }
                
                print("EditNoteView.onAppear: Note ID: \"\(noteID)\"")
                print("EditNoteView.onAppear: Text (\(noteText.count) chars): \"\(noteText.prefix(20))...\"")
                print("EditNoteView.onAppear: Bible: \(bibleName), Book: \(book), Chapter: \(chapter)")
            }
        }
        .navigationViewStyle(.stack)
        .accentColor(.canvasPrimaryAction)
    }
    
    private func saveEditedNote() {
        let trimmedText = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else {
            print("EditNoteView: Note is empty, not saving or posting.")
            return
        }

        guard let noteUUID = UUID(uuidString: noteID) else {
            print("EditNoteView Error: Invalid UUID string for noteID: \(noteID)")
            return
        }

        viewContext.perform {
            let fetchRequest: NSFetchRequest<TextNote> = TextNote.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "id == %@", noteUUID as CVarArg)
            fetchRequest.fetchLimit = 1

            do {
                let results = try viewContext.fetch(fetchRequest)
                if let noteToUpdate = results.first {
                    noteToUpdate.text = trimmedText
                    noteToUpdate.timestamp = Date()
                    try viewContext.save()
                    print("EditNoteView: Updated note with ID: \(noteID) in Core Data")

                    let userInfo: [String: Any] = [
                        "bibleName": bibleName,
                        "book": book,
                        "chapter": chapter,
                        "noteID": noteID,
                        "noteText": trimmedText
                    ]
                    
                    DispatchQueue.main.async {
                         NotificationCenter.default.post(name: Notification.Name.chapterNoteEdited, object: nil, userInfo: userInfo)
                         print("EditNoteView: Posted notification for edited note.")
                    }

                } else {
                    print("EditNoteView Error: Could not find note with ID \(noteID) in Core Data to update.")
                }
            } catch {
                print("EditNoteView Error: Failed to fetch or save updated note \(noteID): \(error)")
            }
        }
    }
}

struct EditNoteView_Previews: PreviewProvider {
    static var previews: some View {
        EditNoteView(
            noteID: "preview-id",
            noteText: "This is a sample note for previewing the edit interface.",
            bibleName: "Preview Bible",
            book: "Genesis",
            chapter: 1
        )
    }
}
