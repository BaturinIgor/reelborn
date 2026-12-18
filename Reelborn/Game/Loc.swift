import Foundation

/// UI strings. English is the source; every other language must have every key (checked when the
/// translation files land, 20+ languages before release).
enum Loc {
    /// en and ru live in the Swift tables; the other 20 come from Resources/l10n/<code>.json
    /// (made from tools/l10n/en.json, checked by tools/l10n/check.py: same keys, same placeholders).
    static let all = ["en", "ru", "de", "fr", "es", "pt", "it", "nl", "pl", "tr", "sv", "uk",
                      "ja", "ko", "zh-Hans", "zh-Hant", "th", "id", "vi", "da", "nb", "fi"]

    static func code(for pref: String) -> String {
        let p = pref.lowercased()
        if p.hasPrefix("zh") {
            return (p.contains("hant") || p.contains("-tw") || p.contains("-hk") || p.contains("-mo")) ? "zh-Hant" : "zh-Hans"
        }
        if p.hasPrefix("no") || p.hasPrefix("nn") { return "nb" }
        let base = String(p.prefix { $0 != "-" && $0 != "_" })
        return all.contains(base) ? base : "en"
    }

    static let lang: String = {
        if let i = ProcessInfo.processInfo.arguments.firstIndex(of: "-lang"), i + 1 < ProcessInfo.processInfo.arguments.count {
            return code(for: ProcessInfo.processInfo.arguments[i + 1])
        }
        return code(for: Locale.preferredLanguages.first ?? "en")
    }()

    private static let file: [String: String] = {
        guard lang != "en", lang != "ru",
              let u = Bundle.main.url(forResource: lang, withExtension: "json", subdirectory: "l10n")
                ?? Bundle.main.url(forResource: lang, withExtension: "json"),
              let d = try? Data(contentsOf: u),
              let j = try? JSONDecoder().decode([String: String].self, from: d) else { return [:] }
        return j
    }()

    static func t(_ key: String, _ args: CVarArg...) -> String {
        let s = table[lang]?[key] ?? Names.table[lang]?[key] ?? file[key]
            ?? table["en"]?[key] ?? Names.table["en"]?[key] ?? key
        return args.isEmpty ? s : String(format: s, arguments: args)
    }

    static let table: [String: [String: String]] = [
        "en": [
            "strike": "STRIKE", "respin": "Respin", "turn": "Turn %d", "act": "Act %d",
            "victory": "Victory", "defeat": "Defeat", "tap": "Tap to continue",
            "combo": "COMBO", "mega": "MEGA COMBO", "phase2": "Phase two!", "blocked": "Blocked %d",
            "ult_ready": "ULTIMATE", "hold": "Hold", "nudge": "Nudge", "overkill": "OVERKILL",
            "evolved": "Evolved!", "hexed": "Hex!", "curses": "+%d curses", "drained": "-%d fate", "set": "SET BONUS!", "map_tip": "Choose your path",
            "story.1": "Above the world, the Weaver of Fate spins every life on her loom of stars.", "story.2": "One night a single thread snapped. A small knight's fate fell free.", "story.3": "Deep in the catacombs he found a relic older than the Weaver herself: the reel machine.", "story.4": "Its reels answered his touch. Now he spins his own fate, one turn at a time.", "story.5": "Down through crypts, a drowned cathedral and halls of stars, the Weaver is waiting.", "story.end1": "The loom shattered. Every thread fell free.", "story.end2": "Dawn rose over a world where no one's fate is spun for them anymore.", "story.skip": "Skip", "tip_controls": "Tap a reel to hold it · swipe to nudge · tap an enemy to target",
        ],
        "ru": [
            "strike": "УДАР", "respin": "Перекрут", "turn": "Ход %d", "act": "Акт %d",
            "victory": "Победа", "defeat": "Поражение", "tap": "Нажми, чтобы продолжить",
            "combo": "КОМБО", "mega": "МЕГА-КОМБО", "phase2": "Вторая фаза!", "blocked": "Блок %d",
            "ult_ready": "УЛЬТА", "hold": "Держать", "nudge": "Сдвиг", "overkill": "ДОБИВАНИЕ",
            "evolved": "Эволюция!", "hexed": "Сглаз!", "curses": "+%d проклятия", "drained": "-%d судьбы", "set": "НАБОР!", "map_tip": "Выбери путь",
            "story.1": "Над миром Ткачиха судьбы прядёт каждую жизнь на звёздном станке.", "story.2": "Однажды ночью одна нить оборвалась. Судьба маленького рыцаря стала свободной.", "story.3": "В глубине катакомб он нашёл реликвию древнее самой Ткачихи: машину барабанов.", "story.4": "Барабаны откликнулись на его касание. Теперь он сам вращает свою судьбу, ход за ходом.", "story.5": "Через склепы, затонувший собор и звёздные залы. Ткачиха ждёт его.", "story.end1": "Станок рассыпался. Все нити стали свободны.", "story.end2": "Над миром взошёл рассвет, и больше ничью судьбу не прядут за него.", "story.skip": "Пропустить", "tip_controls": "Тап по барабану: придержать · свайп: сдвинуть · тап по врагу: цель",
        ],
    ]
}
