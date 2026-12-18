# Check every Resources/l10n/<code>.json against tools/l10n/en.json: same keys, same placeholders.
import json, os, re, sys
here = os.path.dirname(os.path.abspath(__file__))
en = json.load(open(os.path.join(here, "en.json")))
ph = re.compile(r"%(?:\d+\$)?[-+#0]*\d*(?:\.\d+)?[dif@s%]")
langs = ["de","fr","es","pt","it","nl","pl","tr","sv","uk","ja","ko","zh-Hans","zh-Hant","th","id","vi","da","nb","fi"]
d = os.path.join(here, "..", "..", "Reelborn", "Resources", "l10n")
bad = 0
def norm(x): return sorted(re.sub(r'%\d+\$', '%', p) for p in ph.findall(x))
for l in langs:
    p = os.path.join(d, l + ".json")
    if not os.path.exists(p): print("MISSING", l); bad += 1; continue
    t = json.load(open(p))
    miss = set(en) - set(t); extra = set(t) - set(en)
    if miss or extra: print(l, "missing", sorted(miss)[:8], "extra", sorted(extra)[:8]); bad += 1
    for k, v in en.items():
        if k in t and norm(v) != norm(t[k]):
            print(l, k, "placeholders", ph.findall(v), "vs", ph.findall(t[k])); bad += 1
        if k in t and not t[k].strip(): print(l, k, "empty"); bad += 1
print("bad", bad)
sys.exit(1 if bad else 0)
