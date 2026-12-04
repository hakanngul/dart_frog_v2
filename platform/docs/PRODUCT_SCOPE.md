# Product Scope

## Ürün vizyonu

Dart Frog'un hızlı, minimal HTTP/routing çekirdeğini koruyarak Dart ve Flutter geliştiricilerine seçilebilir backend yetenekleri sunan modüler bir platform oluşturmak.

## Hedef kullanıcılar

- Flutter uygulaması için Dart tabanlı API geliştiren ekipler.
- Birden fazla servisten veri birleştiren BFF/API ekipleri.
- Dart ile küçük servisler ve üretim backend'leri geliştiren ekipler.

## Ürün hedefleri

1. Tek bir Dart dili ve araç zinciriyle sunucu + istemci modellerini paylaşabilmek.
2. PostgreSQL, MySQL/MariaDB ve SQLite için ortak veri erişim API'si sunmak.
3. Supabase Auth dahil harici kimlik sağlayıcılarını ve yerleşik JWT/session ihtiyaçlarını desteklemek.
4. API sözleşmesinden OpenAPI ve Dart istemcisi üretmek.
5. Background jobs ve operasyonel özellikleri isteğe bağlı paketlerle sunmak.
6. Minimal çekirdeği korumak; kullanıcıyı kullanmadığı altyapıları yüklemeye zorlamamak.

## MVP kapsamı (çekirdek platform)

- Monorepo/CI yönetişimi ve paket sürüm stratejisi.
- Database SPI ve ilk üç SQL adapter'ı.
- Migration ve ORM temelleri.
- JWT ve Supabase Auth doğrulama; OIDC/session/RBAC altyapısının genişletilmesi.
- DTO/validation, API metadata, OpenAPI ve Dart client üretimi.

## Üretim genişletme kapsamı

- PostgreSQL/Redis tabanlı job queue ve worker yaşam döngüsü.
- Scheduler, cache, rate limiting.
- OpenTelemetry, health/readiness, güvenlik middleware'leri, graceful shutdown.
- CLI starter, örnek Flutter uygulaması, dağıtım dokümantasyonu ve benchmark.

## Kapsam dışı / ilk sürümde yapılmayacaklar

- Tam teşekküllü Supabase/Firebase alternatifi (realtime database, storage, dashboard, hosted cloud).
- Kendi OAuth Authorization Server'ımızı sıfırdan yazmak.
- Tüm veritabanlarının tüm özel SQL özelliklerini ortak API'ye zorla taşımak.
- İş kurallarını ORM içine gömmek.
- İlk sürümde distributed multi-region scheduler veya exactly-once job garantisi iddiası.
- Dart Frog çekirdeğine zorunlu ORM, Redis veya telemetry bağımlılığı eklemek.

## Başarı ölçütleri

- Üç SQL motorunda ortak conformance suite geçer.
- Migration'lar tekrar çalıştırıldığında güvenli davranır; başarısız migration durumu belgelenir.
- Supabase JWT doğrulaması issuer/audience/signature/expiry kontrolleriyle test edilir.
- Aynı API contract'tan OpenAPI belgesi ve çalışan Dart client üretilebilir.
- Job retry, idempotency ve graceful worker shutdown entegrasyon testleriyle kanıtlanır.
- Temiz bir makinede starter template ile örnek API ayağa kaldırılabilir.
