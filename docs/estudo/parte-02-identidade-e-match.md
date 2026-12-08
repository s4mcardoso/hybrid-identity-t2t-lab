# Parte 2. Identidade: como origem e destino reconhecem a mesma pessoa

Anotações de revisão da sessão de estudo. Leia, feche o arquivo e tente responder as perguntas do fim sem olhar.

> **Status:** estudada. Ponto para revisar: reação a incidente (a ordem do que fazer num chamado grave).

## O conceito

Antes de mover qualquer dado, a ferramenta precisa saber: **"o João da origem é qual João do destino?"** Essa ligação é o **Match** (casamento). Sem ele, o ODM não sabe para onde levar a caixa, o OneDrive ou o Teams de ninguém.

**Analogia:** cadastro num hospital novo. Procurar pelo **nome** pode achar outro "João Silva". Procurar pelo **endereço** falha quando a pessoa se muda. O que nunca muda e nunca se repete é o **CPF**.

| Atributo | Na analogia | Força | Cuidado |
|---|---|---|---|
| `immutableId` | CPF | O mais forte: único e não muda | Grupo não tem |
| `mailNickname` | Apelido combinado dos dois lados | Bom | Precisa ser igual nos dois tenants |
| `mail` | Endereço de casa | Médio | Muda quando o domínio muda |
| `employeeId` | Matrícula do RH | Bom | Só se o RH mantém nos dois lados. Grupo não tem |
| `displayName` | Nome | O mais fraco | Repete e muda |

## A âncora (source anchor)

O Entra Connect liga cada objeto do AD a um objeto na nuvem, e essa ligação tem que durar mesmo se a pessoa trocar de nome, e-mail, UPN ou OU. Para isso ele usa um atributo que nunca muda: a **âncora**. Na nuvem, o valor dela aparece como `immutableId`.

**Analogia: placa x chassi.** A placa do carro pode mudar; o chassi é gravado na fábrica e nunca muda. Nome, e-mail e UPN são a placa. A âncora é o chassi.

**Qual atributo é a âncora** (escolhido na instalação de cada Entra Connect, e difícil de trocar depois):

| Âncora | Como funciona | Problema |
|---|---|---|
| `ms-DS-ConsistencyGuid` (padrão atual) | Na primeira sincronização, se estiver vazio, o Entra Connect copia nele o `objectGUID` e passa a usar esse valor | Nenhum: dá para copiar para outra floresta |
| `objectGUID` (instalações antigas) | Usa o ID interno do AD direto | Muda se o objeto for recriado ou movido para outra floresta, e a ligação quebra |

**Quem preenche o quê:**

| Atributo | Quem preenche | Quando |
|---|---|---|
| `objectGUID` | O próprio AD | Na criação do objeto. Nunca muda e ninguém consegue alterar |
| `ms-DS-ConsistencyGuid` | O Entra Connect (ou uma ferramenta de migração) | Nasce vazio e é preenchido depois |

Na primeira sincronização de um objeto:
- **atributo vazio:** o Entra Connect copia o `objectGUID` para o `ms-DS-ConsistencyGuid`, grava de volta no AD (a conta do conector precisa de permissão de escrita nele) e passa a usar esse valor;
- **atributo já preenchido:** ele usa o valor que está lá, sem mexer.

A diferença que importa: o `objectGUID` é travado; o `ms-DS-ConsistencyGuid` é gravável e pode ser copiado de um objeto para outro. Completando a analogia: o `objectGUID` é o número gravado no motor; o `ms-DS-ConsistencyGuid` é o chassi no documento. Se o carro trocar de motor, o documento continua com o chassi antigo e o Detran segue reconhecendo o carro.

**Mais sobre o `objectGUID`:** é o RG interno que o AD dá para cada objeto na criação. Número de 128 bits, único no mundo, que ninguém consegue escrever. Não muda se a pessoa trocar de nome, UPN, OU ou até de domínio dentro da mesma floresta. O AD usa ele para si mesmo (replicação entre DCs, membros de grupos, gerentes). Só muda quando o objeto é criado de novo: conta apagada e recriada, ou migrada para outra floresta.

**Por que não bastava o `objectGUID`:**
1. No começo, a âncora era o `objectGUID`, e funcionava enquanto a conta ficava na mesma floresta.
2. Quando as empresas começaram a juntar ou separar florestas, o usuário ganhava `objectGUID` novo na floresta nova, e o Entra Connect criava outra conta na nuvem. A antiga ficava órfã, com a caixa e o OneDrive.
3. O `objectGUID` não podia virar gravável, porque o próprio AD depende dele.
4. A saída foi um segundo atributo, gravável, só para a identidade externa: o `ms-DS-ConsistencyGuid`, padrão do Entra Connect desde por volta de 2017.

