# ADR-003 — ORM sıfırdan yazılmadan önce değerlendirilir

## Status

Proposed — superseded by [ADR-009](ADR-009-database-drivers-and-orm.md) once accepted

## Context

ORM geliştirmek yüksek bakım, query planner/dialect ve migration maliyeti taşır. `DEPENDENCIES.md` riski: ORM'i gereğinden erken sıfırdan yazmak yüksek bakım ve gecikmeye yol açar; DB-001'de karşılaştırmalı spike ve ADR zorunludur.

## Decision

Dox ORM/Migration ve diğer olgun Dart çözümleri teknik spike ile incelenir. Kendi ORM yalnızca gereksinimler karşılanmıyorsa geliştirilir.

## Consequences

- `frogkit_orm`, `frogkit_migrations` ve `frogkit_orm_generator` paketlerinin kapsamı spike sonucuna bağlıdır.
- Mevcut çözümler prototiplenir; yalnızca belirgin uyumsuzluk kanıtlanırsa kendi ORM'imiz yazılır.
- Spike sonucu ayrı bir ADR ile kaydedilir.

## Open questions

- DB-001 spike: hangi çözümler, hangi kriterlerle karşılaştırılacak ve "gereksinimler karşılanmıyor" eşiği nedir?
- Bu ADR spike sonrası yeni bir ADR ile superseded edilecek mi?

## Review record

- Karar (Accepted / Rejected / Superseded):
- Tarih:
- Gerekçe:
