#!/usr/bin/env python3
"""Put the PNGs of one folder on a branch through the GitHub contents API: put.py <local dir> <repo path> <branch>.
No clone and no git push: a job that clones or pushes a branch holding gigabytes of pictures can stall for an hour.
Every request has a time limit and is retried; a file that still fails is reported and the rest go on."""
import base64, json, os, sys, time, urllib.request, urllib.error
src, dst, branch = sys.argv[1], sys.argv[2].strip("/"), sys.argv[3]
api = f"https://api.github.com/repos/{os.environ['GITHUB_REPOSITORY']}/contents/"
head = {"Authorization": "Bearer " + os.environ["TOKEN"], "Accept": "application/vnd.github+json", "User-Agent": "store-shots"}

def call(method, url, body=None, limit=180):
    req = urllib.request.Request(url, data=json.dumps(body).encode() if body else None, method=method, headers=head)
    with urllib.request.urlopen(req, timeout=limit) as r: return json.load(r)

def shas():
    try: return {x["name"]: x["sha"] for x in call("GET", f"{api}{dst}?ref={branch}", limit=60)}
    except urllib.error.HTTPError as e:
        if e.code == 404: return {}
        raise

bad = 0
for name in sorted(os.listdir(src)):
    if not name.endswith(".png"): continue
    data = base64.b64encode(open(os.path.join(src, name), "rb").read()).decode()
    for attempt in range(1, 7):
        try:
            body = {"message": f"raw {dst}/{name} {os.environ.get('GITHUB_SHA', '')[:7]}", "branch": branch, "content": data}
            old = shas().get(name)
            if old: body["sha"] = old
            call("PUT", f"{api}{dst}/{name}", body)
            print(time.strftime("%H:%M:%S"), "put", f"{dst}/{name}", flush=True); break
        except Exception as e:   # 409 = another job moved the branch between the read and the write: read again
            print("  retry", attempt, name, str(e)[:120], flush=True); time.sleep(4 * attempt)
    else:
        bad += 1; print("FAILED", f"{dst}/{name}", flush=True)
sys.exit(1 if bad else 0)
