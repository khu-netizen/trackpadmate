import AppKit

/// The menu bar mark: the icon's pad-and-taps redrawn as a bold template glyph.
/// Kept simple on purpose — at menu size the ripples would only muddy it.
public enum MenuBarIcon {
    public static func image() -> NSImage {
        let size = NSSize(width: 22, height: 22)
        let image = NSImage(size: size)
        image.isTemplate = true
        image.lockFocus()
        NSColor.black.set()
        NSBezierPath(roundedRect: NSRect(x: 2, y: 4, width: 18, height: 14), xRadius: 4, yRadius: 4).stroke()
        for x in [8.5, 12.0, 15.5] {
            NSBezierPath(ovalIn: NSRect(x: x - 1.7, y: 9.5 - 1.7, width: 3.4, height: 3.4)).fill()
        }
        image.unlockFocus()
        return image
    }
}
