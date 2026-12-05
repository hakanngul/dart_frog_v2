# Project Memory — dart_frog_v2 / frogkit

Yeni bir session'ın projeye hızlı girmesi için tek dosyalık özet. Son güncelleme: 2026-12-05, `main` @ `c6679f4`.

## Amaç

`hakanngul/dart_frog_v2`, Dart Frog fork'u. Hedef: Dart Frog çekirdeğini küçük ve upstream ile uyumlu tutarken, üzerine isteğe bağlı `frogkit_*` paketleriyle modüler bir backend platformu kurmak: DB (PostgreSQL, MySQL/MariaDB, SQLite), migration/ORM, Auth (JWT, Supabase, OIDC), OpenAPI + Dart client üretimi, jobs, ops.

Detay: `platform/docs/PRODUCT_SCOPE.md`, `platform/docs/ARCHITECTURE.md`, `platform/planning/SPRINT_PLAN.md`, `platform/planning/BACKLOG.csv` (42 iş).

## Durum: 18 sprint'in 4'ü bitti

| Sprint | İş | Teslim | PR |
|---|---|---|---|
| S0 | FND-001..004 | ADR'ler (`platform/docs/adr/`), `PACKAGING.md`, pub.dev ad kontrolü (`platform/tool/check_pub_names.sh`), `frogkit_packages.yaml` CI, dependency-direction guard, Dependabot, cspell, `UPSTREAM_SYNC.md` | #2 |
| S1 | DB-001, DB-002 | Driver/ORM spike (`platform/spikes/db-001/`, sonuç `platform/docs/research/DB-001-spike-results.md`), ADR-009, `frogkit_db_core` (SPI, `TransactionalConnection`, savepoint ile iç içe transaction) | #3 |
| core-hardening | — | `frogkit_db_core` re-entrancy / deadlock düzeltmeleri | (#3–#4 arası, `development` üzerinden) |
| S2 | DB-003 | `frogkit_db_postgres` (bağlantı, pool, hata eşleme, entegrasyon testleri) | #4 |
| S3 | DB-004, DB-005, DB-009 | `frogkit_db_mysql` (MySQL 8.4 + MariaDB 11), `frogkit_db_sqlite`, `frogkit_db_conformance` (üç DB için ortak test paketi) + S2 sonrası düzeltmeler | #5 |

Tüm paketler `0.1.0-dev.1`; henüz yayın yok.

Sprint tasarım dokümanları: `platform/docs/specs/` (s0–s3).

## Önemli kararlar

- ADR-001…009 hepsi hâlâ **Proposed**; sahibin kabul etmesi gerekiyor. ADR-009 kabul edilirse ADR-003'ü supersede eder.
- **ADR-009, driver'lar:** PostgreSQL `postgres` (v3), SQLite `sqlite3`, MySQL/MariaDB `mysql_dart` (yedek: `mysql_client_plus`).
- **ADR-009, ORM:** `frogkit_db_core` üzerine ince kendi katman (DB-007). `ormed` reuse edilmedi: PG/MySQL'de named parametre yok, frogkit bağlantıları üzerinde çalışmıyor. Ondan alınacak fikirler: `SchemaBuilder`, migration ledger + rollback runner, savepoint ile iç içe transaction. Dox değerlendirilmedi (Rust-native driver riski).
- **Upstream ayrımı (ADR-001/008):** `dart_frog*` paketleri asla `frogkit_*`'a bağımlı olamaz; CI guard bunu kontrol ediyor. Fork dokümanları upstream `docs/` (Astro sitesi) yerine `platform/` altında, sync conflict'i olmasın diye.

## Konvansiyonlar

- **Branch modeli:** iş `feat/*` branch'lerinde → PR ile `development` → `development` → `main` PR. Upstream sync `sync/upstream-*`. Bkz. `platform/docs/UPSTREAM_SYNC.md`.
- **Doküman dili:** gövde Türkçe, dosya adları ve tanımlayıcılar İngilizce. `platform/**` cspell'den hariç (`.github/cspell.json`).
- **Coverage:** `frogkit_*` için %100. İstisna: `frogkit_db_postgres` unit job'ı %95 (ServerException dalı yalnız entegrasyonda; entegrasyon %100). Bağlantı/pool glue dosyaları `coverage_excludes` ile unit coverage dışında.
- **Sürümleme:** paket başına SemVer, `0.1.0-dev.1` başlangıç, M1 öncesi yayın yok.
- **CI:** `.github/workflows/frogkit_packages.yaml`. `frogkit_*` paketlerini otomatik bulur; very_good_workflows ile format/analyze/test/coverage çalıştırır; `postgres_integration`, `mysql_integration` (MySQL + MariaDB leg'leri) ve conformance job'ları var.
- **Testler:** özellik başına 2–4 anahtar davranış testi; basit çözüm, gereksiz katman yok.

## Doğrulanmamış / riskli noktalar

- `main`'de iki CI kontrolü kırmızı: `deploy` ve `SonarCloud Code Analysis`. Muhtemelen fork'ta upstream doküman deploy secret'ı ve Sonar ayarı eksik; log'lara bakılmadı.
- S2/S3'te eklenen `postgres_integration`, `mysql_integration` ve conformance job'larının GitHub'da yeşil çalıştığı doğrulanmadı.
- `very_good_workflows@v2` için `coverage_excludes` girdisinin çalıştığı teyit edilmedi.
- Ortam: cloud container'da IPv6 yok; `packages/dart_frog` içindeki `serve_test.dart` connectionInfo testi (`::1` bekler) lokal olarak fail eder, kod hatası değil.

## Açık review notları (hepsi "note" seviyesi)

### S0
- `.github/dependabot.yaml`: `frogkit_*` glob'u ilk paket olana kadar hiçbir şeyle eşleşmiyordu; Dependabot hata loglayabilir.
- `.github/workflows/frogkit_packages.yaml`: dependency guard upstream pubspec dosyalarının tamamını grep'liyor, sadece dependency bölümlerini değil (false positive güvenli tarafta; kabul edildi).
- actionlint/shellcheck lokal yoktu; workflow'lar yalnızca GitHub CI ile doğrulanabilir.

### S1 / core
- `packages/frogkit_db_core/lib/src/transactional_connection.dart` `_serial`: savepoint A içinde yaratılan ayrık bir callback `tx`'i içeren zone'u tutar; daha sonra savepoint B kuyruğu tutarken `tx.execute` çağırırsa kuyruğa girmek yerine hata fırlatır. Opsiyonel düzeltme: tutan savepoint'i zone'a koyup kimlik karşılaştırmak.
- S1 üç, core-hardening iki review turu gerektirdi (düzeltmelerin getirdiği re-entrancy deadlock'ları); hepsi düzeltildi.

### S2
- `postgres_integration` job'ı GitHub'da henüz koşmadı; unit job'ın coverage ayarı `coverage_excludes` girdisine bağlı (teyitsiz).
- Testlerle çalıştırılmayanlar: pool acquire timeout (15 sn varsayılan), başarısız pool close.
- `packages/frogkit_db_postgres/lib/src/postgres_pool.dart:91-95`: pool üzerinden `execute('BEGIN')` artık hata vermiyor; bağlantı sessizce rollback edilip dispose ediliyor. Opsiyonel düzeltme: statement sonrası `transactionStatus != idle` ise `TransactionException` fırlat.
- `postgres_pool.dart:127-133`: callback çalıştıktan sonraki driver dispose hatası eşlenmeden geçiyor (nadir).

### S3
- `packages/frogkit_db_mysql/lib/src/placeholder_rewriter.dart:78`: `@`'den hemen sonra ASCII olmayan karakter (`@ä`) ArgumentError yerine user variable (NULL) olarak gidiyor.
- `packages/frogkit_db_mysql/test/integration/support.dart:86`: proxy, `stop()`'tan hemen önce kabul edilen socket'leri sızdırabilir; test fail olasılığı düşük.
- `frogkit_db_sqlite`: boşaltılan rowid tekrar kullanıldığında veya `INSERT OR REPLACE` açık rowid koruduğunda `lastInsertId` null (dokümante; RETURNING önerilir).
- MariaDB leg'i `MYSQL_*` env adlarını kullanıyor (deprecated alias); ilk CI koşusu başlamazsa `MARIADB_*`'a geç.
- MySQL BINARY/VARBINARY geri okumada kayıplı (driver utf8 decode ediyor); dokümante, BLOB kullan.

## Kalan iş (S4–S17)

S4 migration engine (DB-006) · S5 ORM query builder (DB-007) · S6 ORM/repository codegen (DB-008) · S7 Auth core, JWT, Supabase · S8 OIDC, session · S9 yetkilendirme + API contract · S10 OpenAPI üretimi · S11 Dart client generator · S12 jobs core + PostgreSQL queue · S13 retry, worker lifecycle, Redis queue · S14 scheduler, cache, rate limit · S15 observability, runtime ops · S16 CLI, starter, örnek, dokümantasyon · S17 benchmark, hardening, stable sürüm.

Liste ve tahminler: `platform/planning/SPRINT_OVERVIEW.csv`.

## Önerilen sonraki adımlar

1. `main`'deki kırmızı `deploy`/SonarCloud kontrollerini düzelt ve DB entegrasyon job'larının GitHub'da yeşil olduğunu doğrula.
2. ADR-001…009'u kabul et veya revize et.
3. S4'ten önce ara hedef koy: DB + Auth + OpenAPI ile tek örnek uygulama (S7–S11 sonrası) ve gerçek kullanıcı geri bildirimi; Jobs/Ops (S12–S15) talebe göre.
