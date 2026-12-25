import SwiftUI

/// Flowing light in the style of Siri: bright along the edge, faint in the middle so text stays readable.
struct SiriLight: View {
    var shape: UnevenRoundedRectangle
    var open: Bool
    /// False moves the light once a second, which costs almost no battery.
    var flowing: Bool
    var now: Date
    var still: Bool
    /// For checks: draws the light at this second.
    var fixed: TimeInterval?

    static let colors: [Color] = [0x3FA9FF, 0x7B5CFF, 0xD64BFF, 0xFF4F9A, 0xFF8A4C, 0xFF4F9A, 0x7B5CFF, 0x3FA9FF].map { Color(cgColor: Glow.color($0)) }

    var body: some View {
        if let fixed {
            light(at: fixed)
        } else if flowing && !still {
            TimelineView(.animation(minimumInterval: 1 / 20)) { light(at: $0.date.timeIntervalSinceReferenceDate) }
        } else {
            light(at: still ? 0 : now.timeIntervalSinceReferenceDate)
        }
    }

    private func light(at time: TimeInterval) -> some View {
        // The same speed in both sizes, so the light does not jump when the island opens.
        let edge = AngularGradient(colors: Self.colors, center: .center, angle: .degrees((time * 24).truncatingRemainder(dividingBy: 360)))
        return ZStack {
            shape.fill(.black)
            GeometryReader { box in
                ForEach(0..<4, id: \.self) { i in
                    let turn = time * (0.35 + Double(i) * 0.07) + Double(i) * 1.7
                    Ellipse().fill(Self.colors[i + 1])
                        .frame(width: box.size.width * 0.55, height: max(24, box.size.height * 0.5))
                        .position(x: box.size.width * (0.5 + 0.45 * cos(turn)), y: box.size.height * (0.6 + 0.4 * sin(turn * 1.3)))
                }
                .blur(radius: open ? 45 : 10)
                .opacity(open ? 0.13 : 0.12)
            }
            // Starts above the screen, so no light runs along the top.
            Group {
                shape.stroke(edge, lineWidth: open ? 14 : 5).blur(radius: open ? 7 : 3).opacity(open ? 0.75 : 0.7)
                shape.stroke(edge, lineWidth: open ? 3 : 2)
            }
            .padding(.top, -20)
        }
        .clipShape(shape)
        // The light that spills onto the screen around the island.
        .background { shape.fill(edge).blur(radius: open ? 14 : 4).opacity(open ? 0.6 : 0.5) }
    }
}