| | `objectGUID` | `ms-DS-ConsistencyGuid` |
|---|---|---|
| Para quem serve | O AD, internamente | O Entra Connect e ferramentas de migração |
| Gravável | Não | Sim |
| Sobrevive a migração entre florestas | Não | Sim, se a ferramenta copiar |

> **Para guardar:** o `objectGUID` é do AD, para o AD. O `ms-DS-ConsistencyGuid` existe porque a identidade na nuvem precisa sobreviver a uma troca de floresta.

Para ver os dois (no lab, também no Attribute Editor, print `01-attribute-editor`):

```powershell
Get-ADUser joao -Properties objectGUID, 'mS-DS-ConsistencyGuid' |
  Select-Object objectGUID, 'mS-DS-ConsistencyGuid'
```

Na nuvem, o `immutableId` é esse mesmo valor em texto (Base64).

O `ms-DS-ConsistencyGuid` poder ser copiado é o que permite levar um usuário da `acme.lab` para a `nexus.lab` sem perder a ligação com a nuvem (Parte 3): o objeto novo na `nexus.lab` tem outro `objectGUID`, mas, se a ferramenta copiar o `ms-DS-ConsistencyGuid` do objeto antigo, o Entra Connect encontra o atributo já preenchido e liga o objeto novo à mesma conta da nuvem, sem duplicar.

**Por que é igual nos dois tenants no lab:** o `SRV-ADC-Acme` (Tenant Origem) e o `SRV-ADC-Nexus` (Tenant B) leem **o mesmo objeto** na `nexus.lab` e usam o mesmo atributo como âncora. O valor está gravado uma vez só no AD, então os dois mandam o mesmo.

> **Para guardar:** um objeto no AD, dois servidores lendo, mesma âncora nos dois tenants.

### E se cada Entra Connect usasse uma âncora diferente?

Exemplo: o `SRV-ADC-Acme` com `ms-DS-ConsistencyGuid` e o `SRV-ADC-Nexus` instalado com `employeeID`.

- A sincronização funcionaria normal: cada servidor só precisa ser coerente consigo mesmo.
- O `immutableId` do mesmo usuário seria diferente nos dois tenants.
- O Match por `immutableId` no ODM não casaria ninguém, e seria preciso casar por `mail`, `employeeId` ou arquivo.

Cada tenant é um mundo separado: um não sabe que o outro existe e nenhum compara o `immutableId` com o do outro. Para cada tenant funcionar, basta a âncora ser única e estável lá dentro. Quem compara os dois lados é o **ODM**, no Match: âncora igual nos dois tenants é o que ele usa para ter certeza de que é a mesma pessoa. Por isso, num projeto, uma das primeiras conferências é qual âncora cada Entra Connect usa.

**Analogia:** dois hospitais que não conversam entre si, os dois cadastrando pelo CPF. Na transferência de um paciente, o hospital novo compara o CPF dos dois prontuários e tem certeza. Se um deles usasse um número interno próprio, o dia a dia funcionaria, mas a transferência teria que ser conferida por nome e data de nascimento.

> **Para guardar:** âncora igual nos dois lados dá o Match mais seguro; âncora diferente obriga a casar por outro caminho.

## Ligando ao lab

- O `immutableId` na nuvem (`onPremisesImmutableId`) vem do `ms-DS-ConsistencyGuid` do AD. Como o mesmo usuário da `nexus.lab` vai para os dois tenants, ele tem **o mesmo `immutableId` nos dois lados** (print `07-immutableid-lado-a-lado`).
- No ODM, os usuários foram casados por `immutableId` (prints `53-odm-match-atributos` e `56-odm-contas-casadas`).
- Grupo não tem `immutableId` nem `employeeId`. Por isso os grupos `-NexusAD` casaram por `mailNickname` (ver Parte 4).
- O que sobra sem par se resolve por **arquivo**, o *Map from File* (print `54-odm-map-csv`), aprovado pelo cliente.

## Por que o `displayName` é a chave mais fraca

| Falha | O que acontece no Match | Estrago |
|---|---|---|
| **Repete:** dois "João Silva" | Casa a pessoa **errada** | A caixa de um vai parar na conta do outro: vazamento de dados |
| **Muda:** "Ana Souza" virou "Ana Souza Lima" | **Não casa** | O Migrate cria uma conta nova e a pessoa fica duplicada |
| **Formato diferente:** "Silva, João" x "João Silva", sufixo "(Nexus)", acento | **Não casa** | Mesmo efeito: conta duplicada |

