import SwiftUI
import PencilKit
import UIKit
import CoreData 

// MARK: - SimpleCanvasHostingViewController

class SimpleCanvasHostingViewController: UIViewController, UIScrollViewDelegate, PKToolPickerObserver, UIGestureRecognizerDelegate, PKCanvasViewDelegate {

    struct InitialData {
        var bibleName: String
        var book: String
        var chapter: Int
        var allVerses: [Verse]
        var textConfig: TextConfiguration
        var canvasSize: CGSize
        var fixedTextWidth: CGFloat
        var noteManager: BibleNoteManager
        weak var coordinator: SimpleCanvasChapterViewRepresentable.Coordinator?
    }

    var scrollView: UIScrollView!
    var containerView: UIView!
    var backgroundTextView: UITextView!
    var canvasTiles: [InteractableTileView] = []
    var overlayCanvas: PKCanvasView!
    var toolPicker: PKToolPicker!

    var initialData: InitialData?
    var currentBibleName: String = ""
    var currentBook: String = ""
    var currentChapter: Int = -1
    var currentVerses: [Verse] = []
    var currentTextConfig: TextConfiguration = TextConfiguration()
    var currentCanvasSize: CGSize = .zero
    var currentFixedTextWidth: CGFloat = 0
    var noteManager: BibleNoteManager?
    weak var coordinator: SimpleCanvasChapterViewRepresentable.Coordinator?
    var drawingCoordinator: DrawingCoordinator?
    var currentTool: PKTool?
    let tileHeight: CGFloat = 4000
    var needsSave: Bool = false
    private var isSavingDrawing = false
    private var saveRequestedDuringInFlightSave = false
    private var hasUnsyncedChanges = false

    private var drawingSaveTimer: Timer?
    private let drawingSaveInterval: TimeInterval = 5.0 // 5 seconds of inactivity before saving drawing

    private var idleSyncTimer: Timer?
    private let idleSyncInterval: TimeInterval = 20.0 // Sync after 20 seconds of inactivity

    var isPlacingNote: Bool = false
    var placementGestureRecognizer: UIPanGestureRecognizer?
    var confirmButton: UIButton?
    var cancelButton: UIButton?

    var undoStack: [UndoGroup] = []
    var myUndoManager = UndoManager()
    override var undoManager: UndoManager? { return myUndoManager }

    private var lastScrollViewBounds: CGRect = .zero

    var noteImageViews: [String: UIImageView] = [:]

    var draggedNoteID: String?
    weak var draggedNoteImageView: UIImageView?
    var dragInitialTouchOffset: CGPoint = .zero
    var isDraggingNote: Bool = false

    private var viewContext: NSManagedObjectContext? {
        return PersistenceController.shared.container.viewContext
    }

    private var syncTimer: Timer?
    private let syncDebounceInterval: TimeInterval = 5.0 // 5 seconds debounce
    
    // MARK: - CloudKit Sync Methods
    
    
    private func scheduleSyncIfNeeded() {

        syncTimer?.invalidate()

        syncTimer = Timer.scheduledTimer(withTimeInterval: syncDebounceInterval, repeats: false) { [weak self] _ in
            self?.performCloudKitSync()
        }
    }
    
    private func performCloudKitSync() {

        print("VC: Performing CloudKit Sync...")


        if needsSave {
            saveDrawingIfNecessary(immediately: true)
        }

        PersistenceController.shared.triggerCloudKitSync { [weak self] error in
            DispatchQueue.main.async {
                if let error = error {
                    print("VC: CloudKit sync failed: \(error)")

                } else {
                    print("VC: CloudKit sync completed successfully")
                }
            }
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .clear

        guard let data = initialData else {
            print("VC Error: Initial data not provided!")
            let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleGlobalTap(_:)))
            tapGesture.cancelsTouchesInView = false
            view.addGestureRecognizer(tapGesture)
            let errorLabel = UILabel(frame: view.bounds)
            errorLabel.text = "Error loading chapter data."
            errorLabel.textAlignment = .center
            errorLabel.textColor = .red
            view.addSubview(errorLabel)
            return
        }

        self.currentBibleName = data.bibleName
        self.currentBook = data.book
        self.currentChapter = data.chapter
        self.currentVerses = data.allVerses.filter { $0.book == data.book && $0.chapter == data.chapter }
        self.currentTextConfig = data.textConfig
        self.currentCanvasSize = data.canvasSize
        self.currentFixedTextWidth = data.fixedTextWidth
        self.noteManager = data.noteManager
        self.coordinator = data.coordinator

        print("📖 Displaying Chapter: \(data.bibleName) \(data.book) \(data.chapter) - Canvas Size: \(data.canvasSize.width)w x \(data.canvasSize.height)h")

        self.drawingCoordinator = DrawingCoordinator(viewController: self)
        self.coordinator?.drawingCoordinator = self.drawingCoordinator

        noteImageViews.values.forEach { $0.removeFromSuperview() }
        noteImageViews.removeAll()
        print("VC viewDidLoad: Cleared any pre-existing note views.")

        setupScrollView()
        setupContainerView()
        setupBackgroundText()
        setupCanvasTiles()
        setupOverlay()


        loadInitialDrawing()
        overlayCanvas.delegate = self.drawingCoordinator

        loadAndDisplayNotes()

