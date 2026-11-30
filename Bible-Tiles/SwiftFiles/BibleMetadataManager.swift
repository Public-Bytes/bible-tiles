import Foundation
import OSLog

// MARK: - Logger Setup
private let metadataLogger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.CanvasBible", category: "BibleMetadataManager")

// MARK: - Metadata Caching
struct TranslationInfo: Identifiable, Equatable, Codable {
    let id = UUID()
    let code: String
    let name: String
    let description: String
    let languageCode: String
}

class BibleMetadataManager {
    static let shared = BibleMetadataManager()
    private var cachedTranslations: [TranslationInfo]?
    private let cacheQueue = DispatchQueue(label: "com.example.CanvasBible.metadataCacheQueue", qos: .utility)
    private var isLoading = false
    private let userDefaultsKey = "discoveredTranslationsCache"

    private init() {}

    // MARK: - Cache Handling (UserDefaults)
    private func loadCachedMetadata() -> [TranslationInfo]? {
        metadataLogger.info("MetadataManager: Attempting to load metadata from UserDefaults (Key: \(self.userDefaultsKey))...")
        guard let data = UserDefaults.standard.data(forKey: userDefaultsKey) else {
            metadataLogger.info("MetadataManager: No cached metadata found in UserDefaults for key '\(self.userDefaultsKey)'.")
            return nil
        }
        metadataLogger.info("MetadataManager: Found data in UserDefaults (\(data.count) bytes). Attempting decode...")
        do {
            let decoder = JSONDecoder()
            let cachedMetadata = try decoder.decode([TranslationInfo].self, from: data)
            metadataLogger.info("MetadataManager: Successfully decoded \(cachedMetadata.count) items from UserDefaults.")
            if !cachedMetadata.isEmpty {
                metadataLogger.info("MetadataManager: Loaded \(cachedMetadata.count) translations from UserDefaults cache.")
                return cachedMetadata
            } else {
                metadataLogger.info("MetadataManager: UserDefaults cache was empty.")
                return nil
            }
        } catch {
            metadataLogger.error("MetadataManager: Error decoding cached metadata from UserDefaults: \(error.localizedDescription)")
            UserDefaults.standard.removeObject(forKey: userDefaultsKey)
            return nil
        }
    }

    private func saveMetadataToCache(_ translations: [TranslationInfo]) {
        guard !translations.isEmpty else {
            metadataLogger.warning("MetadataManager: Attempted to save empty translation list to cache. Skipping.")
            return
        }
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(translations)
            UserDefaults.standard.set(data, forKey: userDefaultsKey)
            metadataLogger.info("MetadataManager: Saved \(translations.count) translations to UserDefaults cache.")
        } catch {
            metadataLogger.error("MetadataManager: Error encoding metadata for UserDefaults cache: \(error.localizedDescription)")
        }
    }

    // MARK: - Public Access
    func getAvailableTranslations(completion: @escaping ([TranslationInfo]) -> Void) {
        // Check memory cache first for instant response
        if let translations = cachedTranslations {
            metadataLogger.info("MetadataManager: Returning in-memory cached translations (\(translations.count)).")
            DispatchQueue.main.async { completion(translations) }
            return
        }

        cacheQueue.async {
            guard !self.isLoading else {
                metadataLogger.info("MetadataManager: Discovery already in progress, waiting...")
                self.cacheQueue.asyncAfter(deadline: .now() + 0.5) {
                    DispatchQueue.main.async {
                        self.getAvailableTranslations(completion: completion)
                    }
                }
                return
            }

            self.isLoading = true
            
            // Always scan directory first to get current count
            metadataLogger.info("MetadataManager: Scanning bundle for available translations...")
            let discoveredTranslations = BibleLoader.discoverAvailableTranslationsInternal()
            metadataLogger.info("MetadataManager: Discovered \(discoveredTranslations.count) translations in bundle.")
            
            // Then attempt to load disk cache for comparison
            let diskCachedTranslations = self.loadCachedMetadata()
            
            // Compare counts and use appropriate data source
            if let diskCache = diskCachedTranslations, diskCache.count == discoveredTranslations.count {
                // If counts match, use the cached data
                metadataLogger.info("MetadataManager: Cache count (\(diskCache.count)) matches discovered count (\(discoveredTranslations.count)). Using cached data.")
                self.cachedTranslations = diskCache
                self.isLoading = false
                DispatchQueue.main.async { completion(diskCache) }
            } else {
                // If counts don't match or cache failed to load, use discovered data and update cache
                if let diskCache = diskCachedTranslations {
                    metadataLogger.info("MetadataManager: Cache count (\(diskCache.count)) differs from discovered count (\(discoveredTranslations.count)). Refreshing cache.")
                } else {
                    metadataLogger.info("MetadataManager: No valid cache found. Using freshly discovered translations.")
                }
                
                if !discoveredTranslations.isEmpty {
                    // Update memory cache
                    self.cachedTranslations = discoveredTranslations
                    // Update disk cache
                    self.saveMetadataToCache(discoveredTranslations)
                } else {
                    metadataLogger.warning("MetadataManager: Discovery returned no translations. Not caching.")
                }
                
                self.isLoading = false
                DispatchQueue.main.async { completion(discoveredTranslations) }
            }
        }
    }

    func clearCache() {
        cacheQueue.async {
            self.cachedTranslations = nil
            UserDefaults.standard.removeObject(forKey: self.userDefaultsKey)
            metadataLogger.info("MetadataManager: In-memory and UserDefaults cache cleared.")
        }
    }
}