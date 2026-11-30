import SwiftUI
import PencilKit
import UIKit

// MARK: - BibleChapterView

struct BibleChapterView: View {
    @EnvironmentObject var noteManager: BibleNoteManager
    @ObservedObject var measurements = AppMeasurements.shared

    let bibleName: String
    let book: String
    let chapter: Int
    let allVerses: [Verse]
    let notes: [NoteDisplayData]

    let textConfig: TextConfiguration
    let isTopMenuVisible: Bool
    let menuHeight: CGFloat
    
    private var translationCode: String {
        let translationKey = "translation_\(bibleName)"
        return UserDefaults.standard.string(forKey: translationKey) ?? "BBE"
    }

    private var chapterKey: String {
        measurements.chapterCanvasSizeKey(
            translationCode: translationCode,
            book: book,
            chapter: chapter,
            textConfig: textConfig
        )
    }

    var body: some View {
        GeometryReader { geo in
            if #available(iOS 17.0, *) {
                SimpleCanvasChapterViewRepresentable(
                    bibleName: bibleName,
                    book: book,
                    chapter: chapter,
                    allVerses: allVerses,
                    textConfig: textConfig,
                    canvasSize: measurements.chapterCanvasSizes[chapterKey] ?? CGSize(width: measurements.deviceWidthLandscape, height: geo.size.height),
                    fixedTextWidth: measurements.fixedTextWidth,
                    noteManager: noteManager
                )
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                    print("📱 App resigning active notification received by SwiftUI View (handling moved)")
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                    print("📱 App became active notification received by SwiftUI View (handling moved)")
                }
                .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
                    print("🔄 Device orientation changed notification received by SwiftUI View (handling moved)")
                }
                .task {
                    print("📚 BibleChapterView: .task triggered (loading logic moved)")
                    logChapterVisit(book: book, chapter: chapter, orientation: UIDevice.current.orientation)
                }
                .onChange(of: chapter) { oldChapter, newChapter in
                    print("📚 BibleChapterView: .onChange(of: chapter) triggered (handling moved to Representable)")
                    logChapterChange(oldChapter: oldChapter, newChapter: newChapter, book: book)
                }
                .edgesIgnoringSafeArea(.all)
            } else {
                // Fallback on earlier versions
            }
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - Logging Methods
    private func logChapterVisit(book: String, chapter: Int, orientation: UIDeviceOrientation) {
        print("📖 Visiting \(book) \(chapter) - Orientation: \(orientationDescription(orientation))")
    }

    private func logChapterChange(oldChapter: Int, newChapter: Int, book: String) {
        print("📖 Chapter changed from \(book) \(oldChapter) to \(book) \(newChapter)")
    }

    private func logTextSizeChange(oldSize: CGSize, newSize: CGSize, book: String, chapter: Int) {
        print("📏 \(book) \(chapter): Text size change logged - Old: \(oldSize), New: \(newSize)")
    }

    private func logDrawingAreaSetup(book: String, chapter: Int, measuredTextSize: CGSize, geoSize: CGSize, candidateHeight: CGFloat, drawingAreaHeight: CGFloat, tileCount: Int) {
        print("📏 \(book) \(chapter): Drawing area setup logged - Measured: \(measuredTextSize), Geo: \(geoSize), Candidate: \(candidateHeight), Final: \(drawingAreaHeight), Tiles: \(tileCount)")
    }

    private func logOrientationChange(book: String, chapter: Int, orientation: UIDeviceOrientation) {
        print("🔄 \(book) \(chapter): Orientation changed to \(orientationDescription(orientation))")
    }

    private func orientationDescription(_ orientation: UIDeviceOrientation) -> String {
        switch orientation {
        case .portrait: return "Portrait"
        case .landscapeLeft: return "Landscape Left"
        case .landscapeRight: return "Landscape Right"
        case .unknown: return "Unknown"
        default: return "Other (\(orientation.rawValue))"
        }
    }
}

// MARK: - SimpleCanvasChapterViewRepresentable

struct SimpleCanvasChapterViewRepresentable: UIViewControllerRepresentable {
    let bibleName: String
    let book: String
    let chapter: Int
    let allVerses: [Verse]
    let textConfig: TextConfiguration
    let canvasSize: CGSize
    let fixedTextWidth: CGFloat
    let noteManager: BibleNoteManager

    func makeUIViewController(context: Context) -> SimpleCanvasHostingViewController {
        let viewController = SimpleCanvasHostingViewController()
        viewController.initialData = SimpleCanvasHostingViewController.InitialData(
            bibleName: bibleName,
            book: book,
            chapter: chapter,
            allVerses: allVerses,
            textConfig: textConfig,
            canvasSize: canvasSize,
            fixedTextWidth: fixedTextWidth,
            noteManager: noteManager,
            coordinator: context.coordinator
        )
        context.coordinator.viewController = viewController
        return viewController
    }

    func updateUIViewController(_ uiViewController: SimpleCanvasHostingViewController, context: Context) {
        uiViewController.updateData(
            bibleName: bibleName,
            book: book,
            chapter: chapter,
            allVerses: allVerses,
            textConfig: textConfig,
            canvasSize: canvasSize,
            fixedTextWidth: fixedTextWidth
        )
    }

    func makeCoordinator() -> Coordinator {
        return Coordinator(parent: self)
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, TileDrawingResponder {
        var parent: SimpleCanvasChapterViewRepresentable
        weak var viewController: SimpleCanvasHostingViewController?
        var drawingCoordinator: DrawingCoordinator?

        init(parent: SimpleCanvasChapterViewRepresentable) {
            self.parent = parent
        }

        func tileDrawingDidChange(_ tile: InteractableTileView) {
            print("Coordinator: tileDrawingDidChange in tile: \(tile.frame.origin)")

            if let vc = viewController, let tool = vc.currentTool, (tool is PKEraserTool || tool is PKLassoTool) {
                 print("Coordinator: Change likely from Eraser/Lasso on tile \(tile.frame.origin)")
                 viewController?.markDrawingChanged()
            } else {
                viewController?.markDrawingChanged()
            }
        }
    }
}
