# Sprint Plan

## Takvim modeli

- Sprint süresi: 2 hafta.
- Sprint 0: foundation / hazırlık.
- S1–S11: Database, Auth ve API contract/client çekirdek platformu.
- S12–S17: background processing, production operasyonları ve release.
- Referans ekip: 2–3 kişi; puanlar kaba başlangıç tahminleridir.
- Her sprintte ilk gün planlama, son gün demo + retro + backlog refinement yapılır.

## Ürün kilometre taşları

| Milestone | Hedef | Tamamlanma ölçütü |
|---|---|---|
| M0 — Foundation | S0 | ADR, CI ve upstream stratejisi hazır |
| M1 — Database alpha | S1–S6 | Üç SQL adapter, migration ve ORM/codegen örneği |
| M2 — Auth platform | S7–S9 | JWT/Supabase, OIDC/session ve authorization temeli |
| M3 — API platform | S9–S11 | Contract, OpenAPI ve çalışan Dart client |
| M4 — Jobs platform | S12–S14 | PostgreSQL/Redis queue, retry, worker, scheduler |
| M5 — Production beta | S14–S16 | Cache, rate limit, telemetry, health, shutdown, CLI/examples |
| M6 — Stable release | S17 | Benchmark, hardening ve release gate |

## Sprint detayları

### S0 — Foundation & Architecture

**Tahmini kapasite:** 16 SP  
**İşler:** `FND-001; FND-002; FND-003; FND-004`  
**Sprint hedefi:** Ürün ve mimari sınırları onaylanır; paket/versiyon politikası ve CI kalite kapıları kurulur.

**Kabul / çıkış kriterleri**
- [ ] ADR-001..008 taslakları ekip tarafından incelenip kabul/ret gerekçeleriyle kaydedilir.
- [ ] Paket isimleri için Pub.dev çakışma kontrolü tamamlanır.
- [ ] Analyzer, formatter, unit test, license ve dependency kontrolleri CI'da çalışır.
- [ ] Upstream sync prosedürü ve branch politikası dokümante edilir.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S1 — Database SPI & ORM feasibility

**Tahmini kapasite:** 13 SP  
**İşler:** `DB-001; DB-002`  
**Sprint hedefi:** Veritabanı adapter'ları için kararlı bir SPI ve ORM kararını destekleyecek prototip hazırlanır.

**Kabul / çıkış kriterleri**
- [ ] PostgreSQL, MySQL/MariaDB ve SQLite capability matrisi belgelenir.
- [ ] Driver SPI connection/transaction/query/error/capability sözleşmelerini tanımlar.
- [ ] ORM adayları aynı CRUD/transaction/migration senaryosuyla spike edilir.
- [ ] Kendi ORM geliştirme kararı teknik kanıta ve ADR'ye bağlanır.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S2 — PostgreSQL Adapter

**Tahmini kapasite:** 11 SP  
**İşler:** `DB-003`  
**Sprint hedefi:** İlk üretim hedefi PostgreSQL adapter'ı ve entegrasyon testleriyle çalışır.

**Kabul / çıkış kriterleri**
- [ ] Connection açma/kapama ve pool/lifecycle davranışı doğrulanır.
- [ ] Parameterized query, row mapping, transaction ve hata eşlemesi test edilir.
- [ ] Docker tabanlı PostgreSQL integration suite CI'da çalışır.
- [ ] Bağlantı sızıntısı ve shutdown testleri bulunur.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S3 — MySQL, SQLite & Database Conformance

**Tahmini kapasite:** 15 SP  
**İşler:** `DB-004; DB-005; DB-009`  
**Sprint hedefi:** Üç veritabanı için adapter'lar ve ortak conformance suite tamamlanır.

**Kabul / çıkış kriterleri**
- [ ] MySQL/MariaDB destek matrisi ve sürüm aralığı belgelenir.
- [ ] SQLite in-memory ve file-backed senaryoları test edilir.
- [ ] Ortak conformance testleri üç adapter üzerinde çalışır.
- [ ] Desteklenmeyen SQL/capability farkları açık hata veya capability olarak raporlanır.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S4 — Migration Engine

**Tahmini kapasite:** 8 SP  
**İşler:** `DB-006`  
**Sprint hedefi:** Versiyonlu migration ve güvenli çalışma politikası sunulur.