> **Para guardar:** nome repetido casa errado; nome mudado não casa.

## O Match errado é o erro mais grave

Pior do que um erro que trava tudo, porque ninguém percebe:

- **Casou errado:** dados de uma pessoa vão para a conta de outra. Só aparece quando o usuário abre um e-mail que não é dele.
- **Não casou:** o Migrate cria uma conta nova no destino.

Por isso se usa sempre a chave mais forte disponível, e o que sobra é tratado com um arquivo revisado pelo cliente, nunca com "parece ser o mesmo".

## O que o Migrate faz com quem não casou

O Migrate de contas olha cada conta da origem:

- **tem par:** usa a conta do destino que já existe;
- **não tem par:** **cria uma conta nova** no destino.

Ele não sabe diferenciar "essa pessoa não existe no destino" de "existe, mas eu não achei".

**Analogia:** uma mudança com caixas etiquetadas pelo nome do quarto. Para cada caixa sem etiqueta, o motorista monta um quarto novo em vez de colocar no quarto certo.

### Cenário: "roda em todo mundo, depois a gente vê"

3.000 usuários, 2.985 casaram por `immutableId` e 15 ficaram sem par. Se rodar o Migrate em todos, os 15 que já existiam no destino:

- ficam com **duas contas** no destino;
- têm caixa, OneDrive e Teams migrados para a conta **nova**, e entram pela outra sem achar nada;
- consomem licença à toa;
- dão muito mais trabalho para desfazer do que teria dado esperar.

**O que fazer no lugar:**

1. Rodar o Migrate **só nos 2.985 casados**. O prazo não para.
2. Descobrir por que cada um não casou. Motivos comuns:
   - conta criada direto na nuvem (não tem `immutableId`);
   - conta recriada no AD (âncora nova);
   - ex-funcionário;
   - alguém de fora da separação que entrou no escopo por engano.
3. Decidir caso a caso:
   - existe no destino → casar por arquivo (*Map from File*);
   - não deve ir → excluir da migração;
   - precisa ir com outro nome → *Map to new account*.
4. O cliente aprova o arquivo antes de rodar.

> **Para guardar:** sem par, o Migrate cria. Quem não casou não migra até alguém decidir o que ele é.

## Contas criadas direto na nuvem não têm `immutableId`

O `immutableId` vem do `ms-DS-ConsistencyGuid` **do AD**. Uma conta criada direto na nuvem nunca passou pelo AD, então não tem essa chave. Para esse tipo de conta, a chave forte não existe.

Quando a chave forte não existe, não se pula direto para a mais fraca: desce-se um degrau de cada vez (`mail`, `employeeId`) e o que sobra se fecha com um arquivo aprovado pelo cliente.

### Chamado: a Ana do Comercial vendo e-mails do Financeiro

> "Hoje foi o primeiro dia da Ana Souza, do Comercial, no tenant novo. Ela está vendo e-mails que não são dela: relatórios do Financeiro, conversas com o banco, holerites. Tem uma Ana Souza no Financeiro também. Os outros usuários da onda estão normais."
>
> Na onda havia um lote de contas criadas direto na nuvem, e um colega casou esse lote por `displayName` para ganhar tempo.

**Causa:** sem `immutableId` no lote, o Match por `displayName` casou a Ana do Financeiro da origem com a Ana do Comercial do destino. Os usuários vindos do AD casaram por `immutableId`, por isso "os outros estão normais".

**Por que é mais grave que perder acesso:** uma pessoa está vendo dados pessoais de outra. É vazamento de dados (LGPD), não só problema técnico.

**O que fazer, em ordem:**

1. **Avisar:** escalar na hora para o gerente do projeto e o cliente, que aciona segurança e privacidade. Bloquear ou não o acesso da Ana do Comercial é decisão do cliente.
2. **Estancar:** pausar as tarefas do ODM desse lote (deltas e agendamentos), senão o próximo delta manda mais e-mail para a caixa errada.
3. **Confirmar o lote inteiro:** revisar todos os pares casados por `displayName`. "Os outros estão normais" pode ser "os outros ainda não perceberam".
4. **Corrigir:** com o cliente, remover o conteúdo migrado errado (por exemplo, pesquisa de conteúdo e exclusão no Purview), refazer o Match do lote por chave confiável com arquivo aprovado e migrar a Ana do Financeiro para a conta certa.
5. **Provar:** conferir as duas caixas e registrar o incidente.

