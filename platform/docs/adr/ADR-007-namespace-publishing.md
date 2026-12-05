# ADR-007 — Namespace ve yayınlama

## Status

Proposed

## Context

Fork paketlerinin isim, sürüm ve yayın sahipliği upstream'den ayrışmalıdır. `DEPENDENCIES.md` riski: paket isimlerinin kullanılmış olması yayın blokajı yaratır; frogkit namespace çalışma adıdır.

## Decision

Upstream ile aynı isimli paketleri Pub.dev üzerinde çakışacak şekilde yayınlamak yerine `frogkit_*` çalışma namespace'i kullanılır.

## Consequences

- Fork, upstream `dart_frog*` paketlerini yayınlamaz.
- Adlandırma, sürümleme ve yayın sahipliği [PACKAGING.md](../PACKAGING.md) içinde tanımlanır.
- Nihai isimler pub.dev kontrolüne bağlıdır (`platform/planning/PUBDEV_NAME_CHECK.md`).

## Open questions

- pub.dev isim kontrolü (FND-002) sonucu: `frogkit` öneki ve tüm paket adları uygun mu?
- Yayın sahipliği: verified publisher mı, kişisel hesap mı? (Sahip kararı.)

## Review record

- Karar (Accepted / Rejected / Superseded):
- Tarih:
- Gerekçe:
