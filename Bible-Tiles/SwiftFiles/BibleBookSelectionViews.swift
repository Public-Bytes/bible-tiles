import SwiftUI

// MARK: - ChapterListView

struct ChapterListView: View {
    @EnvironmentObject var noteManager: BibleNoteManager
    @Binding var currentBook: String
    @Binding var currentChapter: Int
    @Binding var isPresented: Bool
    let selectedBook: String
    let bibleName: String
    @State private var chapters: [Int] = []

    var body: some View {
        ZStack {
            DS.Color.bg.ignoresSafeArea()
            ScrollView(.vertical, showsIndicators: false) {  
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Space.sm), count: 4), spacing: DS.Space.sm) {
                    ForEach(chapters, id: \.self) { chapter in
                        ChapterButton(
                            chapter: chapter,
                            isSelected: chapter == currentChapter && selectedBook == currentBook, 
                            action: {
                                currentBook = selectedBook
                                currentChapter = chapter
                                isPresented = false
                            }
                        )
                    }
                }
                .padding(DS.Space.lg)
            }
            .scrollIndicators(.hidden)  
        }
        .navigationTitle(selectedBook)
        .navigationBarTitleDisplayMode(.inline)
        .background(DS.Color.bg)
        .onAppear {
            loadChapters(forBook: selectedBook)
        }
    }

    func loadChapters(forBook book: String) {
        // Retrieve the translation code associated with this Bible name
        let translationKey = "translation_\(bibleName)"
        // Default to "BBE" if no specific translation is saved
        let translationCode = UserDefaults.standard.string(forKey: translationKey) ?? "BBE"
        print("ChapterListView: Loading chapters for '\(bibleName)' (\(translationCode)) - Book: \(book)")

        if let allVerses = BibleLoader.loadBibleText(from: translationCode) {
            let chaptersForBook = allVerses.filter { $0.book == book }.map { $0.chapter }
            chapters = Array(Set(chaptersForBook)).sorted()
            print("ChapterListView: Loaded \(chapters.count) chapters for \(book).")
        } else {
            print("ChapterListView Error: Failed to load bible text for \(translationCode).")
            chapters = []
        }
    }
}

struct ChapterButton: View {
    let chapter: Int
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("\(chapter)")
                .font(DS.Font.subhead.weight(isSelected ? .semibold : .regular))
                .foregroundColor(isSelected ? DS.Color.textOnAccent : DS.Color.textPrimary)
                .frame(minHeight: 44)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isSelected ? DS.Color.accent : DS.Color.bgElevated)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(isSelected ? DS.Color.accent : DS.Color.borderSubtle, lineWidth: 1)
                )
        }
        .buttonStyle(ScaleButtonStyle())
    }
}

// MARK: - BookTabsView and Subviews

struct BookTabsView: View {
    @Binding var currentBook: String
    @Binding var isTabsExpanded: Bool
    var onSelect: (String) -> Void
    let isRTL: Bool 
    var dragOffset: CGFloat = 0
    var useOrganizedView: Bool = true

    private let oldTestamentColors: [Color] = [
        Color(red: 0.8, green: 0.4, blue: 0.4),
        Color(red: 0.8, green: 0.6, blue: 0.4),
        Color(red: 0.8, green: 0.8, blue: 0.4),
        Color(red: 0.6, green: 0.8, blue: 0.4),
        Color(red: 0.4, green: 0.8, blue: 0.4)
    ]

    private let newTestamentColors: [Color] = [
        Color(red: 0.4, green: 0.8, blue: 0.6),
        Color(red: 0.4, green: 0.7, blue: 0.8),
        Color(red: 0.5, green: 0.5, blue: 0.8),
        Color(red: 0.6, green: 0.4, blue: 0.8),
        Color(red: 0.8, green: 0.4, blue: 0.7)
    ]

