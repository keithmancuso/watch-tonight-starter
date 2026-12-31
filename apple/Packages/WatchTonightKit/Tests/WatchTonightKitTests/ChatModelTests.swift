import Foundation
import Testing
@testable import WatchTonightKit

@Suite("UIMessage Codable")
struct UIMessageCodableTests {
    private func roundTrip(_ json: String) throws -> (UIMessage, JSONValue) {
        let message = try JSONDecoder().decode(UIMessage.self, from: Data(json.utf8))
        let encoded = try JSONCoding.encoder().encode(message)
        return (message, try JSONDecoder().decode(JSONValue.self, from: encoded))
    }

    @Test func aiSDKShapesRoundTrip() throws {
        let json = """
        {"id":"abc","role":"assistant","metadata":{"model":"claude"},"parts":[
          {"type":"step-start"},
          {"type":"tool-web_search","toolCallId":"srv1","state":"output-available","input":{"query":"q"},"output":[{"url":"https://a"}],"providerExecuted":true},
          {"type":"dynamic-tool","toolName":"mcp_thing","toolCallId":"d1","state":"input-available","input":{"a":1},"title":"MCP"},
          {"type":"tool-add_show","toolCallId":"t2","state":"output-error","input":{"title":"X"},"errorText":"nope"},
          {"type":"source-url","sourceId":"s1","url":"https://a","title":"A"},
          {"type":"source-document","sourceId":"s2","mediaType":"text/plain","title":"Doc"},
          {"type":"file","mediaType":"image/png","url":"data:image/png;base64,AA=="},
          {"type":"reasoning","text":"hmm","state":"done"},
          {"type":"data-weather","id":"w","data":{"temp":70.5}},
          {"type":"text","text":"Hello **you**","state":"done"},
          {"type":"hologram","payload":{"deep":[1,2,{"x":null}]}}
        ]}
        """
        let (message, reencoded) = try roundTrip(json)
        #expect(message.parts.count == 11)
        #expect(message.parts[0] == .stepStart)
        let search = try #require(message.parts[1].toolInvocation)
        #expect(search.toolName == "web_search" && !search.isDynamic && search.providerExecuted == true && search.state == .outputAvailable)
        let dynamic = try #require(message.parts[2].toolInvocation)
        #expect(dynamic.isDynamic && dynamic.toolName == "mcp_thing" && dynamic.title == "MCP" && dynamic.partType == "dynamic-tool")
        #expect(message.parts[3].toolInvocation?.errorText == "nope")
        #expect(message.parts[4] == .sourceURL(sourceId: "s1", url: "https://a", title: "A"))
        #expect(message.parts[5] == .sourceDocument(sourceId: "s2", mediaType: "text/plain", title: "Doc", filename: nil))
        #expect(message.parts[6] == .file(mediaType: "image/png", url: "data:image/png;base64,AA==", filename: nil))
        #expect(message.parts[7] == .reasoning(text: "hmm", state: .done))
        #expect(message.parts[8] == .data(type: "data-weather", id: "w", data: ["temp": 70.5]))
        #expect(message.parts[9] == .text(text: "Hello **you**", state: .done))
        #expect(message.parts[10].wireType == "hologram")
        if case .unknown(let type, let raw) = message.parts[10] {
            #expect(type == "hologram")
            #expect(raw["payload"]?["deep"]?[2]?["x"] == .null)
        } else {
            Issue.record("expected unknown part")
        }
        #expect(message.metadata == ["model": "claude"])

        // Re-encoded JSON equals the original (as JSON values), including the unknown part.
        let original = try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))
        #expect(reencoded == original)
        let types = reencoded["parts"]?.arrayValue?.compactMap { $0["type"]?.stringValue }
        #expect(types == ["step-start", "tool-web_search", "dynamic-tool", "tool-add_show", "source-url", "source-document", "file",
                          "reasoning", "data-weather", "text", "hologram"])
    }

    @Test func userFactoryAndDerived() {
        let user = UIMessage.user("Hi")
        #expect(user.role == .user && user.plainText == "Hi" && !user.id.isEmpty)
        var message = UIMessage(id: "a", role: .assistant, parts: [.text(text: "", state: .streaming)])
        #expect(!message.hasVisibleContent && message.isStreaming)
        message.errorText = "failed"
        #expect(message.metadata == ["wt.error": "failed"])
        message.errorText = nil
        #expect(message.metadata == nil)
    }

    @Test func createdAtLivesInMetadataAndRoundTrips() throws {
        var message = UIMessage.user("Hi")
        #expect(message.createdAt == nil)
        let sent = Date(timeIntervalSince1970: 1_790_000_000)
        message.createdAt = sent
        #expect(message.metadata == ["wt.createdAt": 1_790_000_000])
        let data = try JSONCoding.encoder().encode(message)
        let decoded = try JSONCoding.decoder().decode(UIMessage.self, from: data)
        #expect(decoded.createdAt == sent)
        message.createdAt = nil
        #expect(message.metadata == nil)
        // Not sent to the backend.
        var stamped = UIMessage.user("Hi")
        stamped.createdAt = sent
        #expect(ChatSession.sanitizedHistory([stamped]).first?.metadata == nil)
    }

    @Test func sourcesKeepOnlyHTTPURLs() {
        let message = UIMessage(role: .assistant, parts: [
            .sourceURL(sourceId: "a", url: "https://example.com/a", title: "A"),
            .sourceURL(sourceId: "b", url: "javascript:alert(1)", title: "bad"),
            .sourceURL(sourceId: "c", url: "ftp://files.example.com/x", title: nil),
            .sourceURL(sourceId: "d", url: "not a url", title: nil),
            .sourceURL(sourceId: "e", url: "HTTP://example.com/e", title: nil),
            .sourceURL(sourceId: "f", url: "https://example.com/a", title: "dup"),
        ])
        #expect(message.sources.map(\.id) == ["a", "e"])
        #expect(message.hasVisibleContent)                          // parts stay; only the derived link list filters
    }

    @Test func jsonValueBasics() throws {
        let value: JSONValue = ["n": 29, "f": 1.5, "s": "x", "b": true, "z": nil, "a": [1, "two"]]
        #expect(value["n"]?.intValue == 29)
        #expect(value["f"]?.intValue == nil)
        #expect(value["a"]?[1]?.stringValue == "two")
        #expect(value["z"]?.isNull == true)
        #expect(value.compactJSON == #"{"a":[1,"two"],"b":true,"f":1.5,"n":29,"s":"x","z":null}"#)
        #expect(JSONValue.string("plain").prettyPrinted == "plain")
        #expect(JSONValue.parse("{\"a\": ") == nil)
        #expect(JSONValue.parse(" 42 ") == 42)
        #expect(JSONValue.object(["a": 1, "b": 2]).merging(["b": 3, "c": 4]) == ["a": 1, "b": 3, "c": 4])
    }
}

