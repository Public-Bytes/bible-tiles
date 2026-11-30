import Foundation
import OSLog

private let delegateLogger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.CanvasBible", category: "XMLParsingDelegates")

class ZefaniaXMLParserDelegate: NSObject, XMLParserDelegate {
    // Map book numbers (as strings) to standard English names
    private static let bookNumberToNameMap: [String: String] = [
        "1": "Genesis", "2": "Exodus", "3": "Leviticus", "4": "Numbers", "5": "Deuteronomy",
        "6": "Joshua", "7": "Judges", "8": "Ruth", "9": "1 Samuel", "10": "2 Samuel",
        "11": "1 Kings", "12": "2 Kings", "13": "1 Chronicles", "14": "2 Chronicles", "15": "Ezra",
        "16": "Nehemiah", "17": "Esther", "18": "Job", "19": "Psalms", "20": "Proverbs",
        "21": "Ecclesiastes", "22": "Song of Solomon", "23": "Isaiah", "24": "Jeremiah", "25": "Lamentations",
        "26": "Ezekiel", "27": "Daniel", "28": "Hosea", "29": "Joel", "30": "Amos",
        "31": "Obadiah", "32": "Jonah", "33": "Micah", "34": "Nahum", "35": "Habakkuk",
        "36": "Zephaniah", "37": "Haggai", "38": "Zechariah", "39": "Malachi",
        "40": "Matthew", "41": "Mark", "42": "Luke", "43": "John", "44": "Acts",
        "45": "Romans", "46": "1 Corinthians", "47": "2 Corinthians", "48": "Galatians", "49": "Ephesians",
        "50": "Philippians", "51": "Colossians", "52": "1 Thessalonians", "53": "2 Thessalonians",
        "54": "1 Timothy", "55": "2 Timothy", "56": "Titus", "57": "Philemon", "58": "Hebrews",
        "59": "James", "60": "1 Peter", "61": "2 Peter", "62": "1 John", "63": "2 John",
        "64": "3 John", "65": "Jude", "66": "Revelation"
    ]

    private var verses: [Verse] = []
    private var currentBookName: String = ""
    private var currentChapterNumber: Int = 0
    private var currentVerseNumber: Int = 0
    private var currentVerseText: String = ""
    private var currentElement: String = ""
    private var isParsingVerse: Bool = false

    var parsedVerses: [Verse] {
        return verses
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        self.currentElement = elementName
        
        switch elementName {
        case "BIBLEBOOK":
            // Prioritize 'bnumber' for canonical English name
            if let bnumberStr = attributeDict["bnumber"], let mappedName = ZefaniaXMLParserDelegate.bookNumberToNameMap[bnumberStr] {
                self.currentBookName = mappedName
                delegateLogger.debug("VerseParser: Started Book (from bnumber \(bnumberStr)): \(self.currentBookName)")
            }
            // Fallback to 'bname' if 'bnumber' is missing or invalid
            else if let bname = attributeDict["bname"], !bname.isEmpty {
                // Apply Psalm -> Psalms correction if using bname
                self.currentBookName = (bname == "Psalm") ? "Psalms" : bname
                delegateLogger.debug("VerseParser: Started Book (using fallback bname): \(self.currentBookName)")
            }
            // If neither is valid, log a warning
            else {
                self.currentBookName = ""
                let bnum = attributeDict["bnumber"] ?? "nil"
                let bname = attributeDict["bname"] ?? "nil"
                delegateLogger.warning("VerseParser: Could not determine book name. Valid bnumber mapping not found (bnumber='\(bnum)'), and fallback bname is missing or empty (bname='\(bname)').")
            }
        case "CHAPTER":
            self.currentChapterNumber = Int(attributeDict["cnumber"] ?? "0") ?? 0
            delegateLogger.debug("VerseParser: Started Chapter: \(self.currentChapterNumber)")
        case "VERS":
            self.currentVerseNumber = Int(attributeDict["vnumber"] ?? "0") ?? 0
            self.currentVerseText = ""
            self.isParsingVerse = true
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if self.isParsingVerse {
            self.currentVerseText += string
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "VERS", !self.currentBookName.isEmpty, self.currentChapterNumber > 0, self.currentVerseNumber > 0 {
            let verseTextTrimmed = self.currentVerseText.trimmingCharacters(in: .whitespacesAndNewlines)
            let verse = Verse(book: self.currentBookName, chapter: self.currentChapterNumber, verseNumber: self.currentVerseNumber, text: verseTextTrimmed)
            self.verses.append(verse)
            self.isParsingVerse = false
        } else if elementName == "CHAPTER" {
             delegateLogger.debug("VerseParser: Finished Chapter: \(self.currentChapterNumber)")
        } else if elementName == "BIBLEBOOK" {
             delegateLogger.info("VerseParser: Finished Book: \(self.currentBookName)")
        }
        self.currentElement = ""
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        delegateLogger.error("Verse Parser Error: \(parseError.localizedDescription)")
    }
}