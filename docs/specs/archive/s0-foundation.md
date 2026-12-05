# S0 — Foundation & Architecture (FND-001..004)

Sources: `platform/docs/{ARCHITECTURE,DECISIONS,PRODUCT_SCOPE}.md`, `platform/planning/{SPRINT_PLAN,BACKLOG.csv,DEPENDENCIES,DEFINITION_OF_DONE}.md`.
Fixed decision: fork-specific docs live under `platform/` (not `docs/src`, which is the upstream Astro site).
No `frogkit_*` package is created in S0.

## Requirements

### FND-001 — ADRs
Scope: split `platform/docs/DECISIONS.md` into one file per ADR, ready for the owner's review. Content comes only from the existing ADR-001..008 and the matching notes in `ARCHITECTURE.md` / `DEPENDENCIES.md`; no new decisions.

1. `platform/docs/adr/` contains exactly 8 ADR files (names in Technical design) plus `README.md` (index).
2. Every ADR has the sections: Status, Context, Decision, Consequences, Open questions, Review record.
3. Every ADR has `Status: Proposed`. Review record holds empty fields for the owner: decision (Accepted / Rejected / Superseded), date, reason.
4. Decision text of each ADR matches the current `DECISIONS.md` entry in meaning; nothing added that is not in the platform docs.
5. Open questions cite real pending items (e.g. ADR-003 → DB-001 spike; ADR-007 → pub.dev name check from FND-002).
6. `platform/docs/DECISIONS.md` becomes a short index pointing to `adr/`; `platform/README.md` table and the `docs/adr/` line in `ARCHITECTURE.md`'s tree point to `platform/docs/adr/`.

### FND-002 — Package naming & versioning
1. `platform/docs/PACKAGING.md` defines: naming rule (`frogkit_` prefix, snake_case, `<capability>` for core/API packages, `<capability>_<backend>` for adapters), versioning (independent SemVer per package, 0.x until M6, prerelease form), release tag format `frogkit_<name>-vX.Y.Z` (same shape as upstream `dart_frog-vX.Y.Z` tags), changelog rule, publish ownership (owner decision, see Open questions), and a "new package checklist" (add to root `pubspec.yaml` `workspace:`, add `analysis_options.yaml`, README, CHANGELOG, LICENSE, covered automatically by CI from FND-003).
2. Upstream `dart_frog*` packages are never published by the fork; stated in the doc. No upstream `pubspec.yaml` is changed.
3. `platform/planning/PUBDEV_NAME_CHECK.md` lists the `frogkit` prefix itself plus all 27 package names from the ARCHITECTURE table, each with status (`free` / `taken` / `pending`), check date and method.
4. `platform/tool/check_pub_names.sh` reads the names from a list inside the script (or the md table), queries pub.dev and prints `name status` per line. Exit code 0 when all checked.
5. If network access to pub.dev is unavailable to the agent, the table is committed with `pending` and the owner runs the script; this is reported, not faked.

### FND-003 — Monorepo CI quality gates for `frogkit_*`
1. A PR that touches `packages/frogkit_*/**` runs, per package: format, analyze, test with coverage (via the same reusable workflow upstream packages use).
2. License check covers `frogkit_*` dependencies (existing `license_check.yaml` already triggers on `packages/**/pubspec.yaml`; developer confirms it resolves the whole workspace, otherwise adds a per-package license job).
3. Dependency check: (a) Dependabot covers `packages/frogkit_*`; (b) a guard step fails if any upstream `packages/dart_frog*/pubspec.yaml` depends on a `frogkit_*` package (ADR-001/008 dependency direction).
4. With zero `frogkit_*` packages the workflow succeeds and the per-package job is skipped (no failure on empty matrix).
5. No upstream package workflow (`dart_frog*.yaml`, `publish_*.yaml`, `main.yaml`) is rewritten.
6. Spell check in `main.yaml` does not fail on Turkish `platform/**` docs or on `docs/specs/**`.
7. All new/changed workflow files pass `actionlint` (or, if unavailable, a YAML parse); the verifier reports which.

### FND-004 — Upstream sync & compatibility
1. `platform/docs/UPSTREAM_SYNC.md` documents: upstream remote (`https://github.com/dart-frog-dev/dart_frog.git`), cadence, step-by-step sync procedure, branch policy, conflict resolution policy, and a "fork-modified upstream files" list (each file the fork changed outside `platform/` and `packages/frogkit_*`, with reason; starts with `.github/cspell.json`, `.github/dependabot.yaml`).
2. A compatibility workflow runs the unchanged test suites of the upstream packages on every PR that touches `packages/**`, `pubspec.yaml` or the workflow itself, and on a weekly schedule and manual dispatch.
3. The compatibility workflow does not modify upstream tests and does not enforce coverage or pana (that stays with the upstream workflows).

### Out of scope
- Creating any `frogkit_*` package, code in `packages/`, or changes to upstream package workflows.
- Automated upstream-sync bot / scheduled PR creation.
- Vulnerability (OSV) scanning, release automation / publish workflows for `frogkit_*`.

### Needs the owner (agents cannot do these)
- Accepting/rejecting each ADR (fills the Review record) — required to close FND-001.
- Enabling GitHub Issues, creating the Project, milestones and labels (`platform/github/PROJECT_SETUP.md`).
- pub.dev publisher/ownership (verified publisher or personal account) and running the name check if the agent has no network.
- Confirming the CI runs green on GitHub on the first real PR (agents can only lint workflows locally).

## Technical design

