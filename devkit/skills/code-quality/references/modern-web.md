# Modern web (legacy-scan do Modern Web Guidance)

Referência carregada pela skill `code-quality` quando o scope inclui `modern-web`. Dependência
**soft** do [Modern Web Guidance](https://github.com/GoogleChrome/modern-web-guidance-src)
(Apache-2.0), usado só em modo leitura. Esse repositório é a fonte da CLI npm `modern-web-guidance`
que o wrapper corre; o `GoogleChrome/modern-web-guidance` citado no README do `prumo-design` é o
marketplace do plugin/skill para o Claude Code.

## Quando se aplica

Só em projectos com frontend (passo 1 da skill). Projecto só de backend, CLI ou infra: o scope
não se aplica, o relatório diz "modern-web: não aplicável (sem frontend)" e nada corre.

## Correr o scan

```bash
W="${CLAUDE_PLUGIN_ROOT:-}/skills/code-quality/scripts/mwg-legacy-scan.sh"
[ -f "$W" ] || W="$(find ~/.claude/plugins/cache -path '*/prumo-devkit/*/skills/code-quality/scripts/mwg-legacy-scan.sh' 2>/dev/null | sort -V | tail -1)"
bash "${W:-mwg-legacy-scan.sh-não-encontrado}" <raiz-do-frontend>
```

Wrapper não encontrado, ou qualquer exit diferente de 0/2, conta como exit 3. O wrapper corre
só `legacy-scan <path> --json` da CLI `modern-web-guidance@1.0.3` (versão fixada). Nunca correr o
fluxo "Modernize" da skill do Modern Web Guidance nem editar ficheiros: `code-quality` é read-only.

- exit 0: JSON do scan.
- exit 2: caminho inexistente; dizê-lo e seguir sem o scope.
- exit 3 (sem npx, sem rede, saída que não é JSON do scan): seguir sem o scope e dizê-lo no
  relatório ("modern-web-guidance não disponível: <razão>"). Nunca "sem padrões legados".

## Forma do JSON

`{targetDir, totalFindings, guides[], activeRuleCount, activeGuideCount, scannedFileCount, note}`.
Cada `guides[]` tem `{guideId, count, retrieveCommand, rules[]}`; cada regra tem
`{ruleId, summary, verifierRubric: {keepWhen[], dropWhen[]}, count, findings[]}` e cada finding
`{file, line, message, lineContent}`. `totalFindings: 0` é um resultado válido (nada detectado
pelas regras do scan).

## Verificação keepWhen/dropWhen (obrigatória)

O scan é estático e por padrão de texto; a própria ferramenta pede verificação. Para cada
finding, ler o código à volta de `file:line` e aplicar a `verifierRubric` da regra:

- `keepWhen` cumprido e nenhum `dropWhen` aplicável: manter.
- Algum `dropWhen` aplicável (fallback deliberado, helper noutro ficheiro, vendor code,
  `node_modules`, código gerado, polyfill, alvo de browsers sem suporte): descartar.
- Dúvida real: manter com nota "a confirmar".

O relatório indica sempre "N findings do scan, M descartados na verificação, K mantidos".

## Relatório

- Secção própria "Modernização web", fora do score total.
- Severidade: info ou média. Nunca alta: é modernização, não defeito.
- Por finding mantido: `file:line`, regra (`ruleId`), o que substituir e o `retrieveCommand` do
  guia para quem quiser aplicar (a skill não aplica).
- Nota obrigatória: o `legacy-scan` cobre ~20% do catálogo de guias (só os que têm regras
  determinísticas); `0 findings` não significa que o frontend esteja moderno.
- O guia decide APIs e padrões de plataforma (ex.: `<dialog>` em vez de div), nunca cores nem
  tamanhos.
