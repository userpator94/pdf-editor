import AppKit

/// Собирает главное меню приложения программно.
enum MainMenu {

    static func install(appDelegate: AppDelegate) -> NSMenu {
        let mainMenu = NSMenu()

        // Приложение
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenuItem.submenu = appMenu
        appMenu.addItem(withTitle: "О программе PDF Editor",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Скрыть PDF Editor",
                        action: #selector(NSApplication.hide(_:)),
                        keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Скрыть остальные",
                                         action: #selector(NSApplication.hideOtherApplications(_:)),
                                         keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Показать все",
                        action: #selector(NSApplication.unhideAllApplications(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Завершить PDF Editor",
                        action: #selector(NSApplication.terminate(_:)),
                        keyEquivalent: "q")

        // Файл
        let fileMenuItem = NSMenuItem()
        mainMenu.addItem(fileMenuItem)
        let fileMenu = NSMenu(title: "Файл")
        fileMenuItem.submenu = fileMenu
        fileMenu.addItem(withTitle: "Открыть…", action: Selector(("openDocument:")), keyEquivalent: "o")
        let recentItem = fileMenu.addItem(withTitle: "Открыть недавние", action: nil, keyEquivalent: "")
        let recentMenu = NSMenu(title: "Открыть недавние")
        recentItem.submenu = recentMenu
        recentMenu.delegate = appDelegate
        appDelegate.recentSubmenu = recentMenu
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Закрыть", action: Selector(("performClose:")), keyEquivalent: "w")
        fileMenu.addItem(withTitle: "Сохранить", action: Selector(("saveDocument:")), keyEquivalent: "s")
        let saveAs = fileMenu.addItem(withTitle: "Сохранить как…", action: Selector(("saveDocumentAs:")), keyEquivalent: "s")
        saveAs.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Экспортировать страницы…", action: Selector(("exportPages:")), keyEquivalent: "e")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Печать…", action: Selector(("printDocument:")), keyEquivalent: "p")

        // Правка
        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "Правка")
        editMenuItem.submenu = editMenu
        editMenu.addItem(withTitle: "Отменить", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: "Повторить", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Вырезать", action: Selector(("cut:")), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Копировать", action: Selector(("copy:")), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Вставить", action: Selector(("paste:")), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Удалить", action: Selector(("delete:")), keyEquivalent: "")
        editMenu.addItem(withTitle: "Выделить всё", action: Selector(("selectAll:")), keyEquivalent: "a")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Найти", action: Selector(("find:")), keyEquivalent: "f")
        editMenu.addItem(withTitle: "Найти далее", action: Selector(("findNext:")), keyEquivalent: "g")
        let findPrev = editMenu.addItem(withTitle: "Найти назад", action: Selector(("findPrevious:")), keyEquivalent: "g")
        findPrev.keyEquivalentModifierMask = [.command, .shift]

        // Вставка
        let insertMenuItem = NSMenuItem()
        mainMenu.addItem(insertMenuItem)
        let insertMenu = NSMenu(title: "Вставка")
        insertMenuItem.submenu = insertMenu
        insertMenu.addItem(withTitle: "Пустая страница", action: Selector(("insertBlankPage:")), keyEquivalent: "")
        insertMenu.addItem(withTitle: "Страницы из PDF…", action: Selector(("insertPagesFromPDF:")), keyEquivalent: "")
        insertMenu.addItem(withTitle: "Изображение как страницу…", action: Selector(("insertImageAsPage:")), keyEquivalent: "")

        // Страница
        let pageMenuItem = NSMenuItem()
        mainMenu.addItem(pageMenuItem)
        let pageMenu = NSMenu(title: "Страница")
        pageMenuItem.submenu = pageMenu
        pageMenu.addItem(withTitle: "Повернуть вправо", action: Selector(("rotateClockwise:")), keyEquivalent: "r")
        let rotateLeft = pageMenu.addItem(withTitle: "Повернуть влево", action: Selector(("rotateCounterclockwise:")), keyEquivalent: "r")
        rotateLeft.keyEquivalentModifierMask = [.command, .shift]
        pageMenu.addItem(.separator())
        pageMenu.addItem(withTitle: "Дублировать", action: Selector(("duplicatePages:")), keyEquivalent: "d")
        pageMenu.addItem(withTitle: "Удалить", action: Selector(("deletePages:")), keyEquivalent: "")
        pageMenu.addItem(.separator())
        pageMenu.addItem(withTitle: "Извлечь в новый файл…", action: Selector(("extractPages:")), keyEquivalent: "")

        // Вид
        let viewMenuItem = NSMenuItem()
        mainMenu.addItem(viewMenuItem)
        let viewMenu = NSMenu(title: "Вид")
        viewMenuItem.submenu = viewMenu
        let thumbnails = viewMenu.addItem(withTitle: "Миниатюры", action: Selector(("toggleThumbnails:")), keyEquivalent: "1")
        thumbnails.keyEquivalentModifierMask = [.command, .option]
        let inspector = viewMenu.addItem(withTitle: "Инспектор", action: Selector(("toggleInspector:")), keyEquivalent: "2")
        inspector.keyEquivalentModifierMask = [.command, .option]
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Увеличить", action: Selector(("zoomIn:")), keyEquivalent: "+")
        viewMenu.addItem(withTitle: "Уменьшить", action: Selector(("zoomOut:")), keyEquivalent: "-")
        viewMenu.addItem(withTitle: "По размеру страницы", action: Selector(("zoomToFit:")), keyEquivalent: "0")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Во весь экран", action: Selector(("toggleFullScreen:")), keyEquivalent: "f")

        // Окно
        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "Окно")
        windowMenuItem.submenu = windowMenu
        windowMenu.addItem(withTitle: "Свернуть", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Закрыть окно", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
        return mainMenu
    }
}