@Suite("Chat request, target, history")
struct ChatRequestTests {
    @Test func historySanitizer() {
        let messages: [UIMessage] = [
            .user("hi"),
            UIMessage(id: "a1", role: .assistant, parts: [
                .stepStart,
                .tool(ToolInvocation(toolName: "list_shows", toolCallId: "c1", state: .inputAvailable, input: ["status": "watching"])),
                .tool(ToolInvocation(toolName: "search_shows", toolCallId: "c2", state: .outputAvailable, input: ["query": "x"], output: [])),
                .tool(ToolInvocation(toolName: "add_show", toolCallId: "c3", state: .outputError, input: [:], errorText: "bad")),
                .sourceURL(sourceId: "s", url: "https://a", title: nil),
                .text(text: "", state: .streaming),
                .text(text: "Done", state: .streaming),
            ], metadata: ["wt.error": "x"]),
            UIMessage(id: "a2", role: .assistant, parts: [.text(text: "", state: .done), .stepStart]),   // nothing left → dropped
        ]
        let history = ChatSession.sanitizedHistory(messages)
        #expect(history.count == 2)
        #expect(history[0].parts == [.text(text: "hi", state: nil)])
        #expect(history[1].id == "a1")
        #expect(history[1].metadata == nil)
        #expect(history[1].parts.map(\.wireType) == ["tool-search_shows", "tool-add_show", "text"])
        #expect(history[1].parts.last == .text(text: "Done", state: nil))
    }

