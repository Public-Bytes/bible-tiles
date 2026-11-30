import SwiftUI
import PencilKit

private let debugMode = false

// MARK: - ContentSizePreferenceKey
struct ContentSizePreferenceKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        value.width = max(value.width, next.width)
        value.height = max(value.height, next.height)
    }
}

// MARK: - ZoomableScrollView
struct ZoomableScrollView<Content: View>: UIViewRepresentable {
    var content: Content
    var minimumZoomScale: CGFloat = 1.0
    var maximumZoomScale: CGFloat = 5.0
    var initialOffset: CGPoint = .zero
    
    init(minimumZoomScale: CGFloat = 1.0, maximumZoomScale: CGFloat = 5.0, initialOffset: CGPoint = .zero, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.minimumZoomScale = minimumZoomScale
        self.maximumZoomScale = maximumZoomScale
        self.initialOffset = initialOffset
    }
    
    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.delegate = context.coordinator
        scrollView.minimumZoomScale = minimumZoomScale
        scrollView.maximumZoomScale = maximumZoomScale
        scrollView.bouncesZoom = true
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.backgroundColor = .clear
        
        let hostedView = context.coordinator.hostingController.view!
        hostedView.backgroundColor = .clear
        hostedView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(hostedView)
        
        NSLayoutConstraint.activate([
            hostedView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            hostedView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            hostedView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            hostedView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            hostedView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])
        
        scrollView.contentOffset = initialOffset
        scrollView.panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        return scrollView
    }
    
    func updateUIView(_ uiView: UIScrollView, context: Context) {
        context.coordinator.hostingController.rootView = content
        let hostedView = context.coordinator.hostingController.view!
        
        let contentSize = hostedView.sizeThatFits(CGSize(width: uiView.frame.width, height: .greatestFiniteMagnitude))
        uiView.contentSize = contentSize
        
        if uiView.contentOffset != initialOffset {
            uiView.contentOffset = initialOffset
            print("🔄 ZoomableScrollView: Updated contentOffset to \(initialOffset)")
        }
        
        uiView.setNeedsLayout()
        uiView.layoutIfNeeded()
    }
    func makeCoordinator() -> Coordinator {
        Coordinator(hostingController: UIHostingController(rootView: content))
    }
    
    class Coordinator: NSObject, UIScrollViewDelegate {
        var hostingController: UIHostingController<Content>
        
        init(hostingController: UIHostingController<Content>) {
            self.hostingController = hostingController
            super.init()
            hostingController.view.backgroundColor = .clear
        }
        
        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            hostingController.view
        }
        
        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            scrollView.panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        }
    }
}

// MARK: - UnifiedDrawingView
struct UnifiedDrawingView: UIViewRepresentable {
    @Binding var drawing: PKDrawing
    var contentHeight: CGFloat
    var onDrawingBegan: (() -> Void)?
    var onDrawingEnded: (() -> Void)?
    
    private let tileHeight: CGFloat = 4000
    
