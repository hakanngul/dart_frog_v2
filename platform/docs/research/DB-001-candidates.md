# DB-001 — Aday paketler (driver / ORM / migration)

Kontrol tarihi: 2026-12-05. Kaynak: pub.dev JSON API (`/api/packages/<n>`, `/score`, `/publisher`) + README alıntıları (GitHub raw, hızlı okuma).
Dart SDK hedefi: 3.14.2. "SDK uyumu" = pubspec `environment.sdk` kısıtı 3.14'ü kapsıyor mu.
Kısaltma: pts = pub points (max 160), dl30 = son 30 gün indirme, pub = verified publisher. "?" = doğrulanmadı.
Not: Üç sayısal sütun (likes, dl30) pub.dev'in popülerlik göstergesidir, kalite kanıtı değildir.

## 1. PostgreSQL driver

| Paket | Sürüm / tarih | SDK uyumu | Lisans | pub | pts | likes | dl30 | Not |
|---|---|---|---|---|---|---|---|---|
| postgres (v3) | 3.7.0 / 2026-11-22 | evet (^3.9.0) | BSD-3 | agilord.com | 160 | 417 | 695k | Binary protocol, transaction, statement reuse, yerleşik `Pool` (README: `Pool.withUrl`, max_connection_count/age); Unix socket, SSL modları |
| postgres_pool | 2.1.6+1 / 2023-12-14 | HAYIR (<3.0.0) | BSD-3 | agilord.com | 140 | 20 | 127 | `discontinued`; işlevi postgres v3 `Pool` içine alındı |
| postgresql2 | 1.8.2 / 2026-09-07 | evet | ? (pub.dev'de lisans etiketi yok) | quire.io | 110 | 44 | 922 | Alternatif saf-Dart driver; küçük kullanım |
| dox_postgres_native | 3.2.4 / 2026-12-02 | evet (^3.13.0) | MIT | dartondox.dev | 150 | 0 | 2.3k | Rust tabanlı native client (Dox varsayılanı); native toolchain/binary bağımlılığı riski (?) |

## 2. MySQL / MariaDB driver

| Paket | Sürüm / tarih | SDK uyumu | Lisans | pub | pts | likes | dl30 | Not |
|---|---|---|---|---|---|---|---|---|
| mysql1 | 0.23.0 / 2026-11-18 | evet (^3.0.0) | MIT | yok | 160 | 494 | 11k | MySQL & MariaDB; `pool` bağımlılığı var; prepared/transaction: API'de var (?, kod okunmadı); caching_sha2 desteği ? |
| mysql_client | 0.0.27 / 2022-10-04 | HAYIR (<3.0.0) | BSD-3 | yok | 140 | 186 | 12k | Terk edilmiş görünüyor (4 yıl); fork'ların kaynağı |
| mysql_client_plus | 0.2.0 / 2026-11-13 | evet (>=3.4) | BSD-3 | dev.sumsg.com | 160 | 14 | 21k | mysql_client fork'u; MariaDB 10/11, MySQL 5.7/8, TLS (açıklama); pointycastle bağımlılığı |
| mysql_dart | 4.0.1 / 2026-11-01 | evet (^3.6.0) | BSD-3 + MIT | yok | 160 | 8 | 26k | mysql_client fork'u (insinfo); README: MariaDB 10.11/11.8, MySQL 5.5–9.7, caching_sha2, JSON, prepared statement (binary protocol), TLS; AOT benchmark iddiası (üretici ölçümü, bağımsız doğrulanmadı); pool/transaction ? (README'de aranmadı); 12 sürüm, 2026-10'da hızlı major (3→4) |
| dox_mysql_native | 3.2.4 / 2026-12-02 | evet (^3.13.0) | MIT | dartondox.dev | 140 | 0 | 2.2k | Rust tabanlı native client; MySQL + MariaDB (açıklama) |
| galileo_mysql | 3.0.0 / 2021-04-28 | HAYIR (<3.0.0) | ? | galileodart.com | 130 | 18 | 62 | Terk edilmiş (mysql1 fork) |

## 3. SQLite (dart:ffi, sunucu tarafı)

| Paket | Sürüm / tarih | SDK uyumu | Lisans | pub | pts | likes | dl30 | Not |
|---|---|---|---|---|---|---|---|---|
| sqlite3 | 3.9.2 / 2026-11-22 | evet (>=3.10) | MIT | simonbinder.eu | 150 | 467 | 4.16M | dart:ffi binding; build hooks (`hooks`, `native_toolchain_c`, `code_assets`) ile SQLite derleme/bundle; eşzamanlı (sync) API; prepared statement, transaction SQL ile; web desteği de var |
| sqlite_async | 0.14.8 / 2026-11-06 | evet (>=3.6) | MIT | powersync.com | 160 | 85 | 301k | Async arayüz; read/write ayrımı, pool (`sqlite3_connection_pool`), transaction; pre-1.0 sürüm |
| sqlite3_connection_pool | 0.2.17 / 2026-11-05 | evet (^3.10) | MIT | simonbinder.eu | 160 | 1 | 284k | Native async SQLite pool (drift/sqlite_async altyapısı) |

