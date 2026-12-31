import Foundation

/// The three list tabs shared by every platform (Chat/Search are not list tabs). On iPhone, `watching` and
/// `next` are presented together on the Home screen as the Continue Watching / Up Next trays.
public enum ListTab: String, CaseIterable, Sendable {
    case watching, next, done
}
