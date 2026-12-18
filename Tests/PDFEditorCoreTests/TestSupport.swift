import Foundation

/// Минимальный тестовый раннер (без XCTest/Testing — их нет в Command Line Tools).

private(set) var testPassCount = 0
var testFailureCount = 0

func expect(
    _ condition: @autoclosure () -> Bool,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) {
    if condition() {
        testPassCount += 1
    } else {
        testFailureCount += 1
        let label = message.isEmpty ? "" : " — \(message)"
        print("✗ FAIL \(fileName(file)):\(line)\(label)")
    }
}

func expectEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) {
    if actual == expected {
        testPassCount += 1
    } else {
        testFailureCount += 1
        let label = message.isEmpty ? "" : " — \(message)"
        print("✗ FAIL \(fileName(file)):\(line)\(label): expected \(expected), got \(actual)")
    }
}

func expectThrows<E: Error & Equatable>(
    _ expected: E,
    _ message: String = "",
    file: String = #file,
    line: Int = #line,
    _ block: () throws -> Void
) {
    do {
        try block()
        testFailureCount += 1
        let label = message.isEmpty ? "" : " — \(message)"
        print("✗ FAIL \(fileName(file)):\(line)\(label): expected error, nothing thrown")
    } catch let error as E where error == expected {
        testPassCount += 1
    } catch {
        testFailureCount += 1
        let label = message.isEmpty ? "" : " — \(message)"
        print("✗ FAIL \(fileName(file)):\(line)\(label): expected \(expected), got \(error)")
    }
}

func expectThrowsAny(
    _ message: String = "",
    file: String = #file,
    line: Int = #line,
    _ block: () throws -> Void
) {
    do {
        try block()
        testFailureCount += 1
        let label = message.isEmpty ? "" : " — \(message)"
        print("✗ FAIL \(fileName(file)):\(line)\(label): expected error, nothing thrown")
    } catch {
        testPassCount += 1
    }
}

private func fileName(_ path: String) -> String {
    (path as NSString).lastPathComponent
}