## 4. ORM / query builder / migration

| Paket | Sürüm / tarih | SDK uyumu | Lisans | pub | pts | likes | dl30 | Desteklenen DB | Not |
|---|---|---|---|---|---|---|---|---|---|
| drift | 2.35.4 / 2026-11-08 | evet (>=3.10) | MIT | simonbinder.eu | 160 | 2499 | 2.14M | SQLite (birincil) | Olgun, codegen, migration API; Flutter-odaklı ama saf Dart çalışır; sadece SQLite çekirdeği |
| drift_postgres | 1.3.1 / 2025-06-14 | evet (>=3.0) | MIT | simonbinder.eu | 130 | 28 | 11k | PostgreSQL (postgres v3 üzerinden) | Aynı yazar; 5.5 ay önce son yayın; MySQL desteği için resmi paket YOK (arama: "drift mysql" sonuç vermedi) |
| stormberry | 0.18.0 / 2025-10-19 | evet (^3.7) | MIT | schultek.dev | 150 | 138 | 303 | Yalnız PostgreSQL | Codegen (build_runner); tek maintainer; pre-1.0 |
| dox_orm | 3.2.6 (dox_migration ile aynı repo) / 2026-11-30 | evet (^3.13) | MIT | ? (publisher sorgulanmadı) | 160 | 0 | 2.4k | PostgreSQL, MySQL, MariaDB, SQLite (README) | Active Record tarzı model/ilişki/query builder; sürücüler: dox_postgres_native, dox_mysql_native (Rust), sqlite3; likes=0 (yeni major yeniden yapılanma) |
| dox_migration | 3.2.6 / 2026-11-30 | evet (^3.13) | MIT | dartondox.dev | 160 | 1 | 2.4k | PG, MySQL, MariaDB, SQLite | Migration + seeder; dox_orm'a bağlı (ORM'den bağımsız kullanılamaz) |
| dox_query_builder | 2.1.0 / 2024-01-02 | evet (>=3.0) | MIT | dartondox.dev | 140 | 13 | 245 | PG, MySQL (mysql1) | `discontinued` — eski Dox sürümü |
| orm (prisma-dart) | 5.3.4 / 2025-06-05 | evet (^3.5) | BSD-3 | odroe.dev | 130 | 240 | 1.7k | Açıklama: PG, MySQL, MariaDB, SQL Server, SQLite, Mongo | Prisma engine'e dayanır (Node/Prisma CLI + engine binary gerekir ?); 6 aydır yayın yok; sunucu-Dart'ta engine bağımlılığı doğrulanmadı |
| angel3_orm (+postgres, +mysql) | 10.3.0 / 10.2.0 / 10.1.0, hepsi 2026-11-24 | evet (>=3.13) | BSD-3 | dukefirehawk.com | 160 | 13 / 4 / 8 | 1.9k / 1.6k / 0.9k | PG (postgres), MySQL (mysql_dart); SQLite: ? (migration_runner sqlite3 bağımlı) | Angel3 framework'üne bağlı codegen (`angel3_orm_generator`), migration: angel3_migration_runner (PG/MySQL/SQLite); aktif ama topluluk küçük; framework kavramlarına sıkı bağlı (?) |
| conduit_core + conduit_postgresql | 7.0.0 / 2026-05-24 | evet (>=3.12) | BSD-2 | theconduit.dev | 120 / 140 | 0 / 2 | 8k / 7k | Yalnız PostgreSQL | Framework'e gömülü ORM; MySQL/SQLite yok |
| ormed (+ormed_postgres/mysql/sqlite) | 0.4.0, adapters 0.3.1–0.4.1 / 2026-08..09 | evet (>=3.12) | MIT | glenfordwilliams.com | 150–160 | 0–7 | 64–188 | PG (postgres), MySQL/MariaDB (mysql_client_plus), SQLite (sqlite3) | Driver-interface'li ORM (ADR-002'ye en yakın tasarım); çok yeni, pre-1.0, tek geliştirici gibi (?) |
| knex_dart (+_postgres/_mysql/_sqlite) | 1.4.0 / 2026-11-02 | evet (^3.10) | MIT | mahawarkartikey.in | 150 | 6 | 931 | PG, MySQL, SQLite, MSSQL | Yalnız query builder (Knex.js tarzı), ORM değil; tek maintainer |
| yaroorm | 0.0.4 / 2024-11-05 | evet (^3.3) | MIT | yaroo.dev | 130 | 4 | 30 | PG, SQLite, MySQL, MariaDB | 2 yıl durağan |
| loxia | 0.3.4 / 2026-06-04 | evet (>=3.10) | MIT | serinus.app | 150 | 6 | 299 | SQLite, PG, MySQL (mysql_client) | Hafif ORM, pre-1.0 |
| jao | 0.3.6 / 2026-03-16 | evet (>=3.6) | MIT | yok | 140 | 9 | 90 | PG, SQLite, MySQL (mysql1) | Django tarzı; Dart Frog'u anıyor; pre-1.0, tek maintainer (?) |
| sqleasy | 4.2.0 / 2026-07-28 | evet (^3.6) | MIT | yok | 160 | 0 | 50 | SQL üretici: PG, MySQL, MSSQL, SQLite | Sıfır bağımlılık, ORM/driver değil |
| dbmigrator (+_psql) | 0.4.0 / 0.4.1, 2026-11-29 | evet (>=3.10) | BSD-3 | enfinity.dev | 160 | 0 | 282–320 | DB-agnostik çekirdek; yalnız PG adapter | Dosya tabanlı, up/down; MySQL/SQLite adapter yok |
| migrant | 0.3.0 / 2024-08-09 | evet (>=3.5) | MIT | karapetov.com | 150 | 9 | 900 | SQLite, PG | 2 yıl durağan; MySQL yok |
| angel3_migration_runner | 10.2.0 / 2026-11-24 | evet (>=3.13) | BSD-3 | dukefirehawk.com | 160 | 4 | 1.0k | PG, MySQL, SQLite | Angel3 ORM şemasına bağlı |

