# Export en + ru from Loc.swift / Names.swift to tools/l10n/{en,ru}.json (source for translations).
import re, json, os
root = os.path.join(os.path.dirname(__file__), "..", "..", "Reelborn", "Game")
pat = re.compile(r'"((?:[^"\\]|\\.)+)":\s*"((?:[^"\\]|\\.)*)"')
def tables(path):
    s = open(os.path.join(root, path)).read()
    out = {}
    for lang, body in re.findall(r'"(en|ru)": \[(.*?)\n        \]', s, re.S):
        out[lang] = {k: json.loads('"%s"' % v) for k, v in pat.findall(body)}
    return out
a, b = tables("Loc.swift"), tables("Names.swift")
here = os.path.dirname(__file__)
for lang in ("en", "ru"):
    d = {**b[lang], **a[lang]}
    json.dump(d, open(os.path.join(here, lang + ".json"), "w"), ensure_ascii=False, indent=1, sort_keys=True)
    print(lang, len(d))
missing = set(json.load(open(os.path.join(here, "en.json")))) - set(json.load(open(os.path.join(here, "ru.json"))))
print("ru missing", sorted(missing))
