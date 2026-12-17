import AppKit

/// Finder 会跨进程复制菜单图像。SF Symbol 的 NSImage 直接传过去可能渲染不出来，
/// 因此先渲染成小位图再交给菜单项。
enum MenuIcon {
    static func make(_ name: String) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(configuration),
              let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: 32,
                pixelsHigh: 32,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
              ) else { return nil }

        let size = NSSize(width: 16, height: 16)
        bitmap.size = size
        let bounds = NSRect(origin: .zero, size: size)
        let scale = min(size.width / symbol.size.width, size.height / symbol.size.height, 1)
        let width = symbol.size.width * scale
        let height = symbol.size.height * scale
        let destination = NSRect(
            x: (size.width - width) / 2,
            y: (size.height - height) / 2,
            width: width,
            height: height
        )

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
            symbol.draw(in: destination)
            NSColor.labelColor.setFill()
            bounds.fill(using: .sourceAtop)
        }
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: size)
        image.addRepresentation(bitmap)
        return image
    }
}
