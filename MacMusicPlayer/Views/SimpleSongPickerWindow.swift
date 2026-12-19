import Cocoa
import Combine

class SimpleSongPickerWindow: NSPanel {
    private let playerManager: PlayerManager
    private let libraryManager: LibraryManager
    private weak var actionTarget: AppDelegate?
    private var searchField: NSTextField!
    private var tableView: NSTableView!
    private var contentHost: NSView!
    private var libraryButton: PickerButton!
    private var luckyButton: PickerButton!
    private var previousButton: PickerButton!
    private var playButton: PickerButton!
    private var nextButton: PickerButton!
    private var modeButton: PickerButton!
    private var moreButton: PickerButton!
    private weak var downloadMenuItem: NSMenuItem?
    private var emptyLabel: NSTextField!
    private var chooseFolderButton: NSButton!
    private var filteredTracks: [Track] = []
    private var displayedLibraryID: UUID?
    private var subscriptions = Set<AnyCancellable>()

    init(playerManager: PlayerManager, libraryManager: LibraryManager, actionTarget: AppDelegate) {
        self.playerManager = playerManager
        self.libraryManager = libraryManager
        self.actionTarget = actionTarget
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        level = .floating
        isReleasedWhenClosed = false
        hasShadow = true
        center()
        setupViews()
        playerManager.$playlist.receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.synchronizeLibrary()
        }.store(in: &subscriptions)
        for name in ["TrackChanged", "PlaybackStateChanged", "PlayModeChanged", "DownloadStateChanged"] {
            NotificationCenter.default.publisher(for: NSNotification.Name(name))
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    guard let self else { return }
                    self.reloadTracks(selectedID: self.selectedTrackID)
                    self.updateControls()
                }
                .store(in: &subscriptions)
        }
        NotificationCenter.default.publisher(for: NSNotification.Name("LibrariesChanged"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.synchronizeLibrary() }
            .store(in: &subscriptions)
        synchronizeLibrary()
    }

    override var canBecomeKey: Bool { true }

    private func setupViews() {
        guard let contentView else { return }
        contentHost = setupBackground(in: contentView)

        let header = NSView()
        header.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(header)
        let searchIcon = NSImageView()
        searchIcon.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
        searchIcon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        searchIcon.contentTintColor = .secondaryLabelColor
        searchIcon.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(searchIcon)
        searchField = makeSearchField()
        header.addSubview(searchField)

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(scroll)
        tableView = makeSongTable(doubleAction: #selector(playSelectedTrack))
        scroll.documentView = tableView

        emptyLabel = NSTextField(labelWithString: "")
        emptyLabel.font = .systemFont(ofSize: 13)
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.alignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(emptyLabel)
        chooseFolderButton = NSButton(title: "", target: self, action: #selector(chooseMusicFolder))
        chooseFolderButton.bezelStyle = .rounded
        chooseFolderButton.font = .systemFont(ofSize: 13, weight: .medium)
        chooseFolderButton.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(chooseFolderButton)
        let footer = NSView()
        footer.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(footer)
        for area in [header, footer] {
            let line = NSBox()
            line.boxType = .separator
            line.translatesAutoresizingMaskIntoConstraints = false
            contentHost.addSubview(line)
            NSLayoutConstraint.activate([
                line.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
                line.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
                line.heightAnchor.constraint(equalToConstant: 1),
                line.topAnchor.constraint(equalTo: area == header ? header.bottomAnchor : footer.topAnchor)
            ])
        }
        libraryButton = makeButton(symbol: "folder", title: "Music Libraries", action: #selector(showLibraries), size: 32)
        libraryButton.imagePosition = .imageLeading
        libraryButton.alignment = .center
        libraryButton.font = .systemFont(ofSize: 12)
        libraryButton.cell?.lineBreakMode = .byTruncatingTail
        luckyButton = makeButton(symbol: "wand.and.stars", title: "Feeling Lucky", action: #selector(feelingLucky), size: 32)
        previousButton = makeButton(symbol: "backward.end.fill", title: "Previous", action: #selector(playPrevious), size: 32)
        playButton = makeButton(symbol: "play.fill", title: "Play", action: #selector(togglePlayback), size: 32)
        nextButton = makeButton(symbol: "forward.end.fill", title: "Next", action: #selector(playNext), size: 32)
        modeButton = makeButton(symbol: "repeat", title: "Playback Mode", action: #selector(showModes), size: 28)
        moreButton = makeButton(symbol: "ellipsis", title: "More", action: #selector(showMore), size: 28)
        let transport = NSStackView(views: [luckyButton, previousButton, playButton, nextButton, modeButton])
        transport.orientation = .horizontal
        transport.alignment = .centerY
        transport.spacing = 10
        transport.setCustomSpacing(18, after: luckyButton)
        transport.setCustomSpacing(18, after: nextButton)
        transport.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(transport)
        footer.addSubview(libraryButton)
        footer.addSubview(moreButton)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: contentHost.topAnchor),
            header.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 52),
            searchIcon.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 20),
            searchIcon.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            searchIcon.widthAnchor.constraint(equalToConstant: 17),
            searchIcon.heightAnchor.constraint(equalToConstant: 17),
            searchField.leadingAnchor.constraint(equalTo: searchIcon.trailingAnchor, constant: 10),
            searchField.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -20),
            searchField.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor, constant: 8),
            scroll.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor, constant: -8),
            scroll.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -8),
            footer.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: 52),
            libraryButton.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 16),
            libraryButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            libraryButton.widthAnchor.constraint(lessThanOrEqualToConstant: 164),
            libraryButton.trailingAnchor.constraint(lessThanOrEqualTo: transport.leadingAnchor, constant: -14),
            transport.centerXAnchor.constraint(equalTo: footer.centerXAnchor),
            transport.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            moreButton.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -16),
            moreButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scroll.centerYAnchor, constant: -16),
            chooseFolderButton.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            chooseFolderButton.topAnchor.constraint(equalTo: emptyLabel.bottomAnchor, constant: 12)
        ])
        addBorder(to: contentHost)
    }

    override func makeKeyAndOrderFront(_ sender: Any?) {
        synchronizeLibrary()
        super.makeKeyAndOrderFront(sender)
        makeFirstResponder(searchField)
    }

    private var selectedTrackID: UUID? {
        guard filteredTracks.indices.contains(tableView.selectedRow) else { return nil }
        return filteredTracks[tableView.selectedRow].id
    }

    private func synchronizeLibrary() {
        let libraryID = libraryManager.currentLibrary?.id
        let libraryChanged = displayedLibraryID != libraryID
        if libraryChanged {
            displayedLibraryID = libraryID
            searchField.stringValue = ""
            filteredTracks = []
        }
        filterTracks(preservingSelection: !libraryChanged)
        updateControls()
    }

    private func filterTracks(preservingSelection: Bool) {
        let selectedID = preservingSelection ? selectedTrackID : nil
        let query = searchField.stringValue
        filteredTracks = playerManager.playlist.filter {
            query.isEmpty
                || $0.title.localizedCaseInsensitiveContains(query)
                || $0.artist.localizedCaseInsensitiveContains(query)
                || $0.fileName.localizedCaseInsensitiveContains(query)
        }
        reloadTracks(selectedID: selectedID)
        emptyLabel.isHidden = !filteredTracks.isEmpty
        emptyLabel.stringValue = NSLocalizedString(query.isEmpty ? "No Music Source" : "No results found", comment: "")
        let showCTA = filteredTracks.isEmpty && query.isEmpty
        chooseFolderButton.isHidden = !showCTA
        if showCTA {
            chooseFolderButton.title = NSLocalizedString("Choose Music Folder…", comment: "")
            chooseFolderButton.setAccessibilityLabel(chooseFolderButton.title)
        }
    }

    private func reloadTracks(selectedID: UUID?) {
        tableView.reloadData()
        tableView.deselectAll(nil)
        let preferredID = selectedID ?? (searchField.stringValue.isEmpty ? playerManager.currentTrack?.id : nil)
        let row = preferredID.flatMap { id in filteredTracks.firstIndex { $0.id == id } } ?? 0
        selectRow(row, scrollIntoView: selectedID == nil)
    }

    private func selectRow(_ row: Int, scrollIntoView: Bool = true) {
        guard filteredTracks.indices.contains(row) else { return }
        tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        if scrollIntoView {
            tableView.scrollRowToVisible(row)
        }
    }

    private func updateControls() {
        updateDownloadMenuItem()
        let name = libraryManager.currentLibrary?.name ?? NSLocalizedString("Music Libraries", comment: "")
        libraryButton.title = name
        libraryButton.toolTip = name
        libraryButton.setAccessibilityLabel(NSLocalizedString("Music Libraries", comment: "") + ": " + name)
        libraryButton.isEnabled = !libraryManager.libraries.isEmpty
        let hasTracks = !playerManager.playlist.isEmpty
        luckyButton.isEnabled = hasTracks
        previousButton.isEnabled = hasTracks
        nextButton.isEnabled = hasTracks
        playButton.isEnabled = hasTracks && playerManager.currentTrack != nil
        let playTitle = NSLocalizedString(playerManager.isPlaying ? "Pause" : "Play", comment: "")
        playButton.toolTip = playTitle
        playButton.setAccessibilityLabel(playTitle)
        playButton.image = NSImage(systemSymbolName: playerManager.isPlaying ? "pause.fill" : "play.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .regular))
        let modeTitle = NSLocalizedString("Playback Mode", comment: "") + ": " + playerManager.playMode.localizedString
        modeButton.toolTip = modeTitle
        modeButton.setAccessibilityLabel(modeTitle)
        let symbol: String
        switch playerManager.playMode {
        case .sequential: symbol = "repeat"
        case .singleLoop: symbol = "repeat.1"
        case .random: symbol = "shuffle"
        }
        modeButton.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .regular))
    }

    private func popUp(_ menu: NSMenu, above button: NSButton) {
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 6), in: button)
    }

    @objc private func showLibraries() {
        let menu = NSMenu()
        for library in libraryManager.libraries {
            let item = NSMenuItem(title: library.name, action: #selector(switchLibrary(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = library.id
            item.state = library.id == libraryManager.currentLibrary?.id ? .on : .off
            menu.addItem(item)
        }
        popUp(menu, above: libraryButton)
    }

    @objc private func switchLibrary(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        libraryManager.switchLibrary(id: id)
        synchronizeLibrary()
    }

    @objc private func showModes() {
        let menu = NSMenu()
        for mode in PlayMode.allCases {
            let item = NSMenuItem(title: mode.localizedString, action: #selector(setMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode
            item.state = mode == playerManager.playMode ? .on : .off
            menu.addItem(item)
        }
        popUp(menu, above: modeButton)
    }

    @objc private func setMode(_ sender: NSMenuItem) {
        guard let mode = sender.representedObject as? PlayMode else { return }
        playerManager.playMode = mode
        updateControls()
    }

    @objc private func showMore() {
        let menu = NSMenu()
        for (title, symbol, action) in [
            ("Download Music", "square.and.arrow.down", #selector(showDownloads)),
            ("Settings", "gearshape", #selector(showSettings))
        ] {
            let item = NSMenuItem(title: NSLocalizedString(title, comment: ""), action: action, keyEquivalent: "")
            item.target = self
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            if title == "Download Music" {
                downloadMenuItem = item
                updateDownloadMenuItem()
            }
            menu.addItem(item)
        }
        let menuTop = moreButton.isFlipped ? -menu.size.height - 6 : moreButton.bounds.maxY + menu.size.height + 6
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: menuTop), in: moreButton)
    }

    private func updateDownloadMenuItem() {
        guard let item = downloadMenuItem else { return }
        let title = NSLocalizedString("Download Music", comment: "")
        if actionTarget?.isDownloading == true {
            let runningTitle = title + " · " + NSLocalizedString("Downloading", comment: "")
            item.title = runningTitle
            item.attributedTitle = NSAttributedString(
                string: runningTitle,
                attributes: [.foregroundColor: NSColor.controlAccentColor]
            )
            item.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: nil)
        } else {
            item.title = title
            item.attributedTitle = nil
            item.image = NSImage(systemSymbolName: "square.and.arrow.down", accessibilityDescription: nil)
        }
    }

    @objc private func showDownloads() {
        actionTarget?.showDownloadWindow()
    }

    @objc private func showSettings() { actionTarget?.showConfigWindow() }
    @objc private func chooseMusicFolder() { actionTarget?.addNewLibrary() }
    @objc private func feelingLucky() { playerManager.feelingLucky() }
    @objc private func playPrevious() { playerManager.playPrevious() }
    @objc private func playNext() { playerManager.playNext() }

    @objc private func togglePlayback() {
        if playerManager.isPlaying { playerManager.pause() } else { playerManager.play() }
    }

    @objc private func playSelectedTrack() {
        guard let id = selectedTrackID,
              let index = playerManager.playlist.firstIndex(where: { $0.id == id }) else { return }
        playerManager.playTrack(at: index)
        close()
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: playSelectedTrack()
        case 53: close()
        case 49:
            guard let id = selectedTrackID else { return }
            if playerManager.currentTrack?.id == id { togglePlayback() } else { playSelectedTrack() }
        default:
            if !event.modifierFlags.contains(.command), !event.modifierFlags.contains(.control),
               let characters = event.characters, characters.rangeOfCharacter(from: .alphanumerics) != nil {
                makeFirstResponder(searchField)
                searchField.currentEditor()?.keyDown(with: event)
            } else {
                super.keyDown(with: event)
            }
        }
    }
}

extension SimpleSongPickerWindow: NSTableViewDataSource {
    func numberOfRows(in tableView: NSTableView) -> Int { filteredTracks.count }
}

extension SimpleSongPickerWindow: NSTableViewDelegate {
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { PickerRowView() }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard filteredTracks.indices.contains(row) else { return nil }
        let track = filteredTracks[row]
        return makeTrackCell(in: tableView, track: track, current: track.id == playerManager.currentTrack?.id, playing: playerManager.isPlaying)
    }

    func tableView(_ tableView: NSTableView, shouldTypeSelectFor event: NSEvent, withCurrentSearch searchString: String?) -> Bool { false }
}

extension SimpleSongPickerWindow: NSTextFieldDelegate {
    func controlTextDidChange(_ obj: Notification) { filterTracks(preservingSelection: false) }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)): playSelectedTrack()
        case #selector(NSResponder.cancelOperation(_:)): close()
        case #selector(NSResponder.moveUp(_:)): selectRow(max(0, tableView.selectedRow - 1))
        case #selector(NSResponder.moveDown(_:)): selectRow(tableView.selectedRow + 1)
        default: return false
        }
        return true
    }
}
