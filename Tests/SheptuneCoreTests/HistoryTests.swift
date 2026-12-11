import Foundation
import Testing
@testable import SheptuneCore

@Suite struct HistoryTests {
    @Test func keepsNewestFirstAndCapsAtLimit() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("history-\(UUID().uuidString)/history.json")
        let history = History(fileURL: url)
        for index in 1...(History.limit + 3) { history.add("entry \(index)") }
        let entries = history.load()
        #expect(entries.count == History.limit)
        #expect(entries.first?.text == "entry \(History.limit + 3)")
        history.clear()
        #expect(history.load().isEmpty)
    }
}
