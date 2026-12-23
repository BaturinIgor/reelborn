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
            "strike": "STRIKE", "respin": "Reweave", "turn": "Turn %d", "act": "Act %d",
            "victory": "Victory", "defeat": "Defeat", "tap": "Tap to continue",
            "combo": "COMBO", "mega": "MEGA COMBO", "phase2": "Phase two!", "blocked": "Blocked %d",
            "ult_ready": "ULTIMATE", "hold": "Hold", "nudge": "Nudge", "overkill": "OVERKILL",
            "evolved": "Evolved!", "hexed": "Hex!", "curses": "+%d curses", "drained": "-%d fate", "set": "SET BONUS!", "map_tip": "Choose your path",
            "story.1": "Above the world, the Weaver of Fate spins every life on her loom of stars.", "story.2": "One night the Weaver cut a single thread too soon. Yours.", "story.3": "Deep in the catacombs you found a relic older than the Weaver herself: the Loom-engine.", "story.4": "Its reels answered your touch. Now your fate turns in your own hands, one turn at a time.", "story.5": "Down through the crypts and a drowned cathedral, then up the stair of stars. The Weaver is waiting for you.", "story.end1": "The loom shattered. Every thread fell free.", "story.end2": "Dawn rose over a world where no one's fate is spun for them anymore.", "story.skip": "Skip", "tip_controls": "Tap a reel to hold it · swipe to nudge · tap an enemy to target",
            // Story cards (StoryScene.actCard / defeat), boss lines, hero origins, codex lore.
            "story.act1": "Act I · The Catacombs\nBeneath the city, the dead keep count. The Bone Oracle has already read your ending.", "story.act2": "Act II · The Drowned Cathedral\nThe bells still ring beneath the sea. The Tide Bishop drowns every thread that drifts too far.", "story.act3": "Act III · The Star Observatory\nAt the top of the last stair, the loom hums. The Fate Weaver lifts her six hands from the threads.", "story.defeat": "Your thread snaps. Six bony hands catch it, knot it and spin it anew. The descent begins again.",
            "boss.boss_bone_oracle.enter": "I have read your bones, little thread. They end here.",
            "boss.boss_bone_oracle.phase2": "The bones lied? Then I will cast them again!",
            "boss.boss_bone_oracle.death": "The Weaver swore… your bones would stay here… She was afraid…",
            "boss.boss_grave_bellringer.enter": "One toll for every sin, little thread. I counted many.",
            "boss.boss_grave_bellringer.phase2": "The bell is cracked? Then it will ring louder!",
            "boss.boss_grave_bellringer.death": "The Weaver promised me… silence… She fears the noise you make…",
            "boss.boss_tide_bishop.enter": "Kneel, and let the tide take your confession.",
            "boss.boss_tide_bishop.phase2": "The bells toll for you! Drown!",
            "boss.boss_tide_bishop.death": "Go, then… the loom is fraying… she cannot hold every thread…",
            "boss.boss_fate_weaver.enter": "I saw your thread unravel my loom, so I cut it. Why are you still here?",
            "boss.boss_fate_weaver.phase2": "Six hands, one thread. I will unmake you myself!",
            "boss.boss_fate_weaver.death": "So I saw true… your thread… was the end of me…",
            "hero.knight.origin": "The smallest knight of a fallen order, he swore to guard the crypt gate until his thread ran out. The night it was cut, he kept his oath and went down.",
            "hero.witch.origin": "In a cottage of herbs and candle smoke, she read the Weaver's pattern in her cauldron. She saw her own thread burning there, and swore to light that fire herself.",
            "hero.rogue.origin": "He ran the rooftops of a sleeping city and was never caught, until Fate came to collect. Now he means to steal the one thing still worth taking: his own thread.",
            "hero.necromancer.origin": "He spent his nights among the graves, keeping company with those whose threads had ended. When his own began to fray, he asked the dead the way down, and they answered.",
            "hero.alchemist.origin": "Among flasks and glowing runes, the old dwarf sought the formula of fate itself. One spilled potion showed him the loom; now he means to change the recipe.",
            "lore.goblin": "Goblins strip the tombs bare. They never ask whose tomb it was.",
            "lore.rat": "Fat on grave-grain, plague rats carry sickness from crypt to crypt.",
            "lore.bat": "Blind, yet it hears a thread fray from three halls away.",
            "lore.slime": "What the crypt digests, the slime keeps. Mostly bones.",
            "lore.skeleton_archer": "Its bowstring is a thread the Weaver forgot to cut.",
            "lore.cultist": "They pray to the Weaver and offer her the threads of strangers.",
            "lore.mimic": "Not every chest wants to be opened. This one wants to be fed.",
            "lore.ghoul": "It feeds on the dead and dreams their last dreams.",
            "lore.spider": "Crypt spiders spin in envy of the loom. Their webs never hold a fate.",
            "lore.bone_guard": "Sworn to the gate in life, it keeps the oath in death.",
            "lore.elite_ogre": "Too big for the crypts, it simply made more room.",
            "lore.elite_lich": "It begged the Weaver for a longer thread. It got one.",
            "lore.boss_bone_oracle": "It casts knucklebones to read the future. Every reading ends with yours.",
            "lore.boss_grave_bellringer": "He rings once for every soul buried here. One toll he has saved for you.",
            "lore.drowned_monk": "A vow of silence, kept beneath a hundred fathoms of water.",
            "lore.eel": "It swims the flooded aisles, hungry for warm blood.",
            "lore.crab_knight": "A shell for armour, a claw for a sword, and no mercy at all.",
            "lore.siren": "Her hymn drew the faithful down. It still does.",
            "lore.coral_golem": "Built from drowned cathedral stone, overgrown by the sea.",
            "lore.lantern_fish": "Its light promises a way out. It has never kept that promise.",
            "lore.bell_wraith": "When the bell fell, the ringer went with it and never stopped ringing.",
            "lore.barnacle": "Patient as the tide. It clings to anything and lets go of nothing.",
            "lore.elite_leviathan_spawn": "Only a hatchling. Pray you never meet its mother.",
            "lore.elite_abbess": "She led her choir into the flood, and still keeps them singing.",
            "lore.boss_tide_bishop": "He blessed the waves that drowned his flock and called it a miracle.",
            "lore.star_wisp": "A spark of dead starlight, lost between the Weaver's threads.",
            "lore.clockwork_sentinel": "It guards the stair to the loom, counting each intruder's last seconds.",
            "lore.astral_hound": "The Weaver's hounds follow a thread's scent across the sky.",
            "lore.void_seer": "It stared into the gap between the stars, and the gap stared back.",
            "lore.comet_imp": "Born when a comet falls, it burns out just as fast.",
            "lore.orrery_knight": "Armour of turning planets; it moves only as the heavens allow.",
            "lore.moth_of_dusk": "Drawn to the glow of living threads, it chews them to dust.",
            "lore.glass_angel": "Once a window to the stars. Now every shard is a blade.",
            "lore.elite_celestial_hydra": "A constellation that learned to bite. Cut one head, two stars rise.",
            "lore.elite_starforged": "Hammered from a fallen star to guard the Weaver's final door.",
            "lore.boss_fate_weaver": "Six arms, one crown, every life on her loom. She has never let go.",
            "lore.arcana.fool": "He steps off the cliff laughing, and the fall becomes a beginning.",
            "lore.arcana.magician": "One hand to the sky, one to the earth: he bends the pattern between.",
            "lore.arcana.priestess": "She keeps the secrets behind the veil, and the quiet gift of healing.",
            "lore.arcana.empress": "Mother of all growing things. Her garden blooms even in the crypt.",
            "lore.arcana.emperor": "Stone throne, iron law. What he guards does not fall.",
            "lore.arcana.chariot": "Two beasts pull apart; will alone drives them forward.",
            "lore.arcana.strength": "She tames the lion with an open hand, not a sword.",
            "lore.arcana.hermit": "Alone with his lantern, he travels light and sees far.",
            "lore.arcana.wheel": "It turns for everyone. Today, perhaps, it turns for you.",
            "lore.arcana.justice": "Her scales weigh every thread. Even the Weaver's.",
            "lore.arcana.tower": "Lightning strikes the proud tower, and all built on lies falls.",
            "lore.arcana.star": "After the storm, a single star. Hope burns slowly, but it burns.",
            // Tutorial, pause/confirm, unlocks, settings, daily run, enemy intents.
            "tut.1": "Three in a row make a line: their power multiplies!", "tut.2": "Tap a reel to hold it, then Reweave the rest.", "tut.3": "Swipe a reel up or down to nudge it one step.", "tut.4": "Ready? Turn the Strike dial to unleash the machine.", "tut.5": "Lines fill Fate. When it is full, unleash your ultimate!", "tut.intent": "The icon above a foe shows what it will do next turn.", "fate": "Fate", "pause.title": "Paused", "pause.resume": "Resume", "pause.abandon": "Abandon run", "pause.abandon_q": "Abandon this run? Progress in it will be lost.", "confirm.yes": "Yes", "confirm.no": "No", "newrun.q": "Start a new run? Your current run will be lost.", "unlock.wins": "Win %d runs to unlock", "unlock.runs": "Play %d runs to unlock", "unlock.boss": "Defeat the act %d boss to unlock", "set.haptics": "Vibration", "set.shake": "Screen shake", "set.flash": "Flashes", "set.bigtext": "Large text", "set.story": "Replay story", "daily": "Daily run", "daily.best": "Best: %d",
            "weekly": "Weekly Trial",
            "end.nextmedal": "Next medal: %@", "hall.medals": "Medals", "hall.records": "Records", "hall.you": "You", "hall.signin": "Sign in to Game Center to see everyone's records", "hall.equal": "Equal start: your own stars do not count here.", "hall.empty": "No one is on the board yet. Be the first!",
            // Hall of Glory (1.0.2): how each medal is earned.
            "hall.title": "Hall of Glory", "ach.d.fool": "Finish your first run.", "ach.d.magician": "Make 30 combos in one run.", "ach.d.highPriestess": "Evolve a symbol.", "ach.d.empress": "Discover 25 symbols.", "ach.d.emperor": "Beat 3 elites in one run.", "ach.d.hierophant": "Defeat a boss.", "ach.d.lovers": "End a run with 3 allies.", "ach.d.chariot": "Win a fight in one turn.", "ach.d.strength": "Deal 20000 damage in one strike.", "ach.d.hermit": "Visit 20 places in one run.", "ach.d.wheel": "Play 10 runs.", "ach.d.justice": "Remove 3 curses in one run.", "ach.d.hangedMan": "Fall in Act 3.", "ach.d.death": "Defeat 300 enemies in total.", "ach.d.temperance": "Win with 10 HP or less.", "ach.d.devil": "Meet 20 kinds of enemies.", "ach.d.tower": "Use your ultimate 25 times in total.", "ach.d.star": "Make 80 combos in one run.", "ach.d.moon": "Defeat 2 bosses in one run.", "ach.d.sun": "Win a run.", "ach.d.judgement": "Win at Omen 10.", "ach.d.world": "Win with every hero.", "ach.d.keepsake": "Defeat the Fate Weaver. Hero: %@", "ach.n.omen5": "Omen Breaker", "ach.n.omen10": "Black Sun", "ach.n.weekly": "Trial of the Week", "ach.n.daily7": "Seven Dawns", "ach.n.runs25": "Long Road", "ach.n.kills1000": "Thousand Foes", "ach.d.omen5": "Win at Omen 5.", "ach.d.omen10": "Win at Omen 10.", "ach.d.weekly": "Finish a Weekly Trial.", "ach.d.daily7": "Finish 7 daily runs.", "ach.d.runs25": "Play 25 runs.", "ach.d.kills1000": "Defeat 1000 enemies in total.",
            "weekly.best": "Week's best: %d", "end.keepsake": "Star of Fate: %@", "end.again": "Again as %@", "unlock.again": "Play Act 1 again, free", "omen.tip": "Omens make runs harder and give more stardust.", "intent.attack": "Attacks for %d", "intent.block": "Gains %d block", "intent.buff": "Grows stronger", "intent.curse": "Adds curses to your bag", "intent.hex": "Hexes a symbol", "intent.drain": "Drains your Fate", "intent.heal": "Heals", "intent.summon": "Calls allies", "blocked.all": "Blocked!", "finale.next": "Act II: your best hit becomes %@", "rage.soon": "Rage in %d", "rage.on": "Rage ×%@", "home.continueAct": "Continue: Act %@", "unlock.launch": "Launch price until %@", "unlock.dust": "Stardust saved: %d · stars it lights: %d", "finale.line2": "The Bishop's tide has turned. Only the Weaver remains.", "finale.line1": "The Oracle's thread is cut. Far below, the Weaver feels it.",
            "finale.line1b": "The bell falls silent. Far below, the Weaver feels it.", "finale.title": "Act %@ Cleared", "unlock.keep": "Your run continues right here, with this bag and squad.", "end.starready": "A new star can be lit!", "end.nextstar": "Next star: %1$d / %2$d", "tal.allylvl": "fighter starts at ★★", "promo.title": "%@ ★★★: choose a path", "cls.titan.d": "Triple damage, weakens", "cls.bastion.d": "Double block, +4 more", "cls.hellhound.d": "+5 burn, +2 poison", "cls.alpha.d": "+3 damage per squad member", "cls.stormcaller.d": "Double area damage, weakens", "cls.pyromancer.d": "Double burn, hits all", "cls.oracle.d": "+6 fate, +3 gold", "cls.saint.d": "Double healing, +4 block", "cls.volley.d": "Arrows hit all foes", "cls.sniper.d": "One foe, far harder", "cls.berserker.d": "Double damage, costs you 2 HP", "cls.guardian.d": "+10 block, less damage", "cls.titan": "Titan", "cls.bastion": "Bastion", "cls.hellhound": "Hellhound", "cls.alpha": "Alpha", "cls.stormcaller": "Stormcaller", "cls.pyromancer": "Pyromancer", "cls.oracle": "Oracle", "cls.saint": "Saint", "cls.volley": "Volley", "cls.sniper": "Sniper", "cls.berserker": "Berserker", "cls.guardian": "Guardian", "ally.golem": "Golem", "ally.hound": "Hound", "sym.summon": "Call: %@", "squad.starborn": "STARBORN %@!", "squad.golden": "Golden %@!", "squad.merge": "%2$@ %1$@", "squad.join": "%@ joins!", "squad.full": "Squad full: +6 fate", "set.unlock": "Unlock / Restore", "unlock.thanks": "Thank you! The thread of fate goes on", "unlock.none": "No purchase found", "unlock.fail": "Purchase failed. Try again", "unlock.pending": "Waiting for approval", "unlock.wait": "Contacting the App Store…", "unlock.later": "Later", "unlock.restore": "Restore purchase", "unlock.buy0": "Unlock", "unlock.buy": "Unlock for %@", "unlock.b3": "One purchase, forever. No ads, ever", "unlock.b2": "All 5 heroes, 15 stars each, every ending", "unlock.full": "Full game", "unlock.b1": "Acts 2 and 3: 2 worlds, 20 new foes, 2 bosses", "unlock.title": "Unlock the Full Game", "ultfx.alchemist": "Curses become potions, all ×1.5", "ultfx.necromancer": "Bones ×3, heal half the damage", "ultfx.rogue": "A line is certain, gold ×3", "ultfx.witch": "Fire and poison ×3", "ultfx.knight": "×2 damage and +20 armor", "node.boss.d": "The guardian of this world. Defeat it to descend deeper.", "node.boss": "Boss", "node.treasure.d": "A chest full of riches. No fight needed.", "node.treasure": "Treasure", "node.forge.d": "Upgrade or reforge a symbol, or add a reel to your machine.", "node.forge": "Forge", "node.rest.d": "Heal, sharpen a symbol, or train your ally.", "node.rest": "Campfire", "node.shop.d": "Spend gold on symbols, arcana and healing, or remove a symbol.", "node.shop": "Shop", "node.event.d": "A story encounter with a choice. Fortune or trouble may await.", "node.event": "Mystery", "node.elite.d": "A dangerous foe. Win for a rare symbol, more gold and an arcana.", "node.elite": "Elite", "node.fight.d": "A monster blocks the way. Win to pick a new symbol and earn gold.", "node.fight": "Fight", "map.go": "Go", "story.skipall": "Skip story", "story.tap": "Tap to continue ▸", "bag.hint": "Tap a symbol to see what it does", "hint.strike": "Strike!", "record.hit": "New record! %d", "tier.4": "CATACLYSM!", "tier.3": "Devastating!", "tier.2": "Brutal!", "tier.1": "Strong!", "intent.hexN": "Hexes %d symbols", "event.loom_shard.sell.after": "The merchant wraps it in lead. It whispers at night, they say.", "event.loom_shard.weave.after": "The shard pulls your threads double. It hurts, beautifully.", "event.squire.train.after": "The squire learns fast. So do you.", "event.squire.hire.after": "My thread was cut too, the squire says. I'll walk with you.", "event.star_well.drink.after": "Starwater. For a moment you hear your own thread humming.", "event.star_well.gaze.after": "In the water, six hands pause over a loom. They have seen you too.", "event.forge_spirit.melt.after": "What you no longer need runs off as bright slag.", "event.forge_spirit.temper.after": "The spirit breathes on your symbols. They ring like bells.", "event.sphinx.wrong": "The sphinx sighs. Not yet. Come back when you know whose thread you hold.", "event.sphinx.right": "Your own. Few ever say it. The sphinx bows its head.", "event.fallen_knight.blade.after": "The blade is still warm. It remembers the stair to the stars.", "event.fallen_knight.bury.after": "His thread was cut short too. You promise to finish his climb.", "event.thread_shrine.take.after": "The gold is cold. Somewhere, a thread frays.", "event.thread_shrine.tie.after": "Your knot joins a thousand others. The air grows lighter.", "event.spinner.listen.after": "She did not cut you by mistake, child. She cut you because she was afraid.", "event.spinner.retie.after": "The knot burns, then holds. Tighter than the Weaver ever tied it.", "lore.arcana.world": "The circle closes. Whoever finishes the dance may weave the next one.", "lore.arcana.judgement": "The horn sounds, and every cut thread stirs in the dust. Even the forgotten answer.", "lore.arcana.sun": "The child rides out at dawn, unafraid. Some threads are spun in light, not in the dark.", "lore.arcana.moon": "By moonlight every path looks true. Only one of them leads down to the loom.", "lore.arcana.devil": "The chains are loose enough to slip. He only hopes you never try.", "lore.arcana.temperance": "She pours fate from cup to cup and never spills a drop. Patience, too, is a weapon.", "lore.arcana.death": "Not an end, only a cut. Every thread she severs is a story that can be tied again.", "lore.arcana.hangedMan": "He hangs by one foot and smiles: upside down, the Weaver's loom looks like a cage.", "lore.arcana.lovers": "Two threads crossed by chance. The Weaver tried to part them twice and failed.", "lore.arcana.hierophant": "He reads the old rules aloud, so that no thread forgets where it was tied.", "event.sphinx.text2": "A stone sphinx blocks the stair. \"The Weaver cannot spin me, cut me, or weigh me, yet you carry me down every stair. What am I?\"", "event.sphinx.text1": "A stone sphinx blocks the stair. \"Every hero takes me, no hero keeps me, and the dead leave me to strangers. What am I?\"", "end.newbest": "New best!", "dry.fate": "+%d Fate", "forge.reforged": "Reforged!", "pick.reforge": "Choose a symbol to reforge", "forge.reforge.d": "Turn a symbol into a random one of higher rarity.", "forge.reforge": "Reforge", "forge.cost": "(−%d max HP)", "event.riddle": "Think before you answer", "event.sphinx.answer_none": "“Nothing.”", "event.sphinx.answer_gold": "“Gold.”", "event.sphinx.answer_own": "“My own thread.”", "turn.total": "Total %d", "streak": "Streak ×%d", "map.bag": "Your bag: %d symbols", "story.epi.alchemist": "You bottled the first light of dawn. One drop, and any fate can be rewritten.", "story.epi.necromancer": "You let the dead rest at last. Their threads were finally theirs to finish.", "story.epi.rogue": "You pocketed the Weaver's last coin. Some luck, it turns out, you make yourself.", "story.epi.witch": "You kept one ember from the loom. You light it every night, so no fate goes dark again.", "story.epi.knight": "You laid down the sword. For the first time, tomorrow was a page no one had written.", "set.copied": "Address copied: %@", "set.credits": "Credits", "reward.arcana_pick": "Keep one arcana", "set.feedback": "Write to us",
            "ult.knight": "Oath of Light", "ult.witch": "Coven", "ult.rogue": "Twist of Fate", "ult.necromancer": "Harvest", "ult.alchemist": "Magnum Opus", "ult.ready": "Ready!", "lucky": "Fate smiles!",
            "set.fast": "Fast battles",
        ],
        "ru": [
            "strike": "УДАР", "respin": "Переплести", "turn": "Ход %d", "act": "Акт %d",
            "victory": "Победа", "defeat": "Поражение", "tap": "Нажми, чтобы продолжить",
            "combo": "КОМБО", "mega": "МЕГА-КОМБО", "phase2": "Вторая фаза!", "blocked": "Блок %d",
            "ult_ready": "УЛЬТА", "hold": "Держать", "nudge": "Сдвиг", "overkill": "ДОБИВАНИЕ",
            "evolved": "Эволюция!", "hexed": "Сглаз!", "curses": "+%d проклятия", "drained": "-%d судьбы", "set": "НАБОР!", "map_tip": "Выбери путь",
            "story.1": "Над миром Ткачиха судьбы прядёт каждую жизнь на звёздном станке.", "story.2": "Однажды ночью Ткачиха перерезала одну нить слишком рано. Твою.", "story.3": "В глубине катакомб тебе попалась реликвия древнее самой Ткачихи: Ткацкая машина.", "story.4": "Барабаны откликнулись на твоё касание. Теперь твоя судьба вращается в твоих руках, ход за ходом.", "story.5": "Вниз через склепы и затонувший собор, потом вверх по звёздной лестнице. Ткачиха ждёт тебя.", "story.end1": "Станок рассыпался. Все нити стали свободны.", "story.end2": "Над миром взошёл рассвет, и больше ничью судьбу не прядут за него.", "story.skip": "Пропустить", "tip_controls": "Тап по барабану: придержать · свайп: сдвинуть · тап по врагу: цель",
            // Story cards (StoryScene.actCard / defeat), boss lines, hero origins, codex lore.
            "story.act1": "Акт I · Катакомбы\nПод городом мёртвые ведут счёт. Костяной Оракул уже прочёл твой конец.", "story.act2": "Акт II · Затонувший собор\nПод водой всё ещё звонят колокола. Приливный Епископ топит каждую нить, что уплыла слишком далеко.", "story.act3": "Акт III · Звёздная обсерватория\nНа вершине последней лестницы гудит станок. Ткачиха Судьбы отрывает шесть рук от нитей.", "story.defeat": "Твоя нить рвётся. Шесть костяных рук ловят её, связывают узлом и прядут заново. Спуск начинается снова.",
            "boss.boss_bone_oracle.enter": "Я прочёл твои кости, ниточка. Здесь они и кончаются.",
            "boss.boss_bone_oracle.phase2": "Кости солгали? Тогда я брошу их снова!",
            "boss.boss_bone_oracle.death": "Ткачиха клялась… твои кости останутся здесь… Она боялась…",
            "boss.boss_grave_bellringer.enter": "По удару за каждый грех, ниточка. Я насчитал много.",
            "boss.boss_grave_bellringer.phase2": "Колокол треснул? Значит, зазвонит громче!",
            "boss.boss_grave_bellringer.death": "Ткачиха обещала мне… тишину… Она боится твоего шума…",
            "boss.boss_tide_bishop.enter": "Преклони колени, и прилив примет твою исповедь.",
            "boss.boss_tide_bishop.phase2": "Колокола звонят по тебе! Тони!",
            "boss.boss_tide_bishop.death": "Иди же… станок распускается… ей не удержать все нити…",
            "boss.boss_fate_weaver.enter": "Я видела: твоя нить распустит мой станок. Поэтому я её отрезала. Почему ты всё ещё здесь?",
            "boss.boss_fate_weaver.phase2": "Шесть рук, одна нить. Я сама тебя распущу!",
            "boss.boss_fate_weaver.death": "Значит, я видела верно… твоя нить… мой конец…",
            "hero.knight.origin": "Самый маленький рыцарь павшего ордена, он поклялся стеречь врата склепа, пока не кончится его нить. В ночь, когда её перерезали, он сдержал клятву и спустился вниз.",
            "hero.witch.origin": "В хижине, полной трав и свечного дыма, она читала узор Ткачихи в своём котле. Она увидела, как горит её собственная нить, и поклялась сама разжечь этот огонь.",
            "hero.rogue.origin": "Он бегал по крышам спящего города, и его ни разу не поймали, пока Судьба не пришла за долгом. Теперь он хочет украсть единственное, что ещё стоит красть: свою нить.",
            "hero.necromancer.origin": "Ночи он проводил среди могил, в обществе тех, чьи нити уже оборвались. Когда его собственная начала истончаться, он спросил у мёртвых дорогу вниз, и они ответили.",
            "hero.alchemist.origin": "Среди колб и светящихся рун старый гном искал формулу самой судьбы. Одно пролитое зелье показало ему станок, и теперь он намерен изменить рецепт.",
            "lore.goblin": "Гоблины обдирают гробницы дочиста. Чья это гробница, их не волнует.",
            "lore.rat": "Отъевшись на могильном зерне, чумные крысы носят хворь из склепа в склеп.",
            "lore.bat": "Слепа, но слышит, как рвётся нить, за три зала отсюда.",
            "lore.slime": "Что склеп переварил, то слизь оставила себе. В основном кости.",
            "lore.skeleton_archer": "Его тетива — нить, которую Ткачиха забыла перерезать.",
            "lore.cultist": "Они молятся Ткачихе и приносят ей в дар чужие нити.",
            "lore.mimic": "Не каждый сундук хочет, чтобы его открыли. Этот хочет есть.",
            "lore.ghoul": "Он питается мёртвыми и видит их последние сны.",
            "lore.spider": "Пауки склепа плетут из зависти к станку. Но их сети не держат судеб.",
            "lore.bone_guard": "При жизни поклялся стеречь врата. После смерти держит клятву.",
            "lore.elite_ogre": "Не помещался в склепах, так что просто расширил их.",
            "lore.elite_lich": "Он вымолил у Ткачихи нить подлиннее. И получил её.",
            "lore.boss_bone_oracle": "Бросает кости, чтобы прочесть грядущее. Каждое гадание кончается твоим концом.",
            "lore.boss_grave_bellringer": "Звонит по разу за каждую душу, что здесь лежит. Один удар приберёг для тебя.",
            "lore.drowned_monk": "Обет молчания, хранимый под сотней саженей воды.",
            "lore.eel": "Скользит по затопленным нефам, жаждая тёплой крови.",
            "lore.crab_knight": "Панцирь вместо доспеха, клешня вместо меча, и никакой пощады.",
            "lore.siren": "Её гимн увлёк паству на дно. И увлекает до сих пор.",
            "lore.coral_golem": "Сложен из камней затонувшего собора и порос морем.",
            "lore.lantern_fish": "Её свет обещает выход. Это обещание она ни разу не сдержала.",
            "lore.bell_wraith": "Когда колокол рухнул, звонарь ушёл на дно с ним и звонит до сих пор.",
            "lore.barnacle": "Терпелив, как прилив. Цепляется за всё и ничего не отпускает.",
            "lore.elite_leviathan_spawn": "Всего лишь детёныш. Молись, чтобы не встретить его мать.",
            "lore.elite_abbess": "Она увела свой хор в потоп и до сих пор заставляет его петь.",
            "lore.boss_tide_bishop": "Он благословил волны, что утопили его паству, и назвал это чудом.",
            "lore.star_wisp": "Искра мёртвого звёздного света, заблудившаяся между нитей Ткачихи.",
            "lore.clockwork_sentinel": "Стережёт лестницу к станку и отсчитывает последние секунды чужаков.",
            "lore.astral_hound": "Гончие Ткачихи идут по запаху нити через всё небо.",
            "lore.void_seer": "Он смотрел в щель меж звёзд, и щель посмотрела в ответ.",
            "lore.comet_imp": "Рождается, когда падает комета, и сгорает так же быстро.",
            "lore.orrery_knight": "Доспех из вращающихся планет: он движется, лишь как велят небеса.",
            "lore.moth_of_dusk": "Летит на свет живых нитей и перемалывает их в пыль.",
            "lore.glass_angel": "Когда-то окно к звёздам. Теперь каждый осколок — клинок.",
            "lore.elite_celestial_hydra": "Созвездие, научившееся кусаться. Сруби голову — взойдут две звезды.",
            "lore.elite_starforged": "Выкован из упавшей звезды, чтобы стеречь последнюю дверь Ткачихи.",
            "lore.boss_fate_weaver": "Шесть рук, одна корона, все жизни на её станке. Она не отпускает никого.",
            "lore.arcana.fool": "Он с улыбкой шагает с обрыва, и падение становится началом.",
            "lore.arcana.magician": "Одна рука к небу, другая к земле: он гнёт узор между ними.",
            "lore.arcana.priestess": "Она хранит тайны за завесой и тихий дар исцеления.",
            "lore.arcana.empress": "Мать всего растущего. Её сад цветёт даже в склепе.",
            "lore.arcana.emperor": "Каменный трон, железный закон. Что он хранит, то не падёт.",
            "lore.arcana.chariot": "Два зверя тянут в разные стороны; вперёд их ведёт лишь воля.",
            "lore.arcana.strength": "Она укрощает льва открытой ладонью, а не мечом.",
            "lore.arcana.hermit": "Один, с фонарём в руке, он идёт налегке и видит далеко.",
            "lore.arcana.wheel": "Оно вращается для всех. Сегодня, быть может, и для тебя.",
            "lore.arcana.justice": "Её весы взвешивают каждую нить. Даже нить Ткачихи.",
            "lore.arcana.tower": "Молния бьёт в гордую башню, и всё, что построено на лжи, рушится.",
            "lore.arcana.star": "После бури — одна звезда. Надежда горит медленно, но горит.",
            // Tutorial, pause/confirm, unlocks, settings, daily run, enemy intents.
            "tut.1": "Три в ряд — это линия: её сила умножается!", "tut.2": "Тапни барабан, чтобы придержать его, и переплети остальные.", "tut.3": "Свайпни барабан вверх или вниз, чтобы сдвинуть его на шаг.", "tut.4": "Готов? Поверни диск «Удар» и пробуди машину.", "tut.5": "Линии наполняют Судьбу. Когда она полна — выпусти ульту!", "tut.intent": "Значок над врагом показывает, что он сделает в следующий ход.", "fate": "Судьба", "pause.title": "Пауза", "pause.resume": "Продолжить", "pause.abandon": "Бросить забег", "pause.abandon_q": "Бросить этот забег? Его прогресс будет потерян.", "confirm.yes": "Да", "confirm.no": "Нет", "newrun.q": "Начать новый забег? Текущий забег будет потерян.", "unlock.wins": "Побед для открытия: %d", "unlock.runs": "Забегов для открытия: %d", "unlock.boss": "Победи босса акта %d, чтобы открыть", "set.haptics": "Вибрация", "set.shake": "Тряска экрана", "set.flash": "Вспышки", "set.bigtext": "Крупный текст", "set.story": "Сюжет заново", "daily": "Забег дня", "daily.best": "Рекорд: %d",
            "weekly": "Испытание недели",
            "end.nextmedal": "Следующая медаль: %@", "hall.medals": "Медали", "hall.records": "Рекорды", "hall.you": "Ты", "hall.signin": "Войди в Game Center, чтобы видеть рекорды всех игроков", "hall.equal": "Равный старт: твои звёзды здесь не считаются.", "hall.empty": "В таблице пока никого. Стань первым!",
            // Hall of Glory (1.0.2): how each medal is earned.
            "hall.title": "Зал славы", "ach.d.fool": "Заверши первый забег.", "ach.d.magician": "Собери 30 комбо за один забег.", "ach.d.highPriestess": "Эволюционируй символ.", "ach.d.empress": "Открой 25 символов.", "ach.d.emperor": "Победи 3 элитных врагов за забег.", "ach.d.hierophant": "Победи босса.", "ach.d.lovers": "Заверши забег с 3 союзниками.", "ach.d.chariot": "Выиграй бой за один ход.", "ach.d.strength": "Нанеси 20000 урона одним ударом.", "ach.d.hermit": "Посети 20 мест за один забег.", "ach.d.wheel": "Сыграй 10 забегов.", "ach.d.justice": "Сними 3 проклятия за забег.", "ach.d.hangedMan": "Пади в акте 3.", "ach.d.death": "Победи 300 врагов за всё время.", "ach.d.temperance": "Победи, сохранив не больше 10 здоровья.", "ach.d.devil": "Встреть 20 видов врагов.", "ach.d.tower": "Используй ульту 25 раз за всё время.", "ach.d.star": "Собери 80 комбо за один забег.", "ach.d.moon": "Победи 2 боссов за забег.", "ach.d.sun": "Выиграй забег.", "ach.d.judgement": "Победи на Знамении 10.", "ach.d.world": "Победи каждым героем.", "ach.d.keepsake": "Победи Ткачиху Судьбы. Герой: %@", "ach.n.omen5": "Наперекор знамениям", "ach.n.omen10": "Чёрное солнце", "ach.n.weekly": "Испытание недели", "ach.n.daily7": "Семь рассветов", "ach.n.runs25": "Долгая дорога", "ach.n.kills1000": "Тысяча врагов", "ach.d.omen5": "Победи на Знамении 5.", "ach.d.omen10": "Победи на Знамении 10.", "ach.d.weekly": "Заверши Испытание недели.", "ach.d.daily7": "Заверши 7 забегов дня.", "ach.d.runs25": "Сыграй 25 забегов.", "ach.d.kills1000": "Победи 1000 врагов за всё время.",
            "weekly.best": "Рекорд недели: %d", "end.keepsake": "Звезда судьбы: %@", "end.again": "Ещё раз: %@", "unlock.again": "Сыграть акт 1 ещё раз, бесплатно", "omen.tip": "Знамения усложняют забег и дают больше звёздной пыли.", "intent.attack": "Атакует на %d", "intent.block": "Получит %d брони", "intent.buff": "Набирает силу", "intent.curse": "Подбросит проклятия в мешок", "intent.hex": "Сглазит символ", "intent.drain": "Выпьет твою Судьбу", "intent.heal": "Лечится", "intent.summon": "Зовёт союзников", "blocked.all": "Отбито!", "finale.next": "Акт II: твой лучший удар станет %@", "rage.soon": "Ярость через %d", "rage.on": "Ярость ×%@", "home.continueAct": "Продолжить: акт %@", "unlock.launch": "Цена запуска до %@", "unlock.dust": "Звёздной пыли накоплено: %d · хватит на звёзд: %d", "finale.line2": "Прилив Епископа отступил. Осталась только Ткачиха.", "finale.line1": "Нить Оракула оборвана. Далеко внизу Ткачиха это почувствовала.",
            "finale.line1b": "Колокол умолк. Далеко внизу Ткачиха это почувствовала.", "finale.title": "Акт %@ пройден", "unlock.keep": "Забег продолжится прямо отсюда, с этим мешком и отрядом.", "end.starready": "Можно зажечь новую звезду!", "end.nextstar": "Следующая звезда: %1$d / %2$d", "tal.allylvl": "боец начинает с ★★", "promo.title": "%@ ★★★: выбери путь", "cls.titan.d": "Тройной урон, ослабляет", "cls.bastion.d": "Двойная защита и ещё +4", "cls.hellhound.d": "+5 ожога, +2 яда", "cls.alpha.d": "+3 урона за каждого в отряде", "cls.stormcaller.d": "Двойной урон по всем, ослабляет", "cls.pyromancer.d": "Двойной ожог, по всем", "cls.oracle.d": "+6 судьбы, +3 золота", "cls.saint.d": "Двойное лечение, +4 защиты", "cls.volley.d": "Стрелы бьют всех врагов", "cls.sniper.d": "Один враг, гораздо сильнее", "cls.berserker.d": "Двойной урон, но ранит тебя на 2", "cls.guardian.d": "+10 защиты, меньше урона", "cls.titan": "Титан", "cls.bastion": "Бастион", "cls.hellhound": "Адская гончая", "cls.alpha": "Вожак", "cls.stormcaller": "Громовержец", "cls.pyromancer": "Пиромант", "cls.oracle": "Оракул", "cls.saint": "Святая", "cls.volley": "Залп", "cls.sniper": "Снайпер", "cls.berserker": "Берсерк", "cls.guardian": "Страж", "ally.golem": "Голем", "ally.hound": "Гончая", "sym.summon": "Зов: %@", "squad.starborn": "ЗВЁЗДНЫЙ %@!", "squad.golden": "Золотой %@!", "squad.merge": "%2$@ %1$@", "squad.join": "%@ в отряде!", "squad.full": "Отряд полон: +6 судьбы", "set.unlock": "Открыть игру / Восстановить", "unlock.thanks": "Спасибо! Нить судьбы тянется дальше", "unlock.none": "Покупка не найдена", "unlock.fail": "Покупка не прошла. Попробуй ещё раз", "unlock.pending": "Ждём подтверждения", "unlock.wait": "Связываемся с App Store…", "unlock.later": "Позже", "unlock.restore": "Восстановить покупку", "unlock.buy0": "Открыть", "unlock.buy": "Открыть за %@", "unlock.b3": "Одна покупка навсегда. Без рекламы", "unlock.b2": "Все 5 героев, по 15 звёзд у каждого, все финалы", "unlock.full": "Полная версия", "unlock.b1": "Акты 2 и 3: 2 мира, 20 новых врагов, 2 босса", "unlock.title": "Открой всю игру", "ultfx.alchemist": "Проклятия → зелья, всё ×1.5", "ultfx.necromancer": "Кости ×3, лечение половиной урона", "ultfx.rogue": "Линия гарантирована, золото ×3", "ultfx.witch": "Огонь и яд ×3", "ultfx.knight": "×2 урона и +20 брони", "node.boss.d": "Страж этого мира. Победи его, чтобы спуститься глубже.", "node.boss": "Босс", "node.treasure.d": "Сундук с богатствами. Сражаться не нужно.", "node.treasure": "Сокровище", "node.forge.d": "Улучши или перекуй символ либо добавь машине барабан.", "node.forge": "Кузница", "node.rest.d": "Вылечись, заточи символ или потренируй союзника.", "node.rest": "Привал", "node.shop.d": "Трать золото на символы, арканы и лечение или убери символ из мешка.", "node.shop": "Лавка", "node.event.d": "Сюжетная встреча с выбором. Там может ждать удача или беда.", "node.event": "Тайна", "node.elite.d": "Опасный враг. За победу — редкий символ, больше золота и аркан.", "node.elite": "Элита", "node.fight.d": "Путь преграждает чудовище. Победи, чтобы выбрать новый символ и получить золото.", "node.fight": "Бой", "map.go": "Идти", "story.skipall": "Пропустить сюжет", "story.tap": "Нажми, чтобы продолжить ▸", "bag.hint": "Нажми на символ, чтобы узнать, что он делает", "hint.strike": "Удар!", "record.hit": "Новый рекорд! %d", "tier.4": "КАТАКЛИЗМ!", "tier.3": "Опустошающе!", "tier.2": "Жестоко!", "tier.1": "Сильно!", "intent.hexN": "Сглазит символы: %d", "event.loom_shard.sell.after": "Торговец заворачивает его в свинец. Говорят, по ночам он шепчет.", "event.loom_shard.weave.after": "Осколок сдваивает твои нити. Больно, но как красиво.", "event.squire.train.after": "Оруженосец учится быстро. Ты тоже.", "event.squire.hire.after": "«Мою нить тоже отрезали, — говорит оруженосец. — Я пойду с тобой».", "event.star_well.drink.after": "Звёздная вода. На миг ты слышишь, как гудит твоя нить.", "event.star_well.gaze.after": "В воде шесть рук замирают над станком. Они тоже тебя увидели.", "event.forge_spirit.melt.after": "То, что тебе больше не нужно, стекает яркой окалиной.", "event.forge_spirit.temper.after": "Дух дышит на твои символы. Они звенят, как колокола.", "event.sphinx.wrong": "Сфинкс вздыхает. Ещё нет. Возвращайся, когда поймёшь, чью нить держишь.", "event.sphinx.right": "«Свою». Мало кто это говорит. Сфинкс склоняет голову.", "event.fallen_knight.blade.after": "Клинок ещё тёплый. Он помнит лестницу к звёздам.", "event.fallen_knight.bury.after": "Его нить тоже оборвали раньше срока. Ты обещаешь дойти за него.", "event.thread_shrine.take.after": "Золото холодное. Где-то распускается чья-то нить.", "event.thread_shrine.tie.after": "Твой узел ложится к тысячам других. Дышать становится легче.", "event.spinner.listen.after": "Она отрезала тебя не по ошибке, дитя. Она тебя испугалась.", "event.spinner.retie.after": "Узел жжёт, потом держит. Крепче, чем когда-либо вязала Ткачиха.", "lore.arcana.world": "Круг замыкается. Кто закончит танец, тот и соткёт следующий.", "lore.arcana.judgement": "Звучит рог, и каждая обрезанная нить шевелится в пыли. Отзываются даже забытые.", "lore.arcana.sun": "Дитя выезжает на рассвете без страха. Некоторые нити прядут на свету, а не во тьме.", "lore.arcana.moon": "В лунном свете каждая тропа кажется верной. Лишь одна ведёт вниз, к станку.", "lore.arcana.devil": "Цепи настолько свободны, что их легко сбросить. Он лишь надеется, что ты не попробуешь.", "lore.arcana.temperance": "Она переливает судьбу из чаши в чашу, не проливая ни капли. Терпение — тоже оружие.", "lore.arcana.death": "Не конец, а лишь разрез. Каждая нить, что она режет, — история, которую можно связать заново.", "lore.arcana.hangedMan": "Он висит вниз головой и улыбается: если смотреть так, станок Ткачихи похож на клетку.", "lore.arcana.lovers": "Две нити случайно скрестились. Ткачиха дважды пыталась их разлучить — и не смогла.", "lore.arcana.hierophant": "Он читает вслух древние правила, чтобы ни одна нить не забыла, где её завязали.", "event.sphinx.text2": "Каменная сфинкс преграждает лестницу. «Ткачиха не может меня ни спрясть, ни обрезать, ни взвесить, а ты несёшь меня по каждой лестнице. Что я?»", "event.sphinx.text1": "Каменная сфинкс преграждает лестницу. «Меня берёт каждый герой, не хранит ни один, а мёртвые оставляют чужим. Что я?»", "end.newbest": "Новый рекорд!", "dry.fate": "+%d судьбы", "forge.reforged": "Перекован!", "pick.reforge": "Выбери символ для перековки", "forge.reforge.d": "Превращает символ в случайный символ редкостью выше.", "forge.reforge": "Перековать", "forge.cost": "(−%d к макс. здоровью)", "event.riddle": "Подумай, прежде чем ответить", "event.sphinx.answer_none": "«Ничто».", "event.sphinx.answer_gold": "«Золото».", "event.sphinx.answer_own": "«Моя собственная нить».", "turn.total": "Всего %d", "streak": "Серия ×%d", "map.bag": "Символов в мешке: %d", "story.epi.alchemist": "Ты закупорил в склянку первый луч рассвета. Одна капля, и любую судьбу можно переписать.", "story.epi.necromancer": "Ты наконец отпустил мёртвых на покой. Их нити снова принадлежат им самим.", "story.epi.rogue": "Ты прибрал к рукам последнюю монету Ткачихи. Оказывается, удачу иногда куют сами.", "story.epi.witch": "Ты унесла один уголёк станка и зажигаешь его каждую ночь, чтобы ни одна судьба больше не погасла.", "story.epi.knight": "Ты сложил меч. Впервые завтрашний день стал страницей, которую никто не написал заранее.", "set.copied": "Адрес скопирован: %@", "set.credits": "Авторы", "reward.arcana_pick": "Оставь один аркан", "set.feedback": "Написать нам",
            "ult.knight": "Клятва света", "ult.witch": "Шабаш", "ult.rogue": "Поворот судьбы", "ult.necromancer": "Жатва", "ult.alchemist": "Великое делание", "ult.ready": "Готово!", "lucky": "Судьба улыбается!",
            "set.fast": "Быстрые бои",
        ],
    ]
}
