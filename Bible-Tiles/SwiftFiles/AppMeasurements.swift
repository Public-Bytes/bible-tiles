import SwiftUI
import UIKit

// MARK: - CGSize Codable Extension
extension CGSize: Codable {
    public init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        let width = try container.decode(CGFloat.self)
        let height = try container.decode(CGFloat.self)
        self.init(width: width, height: height)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(width)
        try container.encode(height)
    }
}

// Define a notification name for when config-specific measurements are updated
extension Notification.Name {
    static let configMeasurementsUpdated = Notification.Name("configMeasurementsUpdated")
}

class AppMeasurements: ObservableObject {
    static let shared = AppMeasurements()

    private let chapterSizesCacheKeyPrefix = "chapterCanvasSizesCache_translation_"
    private let configCombinationsKey = "measuredConfigCombinations"
    
    @Published var isLoading: Bool = false
    @Published var deviceWidthPortrait: CGFloat = 0
    @Published var deviceWidthLandscape: CGFloat = 0
    @Published var fixedTextWidth: CGFloat = 0
    @Published var chapterCanvasSizes: [String: CGSize] = [:]
    
    private var loadedTranslationCodes: Set<String> = []
    private var measuredConfigCombinations: Set<String> = []
    private var calculatingConfigCombinations: Set<String> = [] // New: Track in-progress calculations
    
    private init() {
        // Load previously measured font+size+translation combinations
        if let savedCombinations = UserDefaults.standard.array(forKey: configCombinationsKey) as? [String] {
            measuredConfigCombinations = Set(savedCombinations)
            print("📏 AppMeasurements: Loaded \(measuredConfigCombinations.count) previously measured config combinations")
        }
        initializeMeasurements() // Initialize measurements on creation
    }
    
    // Generate a unique key for a font+size+translation combination
    func configCombinationKey(fontFamily: String, fontSize: Int, translationCode: String) -> String {
        return "\(fontFamily)_\(fontSize)_\(translationCode)"
    }

    func chapterCanvasSizeKey(translationCode: String, book: String, chapter: Int, textConfig: TextConfiguration) -> String {
        let deviceKey = "\(Int(deviceWidthPortrait.rounded()))x\(Int(deviceWidthLandscape.rounded()))"
        return "\(translationCode)_\(textConfig.fontFamily.rawValue)_\(textConfig.fontSize.rawValue)_\(textConfig.showVerseNumbers)_\(textConfig.canvasMovement.rawValue)_\(deviceKey)_\(book) \(chapter)"
    }

    private func chapterCanvasSizeKey(translationCode: String, chapterKey: String, textConfig: TextConfiguration) -> String {
        let deviceKey = "\(Int(deviceWidthPortrait.rounded()))x\(Int(deviceWidthLandscape.rounded()))"
        return "\(translationCode)_\(textConfig.fontFamily.rawValue)_\(textConfig.fontSize.rawValue)_\(textConfig.showVerseNumbers)_\(textConfig.canvasMovement.rawValue)_\(deviceKey)_\(chapterKey)"
    }
    
    // Check if a specific configuration combination has been measured before (Simplified)
    private func hasConfigBeenMeasured(textConfig: TextConfiguration, translationCode: String) -> Bool {
        let key = configCombinationKey(
            fontFamily: textConfig.fontFamily.rawValue,
            fontSize: textConfig.fontSize.rawValue,
            translationCode: translationCode
        )
        return measuredConfigCombinations.contains(key)
    }
    
    // Mark a configuration as measured
    private func markConfigAsMeasured(textConfig: TextConfiguration, translationCode: String) {
        let key = configCombinationKey(
            fontFamily: textConfig.fontFamily.rawValue,
            fontSize: textConfig.fontSize.rawValue,
            translationCode: translationCode
        )
        
        if measuredConfigCombinations.insert(key).inserted { // Only save if it was actually inserted
            UserDefaults.standard.set(Array(measuredConfigCombinations), forKey: configCombinationsKey)
            print("📏 AppMeasurements: Marked and saved new config as measured: \(key)")
        }
    }

    // MARK: - Cache Handling
    private func cacheKey(for translationCode: String) -> String {
        return "\(chapterSizesCacheKeyPrefix)\(translationCode)"
    }
    