    @Test func requestBodyShape() throws {
        let context = ShowContext(title: "Severance", service: "Apple TV+", progress: "S2 E4")
        let request = ChatRequest(endpoint: URL(string: "https://tv.example/api/chat")!, chatId: "show-abc",
                                  messages: [UIMessage(id: "u1", role: .user, parts: [.text(text: "Who?", state: nil)])], showContext: context)
        let body = String(decoding: try request.bodyData(), as: UTF8.self)
        #expect(body == #"{"id":"show-abc","messages":[{"id":"u1","parts":[{"text":"Who?","type":"text"}],"role":"user"}],"showContext":{"progress":"S2 E4","service":"Apple TV+","title":"Severance"},"trigger":"submit-message"}"#)
        let urlRequest = try request.urlRequest()
        #expect(urlRequest.httpMethod == "POST")
        #expect(urlRequest.value(forHTTPHeaderField: "Accept") == "text/event-stream")
        #expect(urlRequest.value(forHTTPHeaderField: "Content-Type") == "application/json")

        let agent = ChatRequest(endpoint: URL(string: "https://tv.example/api/agent")!, chatId: "agent", messages: [])
        #expect(String(decoding: try agent.bodyData(), as: UTF8.self) == #"{"id":"agent","messages":[],"trigger":"submit-message"}"#)
    }

    @Test func targetPathsKeysAndCopy() {
        let ref = ShowRef(id: "k1", service: "appletv", title: "Severance")
        let show = ChatTarget.show(ref: ref, title: "Severance", serviceDisplayName: "Apple TV+", progress: "S2 E4")
        #expect(show.path == "/api/chat" && ChatTarget.agent.path == "/api/agent")
        #expect(show.endpoint(webAppURL: URL(string: "https://tv.example.com")!).absoluteString == "https://tv.example.com/api/chat")
        #expect(ChatTarget.agent.endpoint(webAppURL: URL(string: "https://tv.example/")!).absoluteString == "https://tv.example/api/agent")
        #expect(show.showContext == ShowContext(title: "Severance", service: "Apple TV+", progress: "S2 E4"))
        #expect(ChatTarget.agent.showContext == nil)
        #expect(ChatTarget.agent.storageKey == "agent")
        // D19: SHA256("appletv|Severance") first 24 hex — stable, independent of id/display name/progress.
        #expect(show.storageKey == "show-1bda22d904c346332be01f5c")
        let renamed = ChatTarget.show(ref: ShowRef(id: "other", service: "appletv", title: "Severance"), title: "Severance", serviceDisplayName: "Apple TV", progress: "S3 E1")
        #expect(renamed.storageKey == show.storageKey)
        #expect(ChatTarget.show(ref: ShowRef(id: "x", service: "netflix", title: "Severance"), title: "Severance", serviceDisplayName: "Netflix", progress: "").storageKey != show.storageKey)
        #expect(show.emptyTitle == "Ask me about Severance")
        #expect(show.emptySubtitle == "I won't spoil anything past S2 E4.")
        #expect(ChatTarget.show(ref: ref, title: "Severance", serviceDisplayName: "Apple TV+", progress: "Not started").emptySubtitle == "I'll keep it spoiler-free.")
        #expect(ChatTarget.agent.emptyTitle == "Ask anything about your shows")
        #expect(ChatTarget.agent.suggestions.count == 4 && show.suggestions.count == 3)
        #expect(ChatTarget.agent.suggestions.first == "What should I watch tonight?")
    }

