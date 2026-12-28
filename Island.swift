import SwiftUI

/// The size of the island around the notch.
final class IslandModel: ObservableObject {
    /// True while the pointer is on the app menus: the text shrinks to an icon so it does not cover them.
    @Published var tucked = false
    /// Width of the text, set on every tick.
    @Published var textWidth: CGFloat = 140
    /// Size of the camera notch. The width is 0 on a display without one.
    @Published var notch = CGSize(width: 185, height: 33)

    static let window = CGSize(width: 760, height: 60)
    static let ringWidth: CGFloat = 36
    /// Space above the island, so all four round corners show. Without a notch, the same space keeps it off the window below.
    static let gap: CGFloat = 3

    /// The island's place in its window, measured from the top left. It ends at the bottom of the notch.
    var rect: CGRect {
        let left = tucked ? 36 : textWidth + 16
        return CGRect(x: Self.window.width / 2 - notch.width / 2 - left, y: Self.gap,
                      width: left + notch.width + Self.ringWidth, height: notch.height - Self.gap * (notch.width > 0 ? 1 : 2))
    }
}

extension Store {
    /// The theme's colors on black, or red once the time is up.
    var colors: [Color] {
        let over = session?.isOver(at: now) ?? false
        return (over ? Theme.overtime(dark: true) : theme.colors(dark: true)).map { Color(cgColor: Glow.color($0)) }
    }
}

/// The pill at the top of the screen. It keeps its shape; a click opens the dialog.
struct IslandView: View {
    @ObservedObject var store: Store
    @ObservedObject var island: IslandModel
    var click: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var colors: [Color] { store.colors }

    var body: some View {
        let rect = island.rect
        let shape = RoundedRectangle(cornerRadius: rect.height / 2, style: .continuous)
        HStack(spacing: 0) {
            Group {
                if island.tucked {
                    Text("✦").font(.system(size: 13, weight: .semibold)).foregroundStyle(colors[1])
                } else {
                    Image(nsImage: Glow.image(for: store.session, at: store.now, theme: store.theme, dark: true)).fixedSize()
                }
            }
            .frame(maxWidth: .infinity).padding(.leading, 4)
            Color.clear.frame(width: island.notch.width)
            ring.frame(width: IslandModel.ringWidth)
        }
        .frame(width: rect.width, height: rect.height)
        .background { FlowingGradient(shape: shape, flowing: false, now: store.now, still: reduceMotion) }
        .clipShape(shape)
        .contentShape(shape)
        .onTapGesture(perform: click)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Glow.title(for: store.session, at: store.now))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, click)
        .offset(x: rect.minX, y: rect.minY)
        .frame(width: IslandModel.window.width, height: IslandModel.window.height, alignment: .topLeading)
        .ignoresSafeArea()
    }

    @ViewBuilder private var ring: some View {
        if let session = store.session, let length = session.length {
            let left = max(0, min(1, (session.left(at: store.now) ?? 0) / length))
            ZStack {
                Circle().stroke(.white.opacity(0.2), lineWidth: 2.5)
                Circle().trim(from: 0, to: left == 0 ? 1 : left).rotation(.degrees(-90))
                    .stroke(colors[1], style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            .frame(width: 14, height: 14)
        } else if !store.reminders.isEmpty {
            Image(systemName: "bell.fill").font(.system(size: 11)).foregroundStyle(colors[1])
        } else {
            Circle().fill(colors[1]).frame(width: 6, height: 6)
        }
    }
}