    func makeUIView(context: Context) -> UIView {
        if debugMode {
            print("📏 UnifiedDrawingView: Requested contentHeight = \(contentHeight)")
            print("📏 UnifiedDrawingView: Tiling threshold = \(tileHeight)")
        }
        
        if contentHeight > tileHeight {
            let tilesNeeded = Int(ceil(contentHeight / tileHeight))
            if debugMode { print("📏 UnifiedDrawingView: Using Tiled Mode - Creating \(tilesNeeded) tiles") }
            let tiledView = TiledDrawingView(frame: .zero, tileHeight: tileHeight, contentHeight: contentHeight)
            tiledView.delegate = context.coordinator
            tiledView.onDrawingBegan = onDrawingBegan
            tiledView.onDrawingEnded = onDrawingEnded
            tiledView.setDrawing(drawing)
            return tiledView
        } else {
            if debugMode { print("🖼 UnifiedDrawingView: Using Single Canvas Mode - Content height is \(contentHeight)") }
            let canvas = PKCanvasView()
            canvas.backgroundColor = .clear
            canvas.drawingPolicy = .pencilOnly
            canvas.delegate = context.coordinator
            canvas.drawing = drawing
            return canvas
        }
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if let tiledView = uiView as? TiledDrawingView {
            if tiledView.getDrawing() != drawing {
                if debugMode { print("🔄 UnifiedDrawingView: Updating drawing in Tiled View") }
                tiledView.setDrawing(drawing)
            }
        } else if let canvas = uiView as? PKCanvasView {
            if canvas.drawing != drawing {
                if debugMode { print("🔄 UnifiedDrawingView: Updating drawing in Single Canvas") }
                canvas.drawing = drawing
            }
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, PKCanvasViewDelegate {
        var parent: UnifiedDrawingView
        private var lastUpdateTime: DispatchTime = .now()

        init(_ parent: UnifiedDrawingView) {
            self.parent = parent
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            if debugMode { print("✏️ UnifiedDrawingView.Coordinator: canvasViewDrawingDidChange - Strokes: \(canvasView.drawing.strokes.count)") }
            parent.drawing = canvasView.drawing
            parent.onDrawingBegan?()
            let currentTime = DispatchTime.now()
            lastUpdateTime = currentTime

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                guard let self = self else { return }
                if self.lastUpdateTime == currentTime {
                    if debugMode { print("✅ UnifiedDrawingView.Coordinator: onDrawingEnded") }
                    self.parent.onDrawingEnded?()
                }
            }
        }
    }
}

// MARK: - TiledDrawingView
class TiledDrawingView: UIView, PKCanvasViewDelegate {
    let tileHeight: CGFloat
    let contentHeight: CGFloat
    
    var onDrawingBegan: (() -> Void)?
    var onDrawingEnded: (() -> Void)?

    private var overlayCanvas: PKCanvasView!
    private var tileCanvases: [PKCanvasView] = []
    private var isClearing: Bool = false
    weak var delegate: PKCanvasViewDelegate?

    private var scrollViewObservation: NSKeyValueObservation?
    private var zoomScaleObservation: NSKeyValueObservation?
    
    init(frame: CGRect, tileHeight: CGFloat, contentHeight: CGFloat) {
        self.tileHeight = tileHeight
        self.contentHeight = contentHeight
        super.init(frame: frame)
        if debugMode { print("🏗 TiledDrawingView: Initializing with tileHeight=\(tileHeight), contentHeight=\(contentHeight)") }
        setupTiles()
        setupOverlay()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupTiles() {
        let numberOfTiles = Int(ceil(contentHeight / tileHeight))
        if debugMode { print("🧩 TiledDrawingView: Creating \(numberOfTiles) tile(s)") }
        for _ in 0..<numberOfTiles {
            let canvas = PKCanvasView()
            canvas.backgroundColor = .clear
            canvas.drawingPolicy = .pencilOnly
            canvas.isUserInteractionEnabled = false
            tileCanvases.append(canvas)
            addSubview(canvas)
        }
    }
    
    private func setupOverlay() {
        overlayCanvas = PKCanvasView()
        overlayCanvas.backgroundColor = .clear
        overlayCanvas.drawingPolicy = .pencilOnly
        overlayCanvas.isUserInteractionEnabled = true
        overlayCanvas.delegate = self
        
        if let gesture = overlayCanvas.gestureRecognizers?.first(where: { $0 is UIPanGestureRecognizer }) as? UIPanGestureRecognizer {
            gesture.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        }
        addSubview(overlayCanvas)
        if debugMode { print("🧩 TiledDrawingView: Created overlay canvas") }
    }
    
    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        if let scrollView = findEnclosingScrollView() {
            scrollViewObservation = scrollView.observe(\.contentOffset, options: [.new]) { [weak self] scrollView, change in
                guard let self = self, let newOffset = change.newValue else { return }
                self.updateOverlayFrame(scrollView: scrollView, offset: newOffset)
            }
            zoomScaleObservation = scrollView.observe(\.zoomScale, options: [.new]) { [weak self] scrollView, change in
                guard let self = self, let _ = change.newValue else { return }
                self.updateOverlayFrame(scrollView: scrollView, offset: scrollView.contentOffset)
            }
        }
    }
    