        let twoFingerTap = UITapGestureRecognizer(target: self, action: #selector(handleUndoGesture(_:)))
        twoFingerTap.numberOfTouchesRequired = 2
        view.addGestureRecognizer(twoFingerTap)

        NotificationCenter.default.addObserver(self, selector: #selector(recenterView), name: NSNotification.Name("RecenterCanvasView"), object: nil)

        NotificationCenter.default.addObserver(self, selector: #selector(handleNoteSaved(_:)), name: Notification.Name.chapterNoteSaved, object: nil)
        print("VC: Added observer for chapterNoteSaved")

        NotificationCenter.default.addObserver(self, selector: #selector(handleNoteEdited(_:)), name: Notification.Name.chapterNoteEdited, object: nil)
        print("VC: Added observer for chapterNoteEdited")

        let initialTool = currentTool ?? PKInkingTool(.pen, color: .black, width: PKInkingTool.InkType.pen.defaultWidth)
        self.currentTool = initialTool
        updateToolActivation(tool: initialTool)

        let globalTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleGlobalTap(_:)))
        globalTapGesture.cancelsTouchesInView = false
        view.addGestureRecognizer(globalTapGesture)
        print("VC: Added global tap gesture recognizer for notes.")

        let longPressGesture = UILongPressGestureRecognizer(target: self, action: #selector(handleNoteLongPressDrag(_:)))
        longPressGesture.minimumPressDuration = 0.5
        longPressGesture.delegate = self
        view.addGestureRecognizer(longPressGesture)
        print("VC: Added long press gesture recognizer for notes.")

        resetIdleSyncTimer()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        guard let scrollView = self.scrollView,
              let containerView = self.containerView,
              backgroundTextView != nil else {
            return
        }

        let boundsChanged = !scrollView.bounds.equalTo(lastScrollViewBounds)
        let expectedContentWidth = currentCanvasSize.width * scrollView.zoomScale
        let contentSizeCorrect = abs(scrollView.contentSize.width - expectedContentWidth) < 0.1

        if !boundsChanged && contentSizeCorrect {
             updateOverlayFrame()
             return
        }

        lastScrollViewBounds = scrollView.bounds

        updateContainerAndTileFrames()
        updateBackgroundText()
        adjustScrollOffsetForRTL()
        updateOverlayFrame()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        setupToolPicker()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(performSave), object: nil)

        drawingSaveTimer?.invalidate()

        saveDrawingIfNecessary(immediately: true)

        saveCurrentPositionToCoreData()

        if hasUnsyncedChanges {
            performCloudKitSync()
        }

        idleSyncTimer?.invalidate()
        
        cleanupToolPicker()
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name("RecenterCanvasView"), object: nil)
        NotificationCenter.default.removeObserver(self, name: Notification.Name.chapterNoteSaved, object: nil)
        NotificationCenter.default.removeObserver(self, name: Notification.Name.chapterNoteEdited, object: nil)
        print("VC: Removed observers for note notifications")

        noteImageViews.values.forEach { $0.removeFromSuperview() }
        noteImageViews.removeAll()
        print("VC viewWillDisappear: Removed all note image views.")
    }

    @objc func recenterView() {
        print("VC: Recenter button tapped.")
        guard let scrollView = self.scrollView else { return }

        scrollView.zoomScale = 1.0
        view.setNeedsLayout()
        view.layoutIfNeeded()

        let maxOffsetX = max(0, scrollView.contentSize.width - scrollView.bounds.width)
        let targetOffsetX = currentTextConfig.canvasMovement == .right ? maxOffsetX : 0
        let targetOffset = CGPoint(x: targetOffsetX, y: 0)

        UIView.animate(withDuration: 0.4, delay: 0, options: [.curveEaseInOut], animations: {
            scrollView.contentOffset = targetOffset
        }) { _ in
            self.view.setNeedsLayout()
            self.view.layoutIfNeeded()
            print("VC: Recenter animation completed. Offset: \(scrollView.contentOffset), Scale: \(scrollView.zoomScale)")
        }
    }

    func updateData(bibleName: String, book: String, chapter: Int, allVerses: [Verse], textConfig: TextConfiguration, canvasSize: CGSize, fixedTextWidth: CGFloat) {
        let needsFullReload = (book != currentBook || chapter != currentChapter || bibleName != currentBibleName)
        let needsLayoutUpdate = (canvasSize != currentCanvasSize || fixedTextWidth != currentFixedTextWidth || textConfig != currentTextConfig)

        let oldBibleName = currentBibleName
        let oldBook = currentBook
        let oldChapter = currentChapter

        if needsFullReload {
            print("VC: Full reload needed due to chapter/bible change.")
            saveDrawingIfNecessary(bibleName: oldBibleName, book: oldBook, chapter: oldChapter, immediately: true)
            undoStack = []; myUndoManager.removeAllActions(); needsSave = false

            noteImageViews.values.forEach { $0.removeFromSuperview() }
            noteImageViews.removeAll()
            print("VC UpdateData: Removed all existing note image views during full reload.")

            canvasTiles.forEach { $0.drawing = PKDrawing() }
            overlayCanvas?.drawing = PKDrawing()

            self.currentBibleName = bibleName
            self.currentBook = book
            self.currentChapter = chapter
            self.currentVerses = allVerses.filter { $0.book == book && $0.chapter == chapter }
            self.currentTextConfig = textConfig
            self.currentCanvasSize = canvasSize
            self.currentFixedTextWidth = fixedTextWidth

            scrollView.zoomScale = 1.0
            scrollView.contentOffset = .zero
            updateContainerAndTileFrames()
            updateBackgroundText()
            setupCanvasTiles()
            loadInitialDrawing()
            adjustScrollOffsetForRTL()
            updateOverlayFrame()

            loadAndDisplayNotes()
            print("VC: Full reload completed.")
        } else {

            let oldDrawWithFinger = self.currentTextConfig.drawWithFinger
            let oldCanvasMovement = self.currentTextConfig.canvasMovement

            self.currentBibleName = bibleName
            self.currentBook = book
            self.currentChapter = chapter
            self.currentVerses = allVerses.filter { $0.book == book && $0.chapter == chapter }
            self.currentTextConfig = textConfig
            self.currentCanvasSize = canvasSize
            self.currentFixedTextWidth = fixedTextWidth

            if needsLayoutUpdate {
                let drawWithFingerChanged = oldDrawWithFinger != textConfig.drawWithFinger
                let canvasMovementChanged = oldCanvasMovement != textConfig.canvasMovement

                print("VC: Layout update needed due to config/size change.")
                updateContainerAndTileFrames()
                updateBackgroundText()

                if canvasMovementChanged {
                    adjustScrollOffsetForRTL()
                } else {
                    updateOverlayFrame()
                }

                let showGuidelines = currentTextConfig.guideLines != .none
                let guidelineColor = UIColor.lightGray.withAlphaComponent(0.5)
                let frameInfo = calculateTextFrameInfo()

                for tile in canvasTiles {
                    tile.showGuidelines = showGuidelines
                    tile.drawGuidelines(
                        lineHeight: currentTextConfig.fontSize.size,
                        color: guidelineColor,
                        textConfig: currentTextConfig,
                        textFrameX: frameInfo.textX,
                        textFrameWidth: frameInfo.adjustedWidth,
                        fullCanvasWidth: currentCanvasSize.width
                    )
                }
                print("VC: Explicitly updated guidelines on existing tiles due to config change.")

                print("VC: Layout update completed.")
                
                applyDrawingInputPolicy()

                if drawWithFingerChanged {
                    if textConfig.drawWithFinger {
                        print("VC UpdateData: drawWithFinger enabled, setting up tool picker.")
                        setupToolPicker()
                    } else {
                        print("VC UpdateData: drawWithFinger disabled, refreshing tool picker policy.")
                        setupToolPicker()
                    }
                }

            } else {
                 print("VC: No update needed for \(book) \(chapter)")
            }
        }

        if let tool = currentTool {
             updateToolActivation(tool: tool) // Let updateToolActivation handle picker visibility
        } else {
              print("VC Warning: currentTool is nil after update. Setting default tool.")
              let defaultTool = PKInkingTool(.pen, color: .black, width: PKInkingTool.InkType.pen.defaultWidth)
              self.currentTool = defaultTool
              updateToolActivation(tool: defaultTool)
        }
    }

