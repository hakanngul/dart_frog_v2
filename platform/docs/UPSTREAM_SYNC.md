# Upstream Senkronizasyonu

Bu fork, `dart-frog-dev/dart_frog` projesini temel alir (ADR-008). Bu belge upstream degisikliklerinin nasil alinacagini ve fork'a ozgu kurallari tanimlar.

## Upstream remote

```
https://github.com/dart-frog-dev/dart_frog.git
```

## Siklik

- Her sprint basinda.
- Upstream yeni bir surum yayinladiginda.

## Branch politikasi

- `main`: duzenli upstream merge'leri ve PR ile gelen fork calismasi. `development` branch'inden `main`'e gecis yalnizca sahibinin onayiyla yapilir.
- `development`: entegrasyon branch'i. Tum is once buraya iner.
- `feat/*` ve `sef/*`: ozellik calismasi; PR ile `development`'a birlesir.
- `sync/upstream-YYYYMMDD`: upstream senkronizasyon branch'leri.
- `main` uzerinde rebase veya force-push yapilmaz.

## Senkronizasyon adimlari

1. `upstream` remote'unu bir kez ekle: `git remote add upstream https://github.com/dart-frog-dev/dart_frog.git`
2. `git fetch upstream`
3. Drift kontrolu: `git diff --stat upstream/main -- packages/dart_frog* .github`
4. `main`'den `sync/upstream-YYYYMMDD` branch'i ac.
5. `git merge upstream/main` (merge kullan, rebase yapma).
6. Cakismalari coz (asagidaki politikaya gore).
7. Kontrolleri calistir: upstream paket workflow'lari, `frogkit_packages` ve `upstream_compat` (upstream testleri degistirilmeden calisir).
8. `main`'e merge commit ile PR ac; sahibinin onayiyla birlestir.

## Cakisma politikasi

- Upstream yollarinda (`packages/dart_frog*`, upstream workflow'lari) upstream kazanir; istisna asagidaki "fork tarafindan degistirilen upstream dosyalari" listesidir.
- Cekirdekte (`packages/dart_frog*`) yapilacak her degisiklik bir ADR referansi ve test gerektirir (ADR-008).
- `platform/` ve `packages/frogkit_*` yalnizca fork'a aittir; upstream'de karsiligi yoktur.

## Fork tarafindan degistirilen upstream dosyalari

`platform/` ve `packages/frogkit_*` disinda fork'un degistirdigi dosyalar:

| Dosya | Neden |
|---|---|
| `.github/cspell.json` | `platform/**` ve `docs/specs/**` yollari yazim denetiminden haric; `frogkit` kelimesi eklendi. |
| `.github/dependabot.yaml` | `/packages/frogkit_*` pub dizinleri eklendi. |

Yeni bir upstream dosyasi degistirilirse bu listeye eklenmelidir.

## Bagimlilik denetimi

- Dependabot (`frogkit_*` dahil).
- `frogkit_packages` workflow'undaki yon korumasi: upstream `packages/dart_frog*/pubspec.yaml` dosyalari `frogkit_*` paketlerine bagimli olamaz.
- Mevcut `license_check` workflow'u (kok workspace'i cozer).
- S0 kapsaminda guvenlik acigi taramasi yoktur.
