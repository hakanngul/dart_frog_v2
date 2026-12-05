# Upstream Senkronizasyonu

Bu fork, `dart-frog-dev/dart_frog` projesini temel alır (ADR-008). Bu belge upstream değişikliklerinin nasıl alınacağını ve fork'a özgü kuralları tanımlar.

## Upstream remote

```
https://github.com/dart-frog-dev/dart_frog.git
```

## Sıklık

- Her sprint başında.
- Upstream yeni bir sürüm yayınladığında.

## Branch politikası

- `main`: düzenli upstream merge'leri ve PR ile gelen fork çalışması. `development` branch'inden `main`'e geçiş yalnızca sahibinin onayıyla yapılır.
- `development`: entegrasyon branch'i. Tüm iş önce buraya iner.
- `feat/*`: özellik çalışması; PR ile `development`'a birleşir.
- `sync/upstream-YYYYMMDD`: upstream senkronizasyon branch'leri. Sync PR'ları, "iş önce `development`'a iner" kuralının açık istisnasıdır ve doğrudan `main`'e gider.
- `main` üzerinde rebase veya force-push yapılmaz.

## Senkronizasyon adımları

1. `upstream` remote'unu bir kez ekle: `git remote add upstream https://github.com/dart-frog-dev/dart_frog.git`
2. `git fetch upstream`
3. Drift kontrolü: `git diff --stat upstream/main -- packages/dart_frog* .github`
4. `main`'den `sync/upstream-YYYYMMDD` branch'i aç.
5. `git merge upstream/main` (merge kullan, rebase yapma).
6. Çakışmaları çöz (aşağıdaki politikaya göre).
7. Kontrolleri çalıştır: upstream paket workflow'ları, `frogkit_packages` ve `upstream_compat` (upstream testleri değiştirilmeden çalışır).
8. `main`'e merge commit ile PR aç; sahibinin onayıyla birleştir.
9. Sync sonrası `main`'i `development`'a merge et (PR ile veya doğrudan merge).

## Çakışma politikası

- Upstream yollarında (`packages/dart_frog*`, upstream workflow'ları) upstream kazanır; istisna aşağıdaki "fork tarafından değiştirilen upstream dosyaları" listesidir.
- Çekirdekte (`packages/dart_frog*`) yapılacak her değişiklik bir ADR referansı ve test gerektirir (ADR-008).
- `platform/` ve `packages/frogkit_*` yalnızca fork'a aittir; upstream'de karşılığı yoktur.

## Fork tarafından değiştirilen upstream dosyaları

`platform/` ve `packages/frogkit_*` dışında fork'un değiştirdiği dosyalar:

| Dosya | Neden |
|---|---|
| `.github/cspell.json` | `platform/**` yolu yazım denetiminden hariç (sprint spec'leri `platform/docs/specs/` altında); `frogkit` kelimesi eklendi. |
| `.github/dependabot.yaml` | `/packages/frogkit_*` pub dizinleri eklendi. |

Yeni bir upstream dosyası değiştirilirse bu listeye eklenmelidir.

## Bağımlılık denetimi

- Dependabot (`frogkit_*` dahil).
- `frogkit_packages` workflow'undaki yön koruması: upstream `packages/dart_frog*/pubspec.yaml` dosyaları `frogkit_*` paketlerine bağımlı olamaz.
- Mevcut `license_check` workflow'u (kök workspace'i çözer).
- S0 kapsamında güvenlik açığı taraması yoktur.
