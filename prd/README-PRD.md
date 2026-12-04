# PRD — Supabase self-hosted (portaltll.jucesp.sp.gov.br)

Pacote de instalação do Supabase em PRODUÇÃO na VM de app (`hc36100210002` / `10.159.0.50`),
conectando no Postgres externo (`hc36100210001` / `10.159.0.72`).

## Fase A — Supabase core (sem nginx/app ainda)

Rodar na VM, dentro de `/root/supabase-selfhosted`, nesta ordem:

```bash
# 0. pegar este pacote
git fetch origin
git checkout prd-portaltll

# 1. senha do banco na memória (NÃO vai pra arquivo versionado; digite, não cole no chat)
read -rsp 'Senha do banco: ' PGPASS; export PGPASS; echo

# 2. gerar segredos + .env + kong.yml
bash prd/stage-core.sh

# 3. inicializar o Postgres externo (roles/schemas/extensions) — idempotente
bash prd/init-db.sh

# 4. subir o core e checar saúde
bash prd/up-core.sh
```

Esperado no fim: `kong 200`, `auth` respondendo, `rest 200`, `storage 200`, e `docker compose ps`
com os serviços `Up` (menos `db`, que paramos de propósito).

## Depois (Fase B, próximos passos — não nesta rodada)

- `nginx.conf` real do HML (roteamento `/api/` + app) + certificado em `cert/`.
- Clonar o app SIAL, buildar com env de produção, subir (porta 3001) e rotear no nginx.
- Migrations (`supabaseself db push`) + deploy das Edge Functions.
- Clonar as credenciais de integração (GOVBR/ITI/e-mail) do HML.

> Segurança: os segredos (`.env`, `kong.yml` com chaves, `cert/`) só existem na VM e estão no
> `.gitignore`. A senha do banco é digitada na VM (passo 1), nunca commitada nem colada no chat.
