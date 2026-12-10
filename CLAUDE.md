# Working on Cutgenie

## Commits and pull requests

- Never push to `main` directly. Make a branch, push it, and open a pull request; merge only after the owner approves it.
- Do not add `Co-Authored-By` lines or "Generated with Claude Code" lines to commits or pull requests.
- Version numbers are year.feature.fix: 26.1.3 = 2026, feature release 1, fix 3. Feature releases bump the middle number (26.2.0), fixes the last. Windows work starts at 27.1. The version lives in `scripts/build_app.sh`, `mcp/manifest.json`, `mcp/package.json` and `.claude-plugin/plugin.json`.
- New releases must attach the disk image as `Cutgenie.dmg` (techzonical.com links to `releases/latest/download/Cutgenie.dmg`).
- Every release also gets a section in `docs/13-reference/04-release-notes.mdx` (the docs' Release notes page in the top bar): version, date, download link and the changes in plain words, newest first. Keep `CHANGELOG.md` in step.

## Timeline behaviour is locked

- The timeline's editing behaviour is approved and described in `TIMELINE-BEHAVIOUR.md` (latest git tag `timeline-locked-26.2-glide`). Ask the owner before changing it, and run `python3 tests/smoke.py` after any timeline change. If an experiment breaks it, go back to that tag.
