# ADR-004 — Supabase Auth bir doğrulayıcı entegrasyonudur

## Status

Proposed

## Context

Kimlik sağlayıcı sorumlulukları ayrıştırılmalı; token doğrulama ve business authorization net olmalıdır. `ARCHITECTURE.md`: Supabase entegrasyonu kullanıcı girişini yönetmek yerine Supabase'in ürettiği token'ı doğrulamalıdır. `DEPENDENCIES.md` riski: JWT doğrulamasının eksik yapılması kritik güvenlik açığıdır.

## Decision

`frogkit_auth_supabase`, Supabase Auth'ın token/claim/JWKS doğrulamasını yapar; kullanıcı kayıt/giriş akışının sahibi olmaz.

## Consequences

- Paket ortak `AuthPrincipal` / `UserIdentity` sözleşmesine claim'leri eşler.
- Algoritma allowlist, issuer, audience, exp/nbf, signature ve JWKS key rotation testleri zorunludur.
- Authentication ve authorization ayrı paketlerde kalır (`frogkit_authorization`).

## Open questions

- Ortak principal sözleşmesinin alanları ve Supabase claim eşlemesi netleşmeli.
- JWKS önbellekleme ve key rotation politikası belirlenmeli.

## Review record

- Karar (Accepted / Rejected / Superseded):
- Tarih:
- Gerekçe:
