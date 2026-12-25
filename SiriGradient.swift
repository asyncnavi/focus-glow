import SwiftUI

/// Flowing color in the style of Siri: a bright outline, and a faint tint inside so text stays readable. No blur or glow.
struct SiriGradient: View {
    var shape: RoundedRectangle
    /// False moves the color once a second, which costs almost no battery.
    var flowing: Bool
    var now: Date
    var still: Bool
    /// For checks: draws the color at this second.
    var fixed: TimeInterval?

    static let colors: [Color] = [0x3FA9FF, 0x7B5CFF, 0xD64BFF, 0xFF4F9A, 0xFF8A4C, 0xFF4F9A, 0x7B5CFF, 0x3FA9FF].map { Color(cgColor: Glow.color($0)) }

    var body: some View {
        // One view for every state. Swapping views here would make the island fade between sizes instead of growing.
        TimelineView(.animation(minimumInterval: 1 / 12, paused: !flowing || still)) { timeline in
            gradient(at: fixed ?? (still ? 0 : (flowing ? timeline.date : now).timeIntervalSinceReferenceDate))
        }
    }

    private func gradient(at time: TimeInterval) -> some View {
        let angle = Angle.degrees((time * 12).truncatingRemainder(dividingBy: 360))
        let slant = UnitPoint(x: 0.5 + 0.5 * cos(angle.radians), y: 0.5 + 0.5 * sin(angle.radians))
        let tint = LinearGradient(colors: Array(Self.colors[0...4]), startPoint: slant, endPoint: UnitPoint(x: 1 - slant.x, y: 1 - slant.y))
        return shape.fill(.black)
            .overlay { shape.fill(tint).opacity(0.16) }
            .overlay { shape.strokeBorder(AngularGradient(colors: Self.colors, center: .center, angle: angle), lineWidth: 1.5) }
    }
}
