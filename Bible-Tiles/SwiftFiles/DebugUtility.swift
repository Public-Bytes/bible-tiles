import Foundation
import UIKit
import PencilKit

// MARK: - Utilities

struct DebugUtility {
    static func scanDocumentsDirectory() {
        guard let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            print("❌ Could not access documents directory for scanning.")
            return
        }

        print("\n📂 SCANNING DOCUMENTS DIRECTORY 📂")
        print("Directory path: \(documentsDirectory.path)")

        do {
            let fileURLs = try FileManager.default.contentsOfDirectory(at: documentsDirectory, includingPropertiesForKeys: [.nameKey, .isDirectoryKey, .fileSizeKey])
            var bibleFiles: [String: [URL]] = [:]
            var otherFiles: [URL] = []
            var directories: [URL] = []

            for fileURL in fileURLs {
                let resourceValues = try? fileURL.resourceValues(forKeys: [.isDirectoryKey, .nameKey])
                let isDirectory = resourceValues?.isDirectory ?? false
                let filename = resourceValues?.name ?? fileURL.lastPathComponent

                if isDirectory {
                    directories.append(fileURL)
                    continue
                }

                if filename.hasSuffix(".drawing") {
                    if let underscoreIndex = filename.firstIndex(of: "_") {
                        let bibleName = String(filename[..<underscoreIndex])
                        bibleFiles[bibleName, default: []].append(fileURL)
                    } else {
                        otherFiles.append(fileURL)
                    }
                } else {
                    otherFiles.append(fileURL)
                }
            }

            print("\n📚 BIBLE DRAWING FILES:")
            if bibleFiles.isEmpty {
                print("  No Bible drawing files found.")
            } else {
                for (bibleName, files) in bibleFiles.sorted(by: { $0.key < $1.key }) {
                    print("  Bible: \(bibleName) - \(files.count) files")
                    for fileURL in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                        let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
                        let fileSize = attributes?[.size] as? UInt64 ?? 0

                        var strokeCount = "Unknown"
                        var validationStatus = ""
                        do {
                            let data = try Data(contentsOf: fileURL)
                            if !data.isEmpty {
                                let drawing = try PKDrawing(data: data)
                                strokeCount = "\(drawing.strokes.count) strokes"
                                validationStatus = "✅ Valid"
                            } else {
                                strokeCount = "Empty data"
                                validationStatus = "⚠️ Empty"
                            }
                        } catch {
                            strokeCount = "Error loading"
                            validationStatus = "❌ Invalid (\(error.localizedDescription))"
                        }

                        print("    - \(fileURL.lastPathComponent): \(fileSize) bytes | \(strokeCount) | \(validationStatus)")
                    }
                    print("")
                }
            }

