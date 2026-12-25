import AppKit

enum Theme: String, CaseIterable, Identifiable {
    case aurora, ocean, mint, gold, mono

    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    /// Bright colors for a dark menu bar, deep ones for a light menu bar. The middle color also makes the glow.
    /// The first and last colors match, so the gradient can slide without a seam.
    func colors(dark: Bool) -> [UInt32] {
        switch self {
        case .aurora: dark ? [0x7DE2FC, 0xB9A5FF, 0xFF9AD5, 0x7DE2FC] : [0x0B5CB8, 0x6A32C9, 0xB01E69, 0x0B5CB8]
        case .ocean: dark ? [0x6FE7F5, 0x5CB8FF, 0x9CC2FF, 0x6FE7F5] : [0x00667A, 0x0A58B5, 0x3547B8, 0x00667A]
        case .mint: dark ? [0xB8F28A, 0x4FE3A5, 0x6FEBD8, 0xB8F28A] : [0x3F6B00, 0x006B45, 0x006663, 0x3F6B00]
        case .gold: dark ? [0xFFF0B3, 0xFFD54A, 0xFFE58A, 0xFFF0B3] : [0x7A5600, 0x855000, 0x6B5A00, 0x7A5600]
        case .mono: dark ? [0xFFFFFF, 0xC9D1D9, 0xFFFFFF] : [0x1F2328, 0x4B535D, 0x1F2328]
        }
    }

    /// Shown in every theme once the time is up.
    static func overtime(dark: Bool) -> [UInt32] {
        dark ? [0xFF8A5C, 0xFF6B7A, 0xFF8A5C] : [0xB3261E, 0xA81543, 0xB3261E]
    }
}



enum Glow {
    static let maxTaskLength = 22

    static func title(for session: Session?, at now: Date) -> String {
        guard let session else { return "✦ Set your focus" }
        var task = session.task
        if task.count > maxTaskLength { task = task.prefix(maxTaskLength - 1).trimmingCharacters(in: .whitespaces) + "…" }
        let mark = session.isPaused ? "⏸" : "✦"
        return "\(mark) \(task)  \(session.clock(at: now))"
    }

    static func color(_ hex: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    static func image(for session: Session?, at now: Date, theme: Theme, dark: Bool) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        let over = session?.isOver(at: now) ?? false
        let calm = session?.isPaused ?? true
        let colors = (over ? Theme.overtime(dark: dark) : theme.colors(dark: dark)).map(color)
        let text = title(for: session, at: now)
        func line(_ color: NSColor) -> CTLine {
            CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]))
        }
        let width = ceil(CTLineGetTypographicBounds(line(.black), nil, nil, nil))
        let inset: CGFloat = 6
        let size = NSSize(width: width + inset * 2, height: 22)
        // One slow slide of the gradient every 40 seconds.
        let phase = CGFloat(now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 40) / 40)

        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let origin = CGPoint(x: inset, y: (rect.height - font.capHeight) / 2)
            if !calm {
                ctx.saveGState()
                ctx.setShadow(offset: .zero, blur: dark ? 7 : 4, color: colors[1].copy(alpha: dark ? 0.95 : 0.45))
                ctx.textPosition = origin
                CTLineDraw(line(NSColor(cgColor: colors[1]) ?? .white), ctx)
                ctx.restoreGState()
            }
            ctx.saveGState()
            ctx.setAlpha(calm && session != nil ? 0.65 : 1)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            ctx.textPosition = origin
            CTLineDraw(line(.black), ctx)
            ctx.setBlendMode(.sourceIn)
            let space = CGColorSpace(name: CGColorSpace.sRGB)
            if let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil) {
                for step in [-1, 0] as [CGFloat] {
                    let x = (step + phase) * rect.width
                    ctx.saveGState()
                    ctx.clip(to: CGRect(x: x, y: 0, width: rect.width, height: rect.height))
                    // sourceIn also clears what it does not cover, so each half is clipped to its own area.
                    ctx.drawLinearGradient(gradient, start: CGPoint(x: x, y: 0), end: CGPoint(x: x + rect.width, y: 0), options: [])
                    ctx.restoreGState()
                }
            }
            ctx.endTransparencyLayer()
            ctx.restoreGState()
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = text
        return image
    }
}
