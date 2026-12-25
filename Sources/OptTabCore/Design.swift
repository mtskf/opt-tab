import AppKit

/// Every size, radius and duration of the interface, in one place.
enum Design {
    enum Panel {
        static let width: CGFloat = 560
        static let screenMargin: CGFloat = 40
        static let padding: CGFloat = 14
        static let headerHeight: CGFloat = 28
        static let headerGap: CGFloat = 4
        static let headerTextSize: CGFloat = 14
        static let iconSize: CGFloat = 20
        static let iconGap: CGFloat = 8
        static let rowHeight: CGFloat = 40
        /// Space between the text and the edge of its row. The header lines up with it.
        static let rowInset: CGFloat = 14
        static let titleSize: CGFloat = 16
        static let minimisedSize: CGFloat = 16
        static let currentSize: CGFloat = 11
        /// Both icons are centred in a column of this width, which fits the wider one.
        static let markWidth: CGFloat = 23
        /// Between a title and the icon at the right edge.
        static let textGap: CGFloat = 12
        static let rowRadius: CGFloat = 12
        /// Behind the selected row. Stronger than the system fills, which stop at about 10%, because
        /// nothing else shows the selection.
        static let selectionColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(white: 1, alpha: 0.18) : NSColor(white: 0, alpha: 0.12)
        }
        /// Shares its centre with the corner of a row.
        static let radius = rowRadius + padding
        /// Longer lists scroll. The half row shows that there is more.
        static let maximumRows: CGFloat = 9.5

        /// Height of the visible part of the list.
        static func listHeight(rows: Int, available: CGFloat) -> CGFloat {
            let limit = min(maximumRows, available / rowHeight)
            if CGFloat(rows) <= limit { return CGFloat(rows) * rowHeight }
            // Ends in the middle of a row, but always has room for the selected one.
            return max((limit + 0.5).rounded(.down) - 0.5, 1) * rowHeight
        }
    }

    enum Guide {
        static let width: CGFloat = 440
        static let margin: CGFloat = 40
        static let screenMargin: CGFloat = 24
        static let topMargin: CGFloat = 52
        static let bottomMargin: CGFloat = 32
        static let keyHeight: CGFloat = 76
        static let optionKeyWidth: CGFloat = 92
        static let tabKeyWidth: CGFloat = 116
        static let keyRadius: CGFloat = 16
        static let keySpacing: CGFloat = 10
        static let headlineSize: CGFloat = 22
        static let bodySize: CGFloat = 13
        static let footnoteSize: CGFloat = 11
        static let buttonWidth: CGFloat = 220
    }

    enum Motion {
        static let fadeIn: TimeInterval = 0.08
        static let fadeOut: TimeInterval = 0.10
        static let highlight: TimeInterval = 0.12
        static let guide: TimeInterval = 0.25

        /// Zero when the user prefers reduced motion.
        static func duration(_ value: TimeInterval) -> TimeInterval {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : value
        }
    }

    static var increasesContrast: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    /// For secondary text on an opaque background: the label colour, dimmed on the view. The
    /// system secondary colour is about 4:1 on white, below the 4.5:1 that small text needs.
    static var secondaryAlpha: CGFloat { increasesContrast ? 1 : 0.72 }
}

extension NSTextField {
    static func label(
        _ text: String = "", size: CGFloat, weight: NSFont.Weight = .regular,
        secondary: Bool = false
    ) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: size, weight: weight)
        field.textColor = .labelColor
        if secondary { field.alphaValue = Design.secondaryAlpha }
        return field
    }
}
