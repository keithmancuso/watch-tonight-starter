import Foundation
import Testing
@testable import WatchTonightKit

@Suite("ChatStorage")
struct ChatStorageTests {
    @Test func saveLoadDeleteRoundTrip() async throws {
        let dir = TestEnv.tempDirectory().appending(path: "nested", directoryHint: .isDirectory)   // created lazily
        let storage = ChatStorage(directory: dir)
        let (reducer, _) = try SSEReplay.reduce(fixture: "sse-sources.txt")
        let messages: [UIMessage] = [.user("When is Severance back?"), reducer.message]
        await storage.save(messages, key: "show-abc")
        #expect(await storage.load("show-abc") == messages)
        #expect(await storage.load("agent").isEmpty)
        #expect(storage.fileURL(for: "show-abc").lastPathComponent == "show-abc.json")
        #expect(storage.fileURL(for: "../evil/key").lastPathComponent == "___evil_key.json")
        await storage.delete("show-abc")
        #expect(await storage.load("show-abc").isEmpty)
    }

    @Test func capsAt200AndIgnoresCorruptFiles() async throws {
        let storage = ChatStorage(directory: TestEnv.tempDirectory())
        let many = (0..<250).map { UIMessage(id: "m\($0)", role: $0.isMultiple(of: 2) ? .user : .assistant, parts: [.text("\($0)")]) }
        await storage.save(many, key: "agent")
        let loaded = await storage.load("agent")
        #expect(loaded.count == 200)
        #expect(loaded.first?.id == "m50" && loaded.last?.id == "m249")

        try Data("{not json".utf8).write(to: storage.fileURL(for: "broken"))
        #expect(await storage.load("broken").isEmpty)

        await storage.save([.user("x")], key: "other")
        await storage.deleteAll()
        #expect(await storage.load("agent").isEmpty)
        #expect(await storage.load("other").isEmpty)
    }
}