    func setupScrollView() {
        scrollView = UIScrollView(frame: view.bounds)
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.delegate = self
        scrollView.minimumZoomScale = 1.0
        scrollView.maximumZoomScale = 5.0
        scrollView.backgroundColor = .clear
        scrollView.delaysContentTouches = false
        scrollView.canCancelContentTouches = true
        scrollView.panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        scrollView.pinchGestureRecognizer?.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        
        scrollView.panGestureRecognizer.minimumNumberOfTouches = currentTextConfig.drawWithFinger ? 2 : 1
        print("VC: ScrollView setup - Pan gesture requires \(scrollView.panGestureRecognizer.minimumNumberOfTouches) finger(s)")
        
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.showsVerticalScrollIndicator = false     // ADD: Hide vertical scroll indicator
        scrollView.showsHorizontalScrollIndicator = false   // ADD: Hide horizontal scroll indicator
        view.addSubview(scrollView)
        print("VC: ScrollView setup (contentInsetAdjustmentBehavior = .never, scroll indicators hidden)")
    }

    func setupContainerView() {
        let initialWidth = currentCanvasSize.width
        let initialHeight = currentCanvasSize.height
        containerView = UIView(frame: CGRect(x: 0, y: 0, width: initialWidth, height: initialHeight))
        containerView.backgroundColor = .clear
        containerView.isOpaque = false
        containerView.clipsToBounds = true
        scrollView.addSubview(containerView)
        scrollView.contentSize = CGSize(width: initialWidth, height: initialHeight)
        print("VC: ContainerView setup with initial frame \(containerView.frame)")
    }

    func setupBackgroundText() {
        if (backgroundTextView == nil) {
            backgroundTextView = UITextView()
            backgroundTextView.isEditable = false
            backgroundTextView.isSelectable = true
            backgroundTextView.isScrollEnabled = false
            backgroundTextView.isUserInteractionEnabled = false
            backgroundTextView.backgroundColor = .clear
            containerView?.addSubview(backgroundTextView)
            print("VC: setupBackgroundText - Initialized backgroundTextView")
        }
         updateBackgroundText()
    }

    func setupCanvasTiles() {
        canvasTiles.forEach { $0.removeFromSuperview() }
        canvasTiles = []

        guard currentCanvasSize.height > 0 else {
            print("VC Error: Cannot setup tiles with zero height.")
            return
        }
        let initialTileWidth = currentCanvasSize.width
        let heightForTiling = currentCanvasSize.height
        let numberOfTiles = Int(ceil(max(1, heightForTiling) / tileHeight))
        print("VC SetupTiles LOG: Using height \(heightForTiling) and tileHeight \(tileHeight) to calculate tiles.")
        print("VC SetupTiles LOG: Calculated numberOfTiles = \(numberOfTiles)")
        print("VC: Setting up \(numberOfTiles) tiles for conceptual width \(initialTileWidth)")

        for i in 0..<numberOfTiles {
            let yOffset = CGFloat(i) * tileHeight
            let currentTileActualHeight = max(0, min(tileHeight, currentCanvasSize.height - yOffset))
            guard currentTileActualHeight > 0 else { continue }

            let frame = CGRect(x: 0, y: yOffset, width: initialTileWidth, height: currentTileActualHeight)
            let tile = InteractableTileView(frame: frame)
            tile.drawingDelegate = coordinator

            tile.showGuidelines = currentTextConfig.guideLines != .none
            let frameInfo = calculateTextFrameInfo()
            tile.drawGuidelines(
                lineHeight: currentTextConfig.fontSize.size,
                color: UIColor.lightGray.withAlphaComponent(0.5),
                textConfig: currentTextConfig,
                textFrameX: frameInfo.textX,
                textFrameWidth: frameInfo.adjustedWidth,
                fullCanvasWidth: currentCanvasSize.width
            )

            containerView.addSubview(tile)
            canvasTiles.append(tile)
        }
        print("VC: Added \(canvasTiles.count) tiles with guideline setup.")

        if let tv = backgroundTextView {
            containerView.sendSubviewToBack(tv)
        }
    }