### FND-001 — ADR files
Files in `platform/docs/adr/`:
- `ADR-001-core-minimal.md`
- `ADR-002-database-spi-adapters.md`
- `ADR-003-orm-evaluate-before-build.md`
- `ADR-004-supabase-auth-verifier.md`
- `ADR-005-contract-first-client.md`
- `ADR-006-jobs-at-least-once.md`
- `ADR-007-namespace-publishing.md`
- `ADR-008-versioning-upstream.md`
- `README.md`: table (ID, title, status, link) and the section format all ADRs follow; new ADRs take the next number.

Context = existing "Gerekçe" plus related lines from ARCHITECTURE/DEPENDENCIES risks. Consequences = what the decision implies for packages/CI (e.g. ADR-001 → dependency-direction guard in FND-003; ADR-008 → UPSTREAM_SYNC.md). Cross-links to FND-002/004 docs use the exact paths in this spec.

### FND-002 — Packaging
- `platform/docs/PACKAGING.md` as in Requirements; references ADR-007 and ADR-008.
- `platform/planning/PUBDEV_NAME_CHECK.md`: table `Name | Status | Checked | Notes`.
- `platform/tool/check_pub_names.sh`: for each name, HTTP status of `https://pub.dev/api/packages/<name>` (404 → free, 200 → taken, else → error). Plain bash + curl, no Dart dependency. Also documents a manual similar-name search on `https://pub.dev/packages?q=frogkit`.

### FND-003 — CI
- New `.github/workflows/frogkit_packages.yaml`:
  - Triggers: `pull_request` and `push` to `main` on paths `packages/frogkit_*/**`, `packages/*/pubspec.yaml`, `pubspec.yaml`, the workflow file.
  - Job `discover`: lists directories `packages/frogkit_*` that contain `pubspec.yaml`, outputs a JSON array; runs the dependency-direction guard (grep upstream `packages/dart_frog*/pubspec.yaml` for `frogkit_`).
  - Job `build`: `needs: discover`, `if` the array is non-empty, matrix over it, `uses: VeryGoodOpenSource/very_good_workflows/.github/workflows/dart_package.yml@v2` with `working_directory` — identical pattern to `dart_frog_auth.yaml`. Default coverage threshold (see Open questions).
- `.github/workflows/license_check.yaml`: unchanged unless the developer finds the root run does not include workspace members (then the license job goes into `frogkit_packages.yaml` per package, not into the upstream file).
- `.github/dependabot.yaml`: add `/packages/frogkit_*` to the pub `directories` list (glob supported by Dependabot).
- `.github/cspell.json`: add `ignorePaths` for `platform/**` and `docs/specs/**`; add `frogkit` to `words`.

### FND-004 — Upstream sync
- `platform/docs/UPSTREAM_SYNC.md`:
  - Cadence: at each sprint start, plus on upstream releases.
  - Procedure: add `upstream` remote once → `git fetch upstream` → branch `sync/upstream-YYYYMMDD` from `main` → `git merge upstream/main` (merge, never rebase/force-push `main`) → resolve conflicts → run checks incl. compatibility workflow → PR to `main` with a merge commit.
  - Branch policy: per Open question 1; feature work on `feat/*` or `sef/*` branches via PR; sync branches `sync/upstream-*`.
  - Conflict policy: on upstream paths upstream wins unless the change is in the fork-modified list; any core (`packages/dart_frog*`) change needs an ADR reference and tests (ADR-008); `platform/` and `packages/frogkit_*` are fork-only.
  - Manual drift check: `git diff --stat upstream/main -- packages/dart_frog* .github` before each sync.
- New `.github/workflows/upstream_compat.yaml`: triggers as in FND-004 AC 2; one job with matrix over `dart_frog`, `dart_frog_auth`, `dart_frog_gen`, `dart_frog_lint`, `dart_frog_test`, `dart_frog_web_socket`, `dart_frog_cli` (excluding its `e2e`): `dart-lang/setup-dart`, `dart pub get` at root, `dart test` in the package. `fail-fast: false`.

### Order of work and parallelism
All three groups are independent (disjoint files; cross-references use paths fixed above):

| Group | Issue(s) | Files |
|---|---|---|
| A | FND-001 | `platform/docs/adr/` (9 new files), `platform/docs/DECISIONS.md`, `platform/README.md`, `platform/docs/ARCHITECTURE.md` (one tree line) |
| B | FND-002 | `platform/docs/PACKAGING.md`, `platform/planning/PUBDEV_NAME_CHECK.md`, `platform/tool/check_pub_names.sh` |
| C | FND-003, FND-004 | `.github/workflows/frogkit_packages.yaml`, `.github/workflows/upstream_compat.yaml`, `.github/dependabot.yaml`, `.github/cspell.json`, `platform/docs/UPSTREAM_SYNC.md` (+ `license_check.yaml` only if needed) |

Verification after all groups: actionlint/YAML parse on changed workflows; `bash -n` on the script; run the script if network allows; `dart test` in `packages/dart_frog` locally as a smoke run of what `upstream_compat.yaml` does.

## Open questions

1. Branch model: does `main` hold upstream + fork work, or is `main` a pure upstream mirror with a separate integration branch? `platform/README.md` says "keep main in sync with upstream; develop on feature branches". Recommended: `main` = upstream merged regularly + fork work via PR (all existing CI targets `main`).
2. Language of ADR / policy docs. Recommended: Turkish body like the existing plan, English file names and identifiers; `platform/**` excluded from cspell.
3. Coverage threshold for `frogkit_*` packages. Recommended: keep the reusable workflow's default (100%, same as upstream packages); a package may lower it via `min_coverage` with a one-line reason.
4. Scope of "dependency check". Recommended: Dependabot + dependency-direction guard + existing license check in S0; OSV/vulnerability scanning deferred to S17 hardening.
5. Versioning and publishing. Recommended: independent SemVer per package, first version `0.1.0-dev.1`, no publishing before M1; publish later through a pub.dev verified publisher owned by the owner.