    private func loadCachedSizes(for translationCode: String) {
        let key = cacheKey(for: translationCode)
        print("📏 AppMeasurements: Attempting to load sizes from UserDefaults for translation code '\(translationCode)' (Key: \(key))...")
        
        if loadedTranslationCodes.contains(translationCode) {
            print("📏 AppMeasurements: Already loaded translation code '\(translationCode)' during this session.")
            return
        }
        
        guard let data = UserDefaults.standard.data(forKey: key) else {
            print("📏 AppMeasurements: No cached sizes found in UserDefaults for translation code '\(translationCode)'.")
            DispatchQueue.main.async {
                if !self.isLoading {
                     print("📏 AppMeasurements: Cache miss for '\(translationCode)', setting isLoading to true.")
                     self.isLoading = true
                }
            }
            return
        }
        
        print("📏 AppMeasurements: Found data in UserDefaults for translation code '\(translationCode)' (\(data.count) bytes). Attempting decode...")
        do {
            let decoder = JSONDecoder()
            let cachedSizes = try decoder.decode([String: CGSize].self, from: data)
            print("📏 AppMeasurements: Successfully decoded \(cachedSizes.count) items for translation code '\(translationCode)'.")
            
            if (!cachedSizes.isEmpty) {
                 DispatchQueue.main.async {
                     for (key, value) in cachedSizes {
                         self.chapterCanvasSizes[key] = value
                     }
                 }
                 print("📏 AppMeasurements: Loaded \(cachedSizes.count) sizes from cache for translation code '\(translationCode)'.")
                 loadedTranslationCodes.insert(translationCode)
            } else {
                 print("📏 AppMeasurements: Cache was found but empty for translation code '\(translationCode)'.")
                 DispatchQueue.main.async {
                     if !self.isLoading { self.isLoading = true }
                 }
            }
        } catch {
            print("📏 AppMeasurements: Error decoding cached sizes for translation code '\(translationCode)': \(error.localizedDescription)")
            DispatchQueue.main.async {
                if !self.isLoading { self.isLoading = true }
            }
        }
    }

