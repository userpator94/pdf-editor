import SwiftUI
import PDFKit
import PDFEditorCore

struct InspectorPanel: View {
    @ObservedObject var model: DocumentModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if model.pageCount == 0 {
                    Text("Документ пуст")
                        .foregroundStyle(.secondary)
                } else {
                    section("Страница") {
                        row("Номер", "\(model.currentPageIndex + 1) из \(model.pageCount)")
                        row("Размер", model.pageSizeDescription(at: model.currentPageIndex))
                        if let page = model.page(at: model.currentPageIndex) {
                            row("Поворот", "\(page.rotation)°")
                        }
                        row("Выделено", model.selectedPageIndexes.isEmpty ? "—" : "\(model.selectedPageIndexes.count)")
                    }
                    section("Действия") {
                        actionButton("Повернуть вправо", "rotate.right") { model.rotatePages(model.selectedOrCurrentIndexes, clockwise: true) }
                        actionButton("Повернуть влево", "rotate.left") { model.rotatePages(model.selectedOrCurrentIndexes, clockwise: false) }
                        actionButton("Дублировать", "doc.on.doc") { model.duplicatePages(model.selectedOrCurrentIndexes) }
                        actionButton("Удалить", "trash") { model.deletePages(model.selectedOrCurrentIndexes) }
                    }
                }
            }
            .padding(12)
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) { content() }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
        }
        .font(.callout)
    }

    private func actionButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: symbol).frame(width: 18)
                Text(title)
                Spacer()
            }
        }
        .buttonStyle(.borderless)
    }
}
