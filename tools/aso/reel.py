#!/usr/bin/env python3
"""Reelborn per-country keyword research (shard SHARD of NSHARD), public App Store data only:
- hints: search autocomplete (popularity-ordered) for each concept in English and the country's language;
- search: top-25 results for the main terms (competitors' rating counts = how hard the term is).
Output aso_out/reel_<shard>.json"""
import json, os, re, sys, time, html
import requests
sys.path.insert(0, os.path.dirname(__file__))
from storefronts import SF, LANG, ALL
SHARD, N = int(os.environ.get("SHARD", 0)), int(os.environ.get("NSHARD", 1))
S = requests.Session(); S.headers["User-Agent"] = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)"
L = ['en','de','fr','es','pt','it','nl','pl','tr','sv','da','nb','fi','ja','ko','zh-Hans','zh-Hant','th','id','vi','ms','ru','uk','ar']
C = {  # concept: one term per language in L order
 "roguelike": ["roguelike","roguelike","roguelike","roguelike","roguelike","roguelike","roguelike","roguelike","roguelike","roguelike","roguelike","roguelike","roguelike","ローグライク","로그라이크","肉鸽","肉鴿","โร้กไลค์","roguelike","roguelike","roguelike","рогалик","рогалик","roguelike"],
 "deckbuilder": ["deckbuilder","deckbuilder","deckbuilding","deckbuilder","deckbuilder","deckbuilder","deckbuilder","deckbuilder","deste oluşturma","deckbuilder","deckbuilder","deckbuilder","deckbuilder","デッキ構築","덱빌딩","卡组构筑","牌組構築","สร้างเด็ค","deckbuilder","xây bộ bài","deckbuilder","колода","колода","بناء المجموعة"],
 "card_game": ["card game","kartenspiel","jeu de cartes","juego de cartas","jogo de cartas","gioco di carte","kaartspel","gra karciana","kart oyunu","kortspel","kortspil","kortspill","korttipeli","カードゲーム","카드게임","卡牌游戏","卡牌遊戲","เกมการ์ด","game kartu","game thẻ bài","permainan kad","карточная игра","карткова гра","لعبة ورق"],
 "card_rpg": ["card rpg","karten rpg","rpg de cartes","rpg de cartas","rpg de cartas","rpg di carte","kaart rpg","karciane rpg","kart rpg","kort rpg","kort rpg","kort rpg","kortti rpg","カードRPG","카드 RPG","卡牌RPG","卡牌RPG","การ์ด rpg","rpg kartu","rpg thẻ bài","rpg kad","карточная rpg","карткова rpg","ار بي جي ورق"],
 "tarot": ["tarot","tarot","tarot","tarot","tarô","tarocchi","tarot","tarot","tarot","tarot","tarot","tarot","tarot","タロット","타로","塔罗","塔羅","ไพ่ทาโรต์","tarot","tarot","tarot","таро","таро","تاروت"],
 "dungeon": ["dungeon","dungeon","donjon","mazmorra","masmorra","dungeon","kerker","loch","zindan","grotta","fangekælder","fangehull","luolasto","ダンジョン","던전","地牢","地牢","ดันเจี้ยน","dungeon","hầm ngục","penjara bawah tanah","подземелье","підземелля","زنزانة"],
 "dark_fantasy": ["dark fantasy","dark fantasy","dark fantasy","fantasía oscura","fantasia sombria","dark fantasy","dark fantasy","dark fantasy","karanlık fantezi","dark fantasy","dark fantasy","dark fantasy","synkkä fantasia","ダークファンタジー","다크판타지","暗黑奇幻","暗黑奇幻","แฟนตาซีมืด","fantasi gelap","giả tưởng u tối","fantasi gelap","темное фэнтези","темне фентезі","خيال مظلم"],
 "offline_rpg": ["offline rpg","offline rpg","rpg hors ligne","rpg sin internet","rpg offline","rpg offline","offline rpg","rpg offline","çevrimdışı rpg","offline rpg","offline rpg","offline rpg","offline rpg","オフライン RPG","오프라인 RPG","单机RPG","單機RPG","rpg ออฟไลน์","rpg offline","rpg offline","rpg luar talian","офлайн рпг","офлайн рпг","ار بي جي بدون نت"],
 "strategy": ["strategy game","strategiespiel","jeu de stratégie","juego de estrategia","jogo de estratégia","gioco di strategia","strategiespel","gra strategiczna","strateji oyunu","strategispel","strategispil","strategispill","strategiapeli","戦略ゲーム","전략 게임","策略游戏","策略遊戲","เกมวางแผน","game strategi","game chiến thuật","permainan strategi","стратегия","стратегія","لعبة استراتيجية"],
 "witch": ["witch","hexe","sorcière","bruja","bruxa","strega","heks","wiedźma","cadı","häxa","heks","heks","noita","魔女","마녀","女巫","女巫","แม่มด","penyihir","phù thủy","ahli sihir","ведьма","відьма","ساحرة"],
}
EN_ONLY = ["roguelite","slay the spire","balatro","luck be a landlord","deck builder","card battle","card battler","solitaire rpg","dice game","dungeon crawler","necromancer","alchemist","premium rpg","no ads game"]
SEARCH = ["roguelike", "deckbuilder", "card_rpg", "tarot"]

def get(url, params=None, headers=None, as_json=True):
    for a in range(6):
        try:
            r = S.get(url, params=params, headers=headers, timeout=30)
            if r.status_code in (403, 429, 503): time.sleep(20 * (a + 1)); continue
            if r.status_code != 200: return None
            return r.json() if as_json else r.text
        except Exception: time.sleep(5 * (a + 1))
    return None

def hints(cc, term):
    t = get("https://search.itunes.apple.com/WebObjects/MZSearchHints.woa/wa/hints",
            {"clientApplication": "Software", "term": term}, {"X-Apple-Store-Front": f"{SF[cc]},29"}, as_json=False)
    time.sleep(0.25)
    return [html.unescape(x) for x in re.findall(r"<key>term</key>\s*<string>(.*?)</string>", t or "")]

def search(cc, term):
    j = get("https://itunes.apple.com/search", {"term": term, "country": cc, "entity": "software", "limit": 25})
    time.sleep(3.2)
    if not j: return None
    return [{"id": r["trackId"], "n": r.get("trackName"), "r": r.get("userRatingCount", 0), "g": r.get("primaryGenreName"), "p": r.get("price")}
            for r in j.get("results", [])]

out = {}
for i, cc in enumerate([c for c in ALL if c in SF]):
    if i % N != SHARD or cc == "CN": continue
    lang = LANG.get(cc, "en"); li = L.index(lang) if lang in L else 0
    d = {"lang": lang, "hints": {}, "search": {}}
    for k, v in C.items():
        for t in dict.fromkeys([v[0], v[li]]): d["hints"][t] = hints(cc, t)
    for t in EN_ONLY: d["hints"][t] = hints(cc, t)
    for k in SEARCH:
        for t in dict.fromkeys([C[k][0], C[k][li]]): d["search"][t] = search(cc, t)
    out[cc] = d; print(cc, lang, flush=True)
    os.makedirs("aso_out", exist_ok=True)
    json.dump(out, open(f"aso_out/reel_{SHARD}.json", "w"), ensure_ascii=False)
print("done")
