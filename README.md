# flats

CI that builds the Flatpaks I need from source and publishes them as an OSTree remote (GitHub Pages) plus `.flatpak` bundles
(Releases). Nothing is built locally and no binaries live in git.

| Package | Source | Branches |
|---|---|---|
| `org.kde.KStyle.M3E` | [material-dms-themes@m3e-rewrite](https://github.com/randalthor17/material-dms-themes) (Qt style for KDE-runtime Flatpaks) | 6.10, 6.11 |
| `org.jp_minerals.VESTA` | wrapper only; VESTA itself is fetched by the user's Flatpak at install (extra-data) | master |

Use it (unsigned remote, HTTPS only):

    flatpak remote-add --user --no-gpg-verify flats https://randalthor17.github.io/flats/repo
    flatpak --user install flats org.kde.KStyle.M3E//6.11

How it runs (`.github/workflows/flats.yml`): `scripts/plan.py` compares each package's upstream head and files with the last published
`state.json` and builds only what changed (matrix: one job per package and branch, in a `flatpak-github-actions` image with the SDK);
`scripts/publish.sh` merges the new commits into the live repo (other packages keep their refs), regenerates summary and static deltas,
and writes `state.json`. Triggers: a push here, a poll every 30 minutes, manual dispatch (with "force"), or a `repository_dispatch`
of type `upstream-updated`. Add a package or KDE branch: edit `packages.json` (and add the manifest under `packages/`).
