# S0 review — open notes (not fixed by design; severity: note)
- platform/docs/UPSTREAM_SYNC.md: "all work lands on development first" contradicts sync branching from/merging into main; add exception + "merge main into development" step.
- platform/docs/adr/ADR-008-versioning-upstream.md:23: branch-model open question already decided by owner; point to UPSTREAM_SYNC.md.
- platform/docs/PACKAGING.md: 100% coverage default (lowerable with a stated reason) not written down.
- platform/docs/UPSTREAM_SYNC.md: Turkish text without diacritics, unlike other platform docs.
- .github/workflows/frogkit_packages.yaml:35: grep exit 2 (read error) treated as pass; fail when exit > 1.
- .github/workflows/frogkit_packages.yaml, upstream_compat.yaml: no `permissions: contents: read`; checkout@v4 vs upstream @v7.
- .github/dependabot.yaml:45: frogkit_* glob matches nothing until first package; Dependabot may log an error.
- Unverified until first GitHub CI run: cspell globRoot/ignorePaths, both new workflows (no actionlint locally).
