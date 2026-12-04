#!/usr/bin/env python3
"""Decide which (package, branch) builds are needed. A build is needed when the upstream head or the package files changed
since the last publish (state.json on the published site), or when forced. Writes `matrix` and `any` to $GITHUB_OUTPUT.
usage: plan.py PUBLISHED_STATE_URL [--force]"""
import hashlib, json, os, pathlib, subprocess, sys, urllib.request

root = pathlib.Path(__file__).resolve().parent.parent
force = "--force" in sys.argv
try:
    state = json.load(urllib.request.urlopen(sys.argv[1], timeout=30))
except Exception as e:                      # first run / site not up yet
    print("no published state:", e, file=sys.stderr); state = {}

def digest(d):
    h = hashlib.sha256()
    for p in sorted(pathlib.Path(d).rglob("*")):
        if p.is_file(): h.update(str(p.relative_to(d)).encode()); h.update(p.read_bytes())
    return h.hexdigest()

def head(repo, ref):
    out = subprocess.run(["git", "ls-remote", f"https://github.com/{repo}.git", ref], check=True, capture_output=True, text=True).stdout.split()
    if not out: raise SystemExit(f"cannot resolve {repo}@{ref}")
    return out[0]

matrix = []
for p in json.loads((root / "packages.json").read_text())["packages"]:
    files = digest(root / p["dir"])
    commit = head(p["upstream"]["repo"], p["upstream"]["ref"]) if p["upstream"] else ""
    for b in p["builds"]:
        key = f'{p["id"]}/{b["branch"]}'
        old = state.get("builds", {}).get(key, {})
        if force or old.get("files") != files or old.get("commit") != commit:
            matrix.append({"id": p["id"], "branch": b["branch"], "image": b["image"], "dir": p["dir"], "manifest": p["manifest"],
                           "kind": p["kind"], "commit": commit, "files": files, "slug": key.replace("/", "_")})
print(json.dumps(matrix, indent=1))
with open(os.environ.get("GITHUB_OUTPUT", "/dev/null"), "a") as f:
    f.write(f"matrix={json.dumps({'include': matrix})}\nany={'true' if matrix else 'false'}\n")
