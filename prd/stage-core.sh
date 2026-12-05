#!/usr/bin/env bash
# ============================================================================
# SIAL PRODUCAO (portaltll.jucesp.sp.gov.br) — staging do Supabase self-hosted.
# Gera os segredos internos NA VM, escreve .env e kong.yml. NAO imprime segredo.
# A senha do Postgres externo vem da variavel de ambiente PGPASS.
#
#   read -rsp 'Senha do banco: ' PGPASS; export PGPASS; echo
#   bash prd/stage-core.sh
# ============================================================================
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO"

: "${PGPASS:?Defina PGPASS com a senha do Postgres externo. Ex: read -rsp 'Senha: ' PGPASS; export PGPASS; echo}"

DOMINIO="${DOMINIO:-portaltll.jucesp.sp.gov.br}"
PG_HOST="${PG_HOST:-10.159.0.72}"
PG_PORT="${PG_PORT:-5432}"
PG_DB="${PG_DB:-postgres}"

# ── Geradores de JWT HS256 (identicos aos do install.sh / generate-keys.mjs) ──
b64url() { openssl enc -base64 -A | tr '+/' '-_' | tr -d '='; }
gen_jwt() {
  local secret="$1" role="$2" now exp h p s
  now="$(date +%s)"; exp="$((now + 315360000))"   # 10 anos
  h="$(printf '%s' '{"alg":"HS256","typ":"JWT"}' | b64url)"
  p="$(printf '{"role":"%s","iss":"supabase","iat":%s,"exp":%s}' "$role" "$now" "$exp" | b64url)"
  s="$(printf '%s.%s' "$h" "$p" | openssl dgst -sha256 -hmac "$secret" -binary | b64url)"
  printf '%s.%s.%s' "$h" "$p" "$s"
}

# ── Segredos internos (so vivem no .env da VM) ──
JWT_SECRET="$(openssl rand -base64 48 | tr -d '\n')"
ANON_KEY="$(gen_jwt "$JWT_SECRET" anon)"
SERVICE_ROLE_KEY="$(gen_jwt "$JWT_SECRET" service_role)"
SECRET_KEY_BASE="$(openssl rand -base64 48 | tr -d '\n')"
DEPLOY_KEY="$(openssl rand -hex 32)"

# ── .env (contrato exato do docker-compose.yml do repo) ──
umask 077
cat > .env <<ENV
# Supabase Self-Hosted — SIAL PRODUCAO (portaltll) — gerado por prd/stage-core.sh
# Segredos gerados na VM. NAO COMMITAR (ja esta no .gitignore).

# PostgreSQL externo (VM banco hc36100210001)
POSTGRES_HOST=${PG_HOST}
POSTGRES_PORT=${PG_PORT}
POSTGRES_DB=${PG_DB}
POSTGRES_PASSWORD=${PGPASS}

# JWT
JWT_SECRET=${JWT_SECRET}
JWT_EXPIRY=3600
ANON_KEY=${ANON_KEY}
SERVICE_ROLE_KEY=${SERVICE_ROLE_KEY}

# URLs
API_EXTERNAL_URL=https://${DOMINIO}/api
SITE_URL=https://${DOMINIO}
ADDITIONAL_REDIRECT_URLS=

# Auth
DISABLE_SIGNUP=false
ENABLE_EMAIL_AUTOCONFIRM=true

# SMTP (integracao — preencher ao clonar de HML)
SMTP_HOST=
SMTP_PORT=587
SMTP_USER=
SMTP_PASS=
SMTP_SENDER=noreply@${DOMINIO}

# Studio
STUDIO_ORG_NAME=JUCESP
STUDIO_PROJECT_NAME=SIAL Producao

# Realtime
SECRET_KEY_BASE=${SECRET_KEY_BASE}

# Storage
STORAGE_FILE_SIZE_LIMIT=52428800
STORAGE_REGION=us-east-1

# PostgREST
PGRST_DB_SCHEMAS=public,storage,graphql_public

# Nginx
NGINX_HTTP_PORT=80
NGINX_HTTPS_PORT=443

# Edge Functions
VERIFY_JWT=false

# Deploy Service
DEPLOY_KEY=${DEPLOY_KEY}
PROD_DEPLOYER_URL=https://${DOMINIO}/api/deploy
PROD_DEPLOYER_API_KEY=${DEPLOY_KEY}

# ===== INTEGRACOES (vazias por ora; clonar de HML numa etapa posterior) =====
GOVBR_CLIENT_ID=
GOVBR_CLIENT_SECRET=
GOVBR_ENVIRONMENT=
GOVBR_ALLOWED_REDIRECT_URIS=
CEP_API_BASE=
CEP_TOKEN_URL=
CEP_SCOPE=
CEP_CLIENT_ID=
CEP_CLIENT_SECRET=
# ITI_* / GRAPH_* (e-mail M365) / SEFAZ_DARE_* entram junto na etapa de integracoes
ENV

# ── kong.yml a partir do modelo canonico (storage SEM key-auth), chaves substituidas ──
KONG_DEST="volumes/kong/kong.yml"
[ -f "$KONG_DEST" ] && cp -p "$KONG_DEST" "${KONG_DEST}.bak-$(date +%Y%m%d%H%M%S)"
sed -e "s|\${SUPABASE_ANON_KEY}|${ANON_KEY}|g" \
    -e "s|\${SUPABASE_SERVICE_KEY}|${SERVICE_ROLE_KEY}|g" \
    prd/kong.model.yml > "$KONG_DEST"
if grep -q '\${SUPABASE_' "$KONG_DEST"; then
  echo "ERRO: sobrou placeholder \${SUPABASE_...} no kong.yml gerado" >&2; exit 1
fi

# ── nginx.conf (dominio PRD, cert em /etc/nginx/ssl, roteamento /api/ igual HML) ──
mkdir -p volumes/nginx
[ -f volumes/nginx/nginx.conf ] && cp -p volumes/nginx/nginx.conf "volumes/nginx/nginx.conf.bak-$(date +%Y%m%d%H%M%S)"
cp prd/nginx.conf volumes/nginx/nginx.conf

echo "STAGE_CORE_OK"
echo "  .env       -> escrito (modo 600; POSTGRES_PASSWORD via PGPASS; integracoes vazias)"
echo "  kong.yml   -> gerado do modelo (storage-v1 sem key-auth; chaves substituidas)"
echo "  nginx.conf -> instalado (dominio portaltll; cert esperado em cert/fullchain.crt + cert/server.key)"
echo "Nenhum segredo foi impresso. Proximo: PGPASS exportado + bash prd/init-db.sh"
