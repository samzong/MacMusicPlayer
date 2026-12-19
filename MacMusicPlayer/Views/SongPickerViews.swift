import Cocoa

private enum PanelCornerMetrics {
    static let panelRadius: CGFloat = 20
    static let selectionRadius: CGFloat = 10
}

private func applyContinuousPanelCorners(to view: NSView) {
    view.wantsLayer = true
    view.layer?.cornerRadius = PanelCornerMetrics.panelRadius
    view.layer?.cornerCurve = .continuous
    view.layer?.masksToBounds = true
}

private final class PanelBorderView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: PanelCornerMetrics.panelRadius,
            yRadius: PanelCornerMetrics.panelRadius
        )
        NSColor.labelColor.withAlphaComponent(0.12).setStroke()
        path.lineWidth = 1
        path.stroke()
    }
}

final class PickerButton: NSButton {
    private var hovering = false

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        hovering = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        if isEnabled && (hovering || cell?.isHighlighted == true) {
            NSColor.labelColor.withAlphaComponent(cell?.isHighlighted == true ? 0.12 : 0.06).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
        }
        super.draw(dirtyRect)
    }
}

final class PickerRowView: NSTableRowView {
    private var hovering = false

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        hovering = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        needsDisplay = true
    }

    override var isSelected: Bool {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        if isSelected || hovering {
            NSColor.labelColor.withAlphaComponent(isSelected ? 0.08 : 0.05).setFill()
            NSBezierPath(
                roundedRect: bounds.insetBy(dx: 0, dy: 2),
                xRadius: PanelCornerMetrics.selectionRadius,
                yRadius: PanelCornerMetrics.selectionRadius
            ).fill()
        }
    }

    override func drawSelection(in dirtyRect: NSRect) {}
}

private final class PickerTableView: NSTableView {
    override func keyDown(with event: NSEvent) {
        if [36, 76, 53, 49].contains(event.keyCode) {
            window?.keyDown(with: event)
        } else {
            super.keyDown(with: event)
        }
    }
}

extension SimpleSongPickerWindow {
    func setupBackground(in contentView: NSView) -> NSView {
        applyContinuousPanelCorners(to: contentView)
        if #available(macOS 26.0, *) {
            let glassView = NSGlassEffectView()
            glassView.cornerRadius = PanelCornerMetrics.panelRadius
            glassView.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(glassView)

            NSLayoutConstraint.activate([
                glassView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
                glassView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
                glassView.topAnchor.constraint(equalTo: contentView.topAnchor),
                glassView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
            ])

            let host = NSView()
            host.translatesAutoresizingMaskIntoConstraints = false
            applyContinuousPanelCorners(to: host)
            glassView.contentView = host
            NSLayoutConstraint.activate([
                host.leadingAnchor.constraint(equalTo: glassView.leadingAnchor),
                host.trailingAnchor.constraint(equalTo: glassView.trailingAnchor),
                host.topAnchor.constraint(equalTo: glassView.topAnchor),
                host.bottomAnchor.constraint(equalTo: glassView.bottomAnchor)
            ])
            return host
        } else {
            let visualEffect = NSVisualEffectView()
            visualEffect.material = .hudWindow
            visualEffect.blendingMode = .behindWindow
            visualEffect.state = .active
            applyContinuousPanelCorners(to: visualEffect)
            visualEffect.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(visualEffect)

            NSLayoutConstraint.activate([
                visualEffect.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
                visualEffect.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
                visualEffect.topAnchor.constraint(equalTo: contentView.topAnchor),
                visualEffect.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
            ])

            return visualEffect
        }
    }

    func makeSearchField() -> NSTextField {
        let searchField = NSTextField()
        searchField.placeholderString = NSLocalizedString("search_songs_placeholder", comment: "")
        searchField.toolTip = NSLocalizedString("operation_hints", comment: "")
        searchField.setAccessibilityLabel(NSLocalizedString("Search", comment: ""))
        searchField.isBezeled = false
        searchField.isBordered = false
        searchField.drawsBackground = false
        searchField.focusRingType = .none
        searchField.font = .systemFont(ofSize: 17)
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false
        return searchField
    }

    func makeSongTable(doubleAction: Selector) -> NSTableView {
        let tableView = PickerTableView()
        tableView.delegate = self
        tableView.dataSource = self
        tableView.headerView = nil
        tableView.rowSizeStyle = .custom
        tableView.rowHeight = 40
        tableView.intercellSpacing = .zero
        tableView.target = self
        tableView.doubleAction = doubleAction
        tableView.backgroundColor = .clear
        tableView.selectionHighlightStyle = .none
        tableView.focusRingType = .none
        tableView.gridStyleMask = []
        tableView.setAccessibilityLabel(NSLocalizedString("Browse Songs", comment: ""))
        tableView.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("track")))
        return tableView
    }

    func addBorder(to contentHost: NSView) {
        let border = PanelBorderView()
        border.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(border)
        NSLayoutConstraint.activate([
            border.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            border.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
            border.topAnchor.constraint(equalTo: contentHost.topAnchor),
            border.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor)
        ])
    }

    func makeButton(symbol: String, title: String, action: Selector, size: CGFloat) -> PickerButton {
        let button = PickerButton()
        button.title = ""
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size == 32 ? 15 : 13, weight: .regular))
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.setButtonType(.momentaryChange)
        button.contentTintColor = .labelColor
        button.toolTip = NSLocalizedString(title, comment: "")
        button.setAccessibilityLabel(button.toolTip)
        button.target = self
        button.action = action
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: size).isActive = true
        if title != "Music Libraries" {
            button.widthAnchor.constraint(equalToConstant: size).isActive = true
        }
        return button
    }

    func makeTrackCell(in tableView: NSTableView, track: Track, current: Bool, playing: Bool) -> NSTableCellView {
        let identifier = NSUserInterfaceItemIdentifier("TrackCell")
        let cell = (tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView) ?? NSTableCellView()
        if cell.textField == nil {
            cell.identifier = identifier
            let title = NSTextField(labelWithString: "")
            title.font = .systemFont(ofSize: 13)
            title.textColor = .labelColor
            title.lineBreakMode = .byTruncatingTail
            title.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(title)
            cell.textField = title
            let artist = NSTextField(labelWithString: "")
            artist.font = .systemFont(ofSize: 11)
            artist.textColor = .secondaryLabelColor
            artist.lineBreakMode = .byTruncatingTail
            artist.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(artist)
            cell.setAccessibilityElement(true)
            NSLayoutConstraint.activate([
                title.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 12),
                title.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -12),
                title.topAnchor.constraint(equalTo: cell.topAnchor, constant: 3),
                artist.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 12),
                artist.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -12),
                artist.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 1)
            ])
        }
        cell.textField?.stringValue = track.title
        cell.textField?.textColor = current ? .controlAccentColor : .labelColor
        cell.textField?.font = .systemFont(ofSize: 13, weight: current ? .semibold : .regular)
        let artistLabel = cell.subviews.compactMap { $0 as? NSTextField }.first { $0 !== cell.textField }
        artistLabel?.stringValue = track.artist
        let state = current ? ", " + NSLocalizedString(playing ? "Pause" : "Play", comment: "") : ""
        cell.setAccessibilityLabel(track.title + " — " + track.artist + state)
        return cell
    }
}
