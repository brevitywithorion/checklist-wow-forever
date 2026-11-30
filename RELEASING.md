# Releasing Checklist

Repo: https://github.com/brevitywithorion/checklist-wow-forever
CurseForge project: 1842896 (game version: WoW Forever, 1.60.1)

Every pushed tag that starts with `v` runs `.github/workflows/release.yml`:
1. `luac -p` on every Lua file and `busted spec`.
2. The BigWigs packager builds `Checklist-vX.Y.Z-forever.zip` (rules in `.pkgmeta`) and uploads it to CurseForge (secret `CF_API_KEY`) and to GitHub Releases. The CHANGELOG.md text becomes the CurseForge changelog.

## How to release
1. Bump the version in `Checklist/Checklist.toc` and `Checklist/Checklist_Camelot.toc` (`## Version: X.Y.Z`) and in `Checklist/Core.lua` (`ns.VERSION = "X.Y.Z"`). If WoW Forever's client patch changes, update `## Interface:` too.
2. Add a `## vX.Y.Z (YYYY-MM-DD)` entry at the top of `CHANGELOG.md` and copy the file to `Checklist/CHANGELOG.md` (the two must match).
3. Run the tests locally: `for f in Checklist/*.lua; do luac -p "$f"; done && busted spec`.
4. Commit: `git commit -am "Checklist vX.Y.Z"` and `git push origin main`.
5. Tag and push the tag: `git tag vX.Y.Z && git push origin vX.Y.Z`.
6. Watch the run under the repo's Actions tab, then check the file shows on CurseForge (new files can sit in moderation for a while before going public).

Tag names with `alpha` or `beta` in them (for example `v0.2.0-beta1`) upload as alpha/beta files instead of release.
