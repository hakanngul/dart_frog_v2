# ADR-001 — Core minimal kalır

## Status

Proposed

## Context

Minimal kullanım senaryoları ağır bağımlılık taşımaz; platform yetenekleri opt-in olmalıdır. `ARCHITECTURE.md` katmanlı yapıda çekirdeği küçük ve geriye uyumlu tutmayı hedefler.

## Decision

ORM, Auth provider'ları, queue, cache ve telemetry çekirdeğe (`packages/dart_frog*`) zorunlu bağımlılık olarak eklenmez. Bu yetenekler ayrı `frogkit_*` paketleri olarak dağıtılır.

## Consequences

- Upstream `dart_frog*` paketleri hiçbir `frogkit_*` pakete bağımlı olmaz (bağımlılık yönü tek yönlüdür).
- Bu kural CI'da bir guard adımıyla denetlenir (`.github/workflows/frogkit_packages.yaml`).
- Her yetenek kendi paketinde sürümlenir ve yayınlanır; bkz. [PACKAGING.md](../PACKAGING.md).

## Open questions

- Hangi yetenekler "core" sayılır, hangileri paket olur? Sınır vakaları (ör. health, validation) paket planında netleşmeli.

## Review record

- Karar (Accepted / Rejected / Superseded):
- Tarih:
- Gerekçe:
