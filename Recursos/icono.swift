import AppKit

// Dibuja el ícono de Escoba: una escoba oscura sobre fondo color paja.
let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext

let straw = NSColor(srgbRed: 0.93, green: 0.72, blue: 0.30, alpha: 1)
let strawDeep = NSColor(srgbRed: 0.80, green: 0.56, blue: 0.14, alpha: 1)
let ink = NSColor(srgbRed: 0.16, green: 0.11, blue: 0.02, alpha: 1)
let cream = NSColor(srgbRed: 0.99, green: 0.95, blue: 0.84, alpha: 1)

let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.28).cgColor)
straw.setFill()
tile.fill()
ctx.restoreGState()

ctx.saveGState()
tile.addClip()
strawDeep.setFill()
// Piso: una franja más oscura abajo, donde barre la escoba.
NSRect(x: 100, y: 100, width: 824, height: 210).fill()

ctx.translateBy(x: 512, y: 512)
ctx.rotate(by: -.pi / 5.2)

// Mango
ink.setFill()
NSBezierPath(roundedRect: NSRect(x: -24, y: -40, width: 48, height: 440), xRadius: 24, yRadius: 24).fill()

// Cerdas
let bristles = NSBezierPath()
bristles.move(to: NSPoint(x: -92, y: -70))
bristles.line(to: NSPoint(x: 92, y: -70))
bristles.line(to: NSPoint(x: 176, y: -330))
bristles.line(to: NSPoint(x: -176, y: -330))
bristles.close()
ink.setFill()
bristles.fill()

// Separación de las cerdas
cream.withAlphaComponent(0.55).setStroke()
for x in [-88.0, -30.0, 30.0, 88.0] {
    let line = NSBezierPath()
    line.lineWidth = 12
    line.lineCapStyle = .round
    line.move(to: NSPoint(x: x * 0.5, y: -130))
    line.line(to: NSPoint(x: x * 1.25, y: -300))
    line.stroke()
}

// Faja que une mango y cerdas
cream.setFill()
NSBezierPath(roundedRect: NSRect(x: -104, y: -92, width: 208, height: 62), xRadius: 22, yRadius: 22).fill()
ctx.restoreGState()
image.unlockFocus()

let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icono.png"
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
