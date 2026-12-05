# S0 review — open notes (severity: note)
- .github/dependabot.yaml: frogkit_* glob matches nothing until the first package; Dependabot may log an error.
- .github/workflows/frogkit_packages.yaml: dependency guard greps whole upstream pubspec files, not only dependency sections (false positive is fail-safe; accepted).
- Unverified locally: actionlint/shellcheck not available; workflows verified only by GitHub CI runs.
