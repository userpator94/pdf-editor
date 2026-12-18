import SwiftUI
import PDFKit
import PDFEditorCore

struct ContentView: View {
    @ObservedObject var model: DocumentModel
    let document: PDFDocumentFile
    let onPDFViewAvailable: (PDFView) -> Void

    @StateObject private var sidebarWidth = ObservableBox<CGFloat>(200)
    @StateObject private var inspectorWidth = ObservableBox<CGFloat>(270)
    @StateObject private var unlockPassword = ObservableBox<String>("")
    @StateObject private var unlockError = ObservableBox<String?>(nil)

    var body: some View {
        VStack(spacing: 0) {
            ToolbarBar(model: model, document: document)
                .frame(height: 34)
            Divider()
            HStack(spacing: 0) {
                if model.showThumbnails {
                    ThumbnailSidebar(model: model, document: document)
                        .frame(width: sidebarWidth.value)
                        .frame(maxHeight: .infinity)
                    Divider()
                    Splitter { delta in
                        sidebarWidth.value = clamp(sidebarWidth.value + delta, 160, 360)
                    }
                }
                PDFCanvasView(model: model, onPDFViewAvailable: onPDFViewAvailable)
                    .frame(minWidth: 320, maxWidth: .infinity, minHeight: 300, maxHeight: .infinity)
                if model.showInspector {
                    Splitter { delta in
                        inspectorWidth.value = clamp(inspectorWidth.value - delta, 220, 400)
                    }
                    Divider()
                    InspectorPanel(model: model)
                        .frame(width: inspectorWidth.value)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            StatusBar(model: model)
                .frame(height: 26)
        }
        .frame(minWidth: 820, minHeight: 560)
        .sheet(isPresented: Binding(
            get: { model.isLocked },
            set: { _ in }
        )) {
            passwordSheet
        }
    }

    private var passwordSheet: some View {
        VStack(spacing: 14) {
            Text("Документ защищён паролем")
                .font(.headline)
            Text("Введите пароль, чтобы открыть документ.")
                .font(.callout)
                .foregroundStyle(.secondary)
            SecureField("Пароль", text: unlockPassword.binding)
                .textFieldStyle(.roundedBorder)
                .frame(width: 260)
                .onSubmit { attemptUnlock() }
            if let error = unlockError.value {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
            HStack {
                Button("Отмена") {
                    model.isLocked = false
                    document.close()
                }
                .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Открыть") { attemptUnlock() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            .frame(width: 260)
        }
        .padding(24)
    }

    private func attemptUnlock() {
        if model.unlock(withPassword: unlockPassword.value) {
            unlockError.value = nil
        } else {
            unlockError.value = "Неверный пароль"
        }
    }

    private func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        min(max(value, low), high)
    }
}

// MARK: - Splitter

struct Splitter: View {
    var onDrag: (CGFloat) -> Void
    @StateObject private var tracker = ObservableBox<CGFloat>(0)

    var body: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(width: 6)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { NSCursor.resizeLeftRight.set() } else { NSCursor.arrow.set() }
            }
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        let delta = value.translation.width - tracker.value
                        tracker.value = value.translation.width
                        onDrag(delta)
                    }
                    .onEnded { _ in tracker.value = 0 }
            )
    }
}

// MARK: - StatusBar

struct StatusBar: View {
    @ObservedObject var model: DocumentModel

    var body: some View {
        HStack(spacing: 12) {
            Text("Стр. \(model.pageCount > 0 ? model.currentPageIndex + 1 : 0) из \(model.pageCount)")
                .font(.callout)
                .monospacedDigit()
            if let signatureText = SignaturePresentation.shortStatus(for: model),
               let signatureStatus = model.overallSignatureStatus {
                HStack(spacing: 4) {
                    Image(systemName: SignaturePresentation.symbol(signatureStatus))
                        .foregroundStyle(SignaturePresentation.color(signatureStatus))
                    Text(signatureText)
                        .lineLimit(1)
                }
                .font(.callout)
                .help("Подробности — в инспекторе, раздел «Подписи»")
            }
            Spacer()
            Text(model.pageSizeDescription(at: model.currentPageIndex))
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Text("\(Int((model.scaleFactor * 100).rounded()))%")
                .font(.callout)
                .monospacedDigit()
                .frame(width: 48, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(.bar)
    }
}

// MARK: - Empty state

struct EmptyDocumentView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.richtext")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("Документ пуст")
                .font(.title3)
            Text("Добавьте страницы через меню «Вставка».")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
