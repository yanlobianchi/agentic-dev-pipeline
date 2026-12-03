# ASD-STE100 rules applied to Portuguese

The same nine rules of `SKILL.md`, with the adjustments Portuguese needs.

1. **Frase curta.** Passo ou instrução: até 20 palavras. Descrição: até 25.
   Um nome técnico entre crases conta como uma palavra.
2. **Um assunto por frase.** Duas ações viram duas frases ou dois itens. Três
   ou mais itens paralelos viram lista.
3. **Parágrafo de até 6 frases**, sobre um assunto só.
4. **Voz ativa, com sujeito.** Quem faz a ação abre a frase: "O `RetryJob`
   altera a linha." Evite a voz passiva sintética ("foi identificado que",
   "realizou-se").
5. **Um termo por coisa.** Escolha um nome para cada objeto e repita o mesmo
   nome no texto todo. Se o código usa outro nome, apresente uma vez:
   "lote (`billing file`)".
6. **Cada fato uma vez.** Dado, id, nome ou causa aparece numa seção só.
7. **Palavra comum e verbo direto.** "usar", "fazer", "corrigir", "validar"
   (não "realizar a correção", "efetuar a validação"). Tempo simples:
   presente, pretérito perfeito ou futuro.
8. **Imperativo no passo; condição e aviso antes da ação.** "Se a fila parar,
   reinicie o consumidor."
9. **Nome técnico intacto.** Classe, método, tabela, status e flag vão como
   no código, entre crases.

| Antes | Depois |
|---|---|
| Foi identificado que, durante a importação, o serviço acaba realizando a gravação duplicada dos itens quando o Redis responde com timeout, o que faz com que o lote fique com valor maior. | Quando o Redis responde com timeout, a importação grava os itens duas vezes. O valor do lote fica maior que o real. |
| A fila de reprocessamento de importações está sendo consumida pelo pod. | O pod consome a fila que reprocessa as importações. |
