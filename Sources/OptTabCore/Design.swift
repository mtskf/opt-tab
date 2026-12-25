import AppKit

/// Every size, radius and duration of the interface, in one place.
enum Design {
    enum Panel {
        static let padding: CGFloat = 22
        static let screenMargin: CGFloat = 40
        static let minimumWidth: CGFloat = 380
        /// Icons shrink to fit many windows, down to a size at which titles are still readable.
        static let iconSizes: ClosedRange<CGFloat> = 56...104
        /// Space between the icon and the edge of its highlight.
        static let highlightInset: CGFloat = 8
        static let tileSpacing: CGFloat = 8
        static let tileTitleGap: CGFloat = 6
        static let tileTitleHeight: CGFloat = 15
        static let tileTitleSize: CGFloat = 11
        static let selectedTitleGap: CGFloat = 12
        static let selectedTitleHeight: CGFloat = 20
        static let selectedTitleSize: CGFloat = 15
        static let minimisedIconAlpha: CGFloat = 0.45
        static let badgeScale: CGFloat = 0.26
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

    // Corner radii share one centre from the icon outwards. macOS app icons leave about 10% of
    // the image empty on each side, and their own corner is about 18% of the image size.
    static func highlightRadius(icon: CGFloat) -> CGFloat {
        (icon * 0.28 + Panel.highlightInset).rounded()
    }
    static func panelRadius(icon: CGFloat) -> CGFloat {
        highlightRadius(icon: icon) + Panel.padding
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