## Observations

### Gerçekler (doğrulanmış)
- Sadece postgres v3 ve sqlite3 + drift hem çok yaygın (dl30 sırasıyla 695k, 4.16M, 2.14M) hem verified publisher'lı hem de aktif (Kasım 2026 yayını).
- postgres v3 yerleşik Pool içeriyor; `postgres_pool` discontinued ve Dart 3 ile uyumsuz.
- `mysql_client` ve `galileo_mysql` Dart 3.14 ile uyumsuz (sdk <3.0.0) ve 4+ yıldır yayın yok; mysql_client_plus ve mysql_dart bunların fork'ları ve aktif.
- Hiçbir MySQL/MariaDB driver'ı verified publisher'a sahip değil (mysql_client_plus hariç: dev.sumsg.com; Dox native sürücüleri dartondox.dev ile verified).
- drift için MySQL adapter'ı pub.dev'de bulunamadı; drift_postgres son yayın 2025-06.
- Üç DB'yi de (PG + MySQL/MariaDB + SQLite) iddia eden ORM'ler: dox_orm, orm (prisma), angel3 (SQLite?), ormed, yaroorm, loxia, jao. Bunların hiçbiri 1.0 değil (dox_orm hariç, 3.x), çoğunun likes < 10.
- Dox (ADR-003'te adı geçen) 2026-11/12'de büyük yeniden yapılanma geçirmiş: dox_orm/dox_migration 3.x, yeni Rust-native Postgres/MySQL sürücüleri (dox_postgres_native, dox_mysql_native); eski dox_query_builder discontinued.

### Fikirler (yorum)
- PostgreSQL: **postgres v3** — yüksek kullanım, verified publisher, binary protocol, yerleşik pool; riski düşük.
- SQLite: **sqlite3** (+ gerekirse sqlite3_connection_pool veya sqlite_async async/pool için); aynı yazar drift ile uyum sağlıyor.
- MySQL/MariaDB: net kazanan yok. Aday sırası: **mysql_dart** (en kapsamlı doğrulanmış test matrisi: MariaDB 10.11/11.8, MySQL 9.7, caching_sha2) ve **mysql1** (en eski/yaygın, MIT, ancak fork'lara göre daha az güncel protokol desteği olabilir ?). Pool/transaction yetenekleri iki pakette de kodla doğrulanmalı (spike).
- ORM: Üç DB'yi kabul edilebilir kalitede kapsayan, olgun ve topluluğu geniş bir ORM **yok**. En ilgili adaylar spike'a alınmalı: **dox_orm**, **ormed** (driver-interface tasarımı ADR-002 ile örtüşüyor), **angel3_orm**. drift en olgunu ama MySQL/MariaDB eksik, bu yüzden ya yalnız SQLite+PG için ya da kendi dialect katmanımızla.
- Migration: ORM'den bağımsız, üç DB'yi kapsayan olgun araç yok; dbmigrator (çekirdek DB-agnostik) bir temel olabilir, ama adapter'lar bizim SPI'ya yazılmalı.

### En büyük riskler
1. MySQL/MariaDB driver ekosisteminde tek-maintainer, düşük likes (8–14) ve hızlı major değişimleri; Dart 3.14 uyumlu fork'lar arasında standart yok.
2. Yeni ORM'ler (ormed, dox_orm 3.x, jao, loxia) pre-1.0 veya yeniden yazılmış; API kararsızlığı ve bus-factor riski.
3. Rust-native sürücüler (Dox) CI/AOT/derleme zinciri ve platform binary dağıtımı riski ekler (doğrulanmadı).
4. prisma-dart (`orm`) harici Prisma engine'e bağlı olabilir (doğrulanmadı) ve 6 aydır güncellenmedi.
5. Kontrol edilmeyenler: transaction/prepared/pool davranışının gerçek koddaki doğruluğu, DDL transaction farkları, performans — hepsi spike ile doğrulanmalı.