> **Para guardar:** quando o erro expõe dado de alguém, o primeiro passo é avisar, não consertar.

### E se você descobrir antes dos usuários?

Se a conferência das 7h mostra o erro antes de qualquer pessoa entrar, a ordem é a mesma, mas **existe uma janela para evitar** que alguém veja:

1. **Avisar e estancar quase juntos:** avisar o superior e já pausar as tarefas do lote.
2. **Chegar com uma proposta, não só com o problema:** "sugiro segurar o acesso da Ana do Comercial ao tenant novo até limparmos a caixa, e revisar os outros pares do lote antes das 8h". O cliente aprova.

Por que avisar mesmo sem ninguém ter visto: os dados já estão na conta errada, quem avalia o incidente é o cliente, as decisões seguintes são dele, e esconder destrói a confiança no projeto.

> **Para guardar:** o analista avisa o problema; o arquiteto avisa o problema com a proposta de solução.

### Como se corrige na prática

Não existe "desfazer" no ODM: ele copia, mas não apaga no destino. A correção tem quatro frentes.

| Frente | Como | Onde |
|---|---|---|
| **Desfazer o par errado** | Selecionar as contas e usar **Clear existing matches** | ODM, aba Accounts ([guia de contas](../odm-m365/contas.md)) |
| **Casar certo** | **Map from File** com UPN ou `mail` conferido par a par, aprovado pelo cliente | ODM, aba Accounts |
| **Limpar a caixa errada** | Com o time de Exchange e compliance do cliente (ver abaixo) | Purview ou script |
| **Migrar de novo** | Migrar a caixa da Ana do Financeiro para a conta certa. Se o ODM tratar como já migrada, **Reset Migration** força a cópia completa | ODM, aba Mailboxes |

**Limpar a caixa errada:**
- **Pouco conteúdo:** pesquisa de conteúdo no Purview limitada à caixa, filtrando os itens do Financeiro, e ação de exclusão. Remove no máximo 10 itens por caixa a cada execução.
- **Muito conteúdo:** script do time do cliente, ou, se a caixa só tem o conteúdo errado (ninguém usou ainda), esvaziar ou recriar a caixa.
- **Retenção:** com retenção ativa, o que é apagado continua em *Recoverable Items*. O compliance do cliente decide.
- **OneDrive e Teams:** se o lote também foi migrado neles, o problema pode estar lá.

Por fim, provar: as duas caixas conferidas pelo kit de validação e um relatório do incidente.

> **Para guardar:** desfaz o par, casa certo com arquivo aprovado, limpa com o cliente, migra de novo e prova.

## Perguntas para treinar

1. Por que o `displayName` é a chave mais fraca? Dê dois exemplos e o estrago de cada um.
2. De onde vem o `immutableId` de um usuário sincronizado, e por que ele é igual nos dois tenants no lab?
3. Por que os grupos não casam por `immutableId`? Por qual atributo eles casaram no lab?
4. O que o Migrate de contas faz com uma conta que não casou? Por que isso é um problema se a pessoa já existe no destino?
5. Sobraram 15 contas sem par e o prazo está apertado. O que você faz?
6. Quando você usaria *Map to new account*?
7. Por que uma conta criada direto na nuvem não tem `immutableId`? Qual chave você usaria para casar um lote dessas contas?
8. Um usuário está vendo e-mails de outra pessoa depois da migração. Qual é o primeiro passo, e por que não é consertar?
9. Como se desfaz um Match errado no ODM, e como se casa de novo?
10. O ODM migrou conteúdo para a caixa errada. Por que ele não resolve sozinho, e quem limpa?
11. Você achou o erro às 7h, antes dos usuários entrarem. O que muda na sua reação?
12. O que é a âncora do Entra Connect? Por que o `ms-DS-ConsistencyGuid` é melhor que o `objectGUID`?
13. Se cada Entra Connect usasse uma âncora diferente, a sincronização quebraria? O que quebraria?
14. Quem preenche o `objectGUID` e quem preenche o `ms-DS-ConsistencyGuid`? O que o Entra Connect faz se o segundo já estiver preenchido?
15. A conta do João foi criada duas vezes, uma em cada AD. O `immutableId` seria igual? E se ela tivesse sido migrada de um AD para o outro?
16. Quando o `objectGUID` muda? Por que a Microsoft não deixou ele gravável e criou o uso do `ms-DS-ConsistencyGuid`?
