# Paketleme, İsimlendirme ve Sürümleme

İlgili kararlar: `platform/docs/adr/ADR-007-namespace-publishing.md` (namespace ve yayınlama), `platform/docs/adr/ADR-008-versioning-upstream.md` (sürümleme ve upstream).

## İsimlendirme kuralı

- Tüm fork paketleri `frogkit_` önekini taşır ve snake_case yazılır.
- Çekirdek/API paketleri: `frogkit_<capability>` (örn. `frogkit_orm`, `frogkit_contracts`).
- Adaptör paketleri: `frogkit_<capability>_<backend>` (örn. `frogkit_db_postgres`, `frogkit_cache_redis`).
- Paket listesi: `platform/docs/ARCHITECTURE.md`. İsim durumu: `platform/planning/PUBDEV_NAME_CHECK.md`.

## Upstream paketleri

- Upstream `dart_frog*` paketleri fork tarafından **asla yayınlanmaz**.
- Upstream `pubspec.yaml` dosyaları değiştirilmez.

## Sürümleme

- Her paket kendi başına bağımsız SemVer kullanır.
- Başlangıç sürümü `0.1.0-dev.1`; prerelease biçimi `X.Y.Z-dev.N`.
- Paketler M6'ya kadar 0.x kalır.
- Milestone M1'e kadar hiçbir paket yayınlanmaz.

## Release tag biçimi

`frogkit_<name>-vX.Y.Z` (örn. `frogkit_orm-v0.1.0`). Upstream'in `dart_frog-vX.Y.Z` tag biçimiyle aynı şekildedir. Prerelease için `frogkit_orm-v0.1.0-dev.1`.

## Changelog kuralı

- Her paketin kendi `CHANGELOG.md` dosyası vardır; her sürüm girdisi bu dosyaya yazılır.
- Sürüm başlığı `pubspec.yaml` sürümüyle birebir aynı olmalıdır.
- Kullanıcıya görünen her değişiklik (özellik, düzeltme, kırıcı değişiklik) kaydedilir.

## Yayın sahipliği

- M1 sonrası yayın, sahibinin (owner) sahip olduğu doğrulanmış bir pub.dev publisher'ı üzerinden yapılır.
- Publisher'ın oluşturulması/sahipliği **sahibin açık işidir**; ajanlar yapamaz.
- Yayın otomasyonu (publish workflow) bu aşamanın kapsamında değildir.

## Yeni paket kontrol listesi

1. İsmi kurala göre seç; `platform/planning/PUBDEV_NAME_CHECK.md` ile pub.dev'de boş olduğunu doğrula (`platform/tool/check_pub_names.sh <isim>`).
2. Kök `pubspec.yaml` içindeki `workspace:` listesine paketi ekle.
3. `analysis_options.yaml` ekle.
4. `README.md`, `CHANGELOG.md` ve `LICENSE` dosyalarını ekle.
5. `pubspec.yaml` sürümünü `0.1.0-dev.1` yap.
6. CI otomatik kapsar (FND-003 workflow'u `packages/frogkit_*` dizinlerini keşfeder); ek workflow gerekmez.
7. Upstream `dart_frog*` paketlerinin hiçbiri `frogkit_*` paketine bağımlı olmamalıdır (bağımlılık yönü, ADR-001/ADR-008).
8. CI kapsam (coverage) eşiği varsayılan olarak %100'dür (very_good_workflows varsayılanı); bir paket eşiği yalnızca workflow'unda/PR'ında gerekçesini belirterek düşürebilir.