    func setupOverlay() {
        overlayCanvas?.removeFromSuperview()
        overlayCanvas = PKCanvasView(frame: view.bounds)
        overlayCanvas.isOpaque = false
        overlayCanvas.backgroundColor = .clear
        overlayCanvas.isUserInteractionEnabled = true
        
        applyDrawingInputPolicy()
        
        overlayCanvas.gestureRecognizers?.forEach { gesture in
            // Keep disabling scroll view gestures on the overlay
            if gesture != overlayCanvas.drawingGestureRecognizer && (gesture is UIPanGestureRecognizer || gesture is UIPinchGestureRecognizer) {
                 gesture.isEnabled = false
            }
        }
        scrollView.addSubview(overlayCanvas)
        overlayCanvas.layer.zPosition = 10
        print("VC: OverlayCanvas setup initially")
        updateOverlayFrame()
    }

    private func applyDrawingInputPolicy() {
        guard let scrollView = scrollView, let overlayCanvas = overlayCanvas else { return }

        if currentTextConfig.drawWithFinger {
            scrollView.panGestureRecognizer.minimumNumberOfTouches = 2
            overlayCanvas.drawingPolicy = .anyInput
            overlayCanvas.drawingGestureRecognizer.allowedTouchTypes = [
                NSNumber(value: UITouch.TouchType.pencil.rawValue),
                NSNumber(value: UITouch.TouchType.direct.rawValue)
            ]
            print("VC: Drawing policy allows Pencil and finger; scrolling requires 2 fingers.")
        } else {
            scrollView.panGestureRecognizer.minimumNumberOfTouches = 1
            overlayCanvas.drawingPolicy = .pencilOnly
            overlayCanvas.drawingGestureRecognizer.allowedTouchTypes = [
                NSNumber(value: UITouch.TouchType.pencil.rawValue)
            ]
            print("VC: Drawing policy allows Pencil only; scrolling requires 1 finger.")
        }
    }

    func setupToolPicker() {

        guard toolPicker == nil, let window = view.window, overlayCanvas != nil else {
            if toolPicker != nil { print("VC: ToolPicker already setup.") }
            if view.window == nil { print("VC Error: ToolPicker setup failed - no window.") }
            if overlayCanvas == nil { print("VC Error: ToolPicker setup failed - overlayCanvas nil.") }
            return
        }
        print("VC: Setting up ToolPicker for \(currentBook) \(currentChapter)")
        toolPicker = PKToolPicker(); toolPicker.addObserver(self); toolPicker.addObserver(overlayCanvas)
        canvasTiles.forEach { toolPicker.addObserver($0) }
        let activeCanvas = findActiveCanvas() ?? overlayCanvas!
        if !activeCanvas.isFirstResponder { activeCanvas.becomeFirstResponder() }

        let selectedTool = currentTool ?? PKInkingTool(.pen, color: .black, width: PKInkingTool.InkType.pen.defaultWidth)
        toolPicker.selectedTool = selectedTool
        self.currentTool = selectedTool
        activeCanvas.tool = selectedTool

        toolPicker.setVisible(true, forFirstResponder: activeCanvas)
        print("VC: ToolPicker setup complete.")
    }

    private struct TextFrameInfo {
        let textX: CGFloat
        let adjustedWidth: CGFloat
        let frame: CGRect
    }

    private func calculateTextFrameInfo() -> TextFrameInfo {
        let textPadding: CGFloat = 20
        let positioningWidth = currentCanvasSize.width
        let adjustedFixedTextWidth = min(currentFixedTextWidth, max(0, positioningWidth - (2 * textPadding)))
        let textX = currentTextConfig.canvasMovement == .right
            ? max(textPadding, positioningWidth - adjustedFixedTextWidth - textPadding)
            : textPadding
        let textFrame = CGRect(x: textX, y: 0, width: adjustedFixedTextWidth, height: currentCanvasSize.height)
        return TextFrameInfo(textX: textX, adjustedWidth: adjustedFixedTextWidth, frame: textFrame)
    }

    func updateBackgroundText() {
        guard containerView != nil, scrollView != nil else { return }
        guard let backgroundTextView = self.backgroundTextView else {
             print("VC Error: backgroundTextView is nil in updateBackgroundText.")
             setupBackgroundText()
             guard let bgTextView = self.backgroundTextView else { return }
             let frameInfo = calculateTextFrameInfo()
             updateTextViewProperties(textView: bgTextView, frameInfo: frameInfo)
             return
        }
        let frameInfo = calculateTextFrameInfo()
        updateTextViewProperties(textView: backgroundTextView, frameInfo: frameInfo)
    }

    private func updateTextViewProperties(textView: UITextView, frameInfo: TextFrameInfo) {

        if textView.frame != frameInfo.frame {
            textView.frame = frameInfo.frame
        }
        textView.textColor = Color.canvasPrimaryText.toUIColor()
        let uiFont = currentTextConfig.fontFamily.uiFont(withSize: currentTextConfig.fontSize.size)
        if textView.font != uiFont { textView.font = uiFont }

        let finalAttributedString = NSMutableAttributedString()

        let chapterParagraphStyle = NSMutableParagraphStyle()
        chapterParagraphStyle.alignment = currentTextConfig.canvasMovement == .right ? .right : .left
        chapterParagraphStyle.paragraphSpacing = 10

        let chapterAttributes: [NSAttributedString.Key: Any] = [
            .font: uiFont.withSize(uiFont.pointSize + 2),
            .foregroundColor: textView.textColor!,
            .paragraphStyle: chapterParagraphStyle
        ]
        let chapterString = NSAttributedString(string: "\(currentChapter)\n", attributes: chapterAttributes)
        finalAttributedString.append(chapterString)

        let verseParagraphStyle = NSMutableParagraphStyle()
        verseParagraphStyle.alignment = currentTextConfig.canvasMovement == .right ? .right : .left
        verseParagraphStyle.lineSpacing = 5
        verseParagraphStyle.paragraphSpacing = 8

        for verse in currentVerses {
            let versePrefix = currentTextConfig.showVerseNumbers ? "\(verse.verseNumber). " : ""

            let verseTextAttributedString = RedLetterVerses.processRedLetterText(verse: verse, useRedLetter: currentTextConfig.redLetterText)

            let combinedVerse = NSMutableAttributedString(string: versePrefix)
            combinedVerse.append(verseTextAttributedString)

            let range = NSRange(location: 0, length: combinedVerse.length)
            combinedVerse.addAttribute(.font, value: uiFont, range: range)
            combinedVerse.addAttribute(.paragraphStyle, value: verseParagraphStyle, range: range)

            if let defaultColor = textView.textColor {
                 combinedVerse.addAttribute(.foregroundColor, value: defaultColor, range: NSRange(location: 0, length: versePrefix.count))
            }

            finalAttributedString.append(combinedVerse)
            finalAttributedString.append(NSAttributedString(string: "\n"))
        }

        textView.attributedText = finalAttributedString

        containerView?.sendSubviewToBack(textView)
    }