    private let oldTestamentGroups: [(name: String, books: [String])] = [
        ("Law", ["Genesis", "Exodus", "Leviticus", "Numbers", "Deuteronomy"]),
        ("History", ["Joshua", "Judges", "Ruth", "1 Samuel", "2 Samuel",
                     "1 Kings", "2 Kings", "1 Chronicles", "2 Chronicles",
                     "Ezra", "Nehemiah", "Esther"]),
        ("Wisdom", ["Job", "Psalms", "Proverbs", "Ecclesiastes", "Song of Solomon"]),
        ("Major Prophets", ["Isaiah", "Jeremiah", "Lamentations", "Ezekiel", "Daniel"]),
        ("Minor Prophets", ["Hosea", "Joel", "Amos", "Obadiah", "Jonah", "Micah",
                            "Nahum", "Habakkuk", "Zephaniah", "Haggai", "Zechariah", "Malachi"])
    ]

    private let newTestamentGroups: [(name: String, books: [String])] = [
        ("Gospels", ["Matthew", "Mark", "Luke", "John"]),
        ("History", ["Acts"]),
        ("Paul's Letters", ["Romans", "1 Corinthians", "2 Corinthians", "Galatians",
                            "Ephesians", "Philippians", "Colossians", "1 Thessalonians",
                            "2 Thessalonians", "1 Timothy", "2 Timothy", "Titus", "Philemon"]),
        ("General Letters", ["Hebrews", "James", "1 Peter", "2 Peter", "1 John",
                             "2 John", "3 John", "Jude"]),
        ("Apocalyptic", ["Revelation"])
    ]

    var oldTestamentBooks: [String] {
        oldTestamentGroups.flatMap { $0.books }
    }

    var newTestamentBooks: [String] {
        newTestamentGroups.flatMap { $0.books }
    }

    var body: some View {
        ZStack(alignment: isRTL ? .leading : .trailing) {
            ScrollView(.vertical, showsIndicators: false) {
                if useOrganizedView {
                    OrganizedBooksView(
                        currentBook: $currentBook,
                        isTabsExpanded: $isTabsExpanded,
                        oldTestamentGroups: oldTestamentGroups,
                        newTestamentGroups: newTestamentGroups,
                        oldTestamentColors: oldTestamentColors,
                        newTestamentColors: newTestamentColors,
                        onSelect: onSelect,
                        isRTL: isRTL 
                    )
                } else {
                    ClassicBooksView(
                        currentBook: $currentBook,
                        isTabsExpanded: $isTabsExpanded,
                        oldTestamentBooks: oldTestamentBooks,
                        newTestamentBooks: newTestamentBooks,
                        oldTestamentColors: oldTestamentColors,
                        newTestamentColors: newTestamentColors,
                        onSelect: onSelect,
                        isRTL: isRTL 
                    )
                }
            }
            .frame(width: 150)
            .background(DS.Color.bgSubtle)
        }
    }
}

struct OrganizedBooksView: View {
    @Binding var currentBook: String
    @Binding var isTabsExpanded: Bool

    let oldTestamentGroups: [(name: String, books: [String])]
    let newTestamentGroups: [(name: String, books: [String])]
    let oldTestamentColors: [Color]
    let newTestamentColors: [Color]
    var onSelect: (String) -> Void
    let isRTL: Bool 

    var body: some View {
        VStack(alignment: .center, spacing: DS.Space.lg) {
            GroupHeader(title: "OLD TESTAMENT")
            ForEach(oldTestamentGroups, id: \.name) { group in
                BookGroup(
                    title: group.name,
                    books: group.books,
                    colors: oldTestamentColors,
                    currentBook: $currentBook,
                    isTabsExpanded: $isTabsExpanded,
                    onSelect: onSelect,
                    isRTL: isRTL 
                )
            }
            Rectangle()
                .fill(DS.Color.borderSubtle)
                .frame(height: 1)
                .padding(.vertical, DS.Space.sm)
            GroupHeader(title: "NEW TESTAMENT")
            ForEach(newTestamentGroups, id: \.name) { group in
                BookGroup(
                    title: group.name,
                    books: group.books,
                    colors: newTestamentColors,
                    currentBook: $currentBook,
                    isTabsExpanded: $isTabsExpanded,
                    onSelect: onSelect,
                    isRTL: isRTL 
                )
            }
            Spacer(minLength: DS.Space.xxxl)
        }
        .padding(.vertical, DS.Space.lg)
        .padding(.horizontal, DS.Space.sm)
    }
}

