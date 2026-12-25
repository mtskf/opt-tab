import Foundation

/// Text in the system language. The keys are the English text, which is also the fallback.
public enum L10n {
    /// The app bundle holds the translations. The review images replace this to force a language.
    public static var bundle = Bundle.main

    public static func text(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: nil, table: nil)
    }
}
