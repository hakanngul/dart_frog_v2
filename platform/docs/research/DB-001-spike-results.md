# DB-001 — Spike sonuçları (driver ve ORM)

Tarih: 2026-12-05. Ortam: Dart 3.14.2; PostgreSQL 17, MariaDB 11, MySQL 8.4 (Docker), SQLite (dosya + `:memory:`).
Kod: `platform/spikes/db-001/` (`raw_spi/` = yaklaşım A, `orm_ormed/` = yaklaşım B). Aday listesi: [DB-001-candidates.md](DB-001-candidates.md). Karar: [ADR-009](../adr/ADR-009-database-drivers-and-orm.md).
Senaryolar: S1 DDL, S2 CRUD, S3 binding, S4 transaction/savepoint, S5 DDL-in-transaction, S6 hata eşleme (tanım: `docs/specs/s1-database.md`).

- **A** = ince kendi SPI'ı, ham driver'lar: `postgres` 3.7.0, `sqlite3` 3.9.2, `mysql_dart` 4.0.1.
- **B** = `ormed` 0.4.0 (codegen'siz "direct" mod; `ormed_postgres/mysql/sqlite`).

## 1. Senaryo x yaklaşım x DB

| Senaryo | A: PG | A: MariaDB | A: MySQL | A: SQLite | B (ormed), dört DB |
|---|---|---|---|---|---|
| S1 DDL | geçti | geçti | geçti | geçti | geçti (SchemaBuilder) |
| S2 CRUD | geçti | geçti | geçti | geçti | geçti; `queryRaw` yalnız `List<Map>` döner (`affectedRows`/`lastInsertId` yok) |
| S3 binding | geçti | geçti | geçti | geçti | KALDI: named parametre (PG/MariaDB/MySQL), typed scalar + bytes (SQLite) |
| S4 transaction/savepoint | geçti | geçti | geçti | geçti | geçti (iç içe transaction = savepoint) |
| S5 DDL rollback / migration | geçti | geçti | geçti | geçti | migration up/down geçti; rollback sonucu DB'ye göre değişir |
| S6 hata eşleme | geçti | geçti | geçti | geçti | hata sarmalama yok, ham driver exception'ı |

A: 30 test, tamamı geçti (4 DB). B: 71 geçti / 7 kaldı / 2 atlandı; hücre bazlı dağılım B geliştiricisinin raporundadır, burada yalnız başarısızlık nedenleri verilir.
S5 A'da: DDL rollback PG/SQLite'ta tabloyu kaldırır; MariaDB/MySQL'de tablo kalır (implicit commit). Bu bir capability farkıdır (`transactionalDdl`), test farkı doğrular.
`mysql_client_plus` yedeği gerekmedi.

## 2. Capability matrix

| Özellik | PostgreSQL 17 | MariaDB 11 | MySQL 8.4 | SQLite |
|---|---|---|---|---|
| Transactional DDL | evet (S5 doğrulandı) | hayır (implicit commit) | hayır (implicit commit) | evet (S5 doğrulandı) |
| RETURNING | evet | doğrulanmadı (genel bilgi): `INSERT…RETURNING` 10.5+ | hayır | evet (3.35+) |
| Savepoints | evet (S4 doğrulandı) | evet (S4 doğrulandı) | evet (S4 doğrulandı) | evet (S4 doğrulandı) |
| last-insert-id | RETURNING ile (driver alanı yok) | evet | evet | evet |
| Named parametre (native) | evet (`Sql.named`, `@name`) | `mysql_dart`: `:name`; `@name` yok | `mysql_dart`: `:name`; `@name` yok | evet (`@name`) |
| Hata kodu kaynağı | SQLSTATE (23505, 23502, 42601) | errno (1062, 1048, 1064); SQLSTATE yok | errno (aynı) | extended result code (2067, 1299, 1; açılamayan yol: 14) |
| Eşzamanlı yazıcı | doğrulanmadı (genel bilgi): evet | doğrulanmadı (genel bilgi): evet | doğrulanmadı (genel bilgi): evet | doğrulanmadı (genel bilgi): tek yazıcı |

Bağlantı reddi (yanlış port) her motorda `SocketException`'dır; kod yoktur, adapter `ConnectionException`'a çevirir.
Deadlock/serialization eşlemesi yazıldı (40001/40P01, 1213/1205, SQLITE_BUSY/LOCKED) ama çalıştırılıp doğrulanmadı.

## 3. Ölçümler

| Ölçüm | A (ham SPI) | B (ormed) |
|---|---|---|
| Doğrudan / toplam bağımlılık | 3 / 30 | ormed + 3 DB paketi; lock'ta 105 paket (analyzer, source_gen, build, opentelemetry dahil) |
| Kod satırı | lib 489 (3 adapter, her biri ~85–107), test 319 | test kodu B raporunda; typed model için build_runner + ormed_cli gerekir (denenmedi) |
| `dart compile exe` | HATA (sqlite3 build hook'ları) | HATA (aynı neden) |
| `dart build cli` | çalışır (exe + .so paketi) | çalışır |
| Diğer | — | `dart run` close sonrası çıkmaz |

## 4. Gözlemler (A)

- `mysql_dart` vs `mysql:8.4`: spike'ta `secure:false` + `allowPublicKeyRetrieval:true` gerekti (caching_sha2); üretimde TLS kullanılmalı. B için MySQL 8.4 `secure:true` ister.
- Bağlantıdan sonra `SET time_zone='+00:00'` gerekir.
- `mysql_dart` yalnız `:name` destekler; `@name` -> `:name` yeniden yazımı adapter işidir. Spike regex'i string literal'e duyarsız; DB-004 doğru yapmalıdır.
- Çıkış tipleri farklıdır: SQLite/MySQL bool = int, SQLite timestamp = ISO metin, MySQL `DateTime` local. Adapter'lar normalize eder.
- `mysql_dart` yalnız errno sunar, SQLSTATE yok; `ConstraintKind` eşlemesi errno tablosuyla yapılır.

## 5. Gözlemler (B)

- Named parametre yok: PG/MariaDB/MySQL'de yalnız positional `List`, yalnız `?` placeholder.
- SQLite'ta typed scalar kalıyor (timestamp String, bool int); bytes için DB'ye özel çözüm gerekir, SQLite'ta yine kalır.
- Hata sarmalama/eşleme yok; ham driver exception'ları çıkar.
- Kendi bağlantısını host/port'tan açar; `frogkit_db_core` bağlantıları üzerinde çalışmaz, özel `DriverAdapter` gerekir.
- `queryRaw` yalnız `List<Map>` döner (`affectedRows`/`lastInsertId` yok).
- Güçlü yanlar: `SchemaBuilder`, Migration + ledger + rollback runner, iç içe transaction -> savepoint. Lisans MIT; 0.4.0 / 2026-09-10 (pre-1.0).
- Dox: değerlendirilmedi (bkz. ADR-009).

## 6. Karar kriterlerine göre puanlama

| Kriter | A | B |
|---|---|---|
| Must: S1–S6, PG + SQLite + >=1 MariaDB/MySQL | geçti (4 DB) | KALDI (S3, S6) |
| Must: lisans MIT/BSD | geçti (BSD/MIT) | geçti (MIT) |
| Must: son 6 ay sürüm | geçti | geçti (2026-09-10) |
| Must: `dart compile exe` | KALDI as written; `dart build cli` çalışır | KALDI as written; `dart build cli` çalışır |
| Must (reuse): frogkit bağlantıları üzerinde çalışır / forksuz uyarlanır | geçerli değil (A kendi SPI'ıdır) | KALDI: kendi bağlantı sahibi; özel `DriverAdapter` gerekir |
| Hata bilgisi yeterli | evet: SQLSTATE/errno/extended code | hayır: sarmalama yok |
| Bağımlılık sayısı | 30 toplam | 105 paket |
| API kararlılığı | kendi API'miz; driver'lar 3.x/4.x | pre-1.0 (0.4.0), tek sürüm |
| Senaryo LOC | düşük, 3 adapter ~85–107 | B raporunda |

`dart compile exe` kriteri iki yaklaşımda da aynı nedenle (sqlite3 build hook'ları) bozulur; ayırt edici değildir. Eşik: `dart build cli` çıktısı (exe + .so) dağıtım biçimi olarak kabul edilecekse kriter karşılanır; bu karar DX-004'e bırakılır.

## 7. Sonuç

Build-vs-reuse eşiği (ADR-003 açık sorusu): ormed reuse için tüm must kriterlerini karşılamadı (S3, S6 başarısız; frogkit bağlantıları üzerinde çalışmıyor). Karar: ham driver'lar üzerinde ince kendi katman (A). ormed'den tasarım fikirleri alınır: `SchemaBuilder` (DB-006), migration ledger + rollback runner (DB-006), iç içe transaction = savepoint (DB-007).

## 8. Sınırlar

- Deadlock/serialization yolu çalıştırılmadı.
- B için typed model/codegen yolu denenmedi; yalnız codegen'siz mod ölçüldü.
- Eşzamanlılık ve performans ölçülmedi (kapsam dışı).
- MariaDB `RETURNING` ve tüm DB'lerde eşzamanlı yazıcı çalıştırılmadı; matriste "doğrulanmadı (genel bilgi)" işaretli.
