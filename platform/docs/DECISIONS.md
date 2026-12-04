# Architecture Decision Records — Initial Set

Bu kararlar öneridir; Sprint 0'da spike/benchmark ve ekip incelemesiyle kabul edilmeli.

## ADR-001 — Core minimal kalır

**Karar:** ORM, Auth provider'ları, queue, cache ve telemetry çekirdeğe zorunlu bağımlılık olarak eklenmez. Ayrı paketler olarak dağıtılır.

**Gerekçe:** Minimal kullanım senaryoları ağır bağımlılık taşımaz; platform yetenekleri opt-in olur.

## ADR-002 — Database SPI + adapter modeli

**Karar:** `frogkit_db_core` ortak SPI sağlar; PostgreSQL, MySQL/MariaDB ve SQLite bağımsız adapter'lardır.

**Gerekçe:** Dialect ve driver özellikleri farklıdır. Ortak API yalnızca anlamlı ortak davranışları kapsar.

## ADR-003 — ORM sıfırdan yazılmadan önce değerlendirilir

**Karar:** Dox ORM/Migration ve diğer olgun Dart çözümleri teknik spike ile incelenir. Kendi ORM yalnızca gereksinimler karşılanmıyorsa geliştirilir.

**Gerekçe:** ORM geliştirmek yüksek bakım, query planner/dialect ve migration maliyeti taşır.

## ADR-004 — Supabase Auth bir doğrulayıcı entegrasyonudur

**Karar:** `frogkit_auth_supabase`, Supabase Auth'ın token/claim/JWKS doğrulamasını yapar; kullanıcı kayıt/giriş akışının sahibi olmaz.

**Gerekçe:** Kimlik sağlayıcı sorumlulukları ayrıştırılır; token doğrulama ve business authorization netleşir.

## ADR-005 — Contract-first client generation

**Karar:** Dart istemcisi açık DTO/endpoint metadata veya contract tanımından üretilir. Runtime handler introspection temel yöntem olmayacak.

**Gerekçe:** Güvenilir, deterministik ve geriye uyumlu API üretimi.

## ADR-006 — Job delivery at-least-once

**Karar:** İlk sürüm queue semantiği at-least-once; handler idempotency zorunluluğu dokümante edilir.

**Gerekçe:** Dağıtık sistemlerde exactly-once iddiası yanıltıcıdır; retry/lease modelinin test edilmesi daha uygulanabilir.

## ADR-007 — Namespace ve yayınlama

**Karar:** Upstream ile aynı isimli paketleri Pub.dev üzerinde çakışacak şekilde yayınlamak yerine `frogkit_*` çalışma namespace'i kullanılır.

**Gerekçe:** Fork paketlerinin isim/sürüm/yayın sahipliği ayrışır. Nihai isimler Sprint 0'da kontrol edilir.

## ADR-008 — Sürümleme ve upstream

**Karar:** Upstream senkronizasyonu düzenli yapılır; fork özellikleri ayrı paketlerde tutulur. Core değişiklikleri yalnızca gerekli ve testli olduğunda yapılır.

**Gerekçe:** Upstream merge maliyeti azaltılır.
