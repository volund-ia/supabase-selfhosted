#!/usr/bin/env bash
# ============================================================================
# Inicializa o Postgres externo (roles, schemas, extensions, grants, migrations)
# para o Supabase. Idempotente (IF NOT EXISTS). Senha via PGPASS.
# Usa a imagem postgres:16 como cliente psql (nao precisa instalar nada na VM).
# ============================================================================
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO"

: "${PGPASS:?Defina PGPASS com a senha do Postgres externo}"
PG_HOST="${PG_HOST:-10.159.0.72}"
PG_PORT="${PG_PORT:-5432}"
PG_DB="${PG_DB:-postgres}"
PG_USER="${PG_USER:-postgres}"

# Substituicao LITERAL do placeholder (perl: $ENV nao e reinterpretado como regex,
# entao senha com / & etc. nao quebra). pgjwt pode nao existir no Postgres vanilla;
# por isso ON_ERROR_STOP=0 — roles/schemas/grants continuam mesmo se pgjwt falhar.
export PGPASS
echo "== aplicando init-database.sql em ${PG_HOST}:${PG_PORT}/${PG_DB} (user ${PG_USER}) =="
perl -pe 's/\QTROQUE_PELA_SUA_SENHA\E/$ENV{PGPASS}/g' scripts/init-database.sql \
  | docker run --rm -i -e PGPASSWORD="$PGPASS" postgres:16 \
      psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d "$PG_DB" -v ON_ERROR_STOP=0 2>&1 \
  | tail -30

echo "== verificacao (roles / schemas / extensions) =="
docker run --rm -e PGPASSWORD="$PGPASS" postgres:16 \
  psql -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d "$PG_DB" -At -c \
  "select 'roles='||count(*) from pg_roles where rolname in
   ('anon','authenticated','authenticator','service_role','supabase_admin',
    'supabase_auth_admin','supabase_storage_admin','supabase_realtime_admin',
    'supabase_functions_admin','dashboard_user','supabase_read_only_user');
   select 'schemas='||string_agg(nspname,',') from pg_namespace where nspname in
   ('auth','storage','extensions','_realtime','graphql_public','supabase_functions','supabase_migrations');
   select 'extensions='||coalesce(string_agg(extname,','),'(nenhuma)') from pg_extension
   where extname in ('uuid-ossp','pgcrypto','pgjwt');"
echo "INIT_DB_DONE (confira roles=11 e os 7 schemas acima; pgjwt pode faltar e nao bloqueia)"
