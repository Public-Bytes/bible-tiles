import SwiftUI

// MARK: - BookmarkListView

struct BookmarkListView: View {
    @EnvironmentObject var bookmarkManager: BookmarkManager
    @Environment(\.dismiss) var dismiss

    let onSelect: (String, Int) -> Void
    let currentBible: String

    @State private var showingDeleteAlert = false
    @State private var bookmarkToDelete: IndexSet?
    @State private var searchText = ""
    @State private var animateList = false

    var filteredBookmarks: [Bookmark] {
        let bibleBookmarks = bookmarkManager.bookmarks.filter { $0.bibleName == currentBible }
        if searchText.isEmpty {
            return bibleBookmarks
        } else {
            return bibleBookmarks.filter {
                $0.displayName.localizedCaseInsensitiveContains(searchText)
            }
        }
    }

    var body: some View {
        NavigationView {
            ZStack {
                DS.Color.bg.ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack(spacing: DS.Space.sm) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(DS.Color.textSecondary)
                            .font(DS.Font.body)

                        TextField("Search bookmarks", text: $searchText)
                            .font(DS.Font.body)
                            .foregroundColor(DS.Color.textPrimary)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)

                        if !searchText.isEmpty {
                            Button(action: {
                                searchText = ""
                            }) {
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

                    if filteredBookmarks.isEmpty {
                        emptyStateView
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            LazyVStack(spacing: 12) {
                                ForEach(Array(filteredBookmarks.enumerated()), id: \.element.id) { index, bookmark in
                                    BookmarkCard(
                                        bookmark: bookmark,
                                        onSelect: {
                                            onSelect(bookmark.book, bookmark.chapter)
                                            dismiss()
                                        },
                                        onDelete: {
                                            bookmarkToDelete = IndexSet([index])
                                            showingDeleteAlert = true
                                        }
                                    )
                                    .padding(.horizontal)
                                    .offset(y: animateList ? 0 : 50)
                                    .opacity(animateList ? 1 : 0)
                                    .animation(
                                        .spring(response: 0.6, dampingFraction: 0.8)
                                        .delay(Double(index) * 0.05),
                                        value: animateList
                                    )
                                }

                                Spacer().frame(height: 20)
                            }
                            .padding(.top, 12)
                        }
                    }
                }
            }
            .navigationTitle("Bookmarks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundColor(.canvasPrimaryAction)
                }
            }
            .alert(isPresented: $showingDeleteAlert) {
                Alert(
                    title: Text("Remove Bookmark"),
                    message: Text("Are you sure you want to remove this bookmark?"),
                    primaryButton: .destructive(Text("Remove")) {
                        if let indexSet = bookmarkToDelete {
                            let actualIndices = indexSet.map { index in
                                bookmarkManager.bookmarks.firstIndex(of: filteredBookmarks[index])!
                            }
                            bookmarkManager.removeBookmark(at: IndexSet(actualIndices))
                        }
                    },
                    secondaryButton: .cancel()
                )
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                        animateList = true
                    }
                }
            }
        }
    }

    private var emptyStateView: some View {
        CalmEmptyStateView(
            systemImage: "bookmark.slash",
            title: "No Bookmarks",
            message: "Tap the bookmark icon while reading to save favorite chapters."
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    struct BookmarkCard: View {
        let bookmark: Bookmark
        let onSelect: () -> Void
        let onDelete: () -> Void

        @State private var isPressed = false

        var body: some View {
            Button(action: onSelect) {
                HStack(spacing: DS.Space.lg) {
                    ZStack {
                        RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                            .fill(DS.Color.accentMuted)
                            .frame(width: 44, height: 44)

                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 18, weight: .regular))
                            .foregroundColor(DS.Color.accent)
                    }

                    VStack(alignment: .leading, spacing: DS.Space.xs) {
                        Text(bookmark.displayName)
                            .font(DS.Font.headline)
                            .foregroundColor(DS.Color.textPrimary)

                        Text(bookmark.dateAdded.formatted(date: .abbreviated, time: .omitted))
                            .font(DS.Font.subhead)
                            .foregroundColor(DS.Color.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(IconButtonStyle(tint: DS.Color.destructive))
                }
                .padding(DS.Space.lg)
                .background(DS.Color.bgElevated)
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                        .stroke(DS.Color.borderSubtle, lineWidth: 1)
                )
                .dsShadow(DS.Shadow.md)
                .scaleEffect(isPressed ? 0.98 : 1.0)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isPressed)
            }
            .buttonStyle(PlainButtonStyle())
            .onLongPressGesture(minimumDuration: 0.1, pressing: { pressing in
                isPressed = pressing
            }, perform: {})
        }
    }
}