struct ClassicBooksView: View {
    @Binding var currentBook: String
    @Binding var isTabsExpanded: Bool

    let oldTestamentBooks: [String]
    let newTestamentBooks: [String]
    let oldTestamentColors: [Color]
    let newTestamentColors: [Color]
    var onSelect: (String) -> Void
    let isRTL: Bool 

    var body: some View {
        VStack(alignment: .center, spacing: DS.Space.lg) {
            GroupHeader(title: "OLD TESTAMENT")
            VStack(spacing: 4) {
                ForEach(Array(oldTestamentBooks.enumerated()), id: \.element) { index, book in
                    ClassicBookButton(
                        book: book,
                        isSelected: book == currentBook,
                        color: oldTestamentColors[index % oldTestamentColors.count],
                        isRTL: isRTL 
                    ) {
                        if !isTabsExpanded {
                            withAnimation(.easeInOut(duration: 0.4)) { isTabsExpanded = true }
                        } else {
                            onSelect(book)
                        }
                    }
                }
            }
            Rectangle()
                .fill(DS.Color.borderSubtle)
                .frame(height: 1)
                .padding(.vertical, DS.Space.sm)
            GroupHeader(title: "NEW TESTAMENT")
            VStack(spacing: 4) {
                ForEach(Array(newTestamentBooks.enumerated()), id: \.element) { index, book in
                    ClassicBookButton(
                        book: book,
                        isSelected: book == currentBook,
                        color: newTestamentColors[index % newTestamentColors.count],
                        isRTL: isRTL 
                    ) {
                        if !isTabsExpanded {
                            withAnimation(.easeInOut(duration: 0.4)) { isTabsExpanded = true }
                        } else {
                            onSelect(book)
                        }
                    }
                }
            }
            Spacer(minLength: DS.Space.xxxl)
        }
        .padding(.vertical, DS.Space.lg)
        .padding(.horizontal, DS.Space.sm)
    }
}

struct ClassicBookButton: View {
    let book: String
    let isSelected: Bool
    let color: Color
    let isRTL: Bool
    let onTap: () -> Void

    var body: some View {
        BookRowButton(
            title: book,
            isSelected: isSelected,
            isRTL: isRTL,
            fillsWidth: true,
            action: onTap
        )
    }
}

struct GroupHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(DS.Font.caption.weight(.semibold))
            .tracking(0.6)
            .foregroundColor(DS.Color.textSecondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, DS.Space.xs)
    }
}

struct BookGroup: View {
    let title: String
    let books: [String]
    let colors: [Color]
    @Binding var currentBook: String
    @Binding var isTabsExpanded: Bool
    var onSelect: (String) -> Void
    let isRTL: Bool 
    @State private var isExpanded: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.sm) {
            Button(action: {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { isExpanded.toggle() }
            }) {
                HStack(spacing: DS.Space.xs) {
                    Text(title)
                        .font(DS.Font.subhead.weight(.semibold))
                        .foregroundColor(DS.Color.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(DS.Font.caption.weight(.semibold))
                        .foregroundColor(DS.Color.textSecondary)
                        .rotationEffect(.degrees(isExpanded ? 0 : -90))
                }
                .padding(.vertical, DS.Space.sm)
                .padding(.horizontal, DS.Space.sm)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                        .fill(DS.Color.bgElevated)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                        .stroke(DS.Color.borderSubtle, lineWidth: 1)
                )
            }
            if isExpanded {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Space.xs), count: 2), spacing: DS.Space.xs) {
                    ForEach(Array(books.enumerated()), id: \.element) { index, book in
                        BookButton(
                            book: book,
                            isSelected: book == currentBook,
                            color: colors[index % colors.count],
                            isRTL: isRTL 
                        ) {
                            if !isTabsExpanded {
                                withAnimation(.easeInOut(duration: 0.4)) { isTabsExpanded = true }
                            } else {
                                onSelect(book)
                            }
                        }
                    }
                }
                .padding(.top, DS.Space.xxs)
            }
        }
    }
}