**Kabul / çıkış kriterleri**
- [ ] Migration history tablosu ve checksum doğrulaması vardır.
- [ ] Up/down veya desteklenen rollback politikası belgelenir.
- [ ] Yarım kalan/başarısız migration durumu güvenli şekilde raporlanır.
- [ ] Üç DB adapter'ında desteklenen DDL davranışları test edilir.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S5 — ORM Query Builder

**Tahmini kapasite:** 8 SP  
**İşler:** `DB-007`  
**Sprint hedefi:** Model metadata ve temel tür güvenli query builder kullanıma açılır.

**Kabul / çıkış kriterleri**
- [ ] CRUD, filtering, ordering, pagination ve parameter binding desteklenir.
- [ ] Transaction entegrasyonu vardır.
- [ ] SQL injection'a karşı parametreli sorgu testleri bulunur.
- [ ] Dialect'e özel sınırlamalar belgelenir.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S6 — ORM & Repository Code Generation

**Tahmini kapasite:** 8 SP  
**İşler:** `DB-008`  
**Sprint hedefi:** Model/repository codegen ve örnek uygulama tamamlanır.

**Kabul / çıkış kriterleri**
- [ ] Model metadata'dan deterministik Dart kodu üretilir.
- [ ] Generated dosyalar tekrar üretimde kararlı diff verir.
- [ ] Nullable alanlar ve temel ilişkiler test edilir.
- [ ] Generator için golden ve analyzer testleri vardır.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S7 — Auth Core, JWT & Supabase

**Tahmini kapasite:** 16 SP  
**İşler:** `AUTH-001; AUTH-002; AUTH-003`  
**Sprint hedefi:** Ortak principal modeli, güvenli JWT/JWKS doğrulaması ve Supabase token entegrasyonu tamamlanır.

**Kabul / çıkış kriterleri**
- [ ] RequestContext'e güvenli principal aktarımı yapılır.
- [ ] JWT algoritma allowlist, issuer, audience, exp/nbf ve signature kontrolleri vardır.
- [ ] JWKS cache/rotation ve unknown kid davranışı test edilir.
- [ ] Supabase JWT claim ve issuer doğrulaması entegrasyon testinden geçer.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S8 — OIDC & Session Management

**Tahmini kapasite:** 13 SP  
**İşler:** `AUTH-004; AUTH-005`  
**Sprint hedefi:** Harici OIDC sağlayıcıları ve güvenli session temeli eklenir.

**Kabul / çıkış kriterleri**
- [ ] Authorization Code + PKCE, state ve nonce doğrulaması bulunur.
- [ ] Callback, hata ve token yenileme akışları test edilir.
- [ ] Session expiry, revoke, cookie flags ve store API tanımlıdır.
- [ ] Secret/token değerleri loglara yazılmaz.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S9 — Authorization & API Contracts

**Tahmini kapasite:** 13 SP  
**İşler:** `AUTH-006; API-001; API-002`  
**Sprint hedefi:** RBAC ve contract/validation temel API'si hazır olur.

**Kabul / çıkış kriterleri**
- [ ] Role/permission/policy kontrolleri route veya service katmanında uygulanabilir.
- [ ] Parola hash/verify için kanıtlanmış algoritma ve güvenli parametreler kullanılır.
- [ ] DTO/request/response/error contract modeli tanımlanır.
- [ ] Validation hataları tutarlı ve makine tarafından okunabilir formatta döner.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S10 — OpenAPI Generation

**Tahmini kapasite:** 13 SP  
**İşler:** `API-003`  
**Sprint hedefi:** Contract metadata'dan OpenAPI 3.1 dokümanı üretilir.

**Kabul / çıkış kriterleri**
- [ ] Path, method, parameters, request/response schema ve auth security scheme üretilir.
- [ ] OpenAPI çıktısı validator ile doğrulanır.
- [ ] Örnek hata ve pagination cevapları belgelenir.
- [ ] Generator deterministik ve golden testlidir.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S11 — Dart Client Generator

**Tahmini kapasite:** 13 SP  
**İşler:** `API-004; API-005`  
**Sprint hedefi:** Aynı contract'tan typed Dart client üretilir ve uçtan uca doğrulanır.

**Kabul / çıkış kriterleri**
- [ ] Client path/query/body/header ve response serialization işlemlerini yapar.
- [ ] Typed API error, timeout ve configurable auth token provider bulunur.
- [ ] Generated client ile örnek API arasında E2E test çalışır.
- [ ] Flutter uyumlu örnek kullanım ve regenerate komutu dokümante edilir.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S12 — Jobs Core & PostgreSQL Queue