            print("\n📄 OTHER FILES:")
            if otherFiles.isEmpty {
                print("  No other files found.")
            } else {
                for fileURL in otherFiles.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                    let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
                    let fileSize = attributes?[.size] as? UInt64 ?? 0
                    print("  - \(fileURL.lastPathComponent): \(fileSize) bytes")
                }
            }
            
            print("\n📁 DIRECTORIES:")
            if directories.isEmpty {
                print("  No sub-directories found.")
            } else {
                for dirURL in directories.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                     print("  - \(dirURL.lastPathComponent)/")
                }
            }

            print("\n📂 END OF DOCUMENTS DIRECTORY SCAN 📂")
        } catch {
            print("❌ Error scanning documents directory: \(error)")
        }
    }

    static func scanBackupsDirectory() {
        guard let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            print("❌ Could not access documents directory to find Backups.")
            return
        }

        let backupsDir = documentsDirectory.appendingPathComponent("Backups")

        guard FileManager.default.fileExists(atPath: backupsDir.path) else {
            print("ℹ️ Backups directory doesn't exist at: \(backupsDir.path)")
            return
        }

        print("\n📦 SCANNING BACKUPS DIRECTORY 📦")
        print("Directory path: \(backupsDir.path)")

        do {
            let backupFolders = try FileManager.default.contentsOfDirectory(at: backupsDir, includingPropertiesForKeys: [.nameKey, .isDirectoryKey], options: .skipsHiddenFiles)

            print("\nFound \(backupFolders.count) potential backup folders:")

            for folderURL in backupFolders.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                 guard (try? folderURL.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else {
                     print("  Skipping non-directory item: \(folderURL.lastPathComponent)")
                     continue
                 }

                print("\n  📁 \(folderURL.lastPathComponent):")

                let metadataURL = folderURL.appendingPathComponent("metadata.json")
                if FileManager.default.fileExists(atPath: metadataURL.path) {
                    do {
                        let data = try Data(contentsOf: metadataURL)
                        let metadata = try JSONDecoder().decode(BackupMetadata.self, from: data)
                        print("    Metadata:")
                        print("      Bible Name: \(metadata.bibleName)")
                        print("      Translation: \(metadata.translationCode)")
                        print("      Date: \(metadata.timestamp)")
                        print("      Chapters: \(metadata.annotatedChaptersCount)")
                        print("      Note: \(metadata.userNote.isEmpty ? "(none)" : metadata.userNote)")
                        print("      App Version: \(metadata.appVersion)")
                        print("      ID: \(metadata.id)")
                    } catch {
                        print("    Error reading metadata.json: \(error.localizedDescription)")
                    }
                } else {
                    print("    No metadata.json file found")
                }
                
                let configURL = folderURL.appendingPathComponent("textConfig.json")
                if FileManager.default.fileExists(atPath: configURL.path) {
                     print("    Found textConfig.json")
                } else {
                     print("    No textConfig.json file found")
                }

                let drawingsURL = folderURL.appendingPathComponent("drawings")
                if FileManager.default.fileExists(atPath: drawingsURL.path) {
                    do {
                        let files = try FileManager.default.contentsOfDirectory(at: drawingsURL, includingPropertiesForKeys: [.nameKey, .fileSizeKey])
                        let drawingFiles = files.filter { $0.pathExtension == "drawing" }
                        print("    Drawings Folder (\(drawingFiles.count) files):")

                        for file in drawingFiles.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                            let attributes = try? FileManager.default.attributesOfItem(atPath: file.path)
                            let fileSize = attributes?[.size] as? UInt64 ?? 0
                            print("      - \(file.lastPathComponent): \(fileSize) bytes")
                        }
                    } catch {
                        print("    Error reading drawings folder: \(error.localizedDescription)")
                    }
                } else {
                    print("    No drawings folder found")
                }
            }

            print("\n📦 END OF BACKUPS SCAN 📦")
        } catch {
            print("❌ Error scanning backups directory: \(error)")
        }
    }

    static func printEnvironmentInfo() {
        print("\n🔍 ENVIRONMENT INFORMATION 🔍")

        #if DEBUG
        print("Build Configuration: Debug")
        #else
        print("Build Configuration: Release")
        #endif

        if let bundleID = Bundle.main.bundleIdentifier {
             print("Bundle ID: \(bundleID)")
        }
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
             print("App Version: \(version)")
        }
        if let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
             print("Build Number: \(build)")
        }

        print("Device Model: \(UIDevice.current.model)")
        print("iOS Version: \(UIDevice.current.systemVersion)")
        print("System Name: \(UIDevice.current.systemName)")
        print("Device Name: \(UIDevice.current.name)")
        print("Device Orientation: \(UIDevice.current.orientation.description)")
        
        UIDevice.current.isBatteryMonitoringEnabled = true
        print("Battery Level: \(UIDevice.current.batteryLevel * 100)%")
        print("Battery State: \(UIDevice.current.batteryState.description)")
        UIDevice.current.isBatteryMonitoringEnabled = false

        let screenBounds = UIScreen.main.bounds
        print("Screen Size (Points): \(screenBounds.width) x \(screenBounds.height)")
        print("Screen Scale: \(UIScreen.main.scale)")
        print("Screen Size (Pixels): \(screenBounds.width * UIScreen.main.scale) x \(screenBounds.height * UIScreen.main.scale)")

        print("Total Physical Memory: \(ProcessInfo.processInfo.physicalMemory / (1024 * 1024)) MB")
        print("Processor Count: \(ProcessInfo.processInfo.processorCount)")
        print("Active Processor Count: \(ProcessInfo.processInfo.activeProcessorCount)")

        print("\nUserDefaults Keys:")
        let userDefaultsDict = UserDefaults.standard.dictionaryRepresentation()
        if userDefaultsDict.isEmpty {
             print("  (No UserDefaults found)")
        } else {
             for key in userDefaultsDict.keys.sorted() {
                 print("  - \(key)")
             }
        }

        print("\n🔍 END OF ENVIRONMENT INFO 🔍")
    }
}

extension UIDeviceOrientation {
    var description: String {
        switch self {
        case .unknown: return "Unknown"
        case .portrait: return "Portrait"
        case .portraitUpsideDown: return "Portrait Upside Down"
        case .landscapeLeft: return "Landscape Left"
        case .landscapeRight: return "Landscape Right"
        case .faceUp: return "Face Up"
        case .faceDown: return "Face Down"
        @unknown default: return "Unknown Future Case"
        }
    }
}

extension UIDevice.BatteryState {
     var description: String {
         switch self {
         case .unknown: return "Unknown"
         case .unplugged: return "Unplugged"
         case .charging: return "Charging"
         case .full: return "Full"
         @unknown default: return "Unknown Future Case"
         }
     }
}