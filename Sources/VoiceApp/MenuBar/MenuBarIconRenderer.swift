import AppKit

enum MenuBarIconState {
    case idle
    case recording
    case processing
}

@MainActor
enum MenuBarIconRenderer {
    private static let buteaFlame = NSColor(
        srgbRed: 1.0,
        green: 90.0 / 255.0,
        blue: 5.0 / 255.0,
        alpha: 1.0
    )

    static func image(for state: MenuBarIconState) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            switch state {
            case .idle:
                drawIdle(in: ctx)
            case .recording:
                drawRecording(in: ctx)
            case .processing:
                drawProcessing(in: ctx)
            }
            return true
        }
        image.isTemplate = (state != .recording)
        image.accessibilityDescription = "Butea Voice"
        return image
    }

    private static func drawIdle(in ctx: CGContext) {
        let ink = NSColor.black.cgColor
        drawBaseCapsule(in: ctx, strokeColor: ink, fillColor: ink, dotRadius: 1.3)
    }

    private static func drawRecording(in ctx: CGContext) {
        // Resolve labelColor dynamically against current menu bar drawing appearance.
        var ink: CGColor = NSColor.black.cgColor
        NSAppearance.currentDrawing().performAsCurrentDrawingAppearance {
            ink = NSColor.labelColor.cgColor
        }
        drawBaseCapsule(in: ctx, strokeColor: ink, fillColor: buteaFlame.cgColor, dotRadius: 1.5)

        ctx.setStrokeColor(ink)
        ctx.setLineWidth(1.45)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 2.5, y: 5.4))
        ctx.addQuadCurve(to: CGPoint(x: 2.5, y: 11.6), control: CGPoint(x: 0.45, y: 8.5))
        ctx.move(to: CGPoint(x: 15.5, y: 5.4))
        ctx.addQuadCurve(to: CGPoint(x: 15.5, y: 11.6), control: CGPoint(x: 17.55, y: 8.5))
        ctx.strokePath()
    }

    private static func drawProcessing(in ctx: CGContext) {
        let capsule = CGPath(
            roundedRect: CGRect(x: 4.75, y: 2.0, width: 8.5, height: 14.0),
            cornerWidth: 4.25,
            cornerHeight: 4.25,
            transform: nil
        )
        ctx.addPath(capsule)
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.5).cgColor)
        ctx.setLineWidth(1.45)
        ctx.strokePath()

        ctx.beginPath()
        ctx.move(to: CGPoint(x: 7.5, y: 6.4)); ctx.addLine(to: CGPoint(x: 10.5, y: 6.4))
        ctx.move(to: CGPoint(x: 7.5, y: 9.0)); ctx.addLine(to: CGPoint(x: 10.5, y: 9.0))
        ctx.move(to: CGPoint(x: 7.5, y: 11.6)); ctx.addLine(to: CGPoint(x: 10.5, y: 11.6))
        ctx.setStrokeColor(NSColor.black.cgColor)
        ctx.setLineWidth(1.5)
        ctx.strokePath()
    }

    private static func drawBaseCapsule(
        in ctx: CGContext,
        strokeColor: CGColor,
        fillColor: CGColor,
        dotRadius: CGFloat
    ) {
        let capsule = CGPath(
            roundedRect: CGRect(x: 4.75, y: 2.0, width: 8.5, height: 14.0),
            cornerWidth: 4.25,
            cornerHeight: 4.25,
            transform: nil
        )
        ctx.addPath(capsule)
        ctx.setStrokeColor(strokeColor)
        ctx.setLineWidth(1.55)
        ctx.strokePath()

        ctx.beginPath()
        ctx.move(to: CGPoint(x: 7.4, y: 5.5)); ctx.addLine(to: CGPoint(x: 10.6, y: 5.5))
        ctx.move(to: CGPoint(x: 7.0, y: 8.2)); ctx.addLine(to: CGPoint(x: 11.0, y: 8.2))
        ctx.setLineWidth(1.35)
        ctx.strokePath()

        ctx.setFillColor(fillColor)
        ctx.fillEllipse(in: CGRect(
            x: 9.0 - dotRadius,
            y: 12.0 - dotRadius,
            width: dotRadius * 2.0,
            height: dotRadius * 2.0
        ))
    }
}
