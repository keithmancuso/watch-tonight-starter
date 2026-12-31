import Foundation

/// Title key for matching the same show across lists and services: lowercased, accents and a leading "the "
/// dropped, & → and, then only letters and digits ("The Bear" == "bear"). Same as `WT.normalizeTitle` on the TV.
public enum ShowTitle {
    public static func normalize(_ title: String) -> String {
        var s = title.lowercased().folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        s = s.replacingOccurrences(of: "&", with: " and ")
        if s.hasPrefix("the ") { s.removeFirst(4) }
        return String(s.unicodeScalars.filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) }.map(Character.init))
    }
}
