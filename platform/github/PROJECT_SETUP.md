# GitHub Project Setup

## Repository hazırlığı

1. `hakanngul/dart_frog_v2` → Settings → General → Features → Issues etkinleştir.
2. GitHub Projects altında `Dart Frog Platform` isimli board oluştur.
3. Board alanları: `Status`, `Sprint`, `Milestone`, `Priority`, `Estimate`, `Package`, `Blocked By`.
4. Backlog girdilerini GitHub issue'larına dönüştür; CSV'deki ID'yi issue body'nin ilk satırında koru.
5. Aşağıdaki milestone isimlerini oluştur.

## Milestones

| Milestone | Sprintler |
|---|---|
| M0 — Foundation | S0 |
| M1 — Database Platform | S1–S6 |
| M2 — Authentication | S7–S9 |
| M3 — API Contracts & Client | S9–S11 |
| M4 — Background Jobs | S12–S14 |
| M5 — Production Operations | S14–S16 |
| M6 — Stable Release | S17 |

## Labels

### Priority
- `priority:P0` — MVP / release blocker
- `priority:P1` — Production platform scope
- `priority:P2` — Post-stable / future enhancement

### Type
- `type:feature`
- `type:bug`
- `type:refactor`
- `type:docs`
- `type:testing`
- `type:research`
- `type:security`

### Area
- `area:foundation`
- `area:database`
- `area:auth`
- `area:api`
- `area:jobs`
- `area:operations`
- `area:developer-experience`

### Workflow
- `status:blocked`
- `status:needs-design`
- `status:ready`

## Project views

- **Product Backlog:** Status != Done, grouped by Milestone.
- **Current Sprint:** Sprint = active sprint, grouped by Status.
- **Blocked:** label `status:blocked`.
- **Release Readiness:** Milestone M6 and unchecked DoD items.

## CSV alanları

`BACKLOG.csv` sütunları: `ID`, `Title`, `Area`, `Priority`, `Sprint`, `Estimate_SP`, `Depends_On`, `Acceptance_Criteria`.

CSV, issue takip taslağıdır; GitHub'ın otomatik bulk issue import formatı olduğu varsayılmamalıdır. Issue'lar GitHub UI/API üzerinden açılmalıdır.
