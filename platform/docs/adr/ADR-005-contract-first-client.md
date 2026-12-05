# ADR-005 — Contract-first client generation

## Status

Proposed

## Context

Güvenilir, deterministik ve geriye uyumlu API ve istemci üretimi gerekir. `DEPENDENCIES.md` riski: codegen kapsamının belirsizliği kırılgan client üretir. `ARCHITECTURE.md`: codegen girdisi açık metadata/annotation olmalı; handler return type introspection varsayılmamalıdır.

## Decision

Dart istemcisi açık DTO/endpoint metadata veya contract tanımından üretilir. Runtime handler introspection temel yöntem olmayacaktır.

## Consequences

- OpenAPI 3.1 ve Dart client aynı contract modelinden üretilir (`frogkit_contracts`, `frogkit_openapi`, `frogkit_client_generator`).
- Endpoint tanımı method, path, request/response DTO, status code, auth policy ve error schema içerir.
- Generator deterministik olmalı; OpenAPI validator ve E2E testleri gerekir.

## Open questions

- Contract tanımı annotation mı, ayrı bir model mi olacak? Karar ilgili sprint'te verilecek.
- Contract'ın upstream `dart_frog` route yapısıyla ilişkisi netleşmeli.

## Review record

- Karar (Accepted / Rejected / Superseded):
- Tarih:
- Gerekçe:
