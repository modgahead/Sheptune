import AppKit

/// The menu bar icon: a sheep whose wool is a voice waveform, drawn as a template image so
/// macOS tints it for light and dark menu bars.
enum MenuBarIcon {
    static let idle = sheep(active: false)
    static let listening = sheep(active: true)

    /// - Parameter active: taller bars, shown while recording.
    private static func sheep(active: Bool) -> NSImage {
        let side: CGFloat = 18
        let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            // Shapes are laid out on a 24-unit grid with the origin at the top left.
            ctx.scaleBy(x: side / 24, y: side / 24)
            ctx.setFillColor(NSColor.black.cgColor)

            // Wool: four waveform bars, centred on y = 12.
            let bars: [(x: CGFloat, height: CGFloat)] = [(2.6, 6), (6, 11.2), (9.4, 8), (12.8, 13.2)]
            for bar in bars {
                let height = active ? min(bar.height * 1.4, 17) : bar.height
                let rect = CGRect(x: bar.x, y: 12 - height / 2, width: 2.4, height: height)
                ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 1.2, cornerHeight: 1.2, transform: nil))
            }
            // Legs.
            for leg in [CGRect(x: 6.6, y: 18.4, width: 1.3, height: 3.4),
                        CGRect(x: 13.3, y: 19.4, width: 1.3, height: 2.6)] {
                ctx.addPath(CGPath(roundedRect: leg, cornerWidth: 0.65, cornerHeight: 0.65, transform: nil))
            }
            ctx.fillPath()

            // Head and ear, each tilted about its own centre.
            fillEllipse(ctx, centre: CGPoint(x: 19.2, y: 10.4), radii: CGSize(width: 2.7, height: 3.4), degrees: 15)
            fillEllipse(ctx, centre: CGPoint(x: 17, y: 8.4), radii: CGSize(width: 1.7, height: 0.9), degrees: -30)
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func fillEllipse(_ ctx: CGContext, centre: CGPoint, radii: CGSize, degrees: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: centre.x, y: centre.y)
        ctx.rotate(by: degrees * .pi / 180)
        ctx.fillEllipse(in: CGRect(x: -radii.width, y: -radii.height, width: radii.width * 2, height: radii.height * 2))
        ctx.restoreGState()
    }
}
