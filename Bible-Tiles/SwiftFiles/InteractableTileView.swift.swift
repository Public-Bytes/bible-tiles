import UIKit
import PencilKit
import QuartzCore

protocol TileDrawingResponder: AnyObject {
    func tileDrawingDidChange(_ tile: InteractableTileView)
}

class InteractableTileView: PKCanvasView {
    weak var drawingDelegate: TileDrawingResponder?
    private let guidelineLayer = CALayer()
    var showGuidelines: Bool = false {
        didSet {
            guidelineLayer.isHidden = !showGuidelines
        }
    }

    override var drawing: PKDrawing {
        didSet {
            if oldValue != drawing {
                DispatchQueue.main.async {
                     self.drawingDelegate?.tileDrawingDidChange(self)
                }
            }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.backgroundColor = .clear
        self.isOpaque = false
        self.drawingPolicy = .pencilOnly
        self.isUserInteractionEnabled = false
        self.clipsToBounds = true
        self.drawingGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]

        guidelineLayer.frame = self.bounds
        guidelineLayer.masksToBounds = true
        guidelineLayer.isHidden = !showGuidelines
        self.layer.insertSublayer(guidelineLayer, at: 0)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guidelineLayer.frame = self.bounds
    }

    func drawGuidelines(lineHeight: CGFloat, color: UIColor, textConfig: TextConfiguration, textFrameX: CGFloat, textFrameWidth: CGFloat, fullCanvasWidth: CGFloat) {
        guidelineLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        guidelineLayer.contents = nil

        let lineType = textConfig.guideLines
        guard showGuidelines, lineType != .none, lineHeight > 0, fullCanvasWidth > 0 else {
            return
        }

        let spacing: CGFloat
        switch lineType {
        case .wide: spacing = 60
        case .medium: spacing = 40
        case .narrow: spacing = 24
        default: spacing = 40
        }
        guard spacing > 0 else { return }

        let textPadding: CGFloat = 20
        let drawingAreaStartX: CGFloat
        let drawingAreaEndX: CGFloat

        if textConfig.canvasMovement == .right {
            drawingAreaStartX = textPadding
            drawingAreaEndX = max(drawingAreaStartX, textFrameX - textPadding)
        } else {
            drawingAreaStartX = textFrameX + textFrameWidth + textPadding
            drawingAreaEndX = max(drawingAreaStartX, fullCanvasWidth - textPadding)
        }

        let startX = max(0, min(drawingAreaStartX, bounds.width))
        let endX = max(startX, min(drawingAreaEndX, bounds.width))

        guard startX < endX else {
             print("Guideline Error: Calculated startX (\(startX)) >= endX (\(endX)). No drawing area?")
             return
        }

        let path = UIBezierPath()
        let firstLineY = ceil(bounds.minY / spacing) * spacing
        let lastLineY = floor(bounds.maxY / spacing) * spacing
        var currentY = firstLineY

        while currentY <= lastLineY {
             if currentY >= bounds.minY && currentY <= bounds.maxY {
                 path.move(to: CGPoint(x: startX, y: currentY))
                 path.addLine(to: CGPoint(x: endX, y: currentY))
             }
             currentY += spacing
        }

        let shapeLayer = CAShapeLayer()
        shapeLayer.path = path.cgPath
        shapeLayer.strokeColor = color.cgColor
        shapeLayer.lineWidth = 0.5
        shapeLayer.fillColor = UIColor.clear.cgColor

        guidelineLayer.addSublayer(shapeLayer)
    }
}
