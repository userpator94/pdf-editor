import SwiftUI
import AppKit
import PDFKit
import Combine
import PDFEditorCore

/// Кэш миниатюр, привязанный к объекту страницы и её повороту внутри текущего PDFDocument.
/// Не зависит от индекса страницы: перестановка/удаление/вставка не дают чужих превью,
/// а поворот меняет ключ и заставляет перерисовать миниатюру.
final class ThumbnailStore {
    private struct Key: Hashable {
        let pageID: ObjectIdentifier
        let rotation: Int
    }

    private var images: [Key: NSImage] = [:]
    private var documentID: ObjectIdentifier?

    func thumbnail(for page: PDFPage, document: PDFDocument) -> NSImage {
        let currentDocID = ObjectIdentifier(document)
        if documentID != currentDocID {
            documentID = currentDocID
            images.removeAll()
        }
        let key = Key(pageID: ObjectIdentifier(page), rotation: page.rotation)
        if let cached = images[key] { return cached }
        let image = page.thumbnail(of: NSSize(width: 192, height: 256), for: .mediaBox)
        images[key] = image
        return image
    }
}

// MARK: - Ячейка миниатюры (AppKit)

final class ThumbCellView: NSTableCellView {
    private let container = NSView()
    private let thumbView = NSImageView()
    private let numberLabel = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        container.wantsLayer = true
        container.layer?.cornerRadius = 3
        container.layer?.backgroundColor = NSColor.white.cgColor
        container.layer?.borderWidth = 1
        container.layer?.borderColor = NSColor.gray.withAlphaComponent(0.3).cgColor
        container.layer?.masksToBounds = true

        thumbView.imageScaling = .scaleProportionallyUpOrDown
        thumbView.imageAlignment = .alignCenter
        container.addSubview(thumbView)
        addSubview(container)

        numberLabel.alignment = .center
        numberLabel.font = .systemFont(ofSize: 11)
        numberLabel.textColor = .secondaryLabelColor
        addSubview(numberLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }

    var image: NSImage? { thumbView.image }

    func configure(image: NSImage, index: Int, isCurrent: Bool) {
        thumbView.image = image
        numberLabel.stringValue = "\(index + 1)"
        setCurrent(isCurrent)
    }

    func setCurrent(_ isCurrent: Bool) {
        container.layer?.borderWidth = isCurrent ? 2 : 1
        container.layer?.borderColor = (isCurrent ? NSColor.controlAccentColor : NSColor.gray.withAlphaComponent(0.3)).cgColor
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let w: CGFloat = 100
        let h: CGFloat = 132
        let x = max(0, (bounds.width - w) / 2)
        container.frame = NSRect(x: x, y: 4, width: w, height: h)
        thumbView.frame = container.bounds.insetBy(dx: 3, dy: 3)
        numberLabel.frame = NSRect(x: 0, y: 4 + h + 2, width: bounds.width, height: 14)
    }
}

// MARK: - Таблица с контекстным меню

final class ThumbTableView: NSTableView {
    var contextMenuProvider: ((Int) -> NSMenu?)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        let row = self.row(at: point)
        guard row >= 0 else { return nil }
        if !selectedRowIndexes.contains(row) {
            selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        return contextMenuProvider?(row)
    }
}

// MARK: - Контроллер панели страниц

