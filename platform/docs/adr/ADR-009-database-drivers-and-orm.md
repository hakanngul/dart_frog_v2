# ADR-009 — Database driver'ları ve ORM: ince kendi katman

## Status

Proposed (sahip kabul eder). Kabul edilirse [ADR-003](ADR-003-orm-evaluate-before-build.md)'ü supersede eder.

## Context

ADR-002 ortak SPI'ı, ADR-003 ORM'i yazmadan önce değerlendirmeyi şart koştu. DB-001 spike'ı iki yaklaşımı aynı S1–S6 senaryolarıyla PostgreSQL 17, MariaDB 11, MySQL 8.4 ve SQLite üzerinde çalıştırdı: (A) ham driver'lar üzerinde ince kendi SPI, (B) `ormed` 0.4.0. Kanıt: [DB-001-spike-results.md](../research/DB-001-spike-results.md); kod: `platform/spikes/db-001/`.

- A: S1–S6 dört DB'de geçti (30 test), 3 doğrudan / 60 toplam paket (lock).
- B: 71 geçti / 7 kaldı / 2 atlandı. Belirleyici: PG/MariaDB/MySQL'de named parametre yok; kendi bağlantısını açar (frogkit adapter'ları bağlantı sahibi olamaz). İkincil: 105 paket, pre-1.0. SQLite typed/bytes ve hata eşleme belirleyici değil (A'da da adapter/test işi).
- Her iki yaklaşımda `dart compile exe` sqlite3 build hook'ları yüzünden başarısız olur; `dart build cli` çalışır. A da bu must kriterini yazıldığı gibi geçemez; kabulü DX-004 kararına bağlıdır.

## Decision

- Driver'lar: PostgreSQL `postgres` (v3), SQLite `sqlite3`, MySQL/MariaDB `mysql_dart`. Yedek MySQL driver'ı `mysql_client_plus` (spike'ta gerekmedi).
- ORM: `frogkit_db_core` üzerinde ince kendi katman (DB-007). `ormed` ve diğer ORM'ler şimdilik yeniden kullanılmaz (ADR-003 eşiği: reuse için tüm must kriterleri; ormed PG/MariaDB/MySQL'de named parametre sunmuyor ve frogkit bağlantıları üzerinde çalışmıyor).
- ormed'den alınan fikirler: `SchemaBuilder` ve migration ledger + rollback runner (DB-006/DB-007), iç içe transaction = savepoint.
- Dox değerlendirilmedi: Dox 3.x yeni Rust-native driver'lara dayanır (toolchain/AOT/dağıtım riski) ve yeni baştan yazıldı; spike'sız olgunluk kriterini karşılamaz.

## Consequences

- MySQL driver'ı tek bakımcıya bağlı (`mysql_dart`); risk adapter izolasyonu ve yedek driver ile azaltılır.
- MySQL adapter'ı `@name` -> `:name` yeniden yazımını string literal'e duyarlı yapmalıdır (DB-004); spike regex'i yetersiz.
- Adapter yükümlülükleri: çıkış tiplerini normalize et (bool, UTC `DateTime`, bytes; spike bunu testte yaptı, adapter'da değil); driver hata mesajlarından bağlanan değerleri temizle; MySQL `@name` yeniden yazımı string literal'e duyarlı olsun; bağlantıdan sonra `SET time_zone='+00:00'` (MySQL).
- Hata kodu kaynağı farklıdır (SQLSTATE / errno / SQLite extended code); core `code` alanı string taşır. MariaDB/MySQL'de `transactionalDdl` false raporlanır.
- Transaction/savepoint orkestrasyonu ve tek-oturum serileştirme, `frogkit_db_core` içinde adapter'ların extend ettiği tek bir yardımcı taban sınıfta toplanır; üç adapter'a kopyalanmaz.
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
