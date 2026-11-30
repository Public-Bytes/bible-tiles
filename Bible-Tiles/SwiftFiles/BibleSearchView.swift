import SwiftUI

// MARK: - Search Bar

struct SearchBar: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: DS.Space.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(DS.Color.textSecondary)
            TextField("Search", text: $text)
                .font(DS.Font.body)
                .foregroundColor(DS.Color.textPrimary)
            if !text.isEmpty {
                Button(action: { text = "" }) {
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
    }
}

// MARK: - SearchSheetView

struct SearchSheetView: View {
    let allVerses: [Verse]
    let onSelect: (String, Int) -> Void

    @Environment(\.dismiss) var dismiss
    @State private var searchText: String = ""
    @State private var searchResults: [Verse] = []
    @State private var isSearching: Bool = false
    @State private var recentSearches: [String] = []
    @State private var selectedFilter: SearchSheetView.SearchFilter = .all

    enum SearchFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case oldTestament = "Old Testament"
        case newTestament = "New Testament"

        var id: String { self.rawValue }
    }

    var filteredResults: [Verse] {
        guard !searchResults.isEmpty else { return [] }
        switch selectedFilter {
        case .all: return searchResults
        case .oldTestament: return searchResults.filter { isOldTestament(book: $0.book) }
        case .newTestament: return searchResults.filter { !isOldTestament(book: $0.book) }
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
                        TextField("Search Bible", text: $searchText)
                            .font(DS.Font.body)
                            .foregroundColor(DS.Color.textPrimary)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .onChange(of: searchText) { newValue in
                                if newValue.count >= 3 {
                                    isSearching = true
                                    performSearch()
                                } else {
                                    searchResults = []
                                    isSearching = false
                                }
                            }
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

                    if !searchResults.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: DS.Space.sm) {
                                ForEach(SearchFilter.allCases) { filter in
                                    FilterChip(
                                        title: filter.rawValue,
                                        isSelected: selectedFilter == filter,
                                        count: countForFilter(filter)
                                    ) {
                                        withAnimation { selectedFilter = filter }
                                    }
                                }
                            }
                            .padding(.horizontal, DS.Space.lg)
                            .padding(.vertical, DS.Space.sm)
                        }
                        .transition(.opacity)
                    }

                    if isSearching && searchResults.isEmpty && !searchText.isEmpty {
                        VStack {
                            ProgressView().padding()
                            Text("Searching...")
                                .foregroundColor(Color.canvasSecondaryText)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if searchResults.isEmpty && !searchText.isEmpty {
                        EmptyResultsView(searchText: searchText)
                    } else if searchText.isEmpty {
                        if recentSearches.isEmpty {
                            SearchHelpView()
                        } else {
                            RecentSearchesView(
                                recentSearches: recentSearches,
                                onSelect: { search in
                                    searchText = search
                                    performSearch()
                                },
                                onClear: {
                                    recentSearches.removeAll()
                                    saveRecentSearches()
                                }
                            )
                        }
                    } else {
                        ResultsList(results: filteredResults, onSelect: { verse in
                            addToRecentSearches(searchText)
                            onSelect(verse.book, verse.chapter)
                            dismiss()
                        })
                    }
                }
            }
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundColor(DS.Color.accent)
                }
            }
            .onAppear { loadRecentSearches() }
        }
    }

    struct FilterChip: View {
        let title: String
        let isSelected: Bool
        let count: Int
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                HStack(spacing: DS.Space.xs) {
                    Text(title)
                        .font(DS.Font.subhead.weight(isSelected ? .semibold : .regular))
                    if count > 0 {
                        Text("\(count)")
                            .font(DS.Font.caption.weight(.semibold))
                            .padding(.horizontal, DS.Space.sm)
                            .padding(.vertical, DS.Space.xxs)
                            .background(Capsule(style: .continuous).fill(isSelected ? DS.Color.textOnAccent : DS.Color.accentMuted))
                            .foregroundColor(isSelected ? DS.Color.accent : DS.Color.textPrimary)
                    }
                }
                .padding(.horizontal, DS.Space.md)
                .padding(.vertical, DS.Space.sm)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? DS.Color.accent : DS.Color.bgElevated)
                        .overlay(Capsule(style: .continuous).stroke(isSelected ? DS.Color.accent : DS.Color.borderSubtle, lineWidth: 1))
                )
                .foregroundColor(isSelected ? DS.Color.textOnAccent : DS.Color.textPrimary)
            }
            .buttonStyle(ScaleButtonStyle())
        }
    }

    struct ResultsList: View {
        let results: [Verse]
        let onSelect: (Verse) -> Void

        var body: some View {
            List {
                ForEach(results) { verse in
                    Button(action: { onSelect(verse) }) {
                        VStack(alignment: .leading, spacing: DS.Space.sm) {
                            Text("\(verse.book) \(formatChapter(verse.chapter)):\(verse.verseNumber)")
                                .font(DS.Font.caption.weight(.semibold))
                                .foregroundColor(DS.Color.accent)
                            Text(verse.text)
                                .font(DS.Font.subhead)
                                .foregroundColor(DS.Color.textPrimary)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(.vertical, DS.Space.sm)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .listRowBackground(DS.Color.bg)
                }
            }
            .listStyle(PlainListStyle())
        }

        private func formatChapter(_ internalChapter: Int) -> Int {
            return internalChapter >= 10000 ? internalChapter / 10000 : internalChapter
        }
    }

    struct EmptyResultsView: View {
        let searchText: String

        var body: some View {
            CalmEmptyStateView(
                systemImage: "doc.text.magnifyingglass",
                title: "No results found",
                message: "No verses matched \"\(searchText)\". Try different keywords or check for typos."
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    struct RecentSearchesView: View {
        let recentSearches: [String]
        let onSelect: (String) -> Void
        let onClear: () -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Recent Searches")
                        .font(.headline)
                        .foregroundColor(Color.canvasPrimaryText)
                    Spacer()
                    Button("Clear") {
                        onClear()
                    }
                    .font(.subheadline)
                    .foregroundColor(DS.Color.accent)
                }
                .padding(.horizontal)
                .padding(.top)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(recentSearches, id: \.self) { search in
                            Button(action: { onSelect(search) }) {
                                HStack {
                                    Image(systemName: "clock")
                                        .font(.system(size: 16))
                                        .foregroundColor(Color.canvasDisabledText)
                                    Text(search)
                                        .foregroundColor(Color.canvasPrimaryText)
                                    Spacer()
                                    Image(systemName: "arrow.up.left")
                                        .font(.system(size: 14))
                                        .foregroundColor(Color.canvasDisabledText)
                                }
                                .padding(.vertical, 12)
                                .padding(.horizontal)
                            }
                            .buttonStyle(PlainButtonStyle())
                            Divider().padding(.leading, 46)
                        }
                    }
                }
            }
        }
    }

    struct SearchHelpView: View {
        var body: some View {
            VStack(spacing: DS.Space.xl) {
                CalmEmptyStateView(
                    systemImage: "magnifyingglass",
                    title: "Search the Bible",
                    message: "Search keywords, phrases, or references like Genesis 1 and John 3:16."
                )

                VStack(alignment: .leading, spacing: DS.Space.md) {
                    SearchHelpItem(
                        icon: "text.magnifyingglass",
                        title: "Search by keyword",
                        description: "Enter words like \"love\", \"faith\", or phrases."
                    )
                    SearchHelpItem(
                        icon: "book",
                        title: "Search references",
                        description: "Try \"Genesis 1\" or \"John 3:16\"."
                    )
                }
                .padding(.horizontal, DS.Space.xxl)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    struct SearchHelpItem: View {
        let icon: String
        let title: String
        let description: String

        var body: some View {
            HStack(alignment: .top, spacing: DS.Space.md) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundColor(DS.Color.accent)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: DS.Space.xs) {
                    Text(title)
                        .font(DS.Font.headline)
                        .foregroundColor(DS.Color.textPrimary)
                    Text(description)
                        .font(DS.Font.subhead)
                        .foregroundColor(DS.Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(DS.Space.lg)
            .background(DS.Color.bgElevated)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                    .stroke(DS.Color.borderSubtle, lineWidth: 1)
            )
        }
    }

    func performSearch() {
        guard !searchText.isEmpty else {
            searchResults = []
            isSearching = false
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            guard self.searchText.count >= 3 else {
                self.searchResults = []
                self.isSearching = false
                return
            }

            if let referenceResult = self.searchByReference(query: self.searchText) {
                self.searchResults = referenceResult
            } else {
                self.searchResults = self.allVerses.filter { verse in
                    verse.text.lowercased().contains(self.searchText.lowercased())
                }
            }
            self.isSearching = false
        }
    }

    func searchByReference(query: String) -> [Verse]? {
        let cleanQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if let match = parseBookChapterVerse(query: cleanQuery) {
            let (book, chapter, verse) = match
            return allVerses.filter {
                bookMatches($0.book, query: book) &&
                $0.chapter == chapter &&
                $0.verseNumber == verse
            }
        }
        if let match = parseBookChapter(query: cleanQuery) {
            let (book, chapter) = match
            return allVerses.filter {
                bookMatches($0.book, query: book) &&
                $0.chapter == chapter
            }
        }
        return nil
    }

    func parseBookChapterVerse(query: String) -> (String, Int, Int)? {
        let pattern = "([1-3]?\\s*[A-Za-z]+)\\s+(\\d+):(\\d+)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(query.startIndex..<query.endIndex, in: query)
        guard let match = regex.firstMatch(in: query, range: range) else { return nil }
        guard let bookRange = Range(match.range(at: 1), in: query),
              let chapterRange = Range(match.range(at: 2), in: query),
              let verseRange = Range(match.range(at: 3), in: query),
              let chapter = Int(query[chapterRange]),
              let verse = Int(query[verseRange]) else { return nil }
        let book = String(query[bookRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        return (book, chapter, verse)
    }

    func parseBookChapter(query: String) -> (String, Int)? {
        let pattern = "([1-3]?\\s*[A-Za-z]+)\\s+(\\d+)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(query.startIndex..<query.endIndex, in: query)
        guard let match = regex.firstMatch(in: query, range: range) else { return nil }
        guard let bookRange = Range(match.range(at: 1), in: query),
              let chapterRange = Range(match.range(at: 2), in: query),
              let chapter = Int(query[chapterRange]) else { return nil }
        let book = String(query[bookRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        return (book, chapter)
    }

    func bookMatches(_ actualBook: String, query bookQuery: String) -> Bool {
        if actualBook.lowercased() == bookQuery.lowercased() { return true }
        let bookMap: [String: [String]] = [
            "Genesis": ["Gen", "Gn"],
            "Exodus": ["Ex", "Exo"],
            "Leviticus": ["Lev", "Lv"],
            "Numbers": ["Num", "Nu"],
            "Deuteronomy": ["Deut", "Dt"],
            "Joshua": ["Josh", "Jos"],
            "Judges": ["Judg", "Jdg"],
            "Ruth": ["Ru"],
            "1 Samuel": ["1 Sam", "1 Sa"],
            "2 Samuel": ["2 Sam", "2 Sa"],
            "1 Kings": ["1 Kgs", "1 Ki"],
            "2 Kings": ["2 Kgs", "2 Ki"],
            "1 Chronicles": ["1 Chron", "1 Ch"],
            "2 Chronicles": ["2 Chron", "2 Ch"],
            "Ezra": ["Ezr"],
            "Nehemiah": ["Neh", "Ne"],
            "Esther": ["Esth", "Es"],
            "Job": ["Jb"],
            "Psalms": ["Ps", "Psa"],
            "Proverbs": ["Prov", "Pr"],
            "Ecclesiastes": ["Eccles", "Ec"],
            "Song of Solomon": ["Song", "SoS", "SS"],
            "Isaiah": ["Isa", "Is"],
            "Jeremiah": ["Jer", "Je"],
            "Lamentations": ["Lam", "La"],
            "Ezekiel": ["Ezek", "Eze"],
            "Daniel": ["Dan", "Da"],
            "Hosea": ["Hos", "Ho"],
            "Joel": ["Jl"],
            "Amos": ["Am"],
            "Obadiah": ["Obad", "Ob"],
            "Jonah": ["Jon"],
            "Micah": ["Mic"],
            "Nahum": ["Nah", "Na"],
            "Habakkuk": ["Hab"],
            "Zephaniah": ["Zeph", "Zep"],
            "Haggai": ["Hag", "Hg"],
            "Zechariah": ["Zech", "Zec"],
            "Malachi": ["Mal"],
            "Matthew": ["Matt", "Mt"],
            "Mark": ["Mk"],
            "Luke": ["Lk"],
            "John": ["Jn"],
            "Acts": ["Ac"],
            "Romans": ["Rom", "Ro"],
            "1 Corinthians": ["1 Cor", "1 Co"],
            "2 Corinthians": ["2 Cor", "2 Co"],
            "Galatians": ["Gal", "Ga"],
            "Ephesians": ["Eph"],
            "Philippians": ["Phil", "Php"],
            "Colossians": ["Col"],
            "1 Thessalonians": ["1 Thess", "1 Th"],
            "2 Thessalonians": ["2 Thess", "2 Th"],
            "1 Timothy": ["1 Tim", "1 Ti"],
            "2 Timothy": ["2 Tim", "2 Ti"],
            "Titus": ["Tit"],
            "Philemon": ["Philem", "Phm"],
            "Hebrews": ["Heb"],
            "James": ["Jas", "Jm"],
            "1 Peter": ["1 Pet", "1 Pe"],
            "2 Peter": ["2 Pet", "2 Pe"],
            "1 John": ["1 Jn"],
            "2 John": ["2 Jn"],
            "3 John": ["3 Jn"],
            "Jude": ["Jd"],
            "Revelation": ["Rev", "Re", "Rv"]
        ]
        if let abbreviations = bookMap[actualBook],
           abbreviations.contains(where: { $0.lowercased() == bookQuery.lowercased() }) {
            return true
        }
        return actualBook.lowercased().hasPrefix(bookQuery.lowercased())
    }

    func countForFilter(_ filter: SearchSheetView.SearchFilter) -> Int {
        switch filter {
        case .all: return searchResults.count
        case .oldTestament: return searchResults.filter { isOldTestament(book: $0.book) }.count
        case .newTestament: return searchResults.filter { !isOldTestament(book: $0.book) }.count
        }
    }

    func addToRecentSearches(_ search: String) {
        let trimmed = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            recentSearches.removeAll { $0.lowercased() == trimmed.lowercased() }
            recentSearches.insert(trimmed, at: 0)
            if recentSearches.count > 10 {
                recentSearches = Array(recentSearches.prefix(10))
            }
            saveRecentSearches()
        }
    }

    func saveRecentSearches() {
        UserDefaults.standard.set(recentSearches, forKey: "recentBibleSearches")
    }

    func loadRecentSearches() {
        recentSearches = UserDefaults.standard.stringArray(forKey: "recentBibleSearches") ?? []
    }

    private func isOldTestament(book: String) -> Bool {
        let oldTestamentBooks = Set([
            "Genesis", "Exodus", "Leviticus", "Numbers", "Deuteronomy",
            "Joshua", "Judges", "Ruth", "1 Samuel", "2 Samuel",
            "1 Kings", "2 Kings", "1 Chronicles", "2 Chronicles",
            "Ezra", "Nehemiah", "Esther", "Job", "Psalms",
            "Proverbs", "Ecclesiastes", "Song of Solomon",
            "Isaiah", "Jeremiah", "Lamentations", "Ezekiel", "Daniel",
            "Hosea", "Joel", "Amos", "Obadiah", "Jonah", "Micah",
            "Nahum", "Habakkuk", "Zephaniah", "Haggai", "Zechariah", "Malachi"
        ])
        return oldTestamentBooks.contains(book)
    }
}