    private func saveSizesToCache(for translationCode: String, sizes: [String: CGSize]) {
        let key = cacheKey(for: translationCode)
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(sizes)
            UserDefaults.standard.set(data, forKey: key)
            print("📏 AppMeasurements: Saved \(sizes.count) sizes to cache for translation code '\(translationCode)'.")
            loadedTranslationCodes.insert(translationCode)
        } catch {
            print("📏 AppMeasurements: Error encoding sizes for cache for translation code '\(translationCode)': \(error.localizedDescription)")
        }
    }
    
    func initializeMeasurements() {
        let screenBounds = UIScreen.main.bounds
        deviceWidthPortrait = min(screenBounds.width, screenBounds.height)
        deviceWidthLandscape = max(screenBounds.width, screenBounds.height)
        
        fixedTextWidth = max(1, deviceWidthPortrait * 0.7)
        
        print("📏 AppMeasurements: Initialized - Portrait Width: \(deviceWidthPortrait), Landscape Width: \(deviceWidthLandscape), Text Width: \(fixedTextWidth)")
    }
    
    func preCalculateChapterSizes(allVerses: [Verse], textConfig: TextConfiguration, isTopMenuVisible: Bool, translationCode: String = "") {
        guard !translationCode.isEmpty else {
            print("📏 AppMeasurements: Warning - Empty translationCode provided to preCalculateChapterSizes")
            DispatchQueue.main.async { self.isLoading = false } // Ensure loading stops
            return
        }
        
        let currentConfigKey = configCombinationKey(
            fontFamily: textConfig.fontFamily.rawValue,
            fontSize: textConfig.fontSize.rawValue,
            translationCode: translationCode
        )
        let isConfigAlreadyMeasured = measuredConfigCombinations.contains(currentConfigKey)
        let isConfigCalculating = calculatingConfigCombinations.contains(currentConfigKey) // New: Check if calculating

        // If already calculating this exact config, do nothing further for now.
        if isConfigCalculating {
            print("📏 AppMeasurements: Calculation already in progress for config key: \(currentConfigKey). Skipping new calculation.")
            // Optionally ensure isLoading reflects ongoing calculation
            DispatchQueue.main.async {
                if !self.isLoading { self.isLoading = true }
            }
            return
        }
        
        if !isConfigAlreadyMeasured {
            print("📏 AppMeasurements: New font+size+translation combination detected: \(currentConfigKey). Triggering full calculation.")
            // Set isLoading true ONLY if we are starting a new calculation for an unmeasured config
             DispatchQueue.main.async {
                 if !self.isLoading { self.isLoading = true }
             }
        } else {
             // If config is known, load cache if needed for this translation
             if (!loadedTranslationCodes.contains(translationCode)) {
                 loadCachedSizes(for: translationCode)
             }
        }
        
        let chapters = Dictionary(grouping: allVerses, by: { "\($0.book) \($0.chapter)" })
        
        guard !chapters.isEmpty else {
            print("📏 AppMeasurements: No chapters found in provided verses for translation code '\(translationCode)'. Aborting pre-calculation.")
            DispatchQueue.main.async {
                if self.isLoading { self.isLoading = false }
            }
            return
        }
        
        var needsCalculation = false
        var chapterKeysToCalculate: [String] = []
        
        // Determine which chapters *actually* need calculation (missing from cache)
        for (chapterKey, _) in chapters {
            let fullKey = self.chapterCanvasSizeKey(translationCode: translationCode, chapterKey: chapterKey, textConfig: textConfig)
            // Always recalculate if the config was not measured before, otherwise only if missing
            if !isConfigAlreadyMeasured || self.chapterCanvasSizes[fullKey] == nil {
                needsCalculation = true
                chapterKeysToCalculate.append(chapterKey)
            }
        }
        
        if !needsCalculation {
            print("📏 AppMeasurements: All chapters for translation code '\(translationCode)' with config '\(currentConfigKey)' already in cache/measured. Skipping calculation.")
            DispatchQueue.main.async {
                if self.isLoading { self.isLoading = false }
            }
            // If the config was new but somehow all chapters were calculated (unlikely), mark it now.
            if !isConfigAlreadyMeasured {
                 self.markConfigAsMeasured(textConfig: textConfig, translationCode: translationCode)
            }
            return
        }
        
        // If we need calculation AND the config was new, ensure isLoading is true
        if !isConfigAlreadyMeasured {
             DispatchQueue.main.async {
                 if !self.isLoading { self.isLoading = true }
             }
        }
        
        print("📏 AppMeasurements: Starting background calculation for \(chapterKeysToCalculate.count) chapters in translation code '\(translationCode)' (Config measured: \(isConfigAlreadyMeasured)).")
        
        // New: Mark this config as calculating BEFORE starting the task
        calculatingConfigCombinations.insert(currentConfigKey)
        
        DispatchQueue.global(qos: .userInitiated).async {
            var calculatedSizes: [String: CGSize] = [:]
            // Filter chapters dictionary to only calculate needed ones
            let chaptersToCalculate = chapters.filter { chapterKeysToCalculate.contains($0.key) }

            for (chapterKey, verses) in chaptersToCalculate {
                let fullKey = self.chapterCanvasSizeKey(translationCode: translationCode, chapterKey: chapterKey, textConfig: textConfig)
                
                // Measure using the *provided* textConfig, not a fixed one if recalculating
                let textHeight = self.measureTextHeight(forWidth: self.fixedTextWidth, verses: verses, textConfig: textConfig, isTopMenuVisible: isTopMenuVisible)
                
                // INCREASED BUFFER: Add a larger fixed buffer (e.g., 250 points) after text height
                let calculatedHeight = textHeight + 250 

                let portraitScreenHeight = self.deviceWidthLandscape // Use landscape width as height reference? Check this logic. Assuming it's correct based on existing code.
                let finalCanvasHeight = max(calculatedHeight, portraitScreenHeight)

                let canvasSize = CGSize(width: self.deviceWidthLandscape, height: finalCanvasHeight)
                calculatedSizes[fullKey] = canvasSize
            }
            
            print("📏 AppMeasurements: Finished background calculation for \(calculatedSizes.count) chapter sizes for translation code '\(translationCode)'.")
            
            DispatchQueue.main.async {
                // New: Remove from calculating set now that the task is finished
                self.calculatingConfigCombinations.remove(currentConfigKey)

                var didUpdateSizes = false
                if !calculatedSizes.isEmpty {
                     for (key, value) in calculatedSizes {
                         // Only update if the value is different or new
                         if self.chapterCanvasSizes[key] != value {
                             self.chapterCanvasSizes[key] = value
                             didUpdateSizes = true
                         }
                     }
                     
                     // Save the newly calculated sizes back to the cache for this translation
                     // Important: Only save the *newly calculated* sizes to avoid overwriting others
                     let sizesToCache = self.chapterCanvasSizes.filter { $0.key.hasPrefix("\(translationCode)_") }
                     self.saveSizesToCache(for: translationCode, sizes: sizesToCache)
                     print("📏 AppMeasurements: Calculation finished and saved for translation code '\(translationCode)'. Updated in-memory: \(didUpdateSizes)")
                     
                     // If this calculation was for a *new* config, mark it and notify
                     if !isConfigAlreadyMeasured {
                         self.markConfigAsMeasured(textConfig: textConfig, translationCode: translationCode)
                         print("📏 AppMeasurements: Posting .configMeasurementsUpdated for \(currentConfigKey)")
                         NotificationCenter.default.post(
                             name: .configMeasurementsUpdated,
                             object: nil,
                             userInfo: ["translationCode": translationCode, "configKey": currentConfigKey]
                         )
                     }
                     
                } else {
                     print("📏 AppMeasurements: Pre-calculation resulted in empty sizes for translation code '\(translationCode)'.")
                     // If the config was new but calculation failed, still mark it to avoid loops? Or maybe not? Let's not mark it.
                }

                // Set isLoading to false only if NO OTHER calculations are in progress
                if self.calculatingConfigCombinations.isEmpty {
                    if self.isLoading {
                        print("📏 AppMeasurements: Setting isLoading to false as no calculations are pending.")
                        self.isLoading = false
                    }
                } else {
                     print("📏 AppMeasurements: Calculation finished for \(currentConfigKey), but \(self.calculatingConfigCombinations.count) other calculations still pending. isLoading remains true.")
                }
            }
        }
    }

    private func measureTextHeight(forWidth width: CGFloat, verses: [Verse], textConfig: TextConfiguration, isTopMenuVisible: Bool) -> CGFloat {
        // Use the ACTUAL font size from textConfig for measurement now
        let fontSize = CGFloat(textConfig.fontSize.size) // Use the actual size
        let fontFamily = textConfig.fontFamily
        
        let uiFont = fontFamily.uiFont(withSize: fontSize)
        let headerHeight: CGFloat = 30
        let padding: CGFloat = (isTopMenuVisible ? 80 : 40) + 20
        
        var totalHeight: CGFloat = headerHeight + padding
        
        for verse in verses {
            let text = textConfig.showVerseNumbers ? "\(verse.verseNumber). \(verse.text)" : verse.text
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.alignment = textConfig.canvasMovement == .right ? .right : .left
            paragraphStyle.lineSpacing = 5
            paragraphStyle.paragraphSpacing = 8
            let attributedString = NSAttributedString(
                string: text,
                attributes: [
                    .font: uiFont,
                    .paragraphStyle: paragraphStyle,
                    .foregroundColor: UIColor.black
                ]
            )
            let constraintWidth = max(1, width - 40)
            let constraintRect = CGSize(width: constraintWidth, height: .greatestFiniteMagnitude)
            let boundingBox = attributedString.boundingRect(
                with: constraintRect,
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
            totalHeight += ceil(boundingBox.height) + paragraphStyle.paragraphSpacing + 1
        }
        
        // INCREASED BUFFER: Use a larger adjustment factor (e.g., 25% buffer)
        let adjustmentFactor: CGFloat = 1.18 
        let finalHeight = totalHeight * adjustmentFactor
        
        // Log sample of calculated heights
        if !verses.isEmpty && verses.count > 10 && (verses[0].verseNumber == 1 || verses.count < 20) {
            let firstVerse = verses[0]
            print("📏 AppMeasurements: Measured height for \(firstVerse.book) \(firstVerse.chapter): \(finalHeight) pts with \(fontFamily.rawValue) size \(fontSize) (\(verses.count) verses) - Factor: \(adjustmentFactor)")
        }
        
        return finalHeight
    }

    // MARK: - Measurement Verification (Safety Net)

    /// Performs the core height calculation logic without using cache or applying final canvas adjustments.
    /// Used as an independent check against cached values.
    private func calculateRawTextHeight(forWidth width: CGFloat, verses: [Verse], textConfig: TextConfiguration, isTopMenuVisible: Bool) -> CGFloat {
        // This logic should mirror the core calculation part of measureTextHeight
        let fontSize = CGFloat(textConfig.fontSize.size)
        let fontFamily = textConfig.fontFamily
        let uiFont = fontFamily.uiFont(withSize: fontSize)
        let headerHeight: CGFloat = 30
        let padding: CGFloat = (isTopMenuVisible ? 80 : 40) + 20
        var totalHeight: CGFloat = headerHeight + padding

        for verse in verses {
            let text = textConfig.showVerseNumbers ? "\(verse.verseNumber). \(verse.text)" : verse.text
            let attributedString = NSAttributedString(
                string: text,
                attributes: [
                    .font: uiFont,
                    .foregroundColor: UIColor.black // Color doesn't affect size
                ]
            )
            let constraintWidth = max(1, width - 40)
            let constraintRect = CGSize(width: constraintWidth, height: .greatestFiniteMagnitude)
            let boundingBox = attributedString.boundingRect(
                with: constraintRect,
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
            totalHeight += boundingBox.height + 8 // Existing spacing
        }

        // Apply the same adjustment factor used in the original measurement
        let adjustmentFactor: CGFloat = 1.18
        let finalHeight = totalHeight * adjustmentFactor

        return finalHeight
    }

    /// Asynchronously verifies if a previously cached canvas size is likely sufficient.
    /// If a significant discrepancy is found, it invalidates the cache for that specific configuration.
    func verifyCachedMeasurement(verses: [Verse], textConfig: TextConfiguration, translationCode: String, chapterKey: String, cachedCanvasSize: CGSize, isTopMenuVisible: Bool) {
        // Avoid running verification if a calculation is already in progress for this config
        let currentConfigKey = configCombinationKey(
            fontFamily: textConfig.fontFamily.rawValue,
            fontSize: textConfig.fontSize.rawValue,
            translationCode: translationCode
        )
        guard !calculatingConfigCombinations.contains(currentConfigKey) else {
            // print("📏 AppMeasurements Verify: Skipping verification, calculation already in progress for \(currentConfigKey)")
            return
        }

        // Run verification on a background thread
        DispatchQueue.global(qos: .background).async {
            // print("📏 AppMeasurements Verify: Starting verification for \(translationCode) - \(chapterKey) (Config: \(currentConfigKey))")

            // 1. Perform independent height calculation
            let verifiedTextHeight = self.calculateRawTextHeight(
                forWidth: self.fixedTextWidth,
                verses: verses,
                textConfig: textConfig,
                isTopMenuVisible: isTopMenuVisible
            )

            // 2. Re-apply the same buffer and screen height logic used in preCalculateChapterSizes
            let buffer: CGFloat = 250
            let calculatedHeightWithBuffer = verifiedTextHeight + buffer
            let portraitScreenHeight = self.deviceWidthLandscape // Assuming this is correct based on existing logic
            let expectedFinalCanvasHeight = max(calculatedHeightWithBuffer, portraitScreenHeight)

            // 3. Compare with the cached height
            let cachedHeight = cachedCanvasSize.height
            let heightDifference = expectedFinalCanvasHeight - cachedHeight

            // Define a tolerance (e.g., 10 points or 1% difference)
            let tolerance: CGFloat = max(10.0, cachedHeight * 0.01)

            if heightDifference > tolerance {
                // Discrepancy found!
                print("🚨 AppMeasurements Verify: DISCREPANCY DETECTED for \(translationCode) - \(chapterKey) (Config: \(currentConfigKey))!")
                print("   - Cached Height: \(cachedHeight)")
                print("   - Verified Expected Height: \(expectedFinalCanvasHeight) (Raw: \(verifiedTextHeight))")
                print("   - Difference: \(heightDifference) (Tolerance: \(tolerance))")
                print("   - Action: Invalidating cache for this configuration.")

                // Invalidate the cache for this specific configuration on the main thread
                DispatchQueue.main.async {
                    self.clearConfigSpecificCache(textConfig: textConfig, translationCode: translationCode)
                    // Optionally: Trigger immediate recalculation if desired, though clearing the cache
                    //             will cause it to recalculate on the next view anyway.
                    // self.preCalculateChapterSizes(allVerses: verses, textConfig: textConfig, isTopMenuVisible: isTopMenuVisible, translationCode: translationCode)
                }
            } else {
                // Verification passed
                // print("📏 AppMeasurements Verify: Verification PASSED for \(translationCode) - \(chapterKey). Cached: \(cachedHeight), Verified: \(expectedFinalCanvasHeight)")
            }
        }
    }

    func clearAllCachedSizes() {
        print("📏 AppMeasurements: 🚨 CLEARING ALL CACHED CHAPTER SIZES 🚨")
        
        // Clear all cached sizes from UserDefaults
        let defaults = UserDefaults.standard
        let allKeys = defaults.dictionaryRepresentation().keys
        let cacheKeys = allKeys.filter { $0.hasPrefix(chapterSizesCacheKeyPrefix) }
        
        print("📏 AppMeasurements: Found \(cacheKeys.count) cached size entries to clear")
        
        for key in cacheKeys {
            defaults.removeObject(forKey: key)
        }
        
        // Clear in-memory cache
        let previousCount = chapterCanvasSizes.count
        chapterCanvasSizes.removeAll()
        loadedTranslationCodes.removeAll()
        print("📏 AppMeasurements: In-memory cache cleared (\(previousCount) entries)")
        print("📏 AppMeasurements: Cache clearing complete - all chapters will be remeasured")
        
        // Also clear the measured configurations
        measuredConfigCombinations.removeAll()
        UserDefaults.standard.removeObject(forKey: configCombinationsKey)
        print("📏 AppMeasurements: Cleared all measured configuration combinations")

        // Also clear the calculating configurations
        calculatingConfigCombinations.removeAll() // New
        print("📏 AppMeasurements: Cleared all calculating configuration combinations")
    }
    
    // Clear specific configuration measurements (Adjusted to use private config key method)
    func clearConfigSpecificCache(textConfig: TextConfiguration, translationCode: String) {
        let configKey = configCombinationKey(
            fontFamily: textConfig.fontFamily.rawValue,
            fontSize: textConfig.fontSize.rawValue, // Use rawValue for consistency
            translationCode: translationCode
        )
        
        print("📏 AppMeasurements: Clearing config-specific cache for \(configKey)")
        
        // Also remove from calculating set if it exists there
        if calculatingConfigCombinations.remove(configKey) != nil { // New
             print("📏 AppMeasurements: Removed \(configKey) from active calculations during clear.")
        }
        
        // Remove from measured combinations to force recalculation
        if measuredConfigCombinations.remove(configKey) != nil { // Check if element was actually removed
            UserDefaults.standard.set(Array(measuredConfigCombinations), forKey: configCombinationsKey)
            
            // Clear related cache entries that match this translation
            let defaults = UserDefaults.standard
            let cacheKeyForTranslation = self.cacheKey(for: translationCode) // Use helper
            
            // Remove the whole cache entry for this translation when a config changes for it
            // This ensures all chapters get recalculated with the new config
            defaults.removeObject(forKey: cacheKeyForTranslation)
            print("📏 AppMeasurements: Removed cache file for translation \(translationCode) (Key: \(cacheKeyForTranslation))")

            // Clear in-memory cache for this translation
            let keysToRemove = chapterCanvasSizes.keys.filter { $0.hasPrefix("\(translationCode)_") }
            var removedCount = 0
            for key in keysToRemove {
                if chapterCanvasSizes.removeValue(forKey: key) != nil {
                    removedCount += 1
                }
            }
            
            if loadedTranslationCodes.contains(translationCode) {
                loadedTranslationCodes.remove(translationCode)
            }
            
            print("📏 AppMeasurements: Cleared configuration-specific cache for \(configKey). Removed \(removedCount) in-memory entries for translation \(translationCode).")
        } else {
            print("📏 AppMeasurements: No measured data found for configuration \(configKey), nothing to clear.")
        }
    }
}
