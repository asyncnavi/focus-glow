import AppKit
import ColorSync

/// A connected screen the island can sit on.
struct Display: Identifiable, Equatable {
    /// Stays the same when the display is unplugged and plugged in again.
    var id: String
    var name: String
    var hasNotch: Bool

    /// The screen you chose. Without a choice, or while it is unplugged: the one with the notch, else the main one.
    static func pick(_ chosen: String?, from displays: [Display]) -> Display? {
        displays.first { $0.id == chosen } ?? displays.first(where: \.hasNotch) ?? displays.first
    }

    /// Numbers displays that share a name, so you can tell them apart in the menu.
    static func numbered(_ displays: [Display]) -> [Display] {
        displays.enumerated().map { i, display in
            guard displays.filter({ $0.name == display.name }).count > 1 else { return display }
            var copy = display
            copy.name += " (\(displays[...i].filter { $0.name == display.name }.count))"
            return copy
        }
    }
}

extension NSScreen {
    var display: Display {
        let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
        let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
        return Display(id: uuid.map { CFUUIDCreateString(nil, $0) as String } ?? String(number), name: localizedName, hasNotch: safeAreaInsets.top > 0)
    }
}