    func updateContainerAndTileFrames() {
        guard containerView != nil, scrollView != nil else {
             print("VC Warning: Skipping updateContainerAndTileFrames - views not ready.")
             return
        }

        guard view.bounds.width > 0 else {
            print("VC Layout LOG: Skipping updateContainerAndTileFrames - view bounds width is zero.")
            return
        }

        let scale = scrollView.zoomScale
        let useFullWidth = currentTextConfig.canvasMovement != .free || scale > 1.001
        let scaledWidth = useFullWidth ? (currentCanvasSize.width * scale) : (view.bounds.width * scale)
        let scaledHeight = currentCanvasSize.height * scale
        let scaledSize = CGSize(width: scaledWidth, height: scaledHeight)

        if containerView.frame.size != scaledSize {
             containerView.frame = CGRect(origin: .zero, size: scaledSize)
             print("VC Layout LOG: Updated container frame to \(containerView.frame) (UseFullWidth: \(useFullWidth))")
        }

        if scrollView.contentSize != scaledSize {
            scrollView.contentSize = scaledSize
            print("VC Layout LOG: Updated contentSize to \(scrollView.contentSize) (UseFullWidth: \(useFullWidth))")
        }

        for (index, tile) in canvasTiles.enumerated() {
            let tileBaseY = CGFloat(index) * tileHeight
            let tileBaseHeight = max(0, min(tileHeight, currentCanvasSize.height - tileBaseY))
            guard tileBaseHeight > 0 else { continue }

            let scaledYOffset = tileBaseY * scale
            let scaledTileHeight = tileBaseHeight * scale
            let frame = CGRect(x: 0, y: scaledYOffset, width: scaledWidth, height: scaledTileHeight)

            if tile.frame != frame {
                tile.frame = frame
                print("VC Layout LOG: Updated Tile \(index) frame to \(frame)")
                let frameInfo = calculateTextFrameInfo()
                tile.drawGuidelines(
                    lineHeight: currentTextConfig.fontSize.size,
                    color: UIColor.lightGray.withAlphaComponent(0.5),
                    textConfig: currentTextConfig,
                    textFrameX: frameInfo.textX,
                    textFrameWidth: frameInfo.adjustedWidth,
                    fullCanvasWidth: currentCanvasSize.width
                 )
             }
         }
         print("VC Layout LOG: Container/Tile frames updated.")
    }

    private func adjustScrollOffsetForRTL() {
        guard let scrollView = self.scrollView,
              scrollView.bounds.width > 0,
              scrollView.contentSize.width >= scrollView.bounds.width else {
            if let sv = self.scrollView, sv.contentOffset.x != 0 {
                print("VC AdjustOffset: Content narrower than bounds. Forcing offset to 0.")
                sv.setContentOffset(CGPoint(x: 0, y: sv.contentOffset.y), animated: false)
                updateOverlayFrame()
            } else if self.scrollView != nil {
                 updateOverlayFrame()
            } else {
                 print("VC AdjustOffset: Guards failed (scrollView nil or bounds invalid).")
            }
            return
        }

        let targetOffsetX: CGFloat
        let currentOffsetX = scrollView.contentOffset.x
        let maxOffsetX = max(0, scrollView.contentSize.width - scrollView.bounds.width)

        switch currentTextConfig.canvasMovement {
        case .left:
            targetOffsetX = 0
            print("VC AdjustOffset: Applying .left alignment. Target X: \(targetOffsetX)")
        case .right:
            targetOffsetX = maxOffsetX
            print("VC AdjustOffset: Applying .right alignment. Target X: \(targetOffsetX) (Max: \(maxOffsetX))")
        case .free:
            print("VC AdjustOffset: Applying .free alignment. No change to offset: \(currentOffsetX)")
            updateOverlayFrame()
            print("VC AdjustOffset: Applying .free alignment. No change to offset: \(currentOffsetX)")
            updateOverlayFrame()
            return
        }

        let offsetDifference = abs(currentOffsetX - targetOffsetX)
        let adjustmentThreshold: CGFloat = 1.0

        if offsetDifference > adjustmentThreshold {
            print("VC AdjustOffset: Setting offset from \(String(format: "%.1f", currentOffsetX)) to \(String(format: "%.1f", targetOffsetX)) for \(currentTextConfig.canvasMovement) alignment.")
            scrollView.setContentOffset(CGPoint(x: targetOffsetX, y: scrollView.contentOffset.y), animated: false)
            updateOverlayFrame()
        } else {
             print("VC AdjustOffset: Offset \(String(format: "%.1f", currentOffsetX)) already close to target \(String(format: "%.1f", targetOffsetX)) for \(currentTextConfig.canvasMovement). No change.")
             updateOverlayFrame()
        }
    }

    func loadInitialDrawing() {
        print("VC: Loading initial drawing for \(currentBibleName) \(currentBook) \(currentChapter)")
        guard let nm = noteManager else {
            print("VC Error: NoteManager is nil in loadInitialDrawing.")
            return
        }

        canvasTiles.forEach { $0.drawing = PKDrawing() }
        overlayCanvas.drawing = PKDrawing()

        let drawing = nm.loadDrawing(bibleName: currentBibleName, book: currentBook, chapter: currentChapter) ?? PKDrawing()
        print("VC: Loaded drawing from Core Data with \(drawing.strokes.count) strokes.")
        distributeDrawingToTiles(drawing)
        overlayCanvas.drawing = PKDrawing(); needsSave = false; undoStack = []; myUndoManager.removeAllActions()
    }

