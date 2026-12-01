import Foundation
import OSLog


struct BibleLoader {

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.CanvasBible", category: "BibleLoader")
    private static let verseCache = NSCache<NSString, NSArray>()
    private static let verseFileCacheDirectory: URL? = {
        guard let cachesDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            logger.error("Could not find caches directory.")
            return nil
        }
        let verseCacheURL = cachesDirectory.appendingPathComponent("VerseCache")
        do {
            try FileManager.default.createDirectory(at: verseCacheURL, withIntermediateDirectories: true, attributes: nil)
            logger.info("Verse cache directory ensured at: \(verseCacheURL.path)")
            return verseCacheURL
        } catch {
            logger.error("Failed to create verse cache directory: \(error.localizedDescription)")
            return nil
        }
    }()

    /// Cache file name tied to the app build, so an app update that ships corrected Bible text
    /// (e.g. NIV with Psalms and Song of Solomon restored) is parsed again instead of the old cached copy being used.
    private static func verseCacheFileName(for translationCode: String) -> String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return "\(translationCode)-v\(version)-\(build).cache"
    }

    static func discoverAvailableTranslationsInternal() -> [TranslationInfo] {
        BibleLoader.logger.info("Starting discoverAvailableTranslationsInternal (Filename Parsing)...")
        var availableTranslations: [TranslationInfo] = []

        guard let xmlFileURLs = Bundle.main.urls(forResourcesWithExtension: "xml", subdirectory: nil), !xmlFileURLs.isEmpty else {
            BibleLoader.logger.error("Could not find any XML files at the bundle's top level using Bundle.main.urls.")
            BibleLoader.logger.debug("Bundle resource path: \(Bundle.main.resourcePath ?? "Not found")")
            return []
        }

        BibleLoader.logger.info("Found \(xmlFileURLs.count) potential XML Bible files. Parsing filenames...")

        for fileURL in xmlFileURLs {
            let filename = fileURL.deletingPathExtension().lastPathComponent
            let components = filename.split(separator: "-", maxSplits: 3).map(String.init)

            if components.count == 4 {
                let title = components[1]
                let identifier = components[2]
                let language = components[3]

                let info = TranslationInfo(code: identifier, name: title, description: title, languageCode: language)
                availableTranslations.append(info)
                BibleLoader.logger.info("Discovered Translation (Filename): \(info.code) - \(info.name) (\(info.languageCode)) from \(fileURL.lastPathComponent)")
            } else {
                BibleLoader.logger.warning("Skipping file: '\(fileURL.lastPathComponent)'. Does not match expected filename format '[NumBooks]-[Title]-[Identifier]-[Language]'. Found \(components.count) parts.")
            }
        }

        BibleLoader.logger.info("discoverAvailableTranslationsInternal: Returning \(availableTranslations.count) translations from filenames.")
        return availableTranslations.sorted { $0.name < $1.name }
    }

    static func loadBibleText(from translationCode: String) -> [Verse]? {
        let cacheKey = translationCode as NSString
        BibleLoader.logger.info("Starting loadBibleText for translation code: \(translationCode)...")

        if let cachedArray = verseCache.object(forKey: cacheKey), let cachedVerses = cachedArray as? [Verse] {
            BibleLoader.logger.info("NSCache HIT for translation code: \(translationCode). Returning \(cachedVerses.count) cached verses.")
            return cachedVerses
        }
        BibleLoader.logger.info("NSCache MISS for translation code: \(translationCode). Checking file cache...")

        if let fileCacheDir = verseFileCacheDirectory {
            let cacheFileURL = fileCacheDir.appendingPathComponent(verseCacheFileName(for: translationCode))
            if FileManager.default.fileExists(atPath: cacheFileURL.path) {
                BibleLoader.logger.info("File Cache HIT found at: \(cacheFileURL.path)")
                do {
                    let data = try Data(contentsOf: cacheFileURL)
                    let decoder = JSONDecoder()
                    let fileCachedVerses = try decoder.decode([Verse].self, from: data)
                    BibleLoader.logger.info("Successfully decoded \(fileCachedVerses.count) verses from file cache.")
                    verseCache.setObject(fileCachedVerses as NSArray, forKey: cacheKey)
                    BibleLoader.logger.info("Stored file cache content into NSCache.")
                    return fileCachedVerses
                } catch {
                    BibleLoader.logger.error("Failed to load or decode from file cache (\(cacheFileURL.lastPathComponent)): \(error.localizedDescription). Proceeding to parse.")
                    try? FileManager.default.removeItem(at: cacheFileURL)
                }
            } else {
                BibleLoader.logger.info("File Cache MISS for \(translationCode). Proceeding to parse.")
            }
        } else {
             BibleLoader.logger.warning("Verse file cache directory not available. Proceeding to parse without file caching.")
        }

        guard let xmlFileURLs = Bundle.main.urls(forResourcesWithExtension: "xml", subdirectory: nil), !xmlFileURLs.isEmpty else {
            BibleLoader.logger.error("Could not find any XML files at the bundle's top level.")
            BibleLoader.logger.debug("Bundle resource path: \(Bundle.main.resourcePath ?? "Not found")")
            return nil
        }

        BibleLoader.logger.debug("Found \(xmlFileURLs.count) potential XML files. Searching for identifier '\(translationCode)'...")

        var matchingFileURL: URL? = nil
        for fileURL in xmlFileURLs {
            let filename = fileURL.deletingPathExtension().lastPathComponent
            let components = filename.split(separator: "-", maxSplits: 3).map(String.init)

            if components.count == 4 && components[2] == translationCode {
                BibleLoader.logger.info("Found matching file for code '\(translationCode)': \(fileURL.lastPathComponent)")
                matchingFileURL = fileURL
                break
            }
        }

        guard let bibleFileURL = matchingFileURL else {
            BibleLoader.logger.error("Could not find any XML file with identifier '\(translationCode)' in its filename at the bundle's top level.")
            return nil
        }

        BibleLoader.logger.info("Parsing full content of: \(bibleFileURL.path)")
        let fileNameForLogging = bibleFileURL.lastPathComponent

        do {
            let fullData = try Data(contentsOf: bibleFileURL)
            BibleLoader.logger.debug("Successfully read full data (\(fullData.count) bytes) from \(fileNameForLogging)")
            let verseParser = XMLParser(data: fullData)
            let verseDelegate = ZefaniaXMLParserDelegate()
            verseParser.delegate = verseDelegate
            BibleLoader.logger.debug("Starting full verse parsing for \(fileNameForLogging)...")
            let success = verseParser.parse()
            BibleLoader.logger.debug("Full verse parsing finished for \(fileNameForLogging). Success: \(success)")

            if success {
                let verses = verseDelegate.parsedVerses
                if verses.isEmpty {
                     BibleLoader.logger.warning("Parsing succeeded, but 0 verses were extracted from \(fileNameForLogging). Check XML structure and delegate logic.")
                } else {
                     BibleLoader.logger.info("Successfully parsed \(verses.count) verses from \(fileNameForLogging)")
                     let totalTextLength = verses.reduce(0) { $0 + $1.text.count }
                     BibleLoader.logger.debug("Total text length: \(totalTextLength)")
                     let bookCount = Set(verses.map { $0.book }).count
                     BibleLoader.logger.debug("Total books found: \(bookCount)")
                }

                verseCache.setObject(verses as NSArray, forKey: cacheKey)
                BibleLoader.logger.info("Stored \(verses.count) verses in NSCache for key: \(translationCode)")

                if let fileCacheDir = verseFileCacheDirectory {
                    let cacheFileURL = fileCacheDir.appendingPathComponent(verseCacheFileName(for: translationCode))
                    do {
                        let encoder = JSONEncoder()
                        let dataToSave = try encoder.encode(verses)
                        try dataToSave.write(to: cacheFileURL, options: .atomic)
                        BibleLoader.logger.info("Successfully saved \(verses.count) verses to file cache: \(cacheFileURL.path)")
                    } catch {
                        BibleLoader.logger.error("Failed to save verses to file cache (\(cacheFileURL.lastPathComponent)): \(error.localizedDescription)")
                    }
                }

                return verses
            } else {
                if let parseError = verseParser.parserError {
                    BibleLoader.logger.error("Failed to parse \(fileNameForLogging). Parser error: \(parseError.localizedDescription)")
                } else {
                    BibleLoader.logger.error("Failed to parse \(fileNameForLogging). Parsing failed with unknown error.")
                }
                BibleLoader.logger.error("loadBibleText: Failed - Verse parsing error.")
                return nil
            }
        } catch {
            BibleLoader.logger.error("Could not read full data from \(fileNameForLogging): \(error.localizedDescription)")
            BibleLoader.logger.error("loadBibleText: Failed - Full data read error.")
            return nil
        }
    }
}