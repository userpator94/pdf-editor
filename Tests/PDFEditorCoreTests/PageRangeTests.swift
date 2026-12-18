import Foundation
import PDFEditorCore

func testBasicRanges() {
    expectEqual(try! PageRange.parse("1-3,5,8-10", pageCount: 10), [1, 2, 3, 5, 8, 9, 10])
}

func testSinglePage() {
    expectEqual(try! PageRange.parse("5", pageCount: 10), [5])
}

func testReversedRange() {
    expectEqual(try! PageRange.parse("3-1", pageCount: 10), [1, 2, 3])
}

func testDeduplicates() {
    expectEqual(try! PageRange.parse("1,2,1-3", pageCount: 10), [1, 2, 3])
}

func testWhitespaceTolerated() {
    expectEqual(try! PageRange.parse(" 1 - 3 , 5 ", pageCount: 10), [1, 2, 3, 5])
}

func testEmptyThrows() {
    expectThrows(PageRangeError.empty) { _ = try PageRange.parse("", pageCount: 10) }
    expectThrows(PageRangeError.empty) { _ = try PageRange.parse("   ", pageCount: 10) }
}

func testInvalidThrows() {
    expectThrowsAny { _ = try PageRange.parse("abc", pageCount: 10) }
    expectThrowsAny { _ = try PageRange.parse("1--3", pageCount: 10) }
}

func testOutOfBoundsThrows() {
    expectThrows(PageRangeError.outOfBounds(11)) { _ = try PageRange.parse("11", pageCount: 10) }
    expectThrowsAny { _ = try PageRange.parse("0", pageCount: 10) }
}

func testZeroBased() {
    expectEqual(PageRange.zeroBased([1, 3, 5]), [0, 2, 4])
}
