import SwiftUI
import Combine

/// Универсальная замена `@State` для окружения без SwiftUIMacros-плагина
/// (Command Line Tools не содержат макросов SwiftUI).
final class ObservableBox<T>: ObservableObject {
    @Published var value: T
    init(_ value: T) { self.value = value }

    var binding: Binding<T> {
        Binding(get: { self.value }, set: { self.value = $0 })
    }
}
