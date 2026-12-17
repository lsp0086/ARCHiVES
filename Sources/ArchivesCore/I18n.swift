import Foundation

/// Internationalisation : le texte français sert de clé ; langues fr, en, it, es, zh-Hans, zh-Hant, ja, ko.
/// Sans réglage, langue du Mac (anglais si non prise en charge) ; le réglage « appLang » la remplace
/// (« auto » ou un code de `langs`), voir `I18n.set` et la carte « Langue » des réglages.
public enum I18n {
    public static let langs = ["fr", "en", "it", "es", "zh-Hans", "zh-Hant", "ja", "ko"]
    static let index = ["en": 0, "it": 1, "es": 2, "zh-Hans": 3, "zh-Hant": 4, "ja": 5, "ko": 6]
    /// Clé UserDefaults : « auto » (langue du Mac) ou un code de `langs`.
    public static let prefKey = "appLang"
    /// Nom de chaque langue dans sa propre langue (menu de choix).
    public static let displayNames = ["fr": "Français", "en": "English", "it": "Italiano", "es": "Español",
                                      "zh-Hans": "简体中文", "zh-Hant": "繁體中文", "ja": "日本語", "ko": "한국어"]
    /// Publiée quand la langue change (menus, titres de fenêtres).
    public static let didChange = Notification.Name("I18n.didChange")
    nonisolated(unsafe) public internal(set) static var lang = "en"

    /// Code de `langs` pour une langue système (« zh-Hans-CN », « zh_TW », « fr-CA »…), nil si non prise en charge.
    public static func match(_ code: String) -> String? {
        let lower = code.replacingOccurrences(of: "_", with: "-").lowercased()
        if lower.hasPrefix("zh") {
            if lower.contains("hant") || lower.hasPrefix("zh-tw") || lower.hasPrefix("zh-hk") || lower.hasPrefix("zh-mo") { return "zh-Hant" }
            return "zh-Hans"
        }
        let two = String(lower.prefix(2))
        return ["fr", "en", "it", "es", "ja", "ko"].contains(two) ? two : nil
    }

    public static func systemLang(_ preferred: [String] = Locale.preferredLanguages) -> String {
        for code in preferred { if let l = match(code) { return l } }
        return "en"
    }

    /// Langue effective : le réglage de l'app s'il est valide, sinon la langue du Mac.
    public static func resolve(_ pref: String?) -> String {
        guard let pref, pref != "auto", langs.contains(pref) else { return systemLang() }
        return pref
    }

    public static func setup() { lang = resolve(UserDefaults.standard.string(forKey: prefKey)) }

    /// Enregistre le réglage (« auto » = langue du Mac), change la langue de l'interface et prévient l'appli.
    public static func set(_ pref: String) {
        UserDefaults.standard.set(pref, forKey: prefKey)
        let new = resolve(pref)
        guard new != lang else { return }
        lang = new
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    public static var keys: Set<String> { Set(translations.keys) }
}

public func L(_ text: String, _ kw: [String: Any] = [:]) -> String {
    var out = text
    if I18n.lang != "fr", let i = I18n.index[I18n.lang], let tr = translations[text], i < tr.count, !tr[i].isEmpty { out = tr[i] }
    for (k, v) in kw { out = out.replacingOccurrences(of: "{\(k)}", with: "\(v)") }
    return out
}
