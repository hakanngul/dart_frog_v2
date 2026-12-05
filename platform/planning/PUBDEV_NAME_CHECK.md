# frogkit_* Paket Check: pub.dev İsim Kontrolü

Kontrol tarihi: 2026-12-05
Yöntem: `platform/tool/check_pub_names.sh`, her isim için `https://pub.dev/api/packages/<name>` HTTP durumu (404 = free, 200 = taken, diğer = error).

| Name | Status | Checked | Notes |
|---|---|---|---|
| `frogkit` | free | 2026-12-05 | Önek (prefix) adı |
| `frogkit_db_core` | free | 2026-12-05 | API 404 |
| `frogkit_db_postgres` | free | 2026-12-05 | API 404 |
| `frogkit_db_mysql` | free | 2026-12-05 | API 404 |
| `frogkit_db_sqlite` | free | 2026-12-05 | API 404 |
| `frogkit_orm` | free | 2026-12-05 | API 404 |
| `frogkit_migrations` | free | 2026-12-05 | API 404 |
| `frogkit_orm_generator` | free | 2026-12-05 | API 404 |
| `frogkit_db_frog` | free | 2026-12-05 | API 404 |
| `frogkit_auth_jwt` | free | 2026-12-05 | API 404 |
| `frogkit_auth_supabase` | free | 2026-12-05 | API 404 |
| `frogkit_auth_oidc` | free | 2026-12-05 | API 404 |
| `frogkit_auth_sessions` | free | 2026-12-05 | API 404 |
| `frogkit_auth_password` | free | 2026-12-05 | API 404 |
| `frogkit_authorization` | free | 2026-12-05 | API 404 |
| `frogkit_contracts` | free | 2026-12-05 | API 404 |
| `frogkit_validation` | free | 2026-12-05 | API 404 |
| `frogkit_openapi` | free | 2026-12-05 | API 404 |
| `frogkit_client_generator` | free | 2026-12-05 | API 404 |
| `frogkit_jobs` | free | 2026-12-05 | API 404 |
| `frogkit_jobs_postgres` | free | 2026-12-05 | API 404 |
| `frogkit_jobs_redis` | free | 2026-12-05 | API 404 |
| `frogkit_scheduler` | free | 2026-12-05 | API 404 |
| `frogkit_cache` | free | 2026-12-05 | API 404 |
| `frogkit_cache_redis` | free | 2026-12-05 | API 404 |
| `frogkit_rate_limit` | free | 2026-12-05 | API 404 |
| `frogkit_observability` | free | 2026-12-05 | API 404 |
| `frogkit_health` | free | 2026-12-05 | API 404 |

## Notlar

- Tablo ARCHITECTURE.md'deki 27 paket adını ve `frogkit` önekini içerir (toplam 28 satır).
- "free" yalnızca o anki durumdur; isim yayınlanana kadar rezerve değildir. Rezervasyon ancak ilk yayınla olur (M1 öncesi yayın yok, bkz. `platform/docs/PACKAGING.md`).
- Benzer isim (typosquat/karışıklık) araması elle yapılmalıdır: https://pub.dev/packages?q=frogkit (sahip işi, henüz yapılmadı).
- Yeniden kontrol: `bash platform/tool/check_pub_names.sh` (argümansız tüm liste; ya da isimleri argüman verin).
- Karar bağlamı: `platform/docs/adr/ADR-007-namespace-publishing.md`.