    func distributeDrawingToTiles(_ drawing: PKDrawing) {
        canvasTiles.forEach { $0.drawing = PKDrawing() }; guard !canvasTiles.isEmpty else { return }
        var strokesByTile: [Int: [PKStroke]] = [:]; var undistributedStrokesCount = 0
        print("VC Distribute LOG: Starting distribution for \(drawing.strokes.count) strokes. Total content height: \(currentCanvasSize.height), Tile height: \(tileHeight), Num tiles: \(canvasTiles.count)")
        for (strokeIndex, stroke) in drawing.strokes.enumerated() {
             let sb = stroke.renderBounds
             let si = Int(floor(sb.minY / tileHeight))
             let ei = Int(floor(sb.maxY / tileHeight))
             let vsi = max(0, si)
             let vei = min(canvasTiles.count - 1, ei)
             var dist = false

             print("VC Distribute LOG [Stroke \(strokeIndex)]: Bounds=\(sb), Raw Indices=(\(si)...\(ei)), Valid Indices=(\(vsi)...\(vei))")

             if vsi <= vei {
                 for ti in vsi...vei {
                     guard ti < canvasTiles.count else {
                         print("VC Distribute LOG [Stroke \(strokeIndex)]: Error - Tile index \(ti) out of bounds (\(canvasTiles.count) tiles). Skipping.")
                         continue
                     }
                     let ty = CGFloat(ti) * tileHeight
                     let th = max(0, min(tileHeight, currentCanvasSize.height - ty))
                     let te = ty + th

                     if max(sb.minY, ty) < min(sb.maxY, te) {
                         var ts = stroke
                         ts.transform = stroke.transform.concatenating(CGAffineTransform(translationX: 0, y: -ty))
                         strokesByTile[ti, default: []].append(ts)
                         dist = true
                         print("VC Distribute LOG [Stroke \(strokeIndex)]: Assigned to Tile \(ti) (Y: \(ty) - \(te))")
                     } else {
                          print("VC Distribute LOG [Stroke \(strokeIndex)]: No overlap with Tile \(ti) (Y: \(ty) - \(te))")
                     }
                 }
             } else {
                  print("VC Distribute LOG [Stroke \(strokeIndex)]: Invalid index range (vsi > vei). Skipping tile loop.")
             }

             if !dist {
                 undistributedStrokesCount += 1
                 print("VC Distribute LOG [Stroke \(strokeIndex)]: FAILED TO DISTRIBUTE.")
             }
        }
        if undistributedStrokesCount > 0 { print("VC Warning: \(undistributedStrokesCount) strokes could not be distributed.") }
        for (index, strokes) in strokesByTile { if index < canvasTiles.count { canvasTiles[index].drawing = PKDrawing(strokes: strokes) } }
        print("VC: Finished distributing loaded drawing to \(strokesByTile.count) tiles.")
    }
    func collectDrawingFromTiles() -> PKDrawing {
        var combinedStrokes: [PKStroke] = []
        for (index, tile) in canvasTiles.enumerated() {
            let ty = CGFloat(index) * tileHeight
            for var stroke in tile.drawing.strokes {
                stroke.transform = stroke.transform.concatenating(CGAffineTransform(translationX: 0, y: ty))
                combinedStrokes.append(stroke)
            }
        }
        combinedStrokes.append(contentsOf: overlayCanvas?.drawing.strokes ?? [])
        return PKDrawing(strokes: combinedStrokes)
    }

    func saveDrawingIfNecessary(bibleName: String? = nil, book: String? = nil, chapter: Int? = nil, immediately: Bool = false) {
        let effectiveBibleName = bibleName ?? self.currentBibleName
        let effectiveBook = book ?? self.currentBook
        let effectiveChapter = chapter ?? self.currentChapter

        guard (needsSave || immediately), let nm = noteManager else { return }

        if isSavingDrawing {
            saveRequestedDuringInFlightSave = true
            return
        }

        drawingSaveTimer?.invalidate()
        isSavingDrawing = true
        needsSave = false

        print("VC: Saving drawing for \(effectiveBibleName) \(effectiveBook) \(effectiveChapter) (Immediately: \(immediately))")
        let combinedDrawing = self.collectDrawingFromTiles()

        nm.saveDrawing(combinedDrawing, bibleName: effectiveBibleName, book: effectiveBook, chapter: effectiveChapter) { [weak self] saved in
            guard let self = self else { return }
            self.isSavingDrawing = false
            if saved {
                print("VC: Drawing save completed for \(effectiveBibleName) \(effectiveBook) \(effectiveChapter).")
            } else {
                self.needsSave = true
                self.resetDrawingSaveTimer()
            }

            if self.saveRequestedDuringInFlightSave || self.needsSave {
                self.saveRequestedDuringInFlightSave = false
                self.saveDrawingIfNecessary(immediately: immediately)
            }
        }
    }

    func markDrawingChanged() {
        needsSave = true
        hasUnsyncedChanges = true
        print("VC: Marked drawing as changed.")
        resetDrawingSaveTimer()
    }
    @objc func performSave() { saveDrawingIfNecessary() }

    // MARK: - Drawing Save Timer
    
