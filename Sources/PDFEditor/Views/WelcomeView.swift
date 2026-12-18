import SwiftUI
import UniformTypeIdentifiers

struct WelcomeView: View {
    let openAction: () -> Void
    let openURL: (URL) -> Void

    @StateObject private var isTargeted = ObservableBox<Bool>(false)

    var recentURLs: [URL] {
        NSDocumentController.shared.recentDocumentURLs.prefix(5).map { $0 }
    }

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "doc.richtext")
                .font(.system(size: 52))
                .foregroundStyle(.tint)
            Text("PDF Editor")
                .font(.largeTitle.bold())
            Text("Откройте PDF или перетащите файл сюда")
                .foregroundStyle(.secondary)

            Button("Открыть PDF…") { openAction() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)

            if !recentURLs.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Недавние")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(recentURLs, id: \.self) { url in
                        Button(url.lastPathComponent) { openURL(url) }
                            .buttonStyle(.link)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6]))
                .foregroundStyle(isTargeted.value ? Color.accentColor : Color.secondary.opacity(0.3))
                .padding(12)
        )
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: isTargeted.binding) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { DispatchQueue.main.async { openURL(url) } }
            }
            return true
        }
    }
}
