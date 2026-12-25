import AppKit

/// The window list. It never becomes key and never activates this app, so the current
/// app keeps keyboard focus while the list is open.
public final class SwitcherPanel: NSPanel, NSTableViewDataSource, NSTableViewDelegate {
    public struct Row {
        let title: String
        let isMinimised: Bool

        public init(title: String, isMinimised: Bool) {
            self.title = title
            self.isMinimised = isMinimised
        }
    }

    public var onClick: ((Int) -> Void)?

    private let table = FirstMouseTableView()
    private let scroll = NSScrollView()
    private var rows: [Row] = []
    private var icon: NSImage?

    private static let cornerRadius: CGFloat = 14

    public init() {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: true)
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none

        table.addTableColumn(NSTableColumn(identifier: .init("window")))
        table.headerView = nil
        table.style = .inset
        table.rowHeight = 34
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.allowsEmptySelection = true
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(rowClicked)

        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true

        let background = NSVisualEffectView()
        background.material = .menu
        background.state = .active
        background.maskImage = Self.roundedMask(radius: Self.cornerRadius)
        background.addSubview(scroll)
        contentView = background
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }

    /// Fills and positions the list without showing it.
    public func prepare(rows: [Row], icon: NSImage?, selected: Int, on screen: NSRect) {
        self.rows = rows
        self.icon = icon
        table.reloadData()
        let width = min(600, screen.width - 80)
        // The inset table style adds its own space above the first and below the last row.
        let inset = table.rect(ofRow: 0).minY
        let wanted = CGFloat(rows.count) * table.rowHeight + 2 * inset
        let size = NSSize(width: width, height: min(wanted, screen.height * 0.7))
        setFrame(
            NSRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2,
                   width: size.width, height: size.height),
            display: false)
        scroll.frame = NSRect(origin: .zero, size: size)
        select(selected)
    }

    public func select(_ index: Int) {
        guard rows.indices.contains(index) else { return }
        table.selectRowIndexes([index], byExtendingSelection: false)
        table.scrollRowToVisible(index)
    }

    /// Hides the list and forgets the window titles.
    public func dismiss() {
        orderOut(nil)
        rows = []
        icon = nil
        table.reloadData()
    }

    @objc private func rowClicked() {
        if table.clickedRow >= 0 { onClick?(table.clickedRow) }
    }

    // MARK: Table

    public func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    public func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        EmphasizedRowView()
    }

    public func tableView(
        _ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int
    ) -> NSView? {
        RowCell(rows[row], icon: icon)
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let side = 2 * radius + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

/// The panel is never key, so the first click must already count.
private final class FirstMouseTableView: NSTableView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Draws the active selection colour although the panel is not key.
private final class EmphasizedRowView: NSTableRowView {
    override var isEmphasized: Bool {
        get { true }
        set {}
    }
}

private final class RowCell: NSTableCellView {
    init(_ row: SwitcherPanel.Row, icon: NSImage?) {
        super.init(frame: .zero)
        let image = NSImageView(image: icon ?? NSImage())
        let title = NSTextField(labelWithString: row.title.isEmpty ? "Untitled window" : row.title)
        // Chrome and VS Code titles differ at both ends, so shorten the middle.
        title.lineBreakMode = .byTruncatingMiddle
        title.maximumNumberOfLines = 1
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        title.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let state = NSTextField(labelWithString: row.isMinimised ? "Minimised" : "")
        state.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        state.textColor = .secondaryLabelColor
        textField = title
        imageView = image

        for view in [image, title, state] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            image.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            image.widthAnchor.constraint(equalToConstant: 22),
            image.heightAnchor.constraint(equalToConstant: 22),
            title.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 8),
            state.leadingAnchor.constraint(equalTo: title.trailingAnchor, constant: 8),
            state.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}
