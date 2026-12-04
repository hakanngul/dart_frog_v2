---
name: code-research
description: How to find where something is in a codebase by reading few files, and report it with locations. The Explore (research) agent started by the Şef loads it when it begins.
---

# Code research

Goal: find the places that answer the question as `file:line`. Not dumping files, not reading the code end to end, not evaluating it.

## 1. Pin down what is being looked for

From the brief work out: is it a name (function, class, file), a behavior ("where is login checked"), or a setting? If the brief can be read two ways, search for both and say in the report which one you found.

## 2. Narrow down, then read

1. **Start from file names** (Glob): `**/*auth*`, `**/*.swift` and the like.
2. **Search the contents** (Grep): the exact name first; if not found, spelling variants (`userProfile`, `user_profile`, `UserProfile`), then synonyms and text visible in the interface.
3. **Read only around the match**: 20–40 lines. Read a whole file only if it is shorter than 200 lines or the question needs the whole file.
4. **Follow one step**: if you found the definition, search for its callers; if you found a call, search for the definition. Go deeper only if the brief asks.

Skip: `node_modules`, `build`, `dist`, `.git`, `Pods`, `DerivedData`, `target`, `vendor`, generated files (`*.g.dart`, `*.pb.go`, `*.generated.*`), lock files. Also do not read the `.claude/` directory (review, spec and QA files and their archives) unless the brief explicitly asks; those are old task records, not code.

## 3. When to stop

- If the question is answered, stop; do not keep scanning because "it may also be somewhere else".
- If three different search attempts brought nothing new, stop and report that it was not found.
- If there are too many matches (more than 50), do not read them all: group them by kind, give one example per group and the count.

## 4. Do not go beyond the evidence

- Write what you saw. If you infer what the code does, mark it with "apparently".
- Pass no judgment on a file you did not read.
- Change no files and cause no side effects with commands.

## 5. Report

```
RESULT
<1–3 sentence answer to the question>

LOCATIONS
file:line — what is here (one line)

NOT FOUND
<searched for but not found> — searches tried

NOT LOOKED AT
<place skipped on purpose> — why
```

Give paths and line numbers verbatim; the Şef will go to them directly.
