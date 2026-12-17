import Foundation

/// UI strings. English is the source; every other language must have every key (checked when the
/// translation files land, 20+ languages before release).
enum Loc {
    static let lang: String = {
        let pref = Locale.preferredLanguages.first ?? "en"
        return table.keys.first { pref.hasPrefix($0) } ?? "en"
    }()

    static func t(_ key: String, _ args: CVarArg...) -> String {
        let s = table[lang]?[key] ?? Names.table[lang]?[key] ?? table["en"]?[key] ?? Names.table["en"]?[key] ?? key
        return args.isEmpty ? s : String(format: s, arguments: args)
    }

    static let table: [String: [String: String]] = [
        "en": [
            "strike": "STRIKE", "respin": "Respin", "turn": "Turn %d", "act": "Act %d",
            "victory": "Victory", "defeat": "Defeat", "tap": "Tap to continue",
            "combo": "COMBO", "mega": "MEGA COMBO", "phase2": "Phase two!", "blocked": "Blocked %d",
            "ult_ready": "ULTIMATE", "hold": "Hold", "nudge": "Nudge", "overkill": "OVERKILL",
            "evolved": "Evolved!", "hexed": "Hex!", "curses": "+%d curses", "drained": "-%d fate", "set": "SET BONUS!", "map_tip": "Choose your path", "tip_controls": "Tap a reel to hold it · swipe to nudge · tap an enemy to target",
        ],
        "ru": [
            "strike": "УДАР", "respin": "Перекрут", "turn": "Ход %d", "act": "Акт %d",
            "victory": "Победа", "defeat": "Поражение", "tap": "Нажми, чтобы продолжить",
            "combo": "КОМБО", "mega": "МЕГА-КОМБО", "phase2": "Вторая фаза!", "blocked": "Блок %d",
            "ult_ready": "УЛЬТА", "hold": "Держать", "nudge": "Сдвиг", "overkill": "ДОБИВАНИЕ",
            "evolved": "Эволюция!", "hexed": "Сглаз!", "curses": "+%d проклятия", "drained": "-%d судьбы", "set": "НАБОР!", "map_tip": "Выбери путь", "tip_controls": "Тап по барабану: придержать · свайп: сдвинуть · тап по врагу: цель",
        ],
    ]
}
