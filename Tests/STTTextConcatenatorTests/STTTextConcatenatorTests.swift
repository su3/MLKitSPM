import XCTest
@testable import STTTextConcatenator

final class STTTextConcatenatorTests: XCTestCase {
    func testChineseOverlap() {
        let concatenator = STTTextConcatenator()
        _ = concatenator.append("你好世界，这是第")
        let result = concatenator.append("是第一段文本")

        XCTAssertEqual(result, "你好世界，这是第一段文本")
        XCTAssertEqual(concatenator.getText(), "你好世界，这是第一段文本")
    }

    func testChineseNoOverlap() {
        let concatenator = STTTextConcatenator()
        _ = concatenator.append("今天天气很好。")
        let result = concatenator.append("我们一起去散步吧。")

        XCTAssertEqual(result, "今天天气很好。我们一起去散步吧。")
    }

    func testEnglishOverlapWithSufficientWords() {
        let concatenator = STTTextConcatenator()
        _ = concatenator.append("This is an example of streaming speech recognition output that might be updated in pieces over time.")
        let result = concatenator.append("pieces over time with additional content for the user.")

        XCTAssertEqual(result, "This is an example of streaming speech recognition output that might be updated in pieces over time with additional content for the user.")
    }

    func testNoOverlapAppendsDirectly() {
        let concatenator = STTTextConcatenator()
        _ = concatenator.append("First message. ")
        let result = concatenator.append("Second message without overlap.")

        XCTAssertEqual(result, "First message. Second message without overlap.")
    }

    func testCompleteOverlapDoesNotDuplicateContent() {
        let concatenator = STTTextConcatenator()
        _ = concatenator.append("Hello world this is repeated.")
        let result = concatenator.append("Hello world this is repeated.")

        XCTAssertEqual(result, "Hello world this is repeated.")
    }

    func testCustomThresholdAllowsShortOverlap() {
        let concatenator = STTTextConcatenator(minWordOverlap: 1, minCharacterOverlap: 3)
        _ = concatenator.append("Edge case fix")
        let result = concatenator.append("fix update applied")

        XCTAssertEqual(result, "Edge case fix update applied")
    }

    func testMixedLanguageOverlap() {
        let concatenator = STTTextConcatenator()
        _ = concatenator.append("这是一个 mixed language example where data keeps streaming")
        let result = concatenator.append("language example where data keeps streaming smoothly")

        XCTAssertEqual(result, "这是一个 mixed language example where data keeps streaming smoothly")
    }

    func testEmptySegmentDoesNotChangeState() {
        let concatenator = STTTextConcatenator()
        _ = concatenator.append("Initial content remains.")
        let result = concatenator.append("")

        XCTAssertEqual(result, "Initial content remains.")
        XCTAssertEqual(concatenator.getText(), "Initial content remains.")
    }
}
