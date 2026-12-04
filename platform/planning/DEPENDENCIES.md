# Dependencies, Risks & Release Gates

## Kritik bağımlılık sırası

```text
FND-001 / FND-002 / FND-003
          |
       DB-001
          |
       DB-002
          |
   +------+------+ 
   |      |      |
 DB-003 DB-004 DB-005
   +------+------+ 
          |
        DB-006
          |
        DB-007
          |
        DB-008

AUTH-001 -> AUTH-002 -> AUTH-003
    |          |
    +------> AUTH-004 / AUTH-005 -> AUTH-006

API-001 -> API-002 -> API-003
                    -> API-004 -> API-005

JOB-001 -> JOB-002 -> JOB-003 / JOB-004 / JOB-005
    |                  |
    +----------------> JOB-006

OPS-001 -> OPS-002
FND-003 -> OPS-003
DB-002 + JOB-004 -> OPS-006
```

## Yüksek riskler

| Risk | Etki | Azaltma |
|---|---|---|
| ORM'i gereğinden erken sıfırdan yazmak | Yüksek bakım ve gecikme | DB-001'de karşılaştırmalı spike ve ADR zorunlu |
| SQL motorları arasındaki semantik farklar | Yanlış taşınabilirlik iddiası | Capability/dialect modeli ve üçlü conformance suite |
| Fork'un upstream'den kopması | Merge maliyeti | Core değişikliklerini sınırlı tut, düzenli sync ve CI uyumluluk testi |
| JWT doğrulamasının eksik yapılması | Kritik güvenlik açığı | Algoritma allowlist, issuer/audience/expiry/signature/JWKS testleri |
| Codegen kapsamının belirsizliği | Kırılgan client | Contract-first, deterministik generator, OpenAPI validator + E2E |
| Queue'da duplicate execution | Veri tutarsızlığı | At-least-once semantiği, idempotency ve lease testleri |
| Monorepo kapsamının aşırı büyümesi | Teslimat gecikmesi | Milestone gate, bağımsız paketler, P0/P1 ayrımı |
| Paket isimlerinin kullanılmış olması | Yayın blokajı | Sprint 0'da pub.dev isim kontrolü; frogkit namespace çalışma adı |

## Release gate

### Alpha — Database + Auth + API

- DB conformance suite yeşil.
- Migration ve ORM örnek uygulamada çalışıyor.
- JWT/Supabase doğrulaması güvenlik testlerinden geçiyor.
- Aynı API contract'tan OpenAPI ve typed Dart client üretiliyor.

### Beta — Background & Operations

- Queue retry/DLQ/worker shutdown testleri geçiyor.
- Rate limit, cache ve health kontrolleri entegre örnekte çalışıyor.
- Telemetry hassas veri sızdırmıyor.

### Stable

- Temiz ortamda starter ve Flutter örneği kurulabiliyor.
- Performans baseline ve yük testi raporu mevcut.
- Public API compatibility ve migration upgrade testleri geçiyor.
- Güvenlik, lisans ve dependency taraması temiz.
- Bilinen sınırlamalar ve desteklenen sürümler dokümante edilmiş.
