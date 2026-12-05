# Dart Frog Platform — Sprint Plan

Bu arşiv, `hakanngul/dart_frog_v2` fork'unu modüler bir Dart backend platformuna dönüştürmek için hazırlanmış başlangıç planıdır.

## Hedef

- Platform yaklaşımı; Dart Frog çekirdeğini küçük ve geriye uyumlu tutmak.
- PostgreSQL, MySQL/MariaDB ve SQLite desteği.
- Dahili kimlik doğrulama yetenekleri ile Supabase Auth entegrasyonu.
- OpenAPI 3.1 ve tür güvenli Dart/Flutter istemcisi üretimi.
- Kalıcı background job altyapısı, scheduler, cache ve operasyon araçları.

## Paketin içeriği

| Dosya | İçerik |
|---|---|
| `docs/PRODUCT_SCOPE.md` | Kapsam, hedefler ve kapsam dışı konular |
| `docs/ARCHITECTURE.md` | Katmanlı mimari, paket sınırları ve veri akışı |
| `docs/DECISIONS.md` | ADR dizinine yönlendiren kısa indeks |
| `docs/adr/` | Mimari kararlar (ADR-001..008), her biri ayrı dosya; `README.md` indeks ve format |
| `docs/PACKAGING.md` | Paket adlandırma, sürümleme ve yayın kuralları |
| `docs/UPSTREAM_SYNC.md` | Upstream senkronizasyon prosedürü ve fork'ta değiştirilen upstream dosyaları |
| `planning/PUBDEV_NAME_CHECK.md` | pub.dev paket adı kontrol tablosu |
| `tool/check_pub_names.sh` | pub.dev ad kontrolü betiği |
| `planning/SPRINT_PLAN.md` | Sprint hedefleri, teslimatlar ve çıkış kriterleri |
| `planning/BACKLOG.csv` | 42 GitHub işi; tahmin, bağımlılık ve kabul kriterleri |
| `planning/DEPENDENCIES.md` | Kritik bağımlılık grafiği ve riskler |
| `planning/DEFINITION_OF_DONE.md` | İş tamamlanma ve kalite kapıları |
| `github/PROJECT_SETUP.md` | Milestone, label ve GitHub Project kurulumu |
| `github/ISSUE_TEMPLATE.md` | Issue açıklama şablonu |

## Planlama varsayımları

- Sprint uzunluğu: **2 hafta**.
- Referans ekip: **2–3 geliştirici** (Dart/backend, entegrasyon/istemci, test/DevOps sorumlulukları paylaşılabilir).
- Story point'ler başlangıç tahminidir; ilk iki sprint sonunda gerçek kapasiteye göre yeniden kalibre edilmelidir.
- Tek geliştiriciyle yürütülüyorsa aynı kapsamın takvim süresi ve sprint kapasitesi yeniden planlanmalıdır. Story point doğrudan saat/gün değildir.
- Sprint 0 hazırlık sprintidir. S1–S11 çekirdek platformu, S12–S17 üretim yetenekleri ve yayın hazırlığını kapsar.

## Başlangıçta yapılacaklar

1. Fork'un `main` dalını upstream ile senkron tut; ürün değişikliklerini ayrı feature branch'lerinde geliştir.
2. GitHub Issues özelliğini aç. Depo metadata'sında son kontrolde kapalı görünüyordu; güncel ayarı tekrar doğrula.
3. Bu arşivdeki `BACKLOG.csv` dosyasını GitHub Project'e aktar veya issue'ları tek tek aç.
4. Sprint 0'da ADR'leri onayla; özellikle ORM/driver seçimini prototip kanıtına bağla.
5. İlk sprint sonunda ekip hızını ölç ve sonraki sprintleri yeniden tahmin et.

## Önemli not

Bu arşiv bir **planlama çıktısıdır**. GitHub'da issue, milestone, branch veya kod değişikliği oluşturmaz. Backlog'daki issue kimlikleri proje içi takip kodlarıdır; GitHub issue numarası değildir.