    private func resetDrawingSaveTimer() {
        drawingSaveTimer?.invalidate() // Cancel existing timer
        drawingSaveTimer = Timer.scheduledTimer(withTimeInterval: drawingSaveInterval, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            print("⏰ Drawing Save Timer Fired: Saving drawing to Core Data...")

            self.saveDrawingIfNecessary(immediately: true)

        }

    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { return containerView }
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        print("VC: scrollViewDidZoom - Scale: \(String(format: "%.2f", scrollView.zoomScale))")
        guard view.bounds.width > 0 else {
            print("VC Zoom LOG: Skipping zoom update - view bounds width is zero.")
            return
        }

        let scale = scrollView.zoomScale
        let useFullWidth = currentTextConfig.canvasMovement != .free || scale > 1.001
        let scaledWidth = useFullWidth ? (currentCanvasSize.width * scale) : (view.bounds.width * scale)
        let scaledHeight = currentCanvasSize.height * scale
        let scaledSize = CGSize(width: scaledWidth, height: scaledHeight)

        if containerView.frame.size != scaledSize {
             containerView.frame = CGRect(origin: .zero, size: scaledSize)
             print("VC Zoom LOG: Updated container frame to \(containerView.frame) (UseFullWidth: \(useFullWidth))")
        }
        if scrollView.contentSize != scaledSize {
             scrollView.contentSize = scaledSize
             print("VC Zoom LOG: Updated contentSize to \(scrollView.contentSize) (UseFullWidth: \(useFullWidth))")
        }
        updateOverlayFrame()
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateOverlayFrame()
    }

    func updateOverlayFrame() { guard overlayCanvas != nil, scrollView != nil else { return }; let of = CGRect(origin: scrollView.contentOffset, size: scrollView.bounds.size); if overlayCanvas.frame != of { CATransaction.begin(); CATransaction.setDisableActions(true); overlayCanvas.frame = of; CATransaction.commit() } }

    func findActiveCanvas() -> PKCanvasView? { if overlayCanvas?.isUserInteractionEnabled ?? false { return overlayCanvas }; return canvasTiles.first { $0.isUserInteractionEnabled } }
    private func updateToolActivation(tool: PKTool) { if tool is PKEraserTool || tool is PKLassoTool { activateAllTiles(tool: tool) } else { activateOverlayCanvas(tool: tool) }; self.currentTool = tool }
    func activateOverlayCanvas(tool: PKTool) {
        guard overlayCanvas != nil else { return }
        
        // Reset tiles to pencil-only interaction when overlay is active
        canvasTiles.forEach { t in
            if t.isUserInteractionEnabled { t.isUserInteractionEnabled = false }
            if t.isFirstResponder { t.resignFirstResponder() }
            // Ensure tiles are reset to pencilOnly when overlay is active
            t.drawingPolicy = .pencilOnly
            t.drawingGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        }
        
        if !overlayCanvas.isUserInteractionEnabled { overlayCanvas.isUserInteractionEnabled = true }
        overlayCanvas.tool = tool
        
        // Adjust overlay drawing policy based on device/setting
        if UIDevice.current.userInterfaceIdiom == .phone && currentTextConfig.drawWithFinger {
            overlayCanvas.drawingPolicy = .anyInput
            overlayCanvas.drawingGestureRecognizer.allowedTouchTypes = [
                NSNumber(value: UITouch.TouchType.pencil.rawValue),
                NSNumber(value: UITouch.TouchType.direct.rawValue)
            ]
        } else {
            overlayCanvas.drawingPolicy = .pencilOnly
            overlayCanvas.drawingGestureRecognizer.allowedTouchTypes = [
                NSNumber(value: UITouch.TouchType.pencil.rawValue)
            ]
        }

        if !overlayCanvas.drawingGestureRecognizer.isEnabled { overlayCanvas.drawingGestureRecognizer.isEnabled = true }
        if !overlayCanvas.isFirstResponder { overlayCanvas.becomeFirstResponder() }
        if let p = toolPicker {
            let shouldShow = UIDevice.current.userInterfaceIdiom == .pad || currentTextConfig.drawWithFinger
            p.setVisible(shouldShow, forFirstResponder: overlayCanvas)
        }
    }

    func activateAllTiles(tool: PKTool) {
        guard overlayCanvas != nil, !canvasTiles.isEmpty else { return }
        
        if overlayCanvas.isUserInteractionEnabled { overlayCanvas.isUserInteractionEnabled = false }
        if overlayCanvas.drawingGestureRecognizer.isEnabled { overlayCanvas.drawingGestureRecognizer.isEnabled = false }
        if overlayCanvas.isFirstResponder { overlayCanvas.resignFirstResponder() }
        
        var first: PKCanvasView? = nil
        canvasTiles.forEach { t in
            if !t.isUserInteractionEnabled { t.isUserInteractionEnabled = true }
            t.tool = tool
            
            // Adjust tile drawing policy for eraser/lasso based on device/setting
            if UIDevice.current.userInterfaceIdiom == .phone && currentTextConfig.drawWithFinger {
                t.drawingPolicy = .anyInput // Allow finger interaction for eraser/lasso on iPhone
                t.drawingGestureRecognizer.allowedTouchTypes = [
                    NSNumber(value: UITouch.TouchType.pencil.rawValue),
                    NSNumber(value: UITouch.TouchType.direct.rawValue) // Allow finger
                ]
            } else {
                t.drawingPolicy = .pencilOnly // Default to pencilOnly for iPad or when finger draw is off
                t.drawingGestureRecognizer.allowedTouchTypes = [
                    NSNumber(value: UITouch.TouchType.pencil.rawValue)
                ]
            }

            if first == nil { first = t }
        }
        
        if let target = first {
            if !target.isFirstResponder { target.becomeFirstResponder() }
            if let p = toolPicker {
                let shouldShow = UIDevice.current.userInterfaceIdiom == .pad || currentTextConfig.drawWithFinger
                p.setVisible(shouldShow, forFirstResponder: target)
            }
        } else {
            print("VC Warn: No tile to make responder.")
        }
    }
    private func cleanupToolPicker() { guard let p = toolPicker else { return }; if let ac = findActiveCanvas() { p.setVisible(false, forFirstResponder: ac); if ac.isFirstResponder { ac.resignFirstResponder() } }; p.removeObserver(self); if overlayCanvas != nil { p.removeObserver(overlayCanvas) }; canvasTiles.forEach { p.removeObserver($0) }; toolPicker = nil; print("VC: ToolPicker cleaned up.") }

