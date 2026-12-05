# Architecture Decision Records

Bu dizin, `platform/docs/DECISIONS.md` içindeki başlangıç kararlarını her ADR için ayrı dosyada tutar. Tüm ADR'ler **Proposed** durumundadır; kabul/ret kararı Review record bölümüne sahip tarafından yazılır.

| ID | Başlık | Durum | Dosya |
|---|---|---|---|
| ADR-001 | Core minimal kalır | Proposed | [ADR-001-core-minimal.md](ADR-001-core-minimal.md) |
| ADR-002 | Database SPI + adapter modeli | Proposed | [ADR-002-database-spi-adapters.md](ADR-002-database-spi-adapters.md) |
| ADR-003 | ORM sıfırdan yazılmadan önce değerlendirilir | Proposed | [ADR-003-orm-evaluate-before-build.md](ADR-003-orm-evaluate-before-build.md) |
| ADR-004 | Supabase Auth bir doğrulayıcı entegrasyonudur | Proposed | [ADR-004-supabase-auth-verifier.md](ADR-004-supabase-auth-verifier.md) |
| ADR-005 | Contract-first client generation | Proposed | [ADR-005-contract-first-client.md](ADR-005-contract-first-client.md) |
| ADR-006 | Job delivery at-least-once | Proposed | [ADR-006-jobs-at-least-once.md](ADR-006-jobs-at-least-once.md) |
| ADR-007 | Namespace ve yayınlama | Proposed | [ADR-007-namespace-publishing.md](ADR-007-namespace-publishing.md) |
| ADR-008 | Sürümleme ve upstream | Proposed | [ADR-008-versioning-upstream.md](ADR-008-versioning-upstream.md) |
| ADR-009 | Database driver'ları ve ORM: ince kendi katman | Proposed | [ADR-009-database-drivers-and-orm.md](ADR-009-database-drivers-and-orm.md) |

## Bölüm formatı

Her ADR şu bölümleri bu sırayla içerir:

1. **Status** — Proposed / Accepted / Rejected / Superseded.
2. **Context** — Kararın gerekçesi ve ilgili mimari/risk notları.
3. **Decision** — Alınan karar.
4. **Consequences** — Paketler ve CI için sonuçları.
5. **Open questions** — Bekleyen, gerçek açık maddeler.
6. **Review record** — Sahip için boş alanlar: karar, tarih, gerekçe.

Yeni ADR'ler bir sonraki numarayı alır (`ADR-009-<kısa-ad>.md`) ve bu tabloya eklenir. Dosya adları İngilizce, metin Türkçedir.
