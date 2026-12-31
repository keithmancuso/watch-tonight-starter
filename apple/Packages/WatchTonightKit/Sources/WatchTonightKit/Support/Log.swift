import Foundation
import os

/// Unified-logging categories for the Kit.
public enum Log {
    public static let subsystem = "com.example.WatchTonight"
    public static let network = Logger(subsystem: subsystem, category: "network")
    public static let store = Logger(subsystem: subsystem, category: "store")
    public static let decoding = Logger(subsystem: subsystem, category: "decoding")
    public static let cache = Logger(subsystem: subsystem, category: "cache")
    public static let settings = Logger(subsystem: subsystem, category: "settings")
    public static let chat = Logger(subsystem: subsystem, category: "chat")
    public static let images = Logger(subsystem: subsystem, category: "images")
}