    func toolPickerSelectedToolDidChange(_ toolPicker: PKToolPicker) { let st = toolPicker.selectedTool ?? PKInkingTool(.pen, color: .black); let changed = (currentTool == nil) || (type(of: st) != type(of: currentTool!)); if changed { updateToolActivation(tool: st) } else { if let ac = findActiveCanvas() { ac.tool = st }; self.currentTool = st } }
    func toolPickerVisibilityDidChange(_ toolPicker: PKToolPicker) { if toolPicker.isVisible { if let ac = findActiveCanvas() { if !ac.isFirstResponder { ac.becomeFirstResponder() } } else { print("VC Warn: No active canvas on picker visible."); if overlayCanvas != nil, !overlayCanvas.isFirstResponder { overlayCanvas.becomeFirstResponder(); toolPicker.setVisible(true, forFirstResponder: overlayCanvas) } } } }

    @objc func handleUndoGesture(_ sender: UITapGestureRecognizer) {if sender.state == .ended { print("VC: Undo gesture"); undoLastAction() } }
    func undoLastAction() { guard let lg = undoStack.popLast() else { print("VC: Undo stack empty."); return }; print("VC: Undoing \(lg.entries.count) strokes."); myUndoManager.registerUndo(withTarget: self) { $0.redoLastAction(lg) }; myUndoManager.setActionName("Undo Ink"); DispatchQueue.main.async { for e in lg.entries { if let i = e.tile.drawing.strokes.firstIndex(where: { strokesAreEqual($0, e.stroke) }) { e.tile.drawing.strokes.remove(at: i) } else { print("VC Warn: Undo stroke not found.") } } }; markDrawingChanged() }
    func redoLastAction(_ group: UndoGroup) { print("VC: Redoing \(group.entries.count) strokes."); undoStack.append(group); myUndoManager.registerUndo(withTarget: self) { $0.undoLastAction() }; myUndoManager.setActionName("Redo Ink"); DispatchQueue.main.async { for e in group.entries { if !e.tile.drawing.strokes.contains(where: { strokesAreEqual($0, e.stroke) }) { e.tile.drawing.strokes.append(e.stroke) } else { print("VC Warn: Redo stroke already found.") } } }; markDrawingChanged() }

    // MARK: - UIGestureRecognizerDelegate
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if (gestureRecognizer is UILongPressGestureRecognizer) {
            return true
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer is UILongPressGestureRecognizer && otherGestureRecognizer == overlayCanvas?.drawingGestureRecognizer {
            return true
        }
        if otherGestureRecognizer is UILongPressGestureRecognizer && gestureRecognizer == overlayCanvas?.drawingGestureRecognizer {
            return true
        }
        return false
    }

    // MARK: - Note Loading (Core Data)
    func loadAndDisplayNotes() {
        guard let context = viewContext else {
            print("VC Error: Core Data context unavailable for loading notes.")
            return
        }
        print("VC: Loading notes from Core Data for \(currentBibleName) \(currentBook) \(currentChapter)")

        context.perform { // Fetch on the context's queue
            let fetchRequest: NSFetchRequest<TextNote> = TextNote.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "bibleName == %@ AND book == %@ AND chapter == %lld",
                                                 self.currentBibleName, self.currentBook, Int64(self.currentChapter))

            do {
                let notes = try context.fetch(fetchRequest)
                print("   Found \(notes.count) notes in Core Data.")
                DispatchQueue.main.async { // Update UI on main thread
                    self.noteImageViews.values.forEach { $0.removeFromSuperview() } // Clear existing visuals
                    self.noteImageViews.removeAll()
                    for note in notes {
                        if let id = note.id?.uuidString, let text = note.text {
                            self.addNoteImageToCanvas(noteID: id, text: text, position: CGPoint(x: note.positionX, y: note.positionY))
                        }
                    }
                }
            } catch {
                print("❌ CoreData: Error fetching notes: \(error)")
            }
        }
    }


    private func saveCurrentPositionToCoreData() {
        print("💾 CoreData: Saving position for \(currentBibleName): \(currentBook) \(currentChapter)")
        guard let context = viewContext else {
            print("💾 CoreData ERROR: No context available to save position")
            return
        }

        context.perform {
            let fetchRequest: NSFetchRequest<BibleSettings> = BibleSettings.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "bibleName == %@", self.currentBibleName)
            
            do {
                let results = try context.fetch(fetchRequest)
                let settings: BibleSettings
                
                if let existingSettings = results.first {
                    settings = existingSettings
                } else {

                    settings = BibleSettings(context: context)
                    settings.bibleName = self.currentBibleName

                    settings.canvasMovementRaw = "\"left\""
                    settings.fontFamilyRaw = "\"Georgia\""
                    settings.fontSizeRaw = 6
                    settings.coverIndex = 0
                    settings.translationCode = "BBE"
                }

                settings.lastViewedBook = self.currentBook
                settings.lastViewedChapter = Int64(self.currentChapter)
                
                try context.save()

            } catch {
                print("💾 CoreData ERROR: Failed to save position: \(error)")
            }
        }
    }
    
    // MARK: - Idle Timer Management
    
    private func resetIdleSyncTimer() {
        idleSyncTimer?.invalidate() // Cancel existing timer
        idleSyncTimer = Timer.scheduledTimer(withTimeInterval: idleSyncInterval, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            print("⏰ Idle Timer Fired: Triggering CloudKit Sync...")

            PersistenceController.shared.triggerCloudKitSync { error in
                if let error = error { print("⏰ Idle Sync Error: \(error)") }
                else { print("⏰ Idle Sync Successful") }
            }
        }

    }

    // MARK: - PKCanvasViewDelegate Methods for Idle Timer

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        resetIdleSyncTimer()
    }
    
    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        resetIdleSyncTimer()
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        resetIdleSyncTimer()
    }
    
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        resetIdleSyncTimer()
    }
}
