import Foundation
import Testing

@testable import ClaudeComputerUse

struct LivePolicyTests {
    @Test func blocksRedirectsAndHTTPFailuresWithoutEchoingResponse() throws {
        let payload = Data("private response".utf8)
        for status in [301, 307, 401, 429, 500] {
            #expect(throws: Failure.api(status)) { try Transport.checked(payload, status: status) }
        }
        #expect(try Transport.checked(payload, status: 200) == payload)
    }

    @Test func unicodeEventsAreBoundedAndNeverSplitASurrogatePair() {
        let text = String(repeating: "a", count: 19) + "🎨" + String(repeating: "é", count: 55)
        let parts = text.eventChunks
        #expect(parts.allSatisfy { $0.count <= 20 })
        #expect(parts.map { String(decoding: $0, as: UTF16.self) }.joined() == text)
    }
}