final class ThumbnailSidebarController: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let model: DocumentModel
    let document: PDFDocumentFile

    let rootView = NSView()
    private let tableView = ThumbTableView()
    private let scrollView = NSScrollView()
    private let store = ThumbnailStore()

    private var cancellables: [AnyCancellable] = []
    private var isSyncingSelection = false

    private let pageType = NSPasteboard.PasteboardType("local.pdfeditor.page-row")
    private let rowHeight: CGFloat = 160
    private let cellID = NSUserInterfaceItemIdentifier("ThumbCell")

    init(model: DocumentModel, document: PDFDocumentFile) {
        self.model = model
        self.document = document
        super.init()
        setupUI()
        observeModel()
    }

    // MARK: Setup

    private func setupUI() {
        rootView.translatesAutoresizingMaskIntoConstraints = true

        // Заголовок
        let titleLabel = NSTextField(labelWithString: "Страницы")
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let addButton = FixedSizeButton(frame: NSRect(x: 0, y: 0, width: 24, height: 22))
        addButton.isBordered = false
        addButton.setButtonType(.momentaryChange)
        addButton.imagePosition = .imageOnly
        addButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        addButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "Добавить страницы")
        addButton.toolTip = "Добавить страницы"
        addButton.target = self
        addButton.action = #selector(showAddMenu(_:))
        addButton.translatesAutoresizingMaskIntoConstraints = false

        let header = NSView()
        header.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(titleLabel)
        header.addSubview(addButton)
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            addButton.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -8),
            addButton.centerYAnchor.constraint(equalTo: header.centerYAnchor),
        ])

        // Таблица
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("page"))
        column.resizingMask = .autoresizingMask
        column.width = 180
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = rowHeight
        tableView.intercellSpacing = NSSize(width: 0, height: 4)
        tableView.backgroundColor = .clear
        tableView.selectionHighlightStyle = .regular
        tableView.allowsMultipleSelection = true
        tableView.allowsEmptySelection = true
        tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        tableView.dataSource = self
        tableView.delegate = self
        tableView.registerForDraggedTypes([pageType])
        tableView.setDraggingSourceOperationMask(.move, forLocal: true)
        tableView.contextMenuProvider = { [weak self] row in self?.makeContextMenu(for: row) }

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        rootView.addSubview(header)
        rootView.addSubview(scrollView)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: rootView.topAnchor),
            header.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 36),
            scrollView.topAnchor.constraint(equalTo: header.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),
        ])
    }

    private func observeModel() {
        // Любая операция/Undo/загрузка увеличивает revision — перезагружаем таблицу
        // синхронно, чтобы не зависеть от доставки через очередь главного потока.
        model.$revision
            .sink { [weak self] _ in self?.reloadAll() }
            .store(in: &cancellables)

        // @Published отдаёт новое значение до записи в свойство, поэтому используем аргумент.
        model.$currentPageIndex
            .sink { [weak self] newValue in self?.syncFromModel(currentPage: newValue) }
            .store(in: &cancellables)
    }

    // MARK: Reload / sync

    private func reloadAll() {
        guard !isSyncingSelection else { return }
        tableView.reloadData()
        syncFromModel()
    }

    private func syncFromModel(currentPage: Int? = nil) {
        guard model.pageCount > 0 else { return }
        let current = currentPage ?? model.currentPageIndex
        let currentClamped = min(max(current, 0), model.pageCount - 1)

        var desired = model.selectedPageIndexes.filter { $0 >= 0 && $0 < model.pageCount }
        if desired.isEmpty || !desired.contains(currentClamped) {
            desired = [currentClamped]
        }
        let desiredIndexes = IndexSet(desired)

        isSyncingSelection = true
        if tableView.selectedRowIndexes != desiredIndexes {
            tableView.selectRowIndexes(desiredIndexes, byExtendingSelection: false)
        }
        isSyncingSelection = false

        let targetSelection = Set(desired)
        if model.selectedPageIndexes != targetSelection {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.model.selectedPageIndexes != targetSelection else { return }
                self.model.selectedPageIndexes = targetSelection
            }
        }

        updateVisibleBorders(current: currentClamped)
        if currentClamped >= 0 && currentClamped < model.pageCount {
            tableView.scrollRowToVisible(currentClamped)
        }
    }

    private func updateVisibleBorders(current: Int) {
        let visible = tableView.rows(in: tableView.visibleRect)
        guard visible.length > 0 else { return }
        let upper = min(visible.location + visible.length, model.pageCount)
        guard visible.location < upper else { return }
        for row in visible.location..<upper where row >= 0 {
            if let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? ThumbCellView {
                cell.setCurrent(current == row)
            }
        }
    }

    // MARK: NSTableViewDataSource

    func numberOfRows(in tableView: NSTableView) -> Int {
        model.pageCount
    }

    // MARK: NSTableViewDelegate

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        rowHeight
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = (tableView.makeView(withIdentifier: cellID, owner: nil) as? ThumbCellView) ?? {
            let newCell = ThumbCellView()
            newCell.identifier = cellID
            return newCell
        }()
        guard let page = model.page(at: row), let pdf = model.document else { return cell }
        let image = store.thumbnail(for: page, document: pdf)
        cell.configure(image: image, index: row, isCurrent: model.currentPageIndex == row)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isSyncingSelection else { return }
        let newSet = Set(tableView.selectedRowIndexes)
        if model.selectedPageIndexes != newSet {
            model.selectedPageIndexes = newSet
        }
        if let first = newSet.sorted().first, model.currentPageIndex != first {
            model.currentPageIndex = first
        }
    }

    // MARK: Drag & Drop (reorder)

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        let item = NSPasteboardItem()
        item.setString(String(row), forType: pageType)
        return item
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation dropOperation: NSTableView.DropOperation) -> NSDragOperation {
        guard dropOperation == .above else { return [] }
        guard let s = info.draggingPasteboard.string(forType: pageType), let source = Int(s) else { return [] }
        // Бросок на собственное место — не принимаем.
        if row == source || row == source + 1 { return [] }
        return .move
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        guard dropOperation == .above,
              let s = info.draggingPasteboard.string(forType: pageType),
              let source = Int(s) else { return false }
        if row == source || row == source + 1 { return false }
        model.movePages(IndexSet(integer: source), to: row)
        reloadAll()
        return true
    }

    // MARK: Context menu

    private func selectRow(_ row: Int) {
        model.selectedPageIndexes = [row]
        model.currentPageIndex = row
        syncFromModel()
    }

    private func makeContextMenu(for row: Int) -> NSMenu? {
        let menu = NSMenu()
        menu.autoenablesItems = false

        func add(_ title: String, _ action: Selector, enabled: Bool = true) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.tag = row
            item.isEnabled = enabled
            menu.addItem(item)
        }

        add("Переместить вверх", #selector(menuMoveUp(_:)), enabled: row > 0)
        add("Переместить вниз", #selector(menuMoveDown(_:)), enabled: row < model.pageCount - 1)
        menu.addItem(.separator())
        add("Повернуть вправо", #selector(menuRotateRight(_:)))
        add("Повернуть влево", #selector(menuRotateLeft(_:)))
        menu.addItem(.separator())
        add("Дублировать", #selector(menuDuplicate(_:)))
        add("Удалить", #selector(menuDelete(_:)))
        menu.addItem(.separator())
        add("Извлечь в новый файл…", #selector(menuExtract(_:)))
        return menu
    }

    @objc private func menuMoveUp(_ sender: NSMenuItem) {
        let row = sender.tag
        guard row > 0 else { return }
        model.movePages(IndexSet(integer: row), to: row - 1)
    }

    @objc private func menuMoveDown(_ sender: NSMenuItem) {
        let row = sender.tag
        guard row < model.pageCount - 1 else { return }
        model.movePages(IndexSet(integer: row), to: row + 2)
    }

    @objc private func menuRotateRight(_ sender: NSMenuItem) {
        selectRow(sender.tag)
        document.rotateClockwise(nil)
    }

    @objc private func menuRotateLeft(_ sender: NSMenuItem) {
        selectRow(sender.tag)
        document.rotateCounterclockwise(nil)
    }

    @objc private func menuDuplicate(_ sender: NSMenuItem) {
        selectRow(sender.tag)
        document.duplicatePages(nil)
    }

    @objc private func menuDelete(_ sender: NSMenuItem) {
        selectRow(sender.tag)
        document.deletePages(nil)
    }

    @objc private func menuExtract(_ sender: NSMenuItem) {
        selectRow(sender.tag)
        document.extractSelected()
    }

    // MARK: Add menu

    @objc private func showAddMenu(_ sender: NSButton) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let items: [(String, Selector)] = [
            ("Вставить пустую страницу", #selector(addBlankPage(_:))),
            ("Вставить страницы из PDF…", #selector(addPagesFromPDF(_:))),
            ("Вставить изображение как страницу…", #selector(addImagePage(_:))),
        ]
        for (title, action) in items {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        _ = menu.popUp(positioning: nil, at: NSPoint(x: 0, y: 0), in: sender)
    }

    @objc private func addBlankPage(_ sender: Any?) { document.insertBlankPage(nil) }
    @objc private func addPagesFromPDF(_ sender: Any?) { document.insertPagesFromPDF() }
    @objc private func addImagePage(_ sender: Any?) { document.insertImageAsPage() }
}

// MARK: - SwiftUI-обёртка

struct ThumbnailSidebar: NSViewRepresentable {
    let model: DocumentModel
    let document: PDFDocumentFile

    func makeCoordinator() -> ThumbnailSidebarController {
        ThumbnailSidebarController(model: model, document: document)
    }

    func makeNSView(context: Context) -> NSView {
        context.coordinator.rootView
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
