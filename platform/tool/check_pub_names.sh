#!/usr/bin/env bash
# pub.dev isim kontrolü: her isim için "isim durum" satırı yazar.
# Kullanım: check_pub_names.sh [isim ...]   (argümansız: varsayılan liste)
# Durum: 404 -> free, 200 -> taken, diğer -> error
# Çıkış kodu: 0 hepsi kontrol edildi (free/taken), 1 en az bir error.
# Benzer isim araması (elle): https://pub.dev/packages?q=frogkit
set -u

DEFAULT_NAMES=(
  frogkit
  frogkit_db_core frogkit_db_postgres frogkit_db_mysql frogkit_db_sqlite
  frogkit_orm frogkit_migrations frogkit_orm_generator frogkit_db_frog
  frogkit_auth_jwt frogkit_auth_supabase frogkit_auth_oidc
  frogkit_auth_sessions frogkit_auth_password frogkit_authorization
  frogkit_contracts frogkit_validation frogkit_openapi frogkit_client_generator
  frogkit_jobs frogkit_jobs_postgres frogkit_jobs_redis frogkit_scheduler
  frogkit_cache frogkit_cache_redis frogkit_rate_limit
  frogkit_observability frogkit_health
)

if [[ "$#" -gt 0 ]]; then
  names=("$@")
else
  names=("${DEFAULT_NAMES[@]}")
fi

rc=0
for name in "${names[@]}"; do
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 \
    "https://pub.dev/api/packages/${name}") || code=000
  case "$code" in
    404) status=free ;;
    200) status=taken ;;
    *) status="error($code)"; rc=1 ;;
  esac
  echo "$name $status"
done
exit "$rc"
