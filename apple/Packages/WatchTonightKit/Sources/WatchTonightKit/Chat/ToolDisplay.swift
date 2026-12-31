import Foundation

/// Human-readable labels for tool rows.
public enum ToolDisplay {
    public static func name(for toolName: String) -> String {
        switch toolName {
        case "list_shows": "Listing shows"
        case "search_shows": "Searching shows"
        case "set_show_status": "Updating status"
        case "set_show_watcher": "Updating watcher"
        case "set_show_starred": "Updating star"
        case "update_show_progress": "Updating progress"
        case "add_show": "Adding show"
        case "get_service_meta": "Checking services"
        case "set_return_date": "Setting return date"
        case "list_movies": "Looking at movies"
        case "hide_movie": "Hiding movie"
        case "web_search", "webSearch": "Searching the web"
        default: humanized(toolName)
        }
    }

    public static func stateLabel(_ state: ToolInvocation.State) -> String {
        switch state {
        case .inputStreaming: "Pending"
        case .inputAvailable: "Running"
        case .approvalRequested: "Approval"
        case .outputAvailable: "Completed"
        case .outputError: "Error"
        case .outputDenied: "Denied"
        }
    }

    /// SF Symbol for the state capsule (UI-SPEC §7.2).
    public static func stateSymbol(_ state: ToolInvocation.State) -> String {
        switch state {
        case .inputStreaming: "circle"
        case .inputAvailable, .approvalRequested: "clock"
        case .outputAvailable: "checkmark.circle.fill"
        case .outputError, .outputDenied: "xmark.circle.fill"
        }
    }

    /// "Tool: Listing shows, completed"
    public static func accessibilityLabel(_ tool: ToolInvocation) -> String {
        "Tool: \(name(for: tool.toolName)), \(stateLabel(tool.state).lowercased())"
    }

    /// `get_foo_bar` → "Get foo bar"; `fooBar` → "Foo bar".
    static func humanized(_ toolName: String) -> String {
        var words: [String] = []
        var current = ""
        for character in toolName {
            if character == "_" || character == "-" || character == " " {
                if !current.isEmpty { words.append(current); current = "" }
            } else if character.isUppercase, !current.isEmpty {
                words.append(current)
                current = String(character).lowercased()
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { words.append(current) }
        guard let first = words.first else { return toolName }
        return ([first.prefix(1).uppercased() + first.dropFirst()] + words.dropFirst()).joined(separator: " ")
    }
}