**Tahmini kapasite:** 13 SP  
**İşler:** `JOB-001; JOB-002`  
**Sprint hedefi:** Kalıcı job queue API'si ve PostgreSQL store/worker temeli tamamlanır.

**Kabul / çıkış kriterleri**
- [ ] Enqueue, reserve/lease, ack, fail ve status API'leri vardır.
- [ ] At-least-once semantics ve idempotency dokümante edilir.
- [ ] Worker concurrency ve graceful lifecycle desteklenir.
- [ ] PostgreSQL integration suite retry/lease yarışlarını test eder.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S13 — Retries, Worker Lifecycle & Redis Queue

**Tahmini kapasite:** 15 SP  
**İşler:** `JOB-003; JOB-004; JOB-005`  
**Sprint hedefi:** Retry/DLQ davranışı ve ikinci queue adapter'ı tamamlanır.

**Kabul / çıkış kriterleri**
- [ ] Bounded exponential backoff + jitter uygulanır.
- [ ] Dead Letter Queue ve max attempts desteklenir.
- [ ] Shutdown sırasında aktif işlerin davranışı tanımlı ve testlidir.
- [ ] Redis adapter ortak jobs conformance suite'i geçer.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S14 — Scheduler, Cache & Rate Limiting

**Tahmini kapasite:** 18 SP  
**İşler:** `JOB-006; OPS-001; OPS-002`  
**Sprint hedefi:** Zamanlanmış işler, cache ve rate-limit modülleri eklenir.

**Kabul / çıkış kriterleri**
- [ ] Scheduler cron/delayed jobs üretir; duplicate scheduling davranışı belirlenir.
- [ ] Distributed lock/lease mekanizması test edilir.
- [ ] Cache API TTL ve invalidation davranışlarını tanımlar.
- [ ] Rate limiting için doğru key strategy ve test edilebilir clock vardır.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S15 — Observability & Runtime Operations

**Tahmini kapasite:** 21 SP  
**İşler:** `OPS-003; OPS-004; OPS-005; OPS-006`  
**Sprint hedefi:** Üretim işletim araçları ve güvenlik middleware koleksiyonu tamamlanır.

**Kabul / çıkış kriterleri**
- [ ] OpenTelemetry trace/metric/log entegrasyonu örnekle çalışır.
- [ ] Liveness ve readiness birbirinden ayrıdır; dependency probe kayıt edilebilir.
- [ ] Security middleware varsayılanları ve güvenli header/policy testlidir.
- [ ] Graceful shutdown HTTP server, DB pool ve worker kaynaklarını sırayla kapatır.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S16 — CLI, Starter, Example & Documentation

**Tahmini kapasite:** 20 SP  
**İşler:** `DX-001; DX-002; DX-003; DX-004`  
**Sprint hedefi:** Geliştirici deneyimi ve uçtan uca Flutter örneği yayıma hazır hale gelir.

**Kabul / çıkış kriterleri**
- [ ] CLI platform template/feature seçimi ile proje oluşturur.
- [ ] Starter template temiz ortamda kurulur, analyze ve test geçer.
- [ ] Flutter örneği Auth + generated client + database-backed API akışını gösterir.
- [ ] Production deployment, configuration, secrets ve backup notları bulunur.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.

### S17 — Benchmark, Hardening & Stable Release

**Tahmini kapasite:** 13 SP  
**İşler:** `DX-005; DX-006`  
**Sprint hedefi:** Performans, güvenlik ve sürümleme kapıları geçilerek kararlı sürüm adayı hazırlanır.

**Kabul / çıkış kriterleri**
- [ ] Baseline benchmark sonuçları ve test ortamı belgelenir.
- [ ] Load test, memory/lifecycle ve security testleri geçer.
- [ ] SemVer, CHANGELOG, migration compatibility ve deprecation politikası hazırdır.
- [ ] Release checklist ve bilinen sınırlamalar yayımlanır.

**Sprint ritmi**
- Gün 1: sprint planning, teknik görev kırılımı ve risk doğrulaması.
- Gün 2–8: geliştirme, review ve sürekli entegrasyon.
- Gün 9: entegrasyon/regresyon ve dokümantasyon.
- Gün 10: demo, kabul, retro ve sonraki sprint refinement.
