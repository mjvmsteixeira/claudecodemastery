# Relatório de pendentes

Como o resultado da triagem é apresentado a quem lê. O formato é fixo: a fase seguinte (comparação com a corrida anterior) reutiliza-o tal como está. A origem dos veredictos, os predicados e os `meaning` estão em `verificacao.md`; os padrões de detecção em `deteccao.md`.

## Estrutura

1. **Conclusão numa linha:** quantos abertos, quantos fecharam desde a corrida anterior, e o pior.
2. **Abertos:** verificados e ainda a existir, mais os `indeterminado`.
3. **Resolvidos:** com a prova ao lado.
4. **Só humanos:** sem predicado possível, com a pergunta que os fecharia.
5. **Uma acção seguinte** concreta, executável em menos de dois minutos.

Máximo 5 itens por balde no corpo, ordenados por consequência (o que custa mais se ficar esquecido vem primeiro). O que passar dos 5 fica no ledger e é nomeado por contagem («mais 4 abertos no ledger»), nunca listado.

Sem corrida anterior, a conclusão omite «fecharam desde a última» em vez de dizer zero.

## Abertos

Um item por linha: o assunto, a origem (data da sessão) e o que o mantém aberto.

- `aberto`: o predicado mediu o estado e o desfecho ainda não aconteceu.
- `indeterminado`: entra aqui, marcado **não verificável agora**, com a razão (prazo esgotado, comando em falta, permissão negada, serviço que devolveu 404). Nunca em Resolvidos, nem com ressalva.

Exemplo:

> - Ficheiro com o token de inicialização do cofre ainda em disco (sessão de 6 de Abril). `test -e` encontrou-o.
> - Serviço de embeddings: **não verificável agora** (o `curl` esgotou o prazo). Conta como aberto.

## Resolvidos

Um item só aqui entra com predicado, veredicto `fechado` e `confiança` alta. A prova vai na mesma linha: o comando que correu e o que ele mediu.

> - Erro de validação do plugin X: `./scripts/validate.sh --plugin X` sai com 0 erros.
> - Serviço local a responder: `curl -sf -m 3 http://127.0.0.1:<porta>/api/tags` devolveu resposta.

Um resolvido sem prova ao lado não se escreve. O veredicto vale para o momento da corrida: um item que a corrida anterior deu como aberto e esta dá como resolvido é o caso para o qual o relatório existe (o serviço que entretanto subiu). Dizê-lo: «já não está aberto desde a corrida de <data>».

## Só humanos

Cada item é nomeado, nunca contado em bloco, e acompanha-o a pergunta que o fecharia, escrita de forma a poder responder-se numa frase.

> - Qual embedder fica como padrão? (decisão, sem rasto verificável)
> - O token que apareceu no histórico foi rodado no fornecedor? (estado fora da máquina)

Um item sem predicado **nunca** aparece em Resolvidos.

## Recall fraco: «não encontrei» não é «não existe»

O detector foi calibrado contra um estilo de fecho de turno estável (listas de «o que fica em aberto» no fim das respostas). Noutro projecto, com outro estilo de escrita, o recall cai. Um zero confiante seria uma verificação a validar a condição errada: dizia «nada pendente» quando o detector só não reconheceu a linguagem.

**Regra:** quando o projecto tem muitas sessões e o scan devolve poucos blocos ou nenhum, o relatório não afirma que não há pendentes. Afirma que o detector não reconheceu o estilo do projecto, com os números ao lado, e propõe alargar os padrões.

Limiar prático: mais de 20 sessões e menos de 1 bloco por 10 sessões. É uma ordem de grandeza, não um corte exacto; perante a dúvida, usa-se a formulação do recall fraco.

Formulação:

> O detector não reconheceu o estilo de escrita deste projecto: 42 sessões, 1 380 mensagens, 3 blocos. Isto não significa que não haja pendentes. Os padrões actuais foram calibrados noutro estilo. Próximo passo: alargar os padrões em `deteccao.md` e voltar a varrer.

Os três números (sessões, mensagens, blocos) vão sempre. Distinguir os dois casos pelos números, não pelo tom:

| Sessões | Blocos | O relatório diz |
|---|---|---|
| poucas (menos de 20) | 0 | «Sem blocos nestas N sessões.» É uma observação sobre o scan; amostra pequena, mas não alarma. |
| muitas | poucos ou 0 | Recall fraco, com a formulação acima. Nunca «sem pendentes». |
| muitas | proporcionais | Relatório normal. |

Mesmo no relatório normal, os blocos são o que o detector reconheceu, não o inventário completo do que ficou em aberto.

## Conclusão: exemplos

> 4 abertos (1 não verificável agora), 2 resolvidos desde a última corrida. O pior: um ficheiro com credenciais ainda em disco.

> 0 blocos em 42 sessões: o detector não reconheceu o estilo deste projecto. Isto não significa que não haja pendentes.
