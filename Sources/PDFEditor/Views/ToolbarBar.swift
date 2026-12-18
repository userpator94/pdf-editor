import SwiftUI
import PDFEditorCore

struct ToolbarBar: View {
    @ObservedObject var model: DocumentModel
    let document: PDFDocumentFile

    @FocusState private var searchFocused: Bool

    var body: some View {
        HStack(spacing: 5) {
            // Файл
            TBButton("folder", "Открыть PDF") { send("openDocument:") }
            TBButton("square.and.arrow.down", "Сохранить") { send("saveDocument:") }
            TBButton("square.and.arrow.up", "Экспортировать страницы…") { document.exportSelectedPages() }
            TBButton("printer", "Печать") { document.printDocument() }

            Divider().frame(height: 20)

            // Отмена
            TBButton("arrow.uturn.backward", "Отменить", disabled: !model.undoManager.canUndo) { document.undo(nil) }
            TBButton("arrow.uturn.forward", "Повторить", disabled: !model.undoManager.canRedo) { document.redo(nil) }

            Divider().frame(height: 20)

            // Страницы
            TBButton("rotate.left", "Повернуть влево") { document.rotateCounterclockwise(nil) }
            TBButton("rotate.right", "Повернуть вправо") { document.rotateClockwise(nil) }
            TBButton("doc.on.doc", "Дублировать") { document.duplicatePages(nil) }
            TBButton("trash", "Удалить") { document.deletePages(nil) }
            TBButton("square.and.arrow.up.on.square", "Извлечь в новый файл…") { document.extractSelected() }

            Divider().frame(height: 20)

            // Вставка
            TBButton("doc.badge.plus", "Вставить страницы из PDF…") { document.insertPagesFromPDF() }
            TBButton("photo.badge.plus", "Вставить изображение как страницу…") { document.insertImageAsPage() }
            TBButton("plus.square", "Вставить пустую страницу") { document.insertBlankPage(nil) }

            Spacer()

            // Поиск
            HStack(spacing: 2) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Поиск", text: $model.searchText)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                    .frame(width: 120)
                    .onSubmit { document.findNext(nil) }
                    .onChange(of: model.searchFocused) { _, newValue in
                        if newValue { searchFocused = true }
                    }
                TBButton("chevron.down", "Найти далее") { document.findNext(nil) }
                TBButton("chevron.up", "Найти назад") { document.findPrevious(nil) }
            }
            .padding(.horizontal, 4)

            Divider().frame(height: 20)

            // Масштаб
            TBButton("minus.magnifyingglass", "Уменьшить") { document.zoomOut(nil) }
            TBButton("plus.magnifyingglass", "Увеличить") { document.zoomIn(nil) }
            TBButton("arrow.up.left.and.arrow.down.right", "По размеру страницы") { document.zoomToFit(nil) }

            Divider().frame(height: 20)

            // Панели
            TBButton("sidebar.left", "Показать/скрыть миниатюры") { document.toggleThumbnails(nil) }
            TBButton("sidebar.right", "Показать/скрыть инспектор") { document.toggleInspector(nil) }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.bar)
    }

    private func send(_ selector: String) {
        NSApp.sendAction(Selector((selector)), to: nil, from: nil)
    }
}
