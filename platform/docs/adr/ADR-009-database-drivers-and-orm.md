# ADR-009 — Database driver'ları ve ORM: ince kendi katman

## Status

Proposed (sahip kabul eder). Kabul edilirse [ADR-003](ADR-003-orm-evaluate-before-build.md)'ü supersede eder.

## Context

ADR-002 ortak SPI'ı, ADR-003 ORM'i yazmadan önce değerlendirmeyi şart koştu. DB-001 spike'ı iki yaklaşımı aynı S1–S6 senaryolarıyla PostgreSQL 17, MariaDB 11, MySQL 8.4 ve SQLite üzerinde çalıştırdı: (A) ham driver'lar üzerinde ince kendi SPI, (B) `ormed` 0.4.0. Kanıt: [DB-001-spike-results.md](../research/DB-001-spike-results.md); kod: `platform/spikes/db-001/`.

- A: S1–S6 dört DB'de geçti (30 test), 3 doğrudan / 30 toplam bağımlılık.
- B: 71 geçti / 7 kaldı / 2 atlandı. Named parametre yok, SQLite'ta typed scalar/bytes hataları, hata eşleme yok, kendi bağlantısını açar (frogkit adapter'ları bağlantı sahibi olamaz), 105 paket.
- Her iki yaklaşımda `dart compile exe` sqlite3 build hook'ları yüzünden başarısız olur; `dart build cli` çalışır.

## Decision

- Driver'lar: PostgreSQL `postgres` (v3), SQLite `sqlite3`, MySQL/MariaDB `mysql_dart`. Yedek MySQL driver'ı `mysql_client_plus` (spike'ta gerekmedi).
- ORM: `frogkit_db_core` üzerinde ince kendi katman (DB-007). `ormed` ve diğer ORM'ler şimdilik yeniden kullanılmaz (ADR-003 eşiği: reuse için tüm must kriterleri; ormed S3/S6'yı geçemedi ve frogkit bağlantıları üzerinde çalışmıyor).
- ormed'den alınan fikirler: `SchemaBuilder` ve migration ledger + rollback runner (DB-006/DB-007), iç içe transaction = savepoint.
- Dox değerlendirilmedi: Dox 3.x yeni Rust-native driver'lara dayanır (toolchain/AOT/dağıtım riski) ve yeni baştan yazıldı; spike'sız olgunluk kriterini karşılamaz.

## Consequences

- MySQL driver'ı tek bakımcıya bağlı (`mysql_dart`); risk adapter izolasyonu ve yedek driver ile azaltılır.
- MySQL adapter'ı `@name` -> `:name` yeniden yazımını string literal'e duyarlı yapmalıdır (DB-004); spike regex'i yetersiz.
- Adapter'lar çıkış tiplerini normalize etmekle yükümlüdür (bool, UTC `DateTime`, bytes); bağlantıdan sonra `SET time_zone='+00:00'` (MySQL).
- Hata kodu kaynağı farklıdır (SQLSTATE / errno / SQLite extended code); core `code` alanı string taşır. MariaDB/MySQL'de `transactionalDdl` false raporlanır.
- Transaction/savepoint orkestrasyonu üç adapter'a kopyalanmaz; DB-003 yeri belirler.
- DX-004 için dağıtım notu: sqlite3 build hook'ları nedeniyle `dart build cli` (exe + .so paketi) kullanılır, `dart compile exe` değil.
- Üretimde MySQL için TLS kullanılır; spike `secure:false` + `allowPublicKeyRetrieval:true` ile çalıştı.

## Open questions

- `dart compile exe` must kriteri: `dart build cli` çıktısı kabul edilir mi (DX-004)?
- Deadlock/serialization eşlemesi spike'ta çalıştırılmadı; DB-009 conformance suite'te doğrulanacak.
- ormed ileride 1.0 ve bağlantı enjeksiyonu ile yeniden değerlendirilsin mi?

## Review record

- Karar (Accepted / Rejected / Superseded):
- Tarih:
- Gerekçe:
