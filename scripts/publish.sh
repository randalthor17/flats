#!/usr/bin/env bash
# Merge freshly built OSTree repos (artifacts/*/repo + meta.json) into the published repo and write the site.
# usage: publish.sh SITE_URL OUT_DIR   (needs ostree, flatpak, jq, curl; env RUN_NUMBER)
set -euo pipefail
site_url=${1:?}; out=$(realpath -m "${2:?}"); art=${ARTIFACTS:-artifacts}
repo=$out/repo; mkdir -p "$out"
ostree --repo="$repo" init --mode=archive-z2

# 1. start from what is live (keeps every other package's refs); first run: nothing there yet
ostree --repo="$repo" remote add --no-gpg-verify live "$site_url/repo"
if ostree --repo="$repo" pull --mirror live >/dev/null 2>&1; then echo "mirrored live repo"; else echo "no live repo yet"; fi
ostree --repo="$repo" remote delete live

# 2. add the new builds (refs: runtime/ID/arch/branch or app/ID/arch/branch; appstream/summary are regenerated below)
for r in "$art"/*/repo; do
  for ref in $(ostree --repo="$r" refs | grep -E "^(app|runtime)/"); do
    c=$(ostree --repo="$r" rev-parse "$ref")
    ostree --repo="$repo" pull-local "$r" "$c"
    ostree --repo="$repo" refs --delete "$ref" 2>/dev/null || true   # the mirrored live repo already has this ref (older commit)
    ostree --repo="$repo" refs --create="$ref" "$c"
    echo "added $ref -> $c"
  done
done

# 3. index (static deltas for fast updates, keep the latest commit per ref)
flatpak build-update-repo --generate-static-deltas --prune --prune-depth=1 --title="flats" "$repo"

# 4. state.json: previous state + this run's successful builds
prev=$(curl -fsS "$site_url/state.json" 2>/dev/null || echo '{}')
metas=$(ls "$art"/*/meta.json)
jq -s --argjson prev "$prev" --arg run "${RUN_NUMBER:-0}" --arg now "$(date -u +%FT%TZ)" \
  '{builds: (($prev.builds // {}) + (map({(.key): {files: .files, commit: .commit, run: $run, time: $now}}) | add))}' $metas > "$out/state.json"

# 5. remote description for `flatpak remote-add --from`
cat > "$out/flats.flatpakrepo" <<REPO
[Flatpak Repo]
Title=flats
Url=$site_url/repo/
GPGVerify=false
Comment=Flatpaks built from source by CI (github.com/randalthor17/flats)
REPO
{ echo "<!doctype html><meta charset=utf-8><title>flats</title><h1>flats</h1><p>Unsigned OSTree remote: <code>flatpak remote-add --user --no-gpg-verify flats $site_url/repo</code> or <a href=flats.flatpakrepo>flats.flatpakrepo</a>.</p><ul>"
  ostree --repo="$repo" refs | grep -E '^(app|runtime)/' | sed 's|.*|<li>&</li>|'; echo "</ul>"; } > "$out/index.html"
touch "$out/.nojekyll"
