import SwiftUI
import PencilKit


struct UndoEntry { let tile: InteractableTileView; let stroke: PKStroke }
struct UndoGroup { let entries: [UndoEntry] }

class DrawingCoordinator: NSObject, PKCanvasViewDelegate {
    weak var viewController: SimpleCanvasHostingViewController?
    private var lastStrokeCountByOverlay: Int = 0
    private var isProcessingDrawingChange = false
    
    init(viewController: SimpleCanvasHostingViewController) {
        self.viewController = viewController
        super.init()
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard !isProcessingDrawingChange, let vc = viewController else { return }
        guard canvasView == vc.overlayCanvas else { return }
        guard let currentTool = vc.currentTool, let overlay = vc.overlayCanvas else {
            print("DrawCoord: Ignore (tool/overlay nil)")
            return
        }
        
        let currentStrokes = overlay.drawing.strokes
        isProcessingDrawingChange = true

        if currentTool is PKInkingTool {
            let processedStrokeCount = lastStrokeCountByOverlay

            if currentStrokes.count > processedStrokeCount {
                let newStrokes = Array(currentStrokes.suffix(currentStrokes.count - processedStrokeCount))
                
                commitStrokesToTiles(newStrokes, tool: currentTool)
                
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                var overlayStrokes = overlay.drawing.strokes
                overlayStrokes.removeAll { overlayStroke in
                    newStrokes.contains { newStroke in
                        strokesAreEqual(overlayStroke, newStroke)
                    }
                }
                overlay.drawing = PKDrawing(strokes: overlayStrokes)
                CATransaction.commit()

                lastStrokeCountByOverlay = overlay.drawing.strokes.count
                
                isProcessingDrawingChange = false

            } else {
                 if currentStrokes.count < processedStrokeCount {
                     print("DrawCoord: Overlay stroke count decreased unexpectedly. Resetting count.")
                 }
                 lastStrokeCountByOverlay = currentStrokes.count
                 isProcessingDrawingChange = false
            }
        } else if currentTool is PKEraserTool {
            print("DrawCoord: Eraser change detected (handled by tile delegate).")
            lastStrokeCountByOverlay = currentStrokes.count
            isProcessingDrawingChange = false
        } else {
            print("DrawCoord: Ignore non-ink/non-eraser tool.")
            isProcessingDrawingChange = false
        }
    }

    func commitStrokesToTiles(_ strokes: [PKStroke], tool: PKTool) {
        guard !strokes.isEmpty,
              let vc = viewController,
              !vc.canvasTiles.isEmpty,
              let scrollView = vc.scrollView else {
            print("DrawCoord: Commit skipped.")
            return
        }
        
        let tiles = vc.canvasTiles
        let scale = scrollView.zoomScale
        let offset = scrollView.contentOffset
        var allUndoEntries: [UndoEntry] = []
        
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for stroke in strokes {
            let strokeBounds = stroke.renderBounds
            let convertedStrokeBounds = strokeBounds
                .applying(CGAffineTransform(scaleX: 1/scale, y: 1/scale))
                .offsetBy(dx: offset.x / scale, dy: offset.y / scale)

            for (tileIndex, tile) in tiles.enumerated() {
                let tileFrame = tile.frame
                guard tileFrame.intersects(convertedStrokeBounds) else { continue }
                
                var transformedStroke = stroke
                let transform = CGAffineTransform(scaleX: 1/scale, y: 1/scale)
                    .concatenating(CGAffineTransform(translationX: (offset.x/scale) - tileFrame.origin.x,
                                                     y: (offset.y/scale) - tileFrame.origin.y))
                transformedStroke.transform = transform

                if !tile.drawing.strokes.contains(where: { strokesAreEqual($0, transformedStroke) }) {
                    tile.drawing.strokes.append(transformedStroke)
                    
                    if tool is PKInkingTool {
                        let entry = UndoEntry(tile: tile, stroke: transformedStroke)
                        allUndoEntries.append(entry)
                    }
                }
            }
        }
        
        CATransaction.commit()

        if tool is PKInkingTool && !allUndoEntries.isEmpty {
            DispatchQueue.main.async {
                guard let currentVC = self.viewController else { return }
                let undoGroup = UndoGroup(entries: allUndoEntries)
                currentVC.undoStack.append(undoGroup)
                currentVC.myUndoManager.registerUndo(withTarget: currentVC) { vcTarget in
                    guard let validVC = vcTarget as? SimpleCanvasHostingViewController else { return }
                    
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    
                    for entry in undoGroup.entries {
                        if let index = entry.tile.drawing.strokes.firstIndex(where: { strokesAreEqual($0, entry.stroke) }) {
                            entry.tile.drawing.strokes.remove(at: index)
                        }
                    }
                    
                    CATransaction.commit()
                    validVC.markDrawingChanged()
                }
                currentVC.myUndoManager.setActionName("Ink")
                currentVC.markDrawingChanged()
            }
        }
    }
}
