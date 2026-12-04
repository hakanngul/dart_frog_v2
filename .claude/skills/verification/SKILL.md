---
name: verification
description: How to find and run a project's build, lint and test commands and report the result briefly with errors quoted verbatim. The qa-tester role loads it when it starts a verification job; the Şef can also use it when verifying Small tasks itself.
---

# Verification

Goal: show, by running commands, whether the change broke the project. No code is fixed and no file is changed.

## 1. Find the commands

If the Şef gave commands, run only those. If not, look in these places in order and use the first you find:

1. CI file (`.github/workflows/*.yml` etc.): the commands the project really uses are here.
2. `Makefile` / `justfile`: the `build`, `lint`, `test` targets.
3. Defaults by project type:

| File seen in the root | Build | Lint | Test |
|---|---|---|---|
| `package.json` | `npm run build` (if the script exists); `npx tsc --noEmit` if there is a `tsconfig.json` | `npm run lint` (if the script exists) | `npm test` (if the script exists) |
| `pubspec.yaml` | — | `flutter analyze` | `flutter test` |
| `Cargo.toml` | `cargo build` | `cargo clippy` | `cargo test` |
| `go.mod` | `go build ./...` | `go vet ./...` | `go test ./...` |
| `Package.swift` | `swift build` | — | `swift test` |
| `*.xcodeproj` / `*.xcworkspace` | find the scheme with `xcodebuild -list`, then `xcodebuild -scheme <scheme> -destination 'platform=iOS Simulator,name=<an installed simulator>' build` | — | the same command ending in `test` |
| `pyproject.toml` / `requirements.txt` | — | `ruff check .` (if configured) | `python3 -m pytest` or `python3 -m unittest discover` |

- For `package.json` pick the tool from the lock file: `pnpm-lock.yaml` → `pnpm`, `yarn.lock` → `yarn`, `bun.lockb` → `bun`, otherwise `npm`.
- If Flutter is not installed use `dart analyze` and `dart test`.
- A step with no entry in the table is reported as "none"; do not invent a command.

## 2. Run

- Order: build → lint → test. If the build fails do not run the others; write "not run".
- If the Şef gave the changed files, run the tests related to them first, then all tests.
- If a test fails, run it once more on its own. If it passes the second time, mark it "flaky".
- If a command runs longer than 10 minutes, stop it and report "timed out".

## 3. Do not

- Install dependencies (`npm install`, `pod install`, `flutter pub get`, etc.). If they are missing, report it.
- Run commands that write to a database or an external service, migrations, or deploys.
- Try to fix the error, skip the test or turn off the rule.

## 4. Read the errors

- The first error is usually the real cause; later ones may be its consequences. Put the first one up front.
- Quote the file name, line number and error message **verbatim**. From a long stack trace keep only the lines that belong to the project's own files.
- Warnings are not failures; give their count, do not list them one by one.
- For a likely cause write at most one sentence and say that it is a guess.

## 5. Report

```
COMMANDS
<command> — passed | failed | could not run | not run | none (duration)

FAILURES
<test name or file:line> — error message (verbatim)

RESULT: PASSED | FAILED | COULD NOT RUN
```

Add the test count if you know it ("21 of 22 tests passed"). If the project has no tests at all, say so plainly; do not say "passed".
