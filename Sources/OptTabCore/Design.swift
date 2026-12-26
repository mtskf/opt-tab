import AppKit

/// Every size, radius and duration of the interface, in one place.
enum Design {
    /// The icons at the right edge of the panel, and of its sample in the guide.
    enum Icon {
        // Point sizes, chosen for the width that is drawn: 16 pt for the gear and the Dock, 14 pt for
        // full screen, 12 pt for the dot. How a point size relates to that width differs by symbol.
        static let settingsSize: CGFloat = 15.75
        static let minimisedSize: CGFloat = 14.25
        static let fullScreenSize: CGFloat = 15
        static let currentSize: CGFloat = 12.5
        /// All icons are centred in a column of this width.
        static let columnWidth: CGFloat = 20
    }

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
        /// Before the title of a private browser window.
        static let incognitoSize: CGFloat = 16
        static let incognitoGap: CGFloat = 4
        /// Where the folder of a Finder window is, after its title.
        static let folderSize: CGFloat = 13
        static let folderGap: CGFloat = 8
        /// Chosen although it is fainter than `secondaryAlpha`: next to the title, the path must stay in the
        /// background. Measured without glass, on a plain and a selected row: 3.9 and 3.7:1 in light mode, 5.9 and
        /// 4.2:1 in dark mode. The system does not make this colour stronger for Increase Contrast.
        static func folderColor(increasesContrast: Bool = Design.increasesContrast) -> NSColor {
            increasesContrast ? .labelColor : .secondaryLabelColor
        }
        /// With less room than this, only the title is shown: a few letters of a path tell nothing.
        static let folderMinimumWidth: CGFloat = 48
        /// The square around the gear that can be pressed.
        static let settingsTarget: CGFloat = 28
        /// Between a text and the icon at the right edge.
        static let textGap: CGFloat = 12
        static let rowRadius: CGFloat = 12
        /// Behind the selected row. Stronger than the system fills, which stop at about 10%, because
        /// nothing else shows the selection.
        static let selectionColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(white: 1, alpha: 0.18) : NSColor(white: 0, alpha: 0.12)
        }
        /// How far the pointer must move, in points, before it selects a row. A hand that only
        /// touches the mouse, or a list that opens or scrolls under the pointer, must select nothing.
        static let pointerSlop: CGFloat = 4
        /// Shares its centre with the corner of a row.
        static let radius = rowRadius + padding
        /// Longer lists scroll. The half row shows that there is more.
        static let maximumRows: CGFloat = 9.5
        /// Seconds. A quick tap also shows that there is no window, for long enough to read it.
        static let noWindowsDuration: TimeInterval = 1

        /// Height of the visible part of the list.
        static func listHeight(rows: Int, available: CGFloat) -> CGFloat {
            let limit = min(maximumRows, available / rowHeight)
            if CGFloat(rows) <= limit { return CGFloat(rows) * rowHeight }
            // Ends in the middle of a row, but always has room for the selected one.
            return max((limit + 0.5).rounded(.down) - 0.5, 1) * rowHeight
        }
    }

    enum Guide {
        static let width: CGFloat = 480
        static let height: CGFloat = 480
        static let radius: CGFloat = 16
        /// The widest line of text, and the picture of the settings.
        static let textWidth: CGFloat = 380
        static let screenMargin: CGFloat = 24

        // Distances from the top of the card. They are the same on every slide.
        static let pictureCenter: CGFloat = 142
        static let headlineCenter: CGFloat = 290
        static let statusCenter: CGFloat = 377
        static let statusGap: CGFloat = 6
        static let buttonCenter: CGFloat = 411
        static let footerCenter: CGFloat = 452
        /// From the middle of the headline to the top of the message.
        static let messageGap: CGFloat = 19
        // Without a message and a button, picture and headline together are in the middle of the card.
        static let readyPictureCenter: CGFloat = 210
        static let readyHeadlineCenter: CGFloat = 300
        // The explanation of a problem is longer, so it starts higher.
        static let problemPictureCenter: CGFloat = 110
        static let problemHeadlineCenter: CGFloat = 206

        static let headlineSize: CGFloat = 21
        static let bodySize: CGFloat = 13
        static let lineHeight: CGFloat = 19
        static let buttonWidth: CGFloat = 220
        static let buttonHeight: CGFloat = 30
        static let buttonRadius: CGFloat = 7
        static let footerMargin: CGFloat = 24
        static let footerButtonHeight: CGFloat = 24
        static let footerButtonRadius: CGFloat = 5
        static let dotSize: CGFloat = 7
        static let dotSpacing: CGFloat = 14

        static let welcomeIconSize: CGFloat = 36
        static let welcomeSize: CGFloat = 23
        static let keyHeight: CGFloat = 76
        static let optionKeyWidth: CGFloat = 92
        static let tabKeyWidth: CGFloat = 116
        static let keyRadius: CGFloat = 16
        static let keySpacing: CGFloat = 10
        static let welcomeIconGap: CGFloat = 12
        static let welcomeGap: CGFloat = 40
        static let keySymbolSize: CGFloat = 22
        static let keySymbolInset = NSSize(width: 12, height: 8)
        static let keyNameInset = NSSize(width: 13, height: 10)
        static let checkmarkSize: CGFloat = 84
    }

    /// The small switcher panel on the second slide.
    enum GuideSample {
        static let radius: CGFloat = 20
        static let padding: CGFloat = 10
        static let headerHeight: CGFloat = 28
        static let headerTextSize: CGFloat = 11
        static let iconSize: CGFloat = 16
        static let iconGap: CGFloat = 8
        static let rowWidth: CGFloat = 310
        static let rowHeight: CGFloat = 34
        /// Shares its centre with the corner of the panel.
        static let rowRadius = radius - padding
        static let rowInset: CGFloat = 12
        static let shadowRadius: CGFloat = 16
        static let shadowDrop: CGFloat = 4
        static let shadowAlpha: CGFloat = 0.25
    }

    /// The drawing of System Settings on the third slide.
    enum GuideSettings {
        static let radius: CGFloat = 14
        static let padding: CGFloat = 13
        static let rowGap: CGFloat = 9
        static let titleSize: CGFloat = 11
        static let lightSize: CGFloat = 9
        static let lightGap: CGFloat = 5
        static let textSize: CGFloat = 12
        static let plusSize: CGFloat = 14
        static let partGap: CGFloat = 8
        static let badgeSize: CGFloat = 21
        static let keyHeight: CGFloat = 27
        static let keyRadius: CGFloat = 7
        static let keyPadding: CGFloat = 10
        static let keyGap: CGFloat = 6
        static let appIconSize: CGFloat = 15
        static let switchSize = NSSize(width: 28, height: 16)
        static let switchInset: CGFloat = 2
        static let edgeWidth: CGFloat = 1
        static let strongEdgeWidth: CGFloat = 2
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