struct BookButton: View {
    let book: String
    let isSelected: Bool
    let color: Color
    let isRTL: Bool
    let onTap: () -> Void

    private var displayName: String {
        if book.contains(" ") {
            let components = book.components(separatedBy: " ")
            if let first = components.first, first.count <= 2 {
                return "\(first) \(components.last?.prefix(3) ?? "")"
            }
            return String(book.prefix(6))
        }
        return String(book.prefix(6))
    }

    var body: some View {
        BookRowButton(
            title: displayName,
            isSelected: isSelected,
            isRTL: isRTL,
            fillsWidth: true,
            action: onTap
        )
    }
}

struct BookRowButton: View {
    let title: String
    let isSelected: Bool
    let isRTL: Bool
    let fillsWidth: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Space.xs) {
                if isRTL { Spacer(minLength: 0) }

                Text(title)
                    .font(DS.Font.caption.weight(isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? DS.Color.textOnAccent : DS.Color.textPrimary)
                    .lineLimit(1)
                    .padding(.vertical, DS.Space.sm)
                    .padding(.horizontal, DS.Space.sm)

                if !isRTL { Spacer(minLength: 0) }
            }
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                    .fill(isSelected ? DS.Color.accent : DS.Color.bgElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                    .stroke(isSelected ? DS.Color.accent : DS.Color.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(ScaleButtonStyle())
    }
}

// MARK: - PickBookSheet

struct PickBookSheet: View {
    @Binding var currentBook: String
    @Binding var currentChapter: Int
    @Binding var isPresented: Bool
    let bibleName: String

    @State private var searchText = ""

    let booksByTestament = [
        "Old Testament": ["Genesis", "Exodus", "Leviticus", "Numbers", "Deuteronomy",
                          "Joshua", "Judges", "Ruth", "1 Samuel", "2 Samuel",
                          "1 Kings", "2 Kings", "1 Chronicles", "2 Chronicles",
                          "Ezra", "Nehemiah", "Esther", "Job", "Psalms",
                          "Proverbs", "Ecclesiastes", "Song of Solomon",
                          "Isaiah", "Jeremiah", "Lamentations", "Ezekiel",
                          "Daniel", "Hosea", "Joel", "Amos", "Obadiah",
                          "Jonah", "Micah", "Nahum", "Habakkuk", "Zephaniah",
                          "Haggai", "Zechariah", "Malachi"],
        "New Testament": ["Matthew", "Mark", "Luke", "John", "Acts",
                          "Romans", "1 Corinthians", "2 Corinthians",
                          "Galatians", "Ephesians", "Philippians", "Colossians",
                          "1 Thessalonians", "2 Thessalonians", "1 Timothy", "2 Timothy",
                          "Titus", "Philemon", "Hebrews", "James", "1 Peter",
                          "2 Peter", "1 John", "2 John", "3 John", "Jude", "Revelation"]
    ]

    var filteredBooks: [(String, [String])] {
        var result: [(String, [String])] = []
        for (testament, books) in booksByTestament {
            let filtered = books.filter { searchText.isEmpty ? true : $0.lowercased().contains(searchText.lowercased()) }
            if !filtered.isEmpty {
                result.append((testament, filtered))
            }
        }
        return result
    }

    var body: some View {
        NavigationView {
            ZStack {
                DS.Color.bg.ignoresSafeArea()
                VStack {
                    SearchBar(text: $searchText)
                        .padding(.top, DS.Space.lg)
                        .padding(.horizontal, DS.Space.lg)
                    List {
                        ForEach(filteredBooks, id: \.0) { (testament, books) in
                            Section(header: Text(testament.uppercased())
                                .font(DS.Font.caption.weight(.semibold))
                                .tracking(0.6)
                                .foregroundColor(DS.Color.textSecondary)
                                .padding(.top, DS.Space.sm)) {
                                    ForEach(books, id: \.self) { book in
                                        BookNavigationLink(book: book,
                                                           bibleName: bibleName,
                                                           currentBook: $currentBook,
                                                           currentChapter: $currentChapter,
                                                           isPresented: $isPresented)
                                    }
                                }
                                .listRowBackground(DS.Color.bg)
                        }
                    }
                    .listStyle(InsetGroupedListStyle())
                    .scrollContentBackground(.hidden)
                    .background(DS.Color.bg)
                }
            }
            .navigationBarTitle("Select Book", displayMode: .inline)
        }
        .accentColor(DS.Color.accent)
    }
}

struct BookNavigationLink: View {
    let book: String
    let bibleName: String
    @Binding var currentBook: String
    @Binding var currentChapter: Int
    @Binding var isPresented: Bool

    var body: some View {
        NavigationLink(destination: ChapterListView(currentBook: $currentBook,
                                                    currentChapter: $currentChapter,
                                                    isPresented: $isPresented,
                                                    selectedBook: book,
                                                    bibleName: bibleName)) {
            HStack(spacing: DS.Space.md) {
                Text(book)
                    .font(DS.Font.body)
                    .foregroundColor(DS.Color.textPrimary)
                    .padding(.vertical, DS.Space.sm)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(DS.Font.caption.weight(.semibold))
                    .foregroundColor(DS.Color.textTertiary)
            }
            .contentShape(Rectangle())
        }
        .listRowBackground(DS.Color.bgElevated)
        .buttonStyle(ScaleButtonStyle())
    }
}

// MARK: - BookTabsSidePanel

struct BookTabsSidePanel: View {
    @Binding var currentBook: String
    @Binding var isTabsExpanded: Bool
    let textConfig: TextConfiguration 
    @Binding var tabDragOffset: CGFloat
    let screenWidth: CGFloat
    let screenHeight: CGFloat
    let menuHeight: CGFloat
    let isTopMenuVisible: Bool
    let onSelectBook: (String) -> Void

    var body: some View {
        ZStack {
            BookTabsView(
                 currentBook: $currentBook,
                 isTabsExpanded: $isTabsExpanded,
                 onSelect: onSelectBook, 
                 isRTL: textConfig.canvasMovement == .right, 
                 dragOffset: tabDragOffset, 
                 useOrganizedView: textConfig.organizedBooks 
             )

           // Chevron button removed
        }
        .frame(width: 150)
        // Size the panel to the visible area below its top edge so the last row
        // (Revelation) is never pushed below the bottom of the screen.
        .frame(height: panelHeight)
        .background(.thinMaterial)
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: textConfig.canvasMovement == .right ? 0 : DS.Radius.xl,
                bottomLeadingRadius: textConfig.canvasMovement == .right ? 0 : DS.Radius.xl,
                bottomTrailingRadius: textConfig.canvasMovement == .right ? DS.Radius.xl : 0,
                topTrailingRadius: textConfig.canvasMovement == .right ? DS.Radius.xl : 0,
                style: .continuous
            )
        )
        .overlay(
            UnevenRoundedRectangle(
                topLeadingRadius: textConfig.canvasMovement == .right ? 0 : DS.Radius.xl,
                bottomLeadingRadius: textConfig.canvasMovement == .right ? 0 : DS.Radius.xl,
                bottomTrailingRadius: textConfig.canvasMovement == .right ? DS.Radius.xl : 0,
                topTrailingRadius: textConfig.canvasMovement == .right ? DS.Radius.xl : 0,
                style: .continuous
            )
            .stroke(DS.Color.borderSubtle, lineWidth: 1)
        )
        .dsShadow(DS.Shadow.lg)
        .position(x: calculatePosition(isExpanded: isTabsExpanded, dragOffset: tabDragOffset, screenWidth: screenWidth, isRTL: textConfig.canvasMovement == .right),
                   y: calculateYPosition())
        .gesture(
            DragGesture(minimumDistance: (textConfig.canvasMovement != .right ? 25 : 10), coordinateSpace: .local)
                .onChanged { value in
                    if (textConfig.canvasMovement == .right && value.translation.width > -150) || (textConfig.canvasMovement != .right && value.translation.width < 150) {
                         tabDragOffset = value.translation.width
                    }
                }
                .onEnded { value in
                    let translation = value.translation.width
                    let velocity = value.predictedEndTranslation.width - translation
                    let threshold: CGFloat = 50
                    let velocityThreshold: CGFloat = 100

                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                        if textConfig.canvasMovement == .right {
                            if isTabsExpanded && (translation < -threshold || velocity < -velocityThreshold) {
                                isTabsExpanded = false
                            } else if !isTabsExpanded && (translation > threshold || velocity > velocityThreshold) {
                                isTabsExpanded = true
                            }
                        } else {
                            if isTabsExpanded && (translation > threshold || velocity > velocityThreshold) {
                                isTabsExpanded = false
                            } else if !isTabsExpanded && (translation < -threshold || velocity < -velocityThreshold) {
                                isTabsExpanded = true
                            }
                        }
                        tabDragOffset = 0
                    }
                }
        )
        .ignoresSafeArea(.all, edges: textConfig.canvasMovement == .right ? .leading : .trailing)
    }
    
    /// Top edge of the panel. Same place as before (50 pt, plus 120 pt when the top menu is
    /// showing); only the bottom edge changes.
    private var panelTopY: CGFloat {
        50 + (isTopMenuVisible ? 120 : 0)
    }

    /// Height that keeps the whole panel on screen, with a small gap at the bottom.
    private var panelHeight: CGFloat {
        max(0, screenHeight - panelTopY - DS.Space.lg)
    }

    private func calculateYPosition() -> CGFloat {
        return panelTopY + panelHeight / 2
    }

     private func calculatePosition(isExpanded: Bool, dragOffset: CGFloat, screenWidth: CGFloat, isRTL: Bool) -> CGFloat {
         let tabWidth: CGFloat = 150
         let tabHalfWidth: CGFloat = tabWidth / 2
         let closedOffset: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? 53 : 42
         
         if !isTopMenuVisible {
             return isRTL ? -tabWidth : screenWidth + tabWidth
         }

         if isRTL {
             if UIDevice.current.userInterfaceIdiom == .phone && screenWidth > UIScreen.main.bounds.height {
                 let landscapeClosedOffset: CGFloat = 75
                 let landscapeExpandedPosition: CGFloat = isExpanded ? (tabHalfWidth - 30) : (-tabHalfWidth + landscapeClosedOffset)
                 return landscapeExpandedPosition + max(0, min(dragOffset, 60))
             } else {
                 let basePosition = isExpanded ? tabHalfWidth : (-tabHalfWidth + closedOffset)
                 return basePosition + max(0, dragOffset)
             }
         } else {
             let basePosition = isExpanded ? (screenWidth - tabHalfWidth) : (screenWidth + tabHalfWidth - closedOffset)
             return basePosition + min(0, dragOffset)
         }
     }
}

// MARK: - Helper Functions for BookTabsView Positioning

private func calculateLTRPosition(isExpanded: Bool, dragOffset: CGFloat, screenWidth: CGFloat) -> CGFloat {
    let tabWidth: CGFloat = 150
    let tabHalfWidth: CGFloat = tabWidth / 2
    let closedOffset: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? 50 : 42
    
    if isExpanded {
        return screenWidth - tabHalfWidth + dragOffset
    } else {
        return screenWidth + tabHalfWidth - closedOffset + dragOffset
    }
}

private func calculateRTLPosition(isExpanded: Bool, dragOffset: CGFloat, screenWidth: CGFloat) -> CGFloat {
    let tabWidth: CGFloat = 150
    let tabHalfWidth: CGFloat = tabWidth / 2
    let closedOffset: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? 50 : 42
    
    let maxDragOffset = UIDevice.current.userInterfaceIdiom == .phone ? 80 : dragOffset
    
    if isExpanded {
        return tabHalfWidth + min(maxDragOffset, dragOffset)
    } else {
        return -tabHalfWidth + closedOffset + dragOffset
    }
}