    override func willMove(toSuperview newSuperview: UIView?) {
        if newSuperview == nil {
            scrollViewObservation?.invalidate()
            zoomScaleObservation?.invalidate()
            scrollViewObservation = nil
            zoomScaleObservation = nil
        }
        super.willMove(toSuperview: newSuperview)
    }
    
    private func findEnclosingScrollView() -> UIScrollView? {
        var view = self.superview
        while view != nil {
            if let scrollView = view as? UIScrollView {
                return scrollView
            }
            view = view?.superview
        }
        return nil
    }
    
    private func updateOverlayFrame(scrollView: UIScrollView, offset: CGPoint) {
        let scale = scrollView.zoomScale
        let visibleFrame = CGRect(
            x: offset.x / scale,
            y: offset.y / scale,
            width: scrollView.bounds.width / scale,
            height: scrollView.bounds.height / scale
        )
        let convertedFrame = self.convert(visibleFrame, from: scrollView)
        DispatchQueue.main.async {
            self.overlayCanvas.frame = convertedFrame
            self.setNeedsLayout()
            if debugMode { print("📏 TiledDrawingView: Overlay frame updated to \(convertedFrame) at scale \(scale)") }
        }
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        for (index, canvas) in tileCanvases.enumerated() {
            let yPosition = CGFloat(index) * tileHeight
            canvas.frame = CGRect(x: 0, y: yPosition, width: width, height: tileHeight)
        }
        if overlayCanvas.frame == .zero {
            overlayCanvas.frame = bounds
        }
    }
    
    func setDrawing(_ drawing: PKDrawing) {
        for tile in tileCanvases {
            tile.drawing = drawing
        }
    }
    
    func getDrawing() -> PKDrawing {
        var combinedDrawing = PKDrawing()
        for tile in tileCanvases {
            combinedDrawing.strokes.append(contentsOf: tile.drawing.strokes)
        }
        return combinedDrawing
    }
    
    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard !isClearing, let scrollView = findEnclosingScrollView() else { return }
        let drawing = canvasView.drawing
        let scale = scrollView.zoomScale
        let offset = scrollView.contentOffset

        var tileDrawings: [Int: PKDrawing] = [:]

        for stroke in drawing.strokes {
            let absoluteStrokeBounds = stroke.renderBounds
                .offsetBy(dx: overlayCanvas.frame.origin.x, dy: overlayCanvas.frame.origin.y)
                .applying(CGAffineTransform(scaleX: 1/scale, y: 1/scale))
                .offsetBy(dx: offset.x/scale, dy: offset.y/scale)

            let startTileIndex = Int(floor(absoluteStrokeBounds.minY / tileHeight))
            let endTileIndex = Int(floor(absoluteStrokeBounds.maxY / tileHeight))
            let validStartIndex = max(0, min(startTileIndex, tileCanvases.count - 1))
            let validEndIndex = max(0, min(endTileIndex, tileCanvases.count - 1))

            for tileIndex in validStartIndex...validEndIndex {
                let tile = tileCanvases[tileIndex]
                let tileOrigin = CGPoint(x: 0, y: CGFloat(tileIndex) * tileHeight)

                var transformedStroke = stroke
                let transform = CGAffineTransform(scaleX: 1/scale, y: 1/scale)
                    .concatenating(CGAffineTransform(translationX: offset.x/scale + overlayCanvas.frame.origin.x - tileOrigin.x,
                                                    y: offset.y/scale + overlayCanvas.frame.origin.y - tileOrigin.y))
                transformedStroke.transform = transform

                if tileDrawings[tileIndex] == nil {
                    tileDrawings[tileIndex] = tile.drawing
                }
                tileDrawings[tileIndex]?.strokes.append(transformedStroke)
            }
        }

        for (index, tileDrawing) in tileDrawings {
            if index < tileCanvases.count {
                tileCanvases[index].drawing = tileDrawing
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) {
            self.isClearing = true
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.overlayCanvas.drawing = PKDrawing()
            CATransaction.commit()
            self.isClearing = false
            if debugMode { print("🧹 TiledDrawingView: Overlay canvas cleared") }
        }

        delegate?.canvasViewDrawingDidChange?(canvasView)
    }
}
