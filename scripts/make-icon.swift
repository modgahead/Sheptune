// Draws the Sheptune app icon: a sheep whose wool is a voice waveform, on a navy tile.
// Usage: swift scripts/make-icon.swift <output.png>   (1024 x 1024)
// scripts/make-icon.sh turns the result into Resources/AppIcon.icns.
import AppKit

let size = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r / 255, g / 255, b / 255, a])!
}

let navy = color(35, 48, 79)
let cream = color(255, 246, 229)
let coral = color(255, 122, 89)
let darkCoral = color(224, 96, 63)

// Tile: Apple's macOS icon grid (824 pt body centred on a 1024 pt canvas).
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0, 0, 0, 0.3))
ctx.addPath(tilePath)
ctx.setFillColor(navy)
ctx.fillPath()
ctx.restoreGState()

// The sheep is laid out on a 512-unit grid with the origin at the tile's top left, y down.
ctx.translateBy(x: tile.minX, y: tile.maxY)
ctx.scaleBy(x: tile.width / 512, y: -tile.height / 512)

func fillRoundedRect(_ rect: CGRect, radius: CGFloat, _ fill: CGColor) {
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.setFillColor(fill)
    ctx.fillPath()
}

func fillEllipse(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat, degrees: CGFloat = 0, _ fill: CGColor) {
    ctx.saveGState()
    ctx.translateBy(x: cx, y: cy)
    ctx.rotate(by: degrees * .pi / 180)
    ctx.setFillColor(fill)
    ctx.fillEllipse(in: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2))
    ctx.restoreGState()
}

// Legs and tail.
fillRoundedRect(CGRect(x: 153, y: 318, width: 16, height: 84), radius: 8, cream)
fillRoundedRect(CGRect(x: 297, y: 318, width: 16, height: 84), radius: 8, cream)
fillEllipse(cx: 82, cy: 238, rx: 16, ry: 16, cream)

// Wool: six waveform bars centred on y = 250.
let heights: [CGFloat] = [120, 190, 150, 220, 170, 130]
for (index, height) in heights.enumerated() {
    let bar = CGRect(x: 96 + CGFloat(index) * 48, y: 250 - height / 2, width: 34, height: height)
    fillRoundedRect(bar, radius: 17, cream)
}

// Ear, head, woolly tuft, eye.
fillEllipse(cx: 388, cy: 194, rx: 22, ry: 11, degrees: -30, darkCoral)
fillEllipse(cx: 414, cy: 216, rx: 40, ry: 50, degrees: 15, coral)
fillEllipse(cx: 402, cy: 172, rx: 24, ry: 24, cream)
fillEllipse(cx: 426, cy: 210, rx: 6, ry: 6, navy)

let image = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