    @Test func targetFromShow() throws {
        let schitts = try #require(Fixtures.liveShows().first { $0.title == "Schitt's Creek" })
        let target = ChatTarget.show(schitts)
        #expect(target.showContext?.service == "Disney+")
        #expect(target.showContext?.title == "Schitt's Creek")
        #expect(target.showContext?.progress == schitts.progress)
        #expect(target.storageKey.hasPrefix("show-") && target.storageKey.count == 29)
    }

    @Test func toolDisplayNames() {
        #expect(ToolDisplay.name(for: "list_shows") == "Listing shows")
        #expect(ToolDisplay.name(for: "search_shows") == "Searching shows")
        #expect(ToolDisplay.name(for: "set_show_status") == "Updating status")
        #expect(ToolDisplay.name(for: "set_show_watcher") == "Updating watcher")
        #expect(ToolDisplay.name(for: "set_show_starred") == "Updating star")
        #expect(ToolDisplay.name(for: "update_show_progress") == "Updating progress")
        #expect(ToolDisplay.name(for: "add_show") == "Adding show")
        #expect(ToolDisplay.name(for: "get_service_meta") == "Checking services")
        #expect(ToolDisplay.name(for: "web_search") == "Searching the web")
        #expect(ToolDisplay.name(for: "webSearch") == "Searching the web")
        #expect(ToolDisplay.name(for: "fetch_episode_guide") == "Fetch episode guide")
        #expect(ToolDisplay.name(for: "lookupCast") == "Lookup cast")
        #expect(ToolDisplay.stateLabel(.inputStreaming) == "Pending")
        #expect(ToolDisplay.stateLabel(.inputAvailable) == "Running")
        #expect(ToolDisplay.stateLabel(.outputAvailable) == "Completed")
        #expect(ToolDisplay.stateLabel(.outputError) == "Error")
        #expect(ToolDisplay.stateLabel(.approvalRequested) == "Approval")
        #expect(ToolDisplay.stateLabel(.outputDenied) == "Denied")
        #expect(ToolDisplay.accessibilityLabel(ToolInvocation(toolName: "list_shows", toolCallId: "c", state: .outputAvailable)) == "Tool: Listing shows, completed")
    }

    @Test func httpErrorBodyExtraction() {
        let extract = { (body: String, type: String?) in ChatClient.errorMessage(from: Data(body.utf8), contentType: type) }
        #expect(extract(#"{"error":"Model overloaded"}"#, "application/json") == "Model overloaded")
        #expect(extract(#"{"error":"Model overloaded"}"#, nil) == "Model overloaded")
        #expect(extract(#"{"message":"no error key"}"#, "application/json") == nil)
        #expect(extract("<html><body>504 Gateway Time-out</body></html>", "text/html") == nil)
        #expect(extract("<html>", "text/plain") == nil)             // mislabeled HTML
        #expect(extract("  Service Unavailable \nsecond line", "text/plain; charset=utf-8") == "Service Unavailable")
        #expect(extract(String(repeating: "y", count: 200), "text/plain")?.count == 120)
        #expect(extract("", "text/plain") == nil)
        #expect(ChatError.http(504, body: nil).errorDescription == "Server returned 504")
    }

    @Test func chatErrorMapping() {
        #expect(ChatError(transportError: URLError(.cancelled)) == .cancelled)
        #expect(ChatError(transportError: CancellationError()) == .cancelled)
        #expect(ChatError(transportError: URLError(.notConnectedToInternet)) == .transport("You're offline"))
        #expect(ChatError(transportError: ChatError.http(500, body: nil)) == .http(500, body: nil))
        #expect(ChatError.http(502, body: "Bad gateway").errorDescription == "Server returned 502: Bad gateway")
        #expect(ChatError.server(errorText: "model: x").errorDescription == "model: x")
    }
}
