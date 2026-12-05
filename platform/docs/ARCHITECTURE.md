# Technical Architecture

## Mimari ilkeler

1. **Core stays small:** `dart_frog` HTTP, routing ve middleware altyapısını sağlar; veri katmanı veya queue çekirdeğe taşınmaz.
2. **Ports and adapters:** Platform paketleri arayüzleri, driver/provider paketleri altyapı adaptörlerini sağlar.
3. **Opt-in dependencies:** PostgreSQL, Redis, OIDC, OpenTelemetry gibi bağımlılıklar ayrı paketlerden eklenir.
4. **Contract-first APIs:** Tür güvenli istemci üretimi için açık DTO ve endpoint metadata kullanılır; handler kaynak kodundan belirsiz tip çıkarımı yapılmaz.
5. **No false portability:** SQL motorları arasındaki farklar adapter yetenekleriyle açıkça ifade edilir.
6. **Testable lifecycle:** Bağlantı, worker ve telemetry kaynakları açık başlatma/durdurma yaşam döngüsüne sahip olur.

## Katmanlar

```text
Flutter / Dart client
        |
Generated Dart SDK  <---->  OpenAPI 3.1 document
        |
HTTP / WebSocket
        |
Dart Frog Runtime (routing, middleware, request context)
        |
Platform packages (auth, validation, contracts, jobs, cache)
        |
Application services (business rules, repositories)
        |
Ports / SPIs
        |
Adapters: PostgreSQL | MySQL/MariaDB | SQLite | Redis | OIDC | OpenTelemetry
```

## Paket sınırları

### Mevcut paketler

- `dart_frog`: minimal HTTP/runtime çekirdeği.
- `dart_frog_cli`: proje/route/dev/build komutları.
- `dart_frog_gen`: mevcut route configuration codegen altyapısı.
- `dart_frog_auth`: mevcut Basic/Bearer/Cookie authentication middleware'leri; silinmeyecek, geriye uyumlu şekilde genişletilecek.
- `dart_frog_test`: test yardımcıları.
- `dart_frog_web_socket`: WebSocket entegrasyonu.
- `dart_frog_lint`: lint kuralları.

### Yeni platform paketleri

| Paket | Sorumluluk | Bağımlılık yönü |
|---|---|---|
| `frogkit_db_core` | Connection, transaction, driver SPI, capability modeli | Bağımsız Dart API |
| `frogkit_db_postgres` | PostgreSQL adaptörü | `frogkit_db_core` |
| `frogkit_db_mysql` | MySQL/MariaDB adaptörü | `frogkit_db_core` |
| `frogkit_db_sqlite` | SQLite adaptörü | `frogkit_db_core` |
| `frogkit_orm` | Model metadata, query builder, ilişkiler | `frogkit_db_core` |
| `frogkit_migrations` | Migration runner, history, rollback politikası | `frogkit_db_core` |
| `frogkit_orm_generator` | Model/repository codegen | `frogkit_orm`, `build`/generator altyapısı |
| `frogkit_db_frog` | DB session/provider'ını RequestContext'e bağlama | DB core + `dart_frog` |
| `frogkit_auth_jwt` | JWT/JWKS doğrulama ve token yardımcıları | `dart_frog_auth`/auth contracts |
| `frogkit_auth_supabase` | Supabase JWT/JWKS/claims entegrasyonu | auth contracts |
| `frogkit_auth_oidc` | OIDC provider entegrasyonu | auth contracts |
| `frogkit_auth_sessions` | Session/cookie store | auth contracts + store adapter |
| `frogkit_auth_password` | Güvenli parola hash/verify API'si | Bağımsız auth contracts |
| `frogkit_authorization` | RBAC/permission/policy | auth principal contracts |
| `frogkit_contracts` | DTO ve endpoint contract metadata | Bağımsız Dart API |
| `frogkit_validation` | Request/response doğrulama | contracts |
| `frogkit_openapi` | OpenAPI 3.1 üretimi | contracts + validation metadata |
| `frogkit_client_generator` | Dart client generation | contracts/OpenAPI metadata |
| `frogkit_jobs` | Queue API, worker lifecycle, job state | Bağımsız Dart API |
| `frogkit_jobs_postgres` | PostgreSQL persistent queue | jobs + DB core |
| `frogkit_jobs_redis` | Redis queue adapter | jobs + Redis client |
| `frogkit_scheduler` | Cron/delayed scheduling | jobs |
| `frogkit_cache` | Cache API | Bağımsız Dart API |
| `frogkit_cache_redis` | Redis cache adapter | cache + Redis client |
| `frogkit_rate_limit` | Rate limiting | cache/storage adapter opsiyonel |
| `frogkit_observability` | Log/metric/trace entegrasyonları | OpenTelemetry API/SDK adapter |
| `frogkit_health` | Liveness/readiness checks | Runtime + registered health probes |

