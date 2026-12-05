# ADR-006 — Job delivery at-least-once

## Status

Proposed

## Context

Dağıtık sistemlerde exactly-once iddiası yanıltıcıdır; retry/lease modelinin test edilmesi daha uygulanabilirdir. `DEPENDENCIES.md` riski: queue'da duplicate execution veri tutarsızlığına yol açabilir.

## Decision

İlk sürüm queue semantiği at-least-once'dır; handler idempotency zorunluluğu dokümante edilir.

## Consequences

- Job store ve worker runtime ayrılır (`frogkit_jobs`, `frogkit_jobs_postgres`, `frogkit_jobs_redis`).
- Retry: sınırlı deneme + exponential backoff + jitter; idempotency key desteği.
- Dead Letter Queue, visibility timeout/lease ve graceful shutdown testleri gerekir.

## Open questions

- Idempotency key'in sağlanma biçimi (framework mü, handler mı) belirlenmeli.
- Exactly-once benzeri davranış sonraki sürümlerde hedeflenecek mi?

## Review record

- Karar (Accepted / Rejected / Superseded):
- Tarih:
- Gerekçe:
