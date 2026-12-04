#!/usr/bin/env bash
# ============================================================================
# Sobe o CORE do Supabase (sem nginx — nginx/cert/app vem na Fase B).
# O container 'db' embarcado sobe so para satisfazer o healthcheck do compose;
# os servicos conectam no Postgres EXTERNO (POSTGRES_HOST do .env). Depois paramos o db.
# ============================================================================
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO"

CORE="db kong auth rest realtime storage meta studio functions deploy-service"

echo "== build do deploy-service =="
docker compose build deploy-service 2>&1 | tail -8

echo "== pull das imagens =="
docker compose pull db kong auth rest realtime storage meta studio functions 2>&1 | tail -8 || true

echo "== up do core (sem nginx) =="
docker compose up -d $CORE

echo "== aguardando o Kong responder (ate ~90s) =="
for i in $(seq 1 30); do
  if curl -s -o /dev/null http://localhost:8000/ ; then echo "kong respondeu"; break; fi
  sleep 3
done

echo "== parando o db embarcado (usamos o externo) =="
docker compose stop db || true

ANON="$(grep '^ANON_KEY=' .env | cut -d= -f2-)"
echo "== status =="
docker compose ps
echo "== healthchecks (localhost) =="
printf 'kong /         : '; curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8000/ || true
printf 'auth /health   : '; curl -s -H "apikey: ${ANON}" http://localhost:8000/auth/v1/health || true; echo
printf 'rest /         : '; curl -s -o /dev/null -w '%{http_code}\n' -H "apikey: ${ANON}" http://localhost:8000/rest/v1/ || true
printf 'storage /status: '; curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8000/storage/v1/status || true
echo "UP_CORE_DONE — esperado: kong 200, auth {date/...}, rest 200, storage 200"
echo "Se algum servico ficou Restarting, veja: docker compose logs --tail=40 <servico>"
