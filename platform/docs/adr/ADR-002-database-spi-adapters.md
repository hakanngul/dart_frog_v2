# ADR-002 — Database SPI + adapter modeli

## Status

Proposed

## Context

PostgreSQL, MySQL/MariaDB ve SQLite'ın dialect ve driver özellikleri farklıdır (`ARCHITECTURE.md` Database notları: pool davranışı, DDL transaction farkları). Ortak API yalnızca anlamlı ortak davranışları kapsamalıdır. `DEPENDENCIES.md` riski: SQL motorları arasındaki semantik farklar yanlış taşınabilirlik iddiasına yol açar.

## Decision

`frogkit_db_core` ortak SPI sağlar; PostgreSQL, MySQL/MariaDB ve SQLite bağımsız adapter paketleridir (`frogkit_db_postgres`, `frogkit_db_mysql`, `frogkit_db_sqlite`).

## Consequences

- Dialect SQL üretimi ORM'e sabitlenmez; adapter/dialect katmanında kalır.
- Capability modeli ve üç motor için conformance suite gerekir.
- Adapter adlandırması `<capability>_<backend>` kuralına uyar (bkz. [PACKAGING.md](../PACKAGING.md)).

## Open questions

- Ortak SPI'ın tam yüzeyi (`DatabaseConnection`, `Transaction`, `QueryExecutor`, `Row`, capability modeli) DB-001 spike sonucuna göre kesinleşecek.
- Driver seçimi (her motor için): bkz. [ADR-009](ADR-009-database-drivers-and-orm.md) (kabul bekliyor).

## Review record

- Karar (Accepted / Rejected / Superseded):
- Tarih:
- Gerekçe:
