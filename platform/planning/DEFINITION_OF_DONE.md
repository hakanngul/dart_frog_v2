# Definition of Done (DoD)

Bir issue yalnızca kod yazıldığı için tamamlanmış sayılmaz. Aşağıdaki maddeler ilgili iş için uygulanmalıdır.

## Her paket / özellik

- [ ] Amaç, kapsam ve public API açıklanmış.
- [ ] Dart format ve analyzer temiz.
- [ ] Unit testler eklendi; kritik dallar kapsandı.
- [ ] Uygunsa integration/E2E test eklendi.
- [ ] Hata durumları ve kaynak yaşam döngüsü test edildi.
- [ ] API/ABI uyumluluğu ve breaking change etkisi değerlendirildi.
- [ ] README, örnek kullanım ve CHANGELOG güncellendi.
- [ ] Lisans ve doğrudan/transitive bağımlılıklar gözden geçirildi.
- [ ] CI tüm kalite kapılarından geçti.
- [ ] En az bir reviewer onayı alındı.

## Database özellikleri

- [ ] Parameter binding kullanılıyor; SQL string interpolation ile user input birleştirilmiyor.
- [ ] Connection/transaction kapatma ve hata senaryoları testli.
- [ ] Adapter capability farkları belgeli.
- [ ] Desteklenen her DB için integration test var.
- [ ] Migration checksum, ordering ve failure behavior testli.

## Authentication özellikleri

- [ ] Token/secret loglanmıyor.
- [ ] Expired, malformed, wrong issuer/audience/signature ve key rotation testleri var.
- [ ] Cookie kullanılıyorsa Secure, HttpOnly, SameSite ve CSRF etkileri ele alındı.
- [ ] Authentication ve authorization ayrımı korunuyor.

## Code generation

- [ ] Aynı input aynı generated output üretir.
- [ ] Golden tests mevcut.
- [ ] Generated code analyzer'dan geçer.
- [ ] Breaking schema değişikliklerinin istemci etkisi belgeli.

## Jobs / Operations

- [ ] Retry ve duplicate execution davranışı tanımlı.
- [ ] Idempotency ve at-least-once semantiği belgeli.
- [ ] Graceful shutdown ve kaynak temizliği testli.
- [ ] Metrics/traces içinde hassas veri maskelenmiş.
