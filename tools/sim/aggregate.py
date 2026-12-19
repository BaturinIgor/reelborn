#!/usr/bin/env python3
"""Sum the shard CSVs of the mass bot run into one report (markdown)."""
import sys, glob, collections
tot = collections.defaultdict(lambda: [0]*12); mx = collections.defaultdict(lambda: [0, 0])
for f in glob.glob(sys.argv[1] + "/**/*.csv", recursive=True):
    for line in open(f):
        p = line.strip().split(",")
        if len(p) != 15: continue
        k = (p[0], int(p[1]), int(p[2])); v = list(map(int, p[3:]))
        t = tot[k]
        for j in (0,1,2,3,4,5,6,7,9,11): t[j] += v[j]
        mx[k][0] = max(mx[k][0], v[8]); mx[k][1] = max(mx[k][1], v[10])
runs = sum(t[0] for t in tot.values())
print(f"# Reelborn mass bot check: {runs} runs\n")
print("| hero | omen | meta | runs | win% | died act1 | act2 | act3 | stuck | turns/run | gold/run | stardust/run | best hit | worst turns/fight | curses at end |")
print("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
for k in sorted(tot, key=lambda k: (k[0], k[2], k[1])):
    n, w, d1, d2, d3, st, tu, g, _, du, _, cu = tot[k]; n = max(n, 1)
    print(f"| {k[0]} | {k[1]} | {'full' if k[2] else 'none'} | {n} | {100*w/n:.1f} | {100*d1/n:.1f} | {100*d2/n:.1f} | {100*d3/n:.1f} | {st} | {tu/n:.0f} | {g/n:.0f} | {du/n:.0f} | {mx[k][0]} | {mx[k][1]} | {cu/n:.2f} |")
stuck = sum(t[5] for t in tot.values())
print(f"\nStuck (unfinished) runs: {stuck}")
