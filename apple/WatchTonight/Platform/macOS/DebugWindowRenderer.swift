import AppKit
import CoreImage
import IOSurface
import SwiftUI
import WatchTonightKit

#if DEBUG
/// Window → PNG for `DebugScreenshot`. Composites the window layer tree, every scroll document and the titlebar,
/// swapping IOSurface-backed layer contents for CGImages so SwiftUI's scrolling content renders.
@MainActor
enum DebugWindowRenderer {
    /// Renders the window's layer tree (titlebar, toolbar, content) into a PNG at backing scale, then composites
    /// every `NSScrollView` document (sidebar list, grids, forms, chat) on top: `CALayer.render(in:)` skips
    /// subtrees under glass/backdrop containers, but renders the documents themselves faithfully. Materials
    /// degrade to the window background colour.
    static func render(_ window: NSWindow) -> Data? {
        window.displayIfNeeded()
        guard let root = window.contentView?.superview ?? window.contentView, let rootLayer = root.layer else { return nil }
        root.layoutSubtreeIfNeeded()
        CATransaction.flush()
        let scale = window.backingScaleFactor
        let size = root.bounds.size
        guard size.width > 0, size.height > 0,
              let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let graphics = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        let context = graphics.cgContext
        let background = canvasColor(for: window)
        context.scaleBy(x: scale, y: scale)
        context.setFillColor(background)
        context.fill(CGRect(origin: .zero, size: size))
        if root.isFlipped {
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
        }
        renderTree(rootLayer, flipped: root.isFlipped, in: context)
        for scroll in scrollViews(in: root) {
            guard let document = scroll.documentView, let layer = document.layer else { continue }
            let clip = scroll.contentView.convert(scroll.contentView.bounds, to: root)
            let frame = document.convert(document.bounds, to: root)
            context.saveGState()
            context.clip(to: clip)
            context.setFillColor(background)
            context.fill(clip)
            context.translateBy(x: frame.minX, y: frame.minY)
            if document.isFlipped != root.isFlipped {
                context.translateBy(x: 0, y: frame.height)
                context.scaleBy(x: 1, y: -1)
            }
            renderTree(layer, flipped: document.isFlipped, in: context)
            context.restoreGState()
        }
        // Full-height scroll views run under the titlebar; draw the titlebar/toolbar again on top.
        for titlebar in root.subviews where String(describing: type(of: titlebar)).contains("Titlebar") {
            guard let layer = titlebar.layer else { continue }
            let frame = titlebar.convert(titlebar.bounds, to: root)
            context.saveGState()
            context.translateBy(x: frame.minX, y: frame.minY)
            if titlebar.isFlipped != root.isFlipped {
                context.translateBy(x: 0, y: frame.height)
                context.scaleBy(x: 1, y: -1)
            }
            renderTree(layer, flipped: titlebar.isFlipped, in: context)
            context.restoreGState()
        }
        return rep.representation(using: .png, properties: [:])
    }

    /// `containerBackground(for: .window)` leaves `NSWindow.backgroundColor` clear (SwiftUI paints the canvas in
    /// a layer `render(in:)` skips), so resolve the canvas token under the window's appearance instead.
    private static func canvasColor(for window: NSWindow) -> CGColor {
        let windowColor: NSColor = window.backgroundColor ?? .clear
        let converted = windowColor.usingColorSpace(.sRGB) ?? windowColor
        if converted.alphaComponent >= 0.99 { return converted.cgColor }
        var resolved = NSColor.windowBackgroundColor.cgColor
        window.effectiveAppearance.performAsCurrentDrawingAppearance {
            resolved = NSColor(WTColor.background).cgColor
        }
        return resolved
    }

    /// `CALayer.render(in:)` cannot read two kinds of layer contents SwiftUI uses for scrolling content: IOSurfaces
    /// and `CABackingStore` text layers. Both are swapped for CGImage copies (the backing store is re-drawn through
    /// `CALayer.draw(in:)`) for the duration of the render so z-order is preserved, then restored.
    private static func renderTree(_ tree: CALayer, flipped: Bool, in context: CGContext) {
        var restore: [(CALayer, Any?)] = []
        prepare(tree, restore: &restore)
        tree.render(in: context)
        for (layer, contents) in restore { layer.contents = contents }
    }

    private static func prepare(_ layer: CALayer, restore: inout [(CALayer, Any?)]) {
        if let contents = layer.contents {
            let typeID = CFGetTypeID(contents as CFTypeRef)
            if typeID == IOSurfaceGetTypeID() {
                let surface = unsafeBitCast(contents as AnyObject, to: IOSurfaceRef.self)
                let image = CIImage(ioSurface: surface)
                if let cgImage = ciContext.createCGImage(image, from: image.extent) {
                    restore.append((layer, contents))
                    layer.contents = cgImage
                }
            } else if (CFCopyTypeIDDescription(typeID) as String?) == "CABackingStore", let image = redraw(layer) {
                restore.append((layer, contents))
                layer.contents = image
            }
        }
        for sublayer in layer.sublayers ?? [] { prepare(sublayer, restore: &restore) }
    }

    /// Draws a backing-store layer into a fresh bitmap via `draw(in:)`, honouring its contents orientation.
    private static func redraw(_ layer: CALayer) -> CGImage? {
        let scale = max(layer.contentsScale, 1)
        let size = layer.bounds.size
        let width = Int(size.width * scale), height = Int(size.height * scale)
        guard width > 0, height > 0,
              let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        if layer.contentsAreFlipped() {
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
        }
        context.translateBy(x: -layer.bounds.minX, y: -layer.bounds.minY)
        layer.draw(in: context)
        return context.makeImage()
    }

    private static let ciContext = CIContext(options: [.cacheIntermediates: false])

    /// Every scroll view in tree order (outer before inner) so nested documents composite last.
    private static func scrollViews(in root: NSView) -> [NSScrollView] {
        var result: [NSScrollView] = []
        var queue: [NSView] = [root]
        while !queue.isEmpty {
            let view = queue.removeFirst()
            if let scroll = view as? NSScrollView, !scroll.isHiddenOrHasHiddenAncestor { result.append(scroll) }
            queue.append(contentsOf: view.subviews)
        }
        return result
    }
}
#endif
