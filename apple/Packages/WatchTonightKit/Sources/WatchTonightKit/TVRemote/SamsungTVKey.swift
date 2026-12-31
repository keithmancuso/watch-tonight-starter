import Foundation

/// Buttons on a Samsung TV remote, as the TV's remote-control channel names them (`KEY_…`).
public enum SamsungTVKey: String, CaseIterable, Sendable, Identifiable {
    case up = "KEY_UP"
    case down = "KEY_DOWN"
    case left = "KEY_LEFT"
    case right = "KEY_RIGHT"
    case enter = "KEY_ENTER"
    case back = "KEY_RETURN"
    case home = "KEY_HOME"
    case volumeUp = "KEY_VOLUP"
    case volumeDown = "KEY_VOLDOWN"
    case mute = "KEY_MUTE"
    case play = "KEY_PLAY"
    case pause = "KEY_PAUSE"
    case playPause = "KEY_PLAY_BACK"
    case rewind = "KEY_REWIND"
    case fastForward = "KEY_FF"
    /// A short press on the Frame flips between the TV picture and Art Mode.
    case power = "KEY_POWER"
    case channelUp = "KEY_CHUP"
    case channelDown = "KEY_CHDOWN"

    public var id: String { rawValue }

    /// Keys worth repeating while a finger stays on them.
    public var repeats: Bool {
        switch self {
        case .up, .down, .left, .right, .volumeUp, .volumeDown, .rewind, .fastForward: true
        default: false
        }
    }
}
