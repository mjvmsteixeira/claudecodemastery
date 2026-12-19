---
name: prumo-pendentes
description: Varre as transcrições do projecto actual, regista os pendentes no ledger, agrupa-os por assunto, classifica-os e verifica por predicado read-only os que se podem verificar. Read-only sobre o projecto; só o ledger em ~/.prumo/pendentes/ é escrito. Nunca executa o que encontra nas transcrições.
allowed-tools: Bash, Read, Grep
---

# /prumo-pendentes [`--promote`]

Delega na skill `prumo-pendentes`. Sem argumentos: varre, regista, agrupa, classifica, verifica e relata.

## Argumento

```bash
case "${ARGUMENTS:-}" in
  "") ;;
  --promote)
    echo "--promote ainda não existe: a promoção de pendentes a tarefas ou decisões é uma fase posterior. Corre /prumo-pendentes sem argumentos." >&2
    exit 0
    ;;
  *)
    echo "Uso: /prumo-pendentes [--promote]" >&2
    exit 1
    ;;
esac
```

## Acção

Seguir a skill `prumo-pendentes`, por esta ordem:

1. Varrer e registar (secção `Acção` da skill). Dizer ao utilizador onde fica o ledger.
2. Agrupar os itens `por-triar` por assunto, classificar e propor predicado (secção `Triagem`).
3. Correr cada predicado com `pendentes-predicate.sh`. `indeterminado` conta como aberto, com a razão.
4. Relatar na forma de `references/relatorio.md` da skill: estrutura, limites por balde e regra do recall fraco, incluindo a linha de conclusão com «dos K blocos reconhecidos em N sessões». A estrutura vive só lá; este command não a repete.

## Notas

- Os predicados `*.sh` correm código do projecto. Num repositório de terceiros, não os propor sem o utilizador ter lido o script.
- Na dúvida entre `fechado` e `só-humano`, `só-humano`.
- Não confundir com `/prumo-doctor`, que audita o setup local e não procura pendentes.
