import Foundation

public enum RefreshReason: Sendable, Equatable {
    case launch, sceneActive, timer, afterMutation, manual, settingsChanged, reconnected
}

public enum LoadPhase: Sendable, Equatable {
    case idle
    case loadingInitial
    case loaded
    case failedInitial(APIError)

    public var isLoaded: Bool { self == .loaded }
}