> `frogkit_*` isimleri çalışma adlarıdır. Pub.dev paket adı uygunluğu ve çakışma kontrolü Sprint 0'da yapılmalıdır.

## Database tasarım notları

- `frogkit_db_core` ortak bir `DatabaseConnection`, `Transaction`, `QueryExecutor`, `Row`, `DatabaseException` ve capability modeli tanımlamalı.
- Driver API, sadece üç SQL motorunda gerçekten ortak olan davranışları standartlaştırmalı.
- Dialect SQL üretimini ORM'nin içine sabitlemek yerine adapter/dialect katmanına ayırmalı.
- Connection pool davranışı her driver'ın gerçek yeteneğine göre tanımlanmalı; SQLite için PostgreSQL pool varsayımları kopyalanmamalı.
- MySQL/MariaDB DDL transaction davranışı PostgreSQL ile aynı varsayılmamalı.
- Migration geçmişi, checksum, lock/coordination ve başarısız migration politikası belirlenmeli.
- ORM değerlendirmesinde mevcut Dart çözümleri prototiplenmeli; kendi ORM'imiz yalnızca belirgin uyumsuzluk kanıtlanırsa yazılmalı.

## Authentication tasarım notları

- Ortak `AuthPrincipal` / `UserIdentity` sözleşmesi oluştur.
- Authentication (kimlik doğrulama) ve Authorization (yetkilendirme) ayrı paketler olmalı.
- Supabase entegrasyonu kullanıcı girişini yönetmek yerine Supabase tarafından üretilen token'ı doğrulamalı.
- JWT doğrulamasında algoritma allowlist'i, issuer, audience, exp/nbf, signature ve JWKS key rotation test edilmeli.
- OIDC için Authorization Code + PKCE ve state/nonce kontrolleri kullanılmalı.
- Parola hash algoritması ve parametreleri güvenli varsayılanlara sahip olmalı; özel kripto algoritması yazılmamalı.

## API contract tasarım notları

- Endpoint tanımı HTTP method, path, request DTO, response DTO, status code, auth policy ve error schema içermeli.
- Codegen girdisi açık metadata/annotation olmalı; arbitrary handler return type introspection varsayılmamalı.
- OpenAPI 3.1 ile Dart client aynı contract modelinden üretilmeli.
- Client tarafında timeout, cancellation yaklaşımı, serialization, typed error ve auth token provider noktaları olmalı.

## Jobs tasarım notları

- Job store ve worker runtime ayrılmalı.
- Retry: bounded attempts + exponential backoff + jitter.
- Idempotency key ve at-least-once yürütme semantiği açıkça belgelenmeli.
- Dead Letter Queue, visibility timeout/lease ve graceful shutdown test edilmeli.
- Scheduler, job enqueue işlemini yapmalı; uzun iş mantığını HTTP request lifecycle'ına bağlamamalı.

## Önerilen monorepo dizini

```text
packages/
  dart_frog/                    # upstream core, minimal
  dart_frog_auth/               # existing auth middleware
  dart_frog_cli/
  dart_frog_gen/
  dart_frog_lint/
  dart_frog_test/
  dart_frog_web_socket/
  frogkit_db_core/
  frogkit_db_postgres/
  frogkit_db_mysql/
  frogkit_db_sqlite/
  frogkit_orm/
  frogkit_migrations/
  frogkit_orm_generator/
  frogkit_db_frog/
  frogkit_auth_jwt/
  frogkit_auth_supabase/
  frogkit_auth_oidc/
  frogkit_auth_sessions/
  frogkit_authorization/
  frogkit_contracts/
  frogkit_validation/
  frogkit_openapi/
  frogkit_client_generator/
  frogkit_jobs/
  frogkit_jobs_postgres/
  frogkit_jobs_redis/
  frogkit_scheduler/
  frogkit_cache/
  frogkit_cache_redis/
  frogkit_rate_limit/
  frogkit_observability/
  frogkit_health/
examples/
  full_stack_flutter/
  database_multi_driver/
  supabase_auth/
platform/docs/adr/
```
