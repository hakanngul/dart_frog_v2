# ADR-008 — Sürümleme ve upstream

## Status

Proposed

## Context

Upstream merge maliyeti azaltılmalıdır. `DEPENDENCIES.md` riski: fork'un upstream'den kopması merge maliyetini artırır; core değişiklikleri sınırlı tutulmalı, düzenli sync ve CI uyumluluk testi yapılmalıdır.

## Decision

Upstream senkronizasyonu düzenli yapılır; fork özellikleri ayrı paketlerde tutulur. Core değişiklikleri yalnızca gerekli ve testli olduğunda yapılır.

## Consequences

- Senkronizasyon prosedürü ve fork'ta değiştirilen upstream dosyaları [UPSTREAM_SYNC.md](../UPSTREAM_SYNC.md) içinde tutulur.
- Upstream paket testleri CI'da değiştirilmeden çalıştırılır (`.github/workflows/upstream_compat.yaml`).
- Core (`packages/dart_frog*`) değişikliği ADR referansı ve test gerektirir.

## Open questions

- Dal modeli: sahibi tarafından karara bağlandı; bkz. [UPSTREAM_SYNC.md](../UPSTREAM_SYNC.md) içindeki dal politikası.
- Sync sıklığı: her sprint başı ve upstream release'lerinde yeterli mi?

## Review record

- Karar (Accepted / Rejected / Superseded):
- Tarih:
- Gerekçe:
