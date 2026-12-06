# CLAUDE.md

Guidance para Claude Code ao trabalhar neste repositório.

## O que é este repositório

Um **marketplace privado de plugins Claude Code** (`prumo`), não uma aplicação. Ships **cinco** plugins: quatro escritos em Markdown + Bash e o `prumo-guard`, que é um **mod** (function hooks em TypeScript, carregado pelo Claude Code sem compilar). Nos quatro não há compilador, test runner nem manifest de dependências. "Build" = zipar um directório num `.plugin`; "correr" = instalar no Claude Code e exercitar commands/skills/hooks.

```
.claude-plugin/marketplace.json   ← declaração do marketplace (lista os plugins)
base/     ← prumo-base   · foundacional (instalar PRIMEIRO)
secops/   ← prumo-secops · SecOps SaaS (recomenda prumo-base)
devkit/   ← prumo-devkit · toolkit de auditoria (recomenda prumo-base)
design/   ← prumo-design · orquestrador de design (standalone)
guard/    ← prumo-guard  · mod de guardrails (recomenda prumo-base e prumo-secops)
```

## Relações entre plugins

**`prumo-base`** é foundacional: libs partilhadas em `lib/` (`prumo-common.sh` — mode/scope/log/backup/fail-or-warn; `vault-env.sh` — função `V()` para Vault nativo ou Docker), vault-toolkit (5 `/vault-*` + bootstraps), setup/diagnóstico (`/prumo-onboard`, `/prumo-doctor`, `/prumo-mode`, `/prumo-smoke`, `/prumo-style`, `/prumo-upgrade`, `/prumo-context-pack`) e hooks SessionStart (auto-unseal) + PreToolUse (audit-guard).

**`prumo-secops`** recomenda prumo-base (soft). `secops/hooks/_lib.sh` procura `*/prumo-base/*/lib/prumo-common.sh` no cache; sem ele usa stubs fail-closed em prod. 6 agents `prumo-*-01`, 10 commands, 6 skills, cadeia PreToolUse/PostToolUse/Stop.

**`prumo-devkit`** recomenda prumo-base (soft) — só `/ngrok-expose` o consome (authtoken via Vault). Audits read-only por defeito; apply opt-in com gates.

**`prumo-guard`** é um mod (`guard/hooks/hooks.json` → `modules`), não um plugin de hooks bash. Valida-se com `claude plugin validate guard`, testa-se com `claude plugin test guard` e `bash guard/smoke.sh`. Usa os hooks do base e do secops como classificadores (approval-gate 0.11.0, `vault-read-field.sh` do base 0.14.0). O validador impõe: um só `session.start` sem matcher e um só hook sem matcher por evento (despachante em `observers.ts`), nomes de evento literais, átomos declarados em cada ficheiro que os usa. API de mods em early access; detalhe em `guard/README.md`.

**`prumo-design`** é standalone quanto a outros plugins prumo, salvo o extract ao vivo, que usa o `chrome-live` do `prumo-devkit` como dependência opcional (soft); depende da stack nativa de design do Claude (frontend-design + Artifact + design-sync).

## Dois CLAUDE.md de runtime — não confundir com este

`secops/CLAUDE.md` e `devkit/CLAUDE.md` são conteúdo *shipped dentro dos plugins* (contexto de runtime para quem os usa). Editar como conteúdo de plugin, não como guidance do repo.

### Identidade da organização — parametrizar, nunca renomear

O `secops/CLAUDE.md` descreve o ambiente de produção de uma organização concreta. Duas regras que **parecem a mesma e não são**:

- **Nunca renomear objectos reais.** Os AppRoles e policies `wire-*` existem no Vault de produção. Trocar o nome no plugin sem o trocar no Vault faz o hook pedir uma role inexistente — e em `prod` os hooks de Vault são fail-closed, portanto não degrada, **bloqueia**. O mesmo vale para hosts, nomes de produto e referências documentais: são o domínio real de alguém.
- **Nunca hardcoded.** O plugin destina-se a mais do que uma organização. A identidade — prefixo, produtos, hosts, referência do registo de controlos — é **configuração da instalação**, não conteúdo de plugin.

A forma de cumprir as duas ao mesmo tempo é **parametrizar**: `prumo_org()` na `prumo-common.sh` lê `~/.prumo/org.json` (com override por `PRUMO_ORG_*`), e o conteúdo do plugin refere-se ao valor, nunca ao literal. A instalação actual continua a resolver para `wire` e nada no Vault muda.

Precedente já existente no plugin: `PRUMO_WAZUH_HOST`, `PRUMO_RAILS_DEPLOY_BASE`, `FORTIGATE_HOST`.

**O que não fazer:** um `sed` global sobre o repositório. São ~876 ocorrências em 70 ficheiros com quatro naturezas misturadas; um replace cego acerta nos exemplos e parte os objectos reais. Migrar por camadas, com os AppRoles em último — ver `BACKLOG.md` B6.

## Convenções

- **Modo operacional** (`PRUMO_OPERATING_MODE` ou `~/.prumo/mode`; default `prod`): `prod` fail-closed (`exit 2`), `dev` warn-only, `lab` bypass (requer `~/.prumo/lab-mode`). Gerir com `/prumo-mode`.
- **Exceções fail-closed** (`FAILCLOSED_EXEMPT` no `validate.sh`): `pre-tool-approval-gate.sh` (negação humana), `pre-tool-self-guard.sh` (protege os ficheiros que definem o modo — bloqueia em todos os modos) e `pre-tool-secret-read.sh` (bloqueia em prod e dev, bypass registado em lab).
- Hooks devem bloquear via `prumo_fail_or_warn`/`prumo_require` (respeitam o modo), excepto negação humana explícita no approval-gate (fail-closed intencional).
- **Fail-closed com allowlist de diagnóstico** no `pre-tool-vault-ttl.sh` — preservar sempre (remover cria diagnose-deadlock).
- **Vault é o broker de credenciais** — nunca introduzir segredos estáticos ou `.env` em conteúdo de plugin.
- **`recommends` é convenção nossa** — o Claude Code não a consome; os hooks `check-recommends.sh` lêem-na manualmente.
- Hooks novos: `chmod +x hooks/*.sh`.

## Package & validação

```bash
./scripts/package.sh <plugin|all>   # → /tmp/<nome>.plugin
./scripts/validate.sh               # checks estáticos; correr antes de release
```

## .gitignore em whitelist-mode

Ignora tudo (`/*`) e re-inclui só o whitelisted. **Ficheiro novo na raiz não é trackado** sem entrada `!`. `docs/` fica intencionalmente fora do git (specs/planos locais), com uma excepção: `docs/decisions/`.

## Registo de decisões

**O registo de decisões deste repositório é `docs/decisions/`** (índice em `docs/decisions/README.md`), versionado. É aí que se procura «o que ficou decidido» e é aí que se regista uma decisão nova. O repositório é público: o que lá entra não identifica a organização de nenhuma instalação.

## Naming

`marketplace.json` é a source of truth: marketplace `prumo`, plugins `prumo-base`, `prumo-secops`, `prumo-devkit`, `prumo-design`, `prumo-guard`. Install: `/plugin install prumo-<x>@prumo`. Rebranding wire→prumo em 2026-07-06 (ver CHANGELOG.md).
