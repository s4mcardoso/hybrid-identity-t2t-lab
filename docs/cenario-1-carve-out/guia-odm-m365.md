# Guia de consulta: Quest ODM M365 (contas e conteúdo)

Anotações do piloto de migração de contas, e-mail e OneDrive entre o Tenant Origem e o Tenant B, para consultar depois. O passo a passo com os problemas está no [README](../../README.md#fase-12-piloto-do-odm-m365-preparação-discovery-e-match).

---

## 1. A ordem do trabalho

No projeto *Accounts and User data*, tudo segue a mesma ordem:

```
DISCOVERY  ->  MATCH  ->  MIGRATE
 (achar)      (casar)    (copiar)
```

Antes de migrar qualquer **conteúdo** (e-mail, OneDrive, Teams), entra mais uma decisão: os **rótulos de confidencialidade** da origem. Se existir conteúdo com rótulo que criptografa, o fluxo de rótulos vem primeiro (seção 6).

O botão **MIGRATE** fica cinza até existirem contas descobertas e casadas.

Para lembrar: descobrir, casar, migrar. Pular o casamento é o erro clássico, porque o ODM acaba criando uma conta nova no destino quando o certo era usar a que já existe.

### As abas do projeto

| Aba | Para que serve |
|---|---|
| **Dashboard** | Visão geral e os passos iniciais (consentimento, descoberta, casamento, migração) |
| **Accounts** | Contas descobertas e o par origem e destino. Tudo começa aqui |
| **Mailboxes** | Migração de e-mail, calendário e contatos |
| **OneDrive** | Migração dos arquivos |
| **Desktop Agents** | Agente que reconfigura o Outlook e o OneDrive no computador do usuário depois da virada |
| **Reports / Events / Tasks** | Acompanhamento: o que rodou, o que deu erro, o que está na fila |

---

## 2. Antes do Discovery: os tenants

O ODM migra conteúdo de uma caixa e de um OneDrive que existem para uma caixa e um OneDrive que existem. Então, antes de abrir o ODM:

| Item | Por quê |
|---|---|
| **Licença na origem** | Sem licença não existe caixa nem OneDrive, e não há o que migrar |
| **Licença no destino** | O ODM grava dentro de uma caixa que já existe. Sem licença no destino, a migração de e-mail falha |
| **Usage location** | A licença só é atribuída com o país preenchido. Conta sincronizada pelo Entra Connect costuma vir sem ele |
| **OneDrive provisionado** | A caixa nasce com a licença. O OneDrive só nasce no primeiro acesso do usuário ou com o `Request-SPOPersonalSite` |
| **Conteúdo conhecido na origem** | Para validar a migração comparando o que tinha com o que chegou |

Para lembrar: caixa nasce com a licença; OneDrive nasce no primeiro acesso.

---

## 3. Discovery

![Opções do Discovery](img/51-odm-discovery-opcoes.png)

| Opção | O que faz | Quando usar |
|---|---|---|
| **Discover All** | Lê todas as contas e grupos da origem | Lab ou projeto que migra a empresa inteira. Em cliente grande, mistura contas que não vão migrar |
| **Discover from File** | Lê só as contas de um CSV | O mais usado em projeto: o cliente manda a planilha da onda |
| **Discover from Security Groups** | Lê os membros de grupos de segurança | Quando as ondas são organizadas por grupo no Entra ID. Para mudar a onda, basta mexer no grupo |
| **Refresh Selected Accounts** | Relê no tenant só as contas já descobertas e marcadas | Depois de uma mudança na origem, ou para completar uma descoberta que ficou pela metade |

Para lembrar: Discover All é para lab; From File e From Security Groups são para projeto. A pergunta que decide é quem define as ondas, uma planilha ou um grupo.

### O CSV do Discovery

![Formato do CSV do Discovery](img/52-odm-discovery-csv.png)

| Formato | Identificador | Quando usar |
|---|---|---|
| `UserPrincipalName,Type` | UPN | O mais comum. Fácil de ler e conferir |
| `ObjectId,Type` | GUID da conta no Entra ID | Quando o UPN pode mudar durante o projeto (troca de domínio, de nome). O ObjectId nunca muda |

A coluna `Type` aceita `user` ou `group`, então contas e grupos podem ir no mesmo arquivo.

O arquivo do piloto:

```
UserPrincipalName,Type
teste.nexus1@<tenant-origem>.onmicrosoft.com,user
teste.nexus2@<tenant-origem>.onmicrosoft.com,user
teste.nexus3@<tenant-origem>.onmicrosoft.com,user
```

Em projeto, o CSV da onda é um documento: tem nome com a onda e a data e fica guardado como prova do que foi migrado.

### Como saber se o Discovery terminou de verdade

A coluna **Source Type** deve mostrar o tipo da conta (por exemplo, *Mailbox-Enabled*). Vazia, quer dizer que a descoberta ficou incompleta, e o Match vai falhar pedindo um novo Discovery. A correção é o **Refresh Selected Accounts**.

---

## 4. Match e Map

| Opção | Como funciona | Quando usar |
|---|---|---|
| **Match Selected** | O ODM procura no destino uma conta com o mesmo valor num atributo escolhido | Quando existe um atributo confiável e igual nos dois lados. Rápido para muitas contas |
| **Map from File** | Um CSV diz os pares, conta por conta | Quando os nomes não batem, ou quando o cliente quer aprovar par por par |

Para lembrar: Match, o ODM descobre os pares; Map, você diz os pares. Em projeto é comum usar os dois: Match para a maioria e Map para o que sobrou ou casou errado.

**Qual vou usar mais (contas):**

| Situação do projeto | O que usar |
|---|---|
| Os dois lados têm um atributo em comum confiável (immutableId, employeeId, prefixo do UPN) | **Match Selected** na onda inteira. É o caso mais comum |
| Algumas contas não casaram ou casaram errado | **Map from File** só para essas, depois do Match |
| O UPN muda entre os tenants (fusão com padrão de nome novo) ou o cliente aprova a lista conta por conta | **Map from File** como regra, com o CSV da onda |
| Não existe nenhum atributo em comum | **Map from File** para tudo |

Na prática: Match para a maioria das contas e Map para as exceções.

### Match Selected

![Atributos do Match](img/53-odm-match-atributos.png)

| Opção | O que faz |
|---|---|
| **Clear existing matches** | Desfaz os casamentos das contas selecionadas. É o caminho de volta quando um Match casou errado |
| **Match by attributes** | Compara um atributo da origem com um atributo do destino. Os dois são escolhidos separadamente |

Os atributos, no cenário do lab:

| Atributo | Origem | Destino | Resultado |
|---|---|---|---|
| **displayName** | Teste Nexus 1 | Teste Nexus 1 | Casa, mas é frágil: nomes se repetem e mudam |
| **mail** | domínio do Tenant Origem | vazio (a regra da Fase 5 apaga) | Não casa |
| **mailNickname** | teste.nexus1 | teste.nexus1 | Casa. Boa opção sem identificador compartilhado |
| **immutableId** | o mesmo valor | o mesmo valor | Casa, e é o mais seguro |
| **employeeId** | vazio | vazio | Não casa no lab. Em empresa, a matrícula do RH costuma ser uma ótima chave |

Usei `immutableId` nos dois lados. Ele é igual nos dois tenants porque os dois Entra Connect usam o `ms-DS-ConsistencyGuid` como Source Anchor (Fases 2 e 4), o que torna o casamento determinístico.

Para lembrar: bom atributo de Match é único e igual nos dois lados. Do mais seguro ao menos seguro: identificador compartilhado (immutableId, employeeId), depois `mail` ou prefixo do UPN, por último `displayName`.

### Map from File

![Formato do CSV de mapeamento](img/54-odm-map-csv.png)

| Opção | Quando usar |
|---|---|
| **Match with existing account** | A conta já existe no destino. No lab, quem cria é o Entra Connect |
| **Map to new account** | O destino está vazio e o ODM vai criar a conta durante a migração |

Escolher *Map to new account* num destino onde a conta já existe leva a conta duplicada ou a erro de UPN em uso. A pergunta que decide: quem cria a conta no destino?

O arquivo do piloto:

```
SourceUPN,TargetUPN
teste.nexus3@<tenant-origem>.onmicrosoft.com,teste.nexus3@<tenant-b>.onmicrosoft.com
```

Também existe o formato `SourceObjectId,TargetObjectId`, mais resistente a mudança de nome.

Logo depois do Map, o Teste Nexus 3 apareceu com o **Target Type** vazio, enquanto os casados por Match já mostravam *Mailbox-Enabled*. Alguns minutos depois, sem nenhuma ação, o campo foi preenchido: o ODM completa os dados do destino em segundo plano. Por isso, depois de um Map, a regra é conferir o **Target Type** depois de alguns minutos. Se ele continuar vazio, o par provavelmente tem um UPN errado no arquivo, e aí um **Refresh Selected Accounts** confirma.

### Resultado do piloto

![Contas casadas](img/56-odm-contas-casadas.png)

| Conta | Método | Par no Tenant B |
|---|---|---|
| Teste Nexus 1 | Match por `immutableId` | Teste Nexus 1 |
| Teste Nexus 2 | Match por `immutableId` | Teste Nexus 2 |
| Teste Nexus 3 | Map from File (UPN) | Teste Nexus 3 |

Depois de um Match, a conferência é conta por conta, olhando **Target Name** e **Target UPN**. Um casamento errado também aparece como *Matched*.

---

## 5. A aba Tasks como diário do projeto

![Tarefas do piloto](img/55-odm-tasks.png)

Lendo de baixo para cima:

| Tarefa | Resultado | O que aconteceu |
|---|---|---|
| Account Discovery (from File) | Failed | Erro de função do Exchange. As contas entraram na lista, mas incompletas |
| Account Matching | Failed | Bloqueado pela falta dos dados de licença, consequência da descoberta incompleta |
| Refresh Selected Accounts | Completed | Os dados das três contas foram completados |
| Account Matching | Completed | Match feito |

O primeiro Discovery continua como *Failed* mesmo com as contas aparecendo. É a tarefa que diz se o trabalho foi completo, não a lista.

Para lembrar: num erro, leia as tarefas em ordem de tempo. A causa costuma estar numa tarefa anterior à que falhou.

### Os dois "refresh"

| Refresh | O que faz |
|---|---|
| **F5 ou atualizar a lista** | Redesenha a tela com o que já está no banco da Quest |
| **Refresh Selected Accounts** | Volta ao tenant e relê as contas |

Quando um dado está faltando ou desatualizado, é o segundo que resolve.

---

## 6. Rótulos de confidencialidade: antes de migrar conteúdo

> [!IMPORTANT]
> **Resolva os rótulos antes da pré-carga.** Um e-mail ou arquivo protegido por rótulo com criptografia fica amarrado ao tenant de origem. Ele migra, mas deixa de abrir quando a origem é desligada. Depois que o conteúdo já migrou sem o tratamento de rótulos, corrigir dá muito mais trabalho.

### Por que vem primeiro

O rótulo (sensitivity label) é uma etiqueta do Microsoft Purview, como "Confidencial". Alguns só marcam o conteúdo; outros também **criptografam**, e a criptografia usa as chaves do tenant de origem. O ODM consegue tirar a proteção na leitura e aplicar de novo no destino com o rótulo equivalente, mas só se os rótulos estiverem descobertos e casados **antes** de a migração copiar o conteúdo.

### A pergunta do levantamento

Antes de qualquer migração de conteúdo:

| Pergunta | Onde conferir |
|---|---|
| A origem tem rótulos publicados? | Purview da origem: **Information Protection > Sensitivity labels** |
| Algum rótulo criptografa? | No rótulo, a parte de **encryption / access control** |
| Existe conteúdo com esses rótulos? | Purview: **Data explorer** ou **Content explorer** |
| O destino já tem rótulos? Com quais nomes? | Purview do destino |

Se a origem não usa rótulos com criptografia, registre que verificou e siga sem o fluxo. Se usa, o fluxo entra no plano.

### O fluxo, na ordem

1. **Consentimentos no Quest On Demand:**

   | Consentimento | Tenant |
   |---|---|
   | AIP protected content migration - **Read** | **Origem** (só pode ser usado nela) |
   | AIP protected content migration - **Write** | **Destino** (só pode ser usado nele) |

2. **Criar os rótulos no destino e publicar.** A definição do rótulo não migra, só o conteúdo rotulado. O cliente decide se o destino terá os mesmos rótulos ou uma estrutura nova. Publicar numa política é obrigatório para o rótulo valer.
3. **Descobrir** (Discover All) na área **Sensitivity Labels** do projeto. O ODM lista os rótulos com o caminho completo; a barra `\` mostra a hierarquia de rótulo e sub-rótulo.
4. **Casar** (Match) cada rótulo da origem com o do destino, por seleção ou por arquivo.
5. Só então migrar o conteúdo com a opção de rótulos marcada: **Process emails and calendar items sensitivity labels** no e-mail, e a opção equivalente no OneDrive, no SharePoint e no Teams.

![Rótulos descobertos na origem](img/68-labels-descobertos.png)

### Match Selected ou Match from File (rótulos)

| Opção | Como funciona | Quando usar |
|---|---|---|
| **Match Selected** | Seleciona os rótulos da origem e escolhe o par no destino na tela | Poucos rótulos com equivalência óbvia, testes, lab |
| **Match from File** | Importa um CSV com os pares origem e destino | Quando o time de segurança do cliente define a tabela de equivalência, ou quando são muitos rótulos e sub-rótulos |

**Qual vou usar mais:** em cliente, o **Match from File**. A equivalência entre rótulos é uma decisão de segurança e compliance, não do migrador: o cliente aprova a tabela, ela fica como evidência no projeto, e o mesmo arquivo serve para refazer o Match se algo for desfeito. O **Match Selected** fica para empresas com poucos rótulos e nomes iguais nos dois lados, e para testes.

O botão **Match Selected** só fica ativo com pelo menos um rótulo marcado na lista.

No lab, a descoberta achou 3 rótulos ativos na origem: *Confidential - Finance*, *Highly Confidential* e *Project - Falcon*. A coluna Target Label fica vazia até o Match.

### Dicas e cuidados

- **Publicação demora.** Rótulo novo leva de minutos a horas para aparecer no Outlook e no OneDrive dos usuários. Crie e publique no destino logo no começo do projeto.
- **Casar pelo sentido, não só pelo nome.** "Confidencial" na origem pode corresponder a "Restrito" no destino. Quem define o par é o time de segurança do cliente, e a decisão fica registrada.
- **Rótulo sem par no destino** precisa de decisão: criar um equivalente ou aceitar migrar sem rótulo, com o cliente de acordo.
- **Arquivo protegido por senha** não passa pelo tratamento de rótulos e migra como está, com o rótulo da origem.
- **Delta não pega mudança só de rótulo.** Se alguém só troca o rótulo de um item na origem, o incremental não leva esse item de novo.
- **Origem só lê, destino escreve.** Por isso Read na origem e Write no destino. É o mesmo padrão dos outros consentimentos (Minimal na origem, Full no destino).
- **Teste com conteúdo de verdade.** Crie na origem um e-mail e um arquivo com um rótulo que criptografa, migre e abra no destino com o usuário migrado. Só a abertura no destino prova que o fluxo funcionou.

### Padrão que uso

1. No levantamento, a pergunta "vocês usam rótulos do Purview com criptografia?" entra no checklist.
2. Se sim: consentimentos Read e Write, rótulos criados e publicados no destino, descoberta e Match, tudo **antes da pré-carga**.
3. Teste com um e-mail e um arquivo protegidos antes da primeira onda.
4. Em todas as tarefas de conteúdo, a opção de rótulos marcada.

---

## 7. Antes de migrar: a foto do destino

Antes da primeira migração rodei o modo de validação do [kit](../../scripts/kit-validacao-odm.ps1) (opção 4). Ele só lê os dois tenants e compara seis camadas: conta, caixa, pastas, itens do kit, uma amostra de e-mails reais e o OneDrive.

![Validação antes da migração](img/57-validacao-antes.png)

- **24 conferências OK**: os 6 pré-requisitos de cada conta (conta no destino, Exchange e SharePoint na licença, usage location, caixa e OneDrive já criados) e duas propriedades da caixa.
- **60 pendentes**: tudo o que ainda tem que chegar. São 20 por conta: o X500, 4 pastas, 7 itens do kit, 6 e-mails da amostra e 2 arquivos do OneDrive.

O destino não estava vazio. A Caixa de Entrada tinha 2 ou 3 e-mails que a própria Microsoft manda quando a licença é atribuída. Por isso a contagem total de itens não prova nada. O que prova a migração é a identidade do item: o Message-ID do e-mail, o hash do anexo e do arquivo.

Esse relatório fica como evidência do "antes". Depois da migração roda de novo, e a meta é os 60 pendentes virarem OK.

## 8. Migrate Mail: o assistente tela por tela

O assistente tem 12 telas: Start, Licensing Plan, Migration Options, Migration Settings, Sensitivity labels, Mail Flow, Mail Folders, Date Range, Notification, Reporting, Schedule e Summary.

### Como a migração de e-mail costuma rodar num projeto

Quase nenhum projeto migra a caixa inteira numa noite só. O desenho mais comum é este:

| Etapa | Quando | O que acontece |
|---|---|---|
| **Pré-carga** | Semanas antes do corte | Primeira passada com tudo, ou com o histórico antigo. É a mais demorada |
| **Deltas** | Durante as semanas seguintes | Novas passadas copiam só o que mudou desde a anterior |
| **Corte** | Normalmente num fim de semana | Último delta, troca da caixa (Switch) e mudança do MX |
| **Pós-corte** | Dias depois | Um delta final para pegar o que chegou atrasado na origem |

Esse desenho deixa o corte rápido, porque no fim de semana só falta copiar alguns dias de e-mail. As opções do assistente são as mesmas em todas as etapas; o que muda é a data e o que se marca em Mail Flow e Schedule.

### Licensing Plan (tela 2)

![Licensing Plan](img/58-migrate-mail-licensing.png)

A caixa do destino só existe se a conta tiver licença com Exchange Online. Esta tela deixa o ODM atribuir a licença durante a migração.

| Opção | O que faz | Quando usar |
|---|---|---|
| **Assign a license plan** desmarcado | Não mexe em licença | Quando as licenças já foram atribuídas antes |
| **Unlicensed accounts** | Atribui só para quem não tem licença | Quando o cliente quer que a ferramenta licencie na hora |
| **All accounts** | Troca a licença de todos pela escolhida | Só quando o projeto manda padronizar licenças |

**Exemplos:**
- Indústria com 2.000 usuários que já licencia por grupo no Entra ID (o usuário entra no grupo e recebe a licença): desmarcado. A licença já está lá quando a migração começa.
- Grupo de clínicas que comprou outra rede e não quer pagar licença antes da hora: marcado, com *unlicensed accounts*. Vale deixar uma folga entre licenciar e migrar, porque a caixa leva alguns minutos para ser criada.
- Fusão em que a diretoria decidiu que todo mundo vai para o mesmo plano: *all accounts*, com aprovação por escrito, porque pode trocar um E5 por um E3.

**Padrão que uso:** desmarcado, com as licenças atribuídas antes por grupo. A validação do kit confirma os pré-requisitos antes da primeira passada.

### Migration Options (tela 3)

![Migration Options](img/59-migrate-mail-options.png)

**Migration Scenario**, de onde para onde:

| De → Para | Quando usar | Exemplo |
|---|---|---|
| **Primary → Primary** | Sempre, na tarefa principal | Todo projeto |
| **Archive → Archive** | Quando a origem tem arquivo morto, numa tarefa separada depois da principal | Escritório de contabilidade com dez anos de e-mail no arquivo morto |
| **Archive → Primary** | Quando o destino não vai usar arquivo morto | Empresa que decidiu acabar com o arquivo morto na nova estrutura |
| **Primary → Archive** | Mandar parte da caixa principal direto para o arquivo, junto com o filtro de datas | Diretor com caixa perto do limite: o que tem mais de dois anos vai para o arquivo |

> [!CAUTION]
> **Migrate Safe Sender and Blocked List deixa a migração muito mais lenta.**
> Ao marcar, o próprio ODM avisa: *"Selecting this option will significantly slow down the migration."*
> Mas não deixe de levar a lista: sem ela, e-mail bom volta a cair no lixo eletrônico e vira chamado.
> **Em qual passada marcar é decisão de desenho, e não regra da Quest.** A documentação não diz quando usar. Ver a discussão logo abaixo da tabela de padrão.

**O que migrar:**

| Opção | O que faz | Quando marcar |
|---|---|---|
| **Mail, Calendar, Contacts, Tasks/Notes** | Os tipos de conteúdo | Sempre os quatro |
| **Migrate Recoverable Items** | A pasta oculta de itens recuperáveis: o que foi apagado da Lixeira e o que está retido | Só com pedido do jurídico ou do compliance do cliente |
| **Migrate Safe Sender and Blocked List** | Remetentes confiáveis e bloqueados do usuário | Pelo menos na passada final, porque vale o estado do dia do corte. Ao marcar, a própria tela avisa que a migração fica bem mais lenta. Mas não pode faltar: quando some, e-mail bom volta a cair no lixo eletrônico e vira chamado |
| **Reset Migration** | Ignora o que já foi copiado e faz a migração completa de novo, em vez do delta | Só para corrigir problema |
| **Refresh Source and Target Accounts** | Relê as contas nos dois tenants antes de migrar, pegando mudança de UPN e de e-mail principal | Sempre. Custa pouco e evita erro de conta desatualizada |

**Exemplos:**
- Escritório de advocacia com caixas em retenção por causa de processos: *Recoverable Items* marcado, com a decisão registrada pelo jurídico do cliente. Outra saída comum é manter o tenant de origem com a retenção ativa por alguns anos, em vez de migrar esses itens.
- Banco, corretora ou hospital com regra de guarda de e-mail: a mesma conversa com o compliance antes de decidir.
- Usuária que mudou de sobrenome no meio do projeto e ganhou UPN novo: o *Refresh* pega a mudança sem precisar rodar o Discovery de novo.
- Alguém apagou uma pasta migrada no destino e precisa de tudo de volta: *Reset Migration* naquela caixa, numa tarefa só para ela.

**Padrão que uso:**

| Opção | Pré-carga e deltas | Passada final (corte) |
|---|---|---|
| Primary → Primary e os quatro tipos de conteúdo | ✅ | ✅ |
| Refresh Source and Target Accounts | ✅ | ✅ |
| Safe Sender and Blocked List | ❌ (deixa a passada bem mais lenta) | ✅ |
| Recoverable Items | só com pedido formal | só com pedido formal |
| Reset Migration | ❌ | ❌ |

Se a origem tiver arquivo morto, crio uma segunda tarefa Archive → Archive depois da principal.

#### Safe Sender: só na passada final ou também antes?

A lista de remetentes é configuração da caixa, como a resposta automática: vale o estado do dia do corte, então ela precisa ir na passada final de qualquer jeito. A dúvida é se ela também deve ir antes. A documentação da Quest não responde, então a tabela acima é a **minha** escolha, e não uma regra.

| Desenho | Como fica | Bom quando |
|---|---|---|
| **A. Só na passada final** | Deltas rápidos; a lista chega atualizada no corte | Poucas caixas, ou janela de corte folgada |
| **B. Na pré-carga e de novo na final** | A pré-carga, sem pressa, já leva a lista; a final só atualiza | Muitas caixas e janela de corte apertada |

O furo do desenho A é que ele joga a opção lenta justamente na janela do corte, quando há menos tempo sobrando. O que decide entre os dois é saber se a segunda passada com a opção fica mais rápida que a primeira, e isso se mede no piloto: anotar a duração de um delta sem a opção, de uma passada com a opção e de uma segunda passada com a opção.

### Migration Settings (tela 4)

![Migration Settings](img/60-migrate-mail-settings.png)

Esta tela cuida do que não é conteúdo: regras, delegações, permissões e configurações da caixa. É onde o usuário mais sente falta de algo depois do corte.

| Opção | O que faz | Cuidado |
|---|---|---|
| **Migrate Mailbox Rules** | Migra as regras da caixa | Apaga as regras que já existem no destino antes de copiar. O Autodiscover do destino precisa funcionar. Regras com condição não suportada precisam ser refeitas à mão |
| **Migrate Mailbox Delegation** | Migra os delegados (quem gerencia a agenda ou a caixa de outra pessoa) | O delegado precisa existir e estar casado no destino, senão dá erro |
| **Enable Automapping for shared mailboxes** | A caixa compartilhada aparece sozinha no Outlook de quem tem acesso total | O usuário não consegue fechar essa caixa no Outlook. Só o admin tira |
| **Migrate Folder Permissions** | Migra as permissões de pasta, como calendário compartilhado | Se a permissão já existir no destino, fica a mais aberta das duas |
| **Migrate Auto Reply** | Migra a resposta automática e a configuração dela | |
| **Migrate Litigation Hold Settings** | Liga a retenção no destino quando ela está ligada na origem | Precisa de licença que suporte retenção. A Quest recomenda usar só na última passada, para a pasta de itens recuperáveis não crescer a cada delta |
| **Synchronize x500 Addresses** | Copia e sincroniza os endereços X500 | Vem marcada. Sem ela, responder e-mail ou reunião antiga pode voltar com NDR, e o X500 teria que ser feito à mão |
| **Synchronize Calendar Deletes** | Reunião apagada na origem também some no destino | Vem marcada e só aparece com Migrate Calendar ligado |

**Exemplos:**
- Diretoria com secretárias que cuidam da agenda dos diretores: *Delegation* marcado, e o diretor e a secretária precisam estar na mesma onda de migração. Se a secretária migra uma semana depois, a delegação dá erro.
- Setor financeiro com caixa compartilhada "financeiro@": *Automapping* marcado, para a caixa aparecer sozinha no Outlook de todo o time no primeiro dia.
- Empresa que tem muito usuário com regra de mover e-mail de fornecedor para pasta: *Rules* marcado. É a reclamação número um quando falta.
- Escritório de advocacia com caixas em retenção: *Litigation Hold* marcado só na passada final, com a licença do destino conferida antes.
- Corte marcado para o fim de semana em que metade do time está de férias: *Auto Reply* marcado na passada do corte, para as respostas de férias continuarem funcionando no destino.

**Padrão que uso:**

| Opção | Pré-carga e deltas | Passada final (corte) |
|---|---|---|
| Rules, Delegation, Automapping, Folder Permissions | ✅ | ✅ |
| Auto Reply | ❌ | ✅ |
| Litigation Hold | ❌ | ✅ se a origem tiver retenção |
| x500 e Calendar Deletes | ✅ | ✅ |

Depois do corte, cuidado com nova passada de *Rules*: ela apaga as regras do destino antes de copiar, então apagaria uma regra que o usuário já criou na caixa nova.

#### Por que Auto Reply e Litigation Hold ficam para o corte

Entre a pré-carga e o corte passam semanas, e o usuário continua trabalhando na origem.

**Auto Reply.** A pré-carga copia a resposta automática daquele dia. Se o usuário muda ou desliga a mensagem depois, o destino fica com a versão velha. E se a resposta ficar ligada no destino antes do corte, um e-mail que chegue lá recebe resposta das duas caixas. Na passada do corte vale o estado real: quem está de férias naquele fim de semana continua com a resposta funcionando na caixa nova.

**Litigation Hold.** A retenção existe para nada ser apagado de verdade, e isso briga com a migração:
- cada delta atualiza itens, e com a retenção ligada as versões antigas ficam guardadas, então a caixa incha a cada passada;
- se uma passada sai errada e é preciso limpar e migrar de novo, a retenção guarda o que foi apagado;
- se o jurídico liga ou desliga uma retenção durante o projeto, o que vale é o estado no dia do corte.

Durante o projeto a caixa continua protegida, porque a origem segue com a retenção ligada. O destino só precisa dela quando vira a caixa oficial.

**Regra geral:** conteúdo (e-mail, agenda, contatos, regras, permissões) migra cedo e vai sendo atualizado nos deltas. Estado ou política da caixa (resposta automática, retenção) migra no corte, porque vale o que estiver ligado no dia da virada.

### Sensitivity labels (tela 5)

![Sensitivity labels](img/61-migrate-mail-labels.png)

O fluxo completo de rótulos, que vem antes da migração, está na [seção 6](#6-rótulos-de-confidencialidade-antes-de-migrar-conteúdo). Resumo:

Rótulos de confidencialidade (sensitivity labels) são as etiquetas do Microsoft Purview, como "Confidencial" ou "Uso interno". Alguns rótulos também **criptografam** o e-mail, e essa criptografia é amarrada ao tenant de origem. Se o e-mail chega ao destino ainda criptografado com a chave da origem, o usuário perde o acesso a ele quando a origem é desligada. É esse o aviso em vermelho da tela.

A caixa só funciona depois de um fluxo próprio, que precisa ser feito antes da migração:

1. Criar os rótulos no destino. A definição do rótulo não migra, só o conteúdo rotulado.
2. Descobrir os rótulos nos dois tenants (Discover Sensitivity Labels).
3. Casar o rótulo da origem com o do destino, por seleção ou por arquivo.
4. Só então marcar esta opção na tarefa de migração.

| Situação | O que fazer |
|---|---|
| A origem não usa rótulos | Deixar desmarcado |
| A origem usa rótulos só como etiqueta, sem criptografia | Fazer o fluxo para o rótulo chegar no destino, ou aceitar perder a etiqueta, com o cliente sabendo |
| A origem usa rótulos com criptografia | Obrigatório fazer o fluxo e marcar. Sem isso, o e-mail chega mas não abre depois que a origem sai do ar |

**Exemplos:**
- Comércio de 300 pessoas que nunca configurou Purview: desmarcado.
- Banco ou empresa de saúde com rótulo "Confidencial" que criptografa e-mail com dados de cliente ou paciente: fluxo completo antes da pré-carga, com o time de segurança do cliente criando os rótulos equivalentes no destino.

**Padrão que uso:** no levantamento inicial, pergunto ao cliente e confiro no Purview se existem rótulos com criptografia em uso. Se não existem, fica desmarcado. Se existem, o fluxo de rótulos entra no plano antes da pré-carga.

### Mail Flow (tela 6)

![Mail Flow](img/62-migrate-mail-flow.png)

Durante o projeto o usuário tem duas caixas: a da origem, que ele usa, e a do destino, que está sendo preenchida. Esta tela decide para onde vai um e-mail que cai na caixa "errada".

| Opção | O que faz | Quando usar |
|---|---|---|
| **Manage Mail Forwarding** | Liga o controle de encaminhamento nesta tarefa | Marcado na pré-carga. A tela é opcional: o encaminhamento também pode ser feito depois, pela tarefa de Switch |
| **Apply Mail Forwarding** | Coloca o encaminhamento | Junto com a direção escolhida |
| **Remove Mail Forwarding** | Tira o encaminhamento que existir | Limpar encaminhamento antigo antes de migrar, ou tirar o do destino no fim do projeto. O Switch não consegue desligar encaminhamento, só esta opção |
| **From target to source** | O destino encaminha para a origem | Antes do corte: o usuário ainda vive na origem |
| **From source to target** | A origem encaminha para o destino | Depois do corte: o usuário já vive no destino |
| **Custom domain for forwarding** | Escolhe o domínio do endereço de encaminhamento | Quando o endereço principal não roteia para o outro tenant. Em branco, usa o SMTP principal |

**Por que o padrão é "do destino para a origem".** Depois da primeira passada, a caixa do destino existe, mas ninguém abre ela ainda. Se alguém do tenant de destino manda e-mail para o colega novo, a mensagem cai numa caixa que ninguém lê. O encaminhamento leva esse e-mail para a caixa que o usuário está usando. No corte, a direção inverte.

**Por que existe o domínio personalizado.** Um domínio próprio (empresa.com.br) só pode estar verificado em um tenant por vez. Quando os dois lados usam o mesmo domínio, ou quando o domínio vai mudar de tenant no corte, o encaminhamento precisa de um endereço que sempre chega no lugar certo, como o domínio .onmicrosoft.com do outro tenant.

**Exemplos:**
- Rede de lojas comprada por um grupo: o time do grupo já vê os novos colegas no catálogo de endereços do destino e manda e-mail para eles lá. Com o encaminhamento do destino para a origem, nada se perde até o corte.
- Aquisição em que o domínio da empresa comprada vai ser movido para o tenant do grupo no fim de semana do corte: domínio personalizado com o .onmicrosoft.com, porque o domínio próprio vai sair de um tenant e entrar no outro.
- Usuário que tinha encaminhamento pessoal para o celular ou para outra conta na origem: avaliar com o cliente antes, porque a tarefa troca o endereço de encaminhamento.

**Padrão que uso:**

| Momento | Configuração |
|---|---|
| Pré-carga e deltas | Manage marcado, Apply, **From target to source** |
| Corte | Tarefa de Switch Mailboxes, que inverte para **From source to target** |
| Fim do projeto | Remove, para limpar o encaminhamento quando a origem for desligada |
| Domínio compartilhado ou movido no corte | Domínio personalizado com o .onmicrosoft.com |

### Mail Folders (tela 7)

![Mail Folders](img/63-migrate-mail-folders.png)

Decide quais pastas migram e onde elas caem no destino.

| Opção | O que faz | Quando usar |
|---|---|---|
| **Migrate all folders** | Leva a caixa inteira, pasta por pasta | O padrão de quase todo projeto |
| **Migrate all folders except** | Leva tudo menos as pastas escolhidas | Cliente que não quer levar Lixo Eletrônico ou Itens Excluídos |
| **Migrate specific folders** | Leva só as pastas escolhidas | Pedido pontual, como levar só uma pasta de contratos |
| **Migrate to custom folder** | Coloca todo o conteúdo dentro de uma pasta, por exemplo "Migrated Mailbox" | Quando a caixa do destino já é usada e o histórico não pode se misturar com o que já está lá |
| **Migrate to folder** | Manda uma pasta conhecida (Inbox, Sent Items...) para uma pasta com outro nome | Separar o histórico só de algumas pastas |

Com a pasta personalizada, as permissões de pastas que não são de e-mail (como o calendário) não migram. Vale avisar o cliente antes.

**Exemplos:**
- Empresa de engenharia que vai juntar duas operações: todo mundo começa do zero no destino, então *all folders*.
- Indústria que quer reduzir o volume da migração: *all folders except* Lixo Eletrônico, e às vezes Itens Excluídos, com o cliente de acordo por escrito.
- Funcionário que já trabalhava nos dois tenants e tem caixa ativa no destino: *custom folder* "Caixa antiga", para o histórico ficar separado do que ele já tem.
- Pedido do jurídico para levar só a pasta "Contratos" de um diretor que saiu: *specific folders*.

**Padrão que uso:** *Migrate all folders*, sem pasta personalizada. E a mesma escolha em todas as passadas do projeto: mudar a configuração de pastas entre a pré-carga e os deltas deixa o destino inconsistente.

### Date Range (tela 8)

![Date Range](img/64-migrate-mail-date-range.png)

Ao marcar **Only migrate mail within specified date range**, aparecem dois campos: excluir e-mail antes de uma data e excluir e-mail depois de uma data. Sem marcar, vai todo o histórico.

Um bug conhecido, das notas de versão da Quest: se você preenche uma das datas e depois apaga, o assistente não deixa terminar. A saída é fechar e criar a tarefa de novo.

**Os três desenhos mais comuns:**

| Desenho | Como fica | Quando usar |
|---|---|---|
| **Tudo** | Caixa desmarcada | O padrão, quando o cliente não tem regra de guarda e o prazo é confortável |
| **Só os últimos anos** | Excluir antes de uma data, por exemplo de 5 anos atrás | Cliente com política de guarda de e-mail, ou que quer reduzir volume. O resto fica na origem ou num backup |
| **Recente primeiro** | Primeira tarefa só com os últimos 30 a 90 dias; depois outra tarefa com o histórico antigo | Prazo apertado: o usuário entra no destino já com o que usa no dia a dia, e o histórico chega nos dias seguintes |

**Exemplos:**
- Escritório de 80 pessoas, sem regra de guarda e com um mês até o corte: tudo.
- Distribuidora com política interna de guardar 5 anos de e-mail: excluir o que tem mais de 5 anos, com a decisão registrada.
- Empresa comprada que precisa estar no tenant novo em duas semanas, com caixas de 30 GB: recente primeiro, e o histórico migra depois do corte.

**Padrão que uso:** caixa desmarcada, todo o histórico. Filtro de data só com pedido do cliente ou com prazo que não comporta a migração inteira antes do corte.

### Notification (tela 9)

![Notification](img/66-migrate-mail-notification.png)

Manda um e-mail quando a tarefa termina (**Send notification email once the task is completed**), ou só quando ela falha (**Only in a case of failure**), para os endereços em **Recipients**. O campo já vem com o e-mail de quem está logado.

**Padrão que uso:** em projeto, aviso só em caso de falha, para uma caixa do time de migração e não para o e-mail pessoal de alguém. Numa onda com centenas de caixas, aviso de sucesso vira ruído. No lab, tanto faz.

### Reporting (tela 10)

![Reporting](img/65-migrate-mail-reporting.png)

| Opção | O que faz | Padrão |
|---|---|---|
| **Generate detailed report of migration errors** | Gera o relatório detalhado de erros da tarefa, guardado por 30 dias | Sempre marcado |
| **Generate AI summary** | Um resumo gerado por IA para cada objeto e um geral da tarefa | Só com aprovação |

**Relatório de erros.** É ele que diz qual item falhou e por quê. Como some depois de 30 dias, eu baixo e guardo na pasta do projeto ao fim de cada onda. Vira evidência para o cliente e base para tratar os itens com problema.

**Resumo por IA.** Na primeira vez a Quest pede para aceitar os termos de uso de IA, e o aceite vale para a organização inteira no Quest On Demand. Isso não é decisão de quem está operando a migração: é da empresa dona da organização e, em muitos casos, do cliente, porque os dados da migração passam pela IA.

**Exemplos:**
- Hospital ou banco com regra rígida sobre dados: resumo por IA desmarcado, a não ser que o cliente aprove por escrito.
- Projeto interno ou cliente que aprovou o uso: marcado, ajuda a ler rápido uma onda grande com muitos avisos.

**Padrão que uso:** relatório de erros marcado sempre; resumo por IA desmarcado até ter aprovação da empresa e do cliente.

### Schedule (tela 11)

![Schedule](img/67-migrate-mail-schedule.png)

| Opção | O que faz | Quando usar |
|---|---|---|
| **Run now** | Começa assim que clicar em Finish | Teste, piloto, caixa isolada |
| **Run later** | Salva a tarefa parada, para iniciar à mão | Deixar a onda inteira pronta e revisada antes do dia, e só apertar o play na hora combinada |
| **Schedule** | Começa sozinha na data e hora escolhidas | Delta do corte numa sexta à noite, onda grande fora do horário comercial |
| **Priority** | A ordem em que tarefas na fila começam | Quando várias tarefas disputam a fila. Não muda o que já está rodando |

A fila existe porque o Microsoft 365 limita o volume de chamadas por tenant (throttling). Em projeto grande, as tarefas esperam a vez, e a prioridade decide quem vai primeiro.

**Exemplos:**
- Onda de 400 caixas de uma rede de varejo: tarefas criadas com *Run later* durante a semana, revisadas com calma, e iniciadas na quinta à noite.
- Corte marcado para sábado: o delta final agendado com *Schedule* para sexta às 20h, e o Switch logo depois.
- Diretoria (VIP) e histórico antigo na mesma fila: diretoria com prioridade *High*, histórico antigo com *Low*.

**Padrão que uso:** *Run later* nas ondas, para revisar antes de começar; *Schedule* no delta do corte; prioridade *Medium*, com *High* só para VIP e corte e *Low* para histórico antigo.

---

## 9. Teams e grupos

### Três tipos de grupo, três caminhos no ODM

Antes de migrar, vale separar o que o cliente chama de "grupo", porque cada tipo tem um propósito e um caminho diferente no ODM.

| Tipo | Para que serve | Onde migra no ODM |
|---|---|---|
| **Team** | Colaboração do dia a dia: canais, conversas, arquivos, Planner. Por trás existe um grupo do M365 | Workspace **Teams**, aba **TEAMS** |
| **Grupo do M365 sem Team** | Caixa compartilhada, calendário e arquivos de uma equipe que não usa o Teams | Workspace **Teams**, aba **M365 GROUPS** |
| **Grupo de segurança** | Dar acesso a recursos (pastas, sites, aplicativos). Não tem conteúdo | **Accounts**, com Migrate |

**Exemplos:**
- "Projeto Nexus" (Team): a equipe conversa no canal e guarda os documentos do projeto lá.
- "Projeto Nexus - Grupo" (grupo do M365): a equipe usa o e-mail e o calendário do grupo, sem Teams.
- "SG-Projeto-Nexus" (segurança): dá acesso à pasta do projeto num site do SharePoint.

No piloto, criei os três com o mesmo nome base de propósito, para ver cada caminho funcionando.

### O workspace Teams

As abas do workspace: **Dashboard, Teams, Team Content, M365 Groups, Chats, Reports, Templates, Events, Tasks**.

O fluxo de um Team é sempre:

1. **Discover**: lista os Teams da origem, com canais, mensagens e arquivos.
2. **Collect Statistics**: completa os números de origem e destino.
3. **Provision**: cria a estrutura no destino.
4. **Migrate**: leva o conteúdo.

![Teams descobertos](img/69-teams-descoberta.png)

**A coluna Migration State depois do Discover:**

| Estado | O que quer dizer | O que fazer |
|---|---|---|
| **Discovered** | Existe só na origem | Segue o fluxo normal |
| **Exists in target** | Já existe um Team com o mesmo nome no destino | Decidir antes: juntar (merge) ou criar outro com sufixo. Pode ser uma colisão de nome que precisa ser renomeada |
| **Provisioned** | A estrutura já foi criada no destino | Pronto para o Migrate |

No lab, os 13 Teams de demonstração aparecem como *Exists in target* porque os dois tenants vêm com os mesmos Teams de exemplo. O Projeto Nexus aparece como *Discovered*.

**Estatísticas.** O Discover já traz canais, mensagens e arquivos da origem. O **Collect Statistics** completa as colunas de destino, de Planner e de abas. Em cliente, rode sempre antes de planejar as ondas: os números mostram quanto tempo cada Team leva, apontam os gigantes que precisam de onda própria e viram a linha de base para validar depois.

**Padrão que uso:** Discover, depois Collect Statistics, depois anotar o "antes" na planilha da onda, depois Provision com antecedência (D-2 ou D-1), conferir no destino e, por fim, Migrate na janela combinada.

### Provision: o assistente

**Por que provisionar antes de migrar.** O Provision cria o Team, os canais, os donos e os membros no destino, e é rápido. Com a estrutura criada primeiro, dá para conferir nome, donos e membros com o Team ainda vazio. Corrigir antes do conteúdo é muito mais fácil.

#### Provision Options (tela 1)

![Provision Options](img/70-teams-provision-options.png)

Se o Team não existe no destino, ele é criado com o nome original. As opções abaixo só valem para os Teams que colidem com um nome que já existe no destino.

| Opção | O que faz | Quando usar |
|---|---|---|
| **Provision a new team... plus suffix** | Cria outro Team com o nome original mais um sufixo, por exemplo "Projeto Nexus Migrated" | **Padrão.** Nunca mistura conteúdo sem querer |
| **Merge to the existing team** | Junta tudo no Team que já existe | Só quando o cliente pedir a junção. Exemplo: fusão em que os dois lados tinham o "Comercial" e querem um só |
| **New team display name suffix** | O sufixo usado na primeira opção | Combine com o cliente, porque o usuário vê. Alguns preferem "- Origem" ou o nome da empresa |
| **Teams location** | Região do Team em tenant multi-geo | Só em tenant multi-geo. Fora disso, *Default* |
| **Suppress Group Welcome Message** | Não manda o e-mail "Bem-vindo ao grupo" aos membros | **Sempre marcado.** Sem isso, o usuário recebe o e-mail antes do corte, estranha e abre chamado |

Para dar outro nome ao Team no destino (por exemplo, "Projeto Nexus" virar "PRJ - Nexus"), o caminho é o **Map from file**, e não o sufixo.

#### Filter Options (tela 2)

![Filtro do Provision](img/71-teams-provision-filter.png)

Filtra o que é provisionado, por exemplo para pular canais arquivados ou com certo nome.

**Exemplo:** uma construtora com canais "Obra 2019" já encerrados que não quer levá-los para o tenant novo.

**Padrão que uso:** desmarcado. O normal é levar a estrutura inteira; filtro só com exclusão combinada e documentada com o cliente.

As telas seguintes (Notification e Schedule) seguem o mesmo padrão do e-mail.

**Nome da tarefa:** `Piloto | Onda 1 | Teams | Provisionamento`.

### Migrate: o assistente tela por tela

São 13 telas. As de SharePoint tratam o site que existe por trás de cada Team.

#### Start (tela 1)

![Start](img/79-teams-migrate-start.png)

**Nome:** `Piloto | Onda 1 | Teams | Conteúdo`. Na primeira vez, as duas caixas ficam desmarcadas. No fim do assistente, salve a configuração como template (**Teams - Conteúdo padrão**). Nas ondas seguintes, marque **Use the settings from an existing template** e **Go to Summary step**, e a tarefa sai em segundos com o mesmo padrão.

#### Migration Options (tela 2)

![Migration Options](img/72-teams-migration-options.png)

A tela mais importante do assistente. No print, Team Membership e o term group ainda estão desmarcados; a tabela mostra o padrão final.

| Opção | Marcar? | O que é e quando usar |
|---|---|---|
| **Channel Posts (Messages)** | Sim | As conversas dos canais. Sempre |
| **Archive** | Não | Leva as mensagens como arquivo HTML em vez de posts nativos. Use quando o cliente aceitar o histórico só para consulta em troca de velocidade, como numa empresa com milhões de mensagens antigas |
| **Migrate Bot Messages** | Não | Mensagens de bots e conectores. Raramente fazem sentido no destino |
| **Use legacy channel post migration experience** | Não | O método antigo. Só se o suporte da Quest pedir |
| **SharePoint Content** | Sim | Os arquivos dos canais |
| **Standard (Channel Files Only)** | Padrão | Só os arquivos dos canais |
| **Standard and Customized** | Exceção | O site inteiro (listas, páginas, bibliotecas extras). Só quando o site do Team foi personalizado. O painel do Team mostra *SharePoint Customized: true/false* |
| **Include site level term group** | Sim | Leva o grupo de termos do site (metadados gerenciados). Sem ele, colunas de metadado chegam vazias. Se o site não tiver grupo de termos, o ODM só pula |
| **Planner** | Sim | Os planos e tarefas do Team |
| **Group Mailbox** | Sim | A caixa e o calendário do grupo por trás do Team |
| **Team Membership** | Sim | Garante donos e membros iguais aos da origem. As contas precisam estar casadas (Match) ou migradas antes |

**Padrão que uso:** posts, SharePoint Standard com term group, Planner, Group Mailbox e Team Membership. Archive só por decisão do cliente.

#### SP Permission Options (tela 3)

![SP Permission Options](img/73-teams-sp-permission.png)

| Opção | Padrão | Por quê |
|---|---|---|
| **Migrate SharePoint user group membership** | Marcado | Leva quem está nos grupos do site (Proprietários, Membros, Visitantes) |
| **Migrate permissions** | Marcado | Leva as permissões exclusivas, como uma pasta "Financeiro" que só duas pessoas acessam. Sem isso, a pasta fica aberta para o Team inteiro no destino: **risco de segurança** |
| **Do not migrate Sharing Links permissions** | Padrão | Links de compartilhamento apontam para o tenant antigo e não funcionam no novo |
| **Migrate Sharing Links permissions as direct permissions** | Exceção | Transforma quem tinha acesso por link em permissão direta. Mais lento e espalha acessos que ninguém lembra que deu. Só quando o cliente exigir, como numa área de diretoria que compartilhou muito por link |

#### SP Sensitivity Labels (tela 4)

![SP Sensitivity Labels](img/74-teams-sp-labels.png)

**Atenção: vem marcado por padrão.** Desmarque **Process document sensitivity labels** enquanto o fluxo de rótulos da seção 6 não estiver pronto (consentimento AIP e Match dos rótulos). Marcado antes disso, gera erro ou deixa arquivo sem rótulo.

Com o fluxo pronto:
- **Match and apply corresponding labels**: o padrão.
- **Remove sensitivity labels**: só quando o cliente decidir não levar a classificação, por exemplo na venda de uma divisão em que o comprador tem os próprios rótulos.

A própria tela avisa que só os rótulos aplicados a arquivos do SharePoint são processados.

#### SP List Options (tela 5)

![SP List Options](img/75-teams-sp-list-options.png)

| Opção | Padrão | O que é |
|---|---|---|
| **Re-migrate all list items** | Exceção | Refaz tudo do zero. Só depois de um problema |
| **Migrate new, updated and failed list items** | Padrão | Incremental: a primeira execução leva tudo e os deltas só o que mudou ou falhou |
| **Overwrite target files** | Alternativa | Em conflito, a origem sempre vence. Deixa o destino idêntico à origem até o corte, mas apaga edições feitas no destino |
| **Skip if the target file is the same version or newer** | Padrão do lab | Não sobrescreve o que já está igual ou mais novo no destino. Protege edições e deixa o delta mais leve |
| **Copy source file if target file is newer** | Raro | Mantém os dois quando o destino é mais novo |
| **Auto re-run list item migrations** | Marcado | Tenta de novo os itens que falharam |
| **Migrate list and library comments** | Marcado | Comentários nos arquivos e listas, como "revisar a cláusula 3". Deixa mais lento, mas perder isso gera reclamação |
| **Migrate Enterprise Keyword column values** | Marcado | Valores da coluna de palavras-chave corporativas. **Só funciona se o repositório de termos global já foi migrado antes**; sem isso, os valores ficam vazios e aparecem avisos, mas a migração não quebra |

**Overwrite ou Skip.** Os dois têm defesa:
- **Overwrite:** até o corte, o usuário só trabalha na origem, e o Overwrite garante que cada delta deixa o destino igual a ela. O risco é rodar um delta com Overwrite **depois** do corte e apagar o que o usuário editou no destino.
- **Skip:** protege qualquer edição no destino e deixa os deltas mais leves, mas depende da comparação de versão e data.

Escolhi Skip no lab, igual ao OneDrive, para manter as duas cargas coerentes. Em projeto, siga o padrão definido pelo time e use a mesma escolha no OneDrive e no Teams.

#### SP Version Options (tela 6)

Define quantas versões de cada arquivo migram. O mesmo raciocínio do OneDrive: só a versão mais recente deixa a migração mais rápida; levar versões só com pedido do cliente (por exemplo, um jurídico que precisa do histórico de um contrato).

#### SP Filter Options (tela 7)

![SP Filter Options](img/76-teams-sp-filter.png)

Filtra os itens de listas e bibliotecas, por exemplo só arquivos modificados depois de uma data ou sem certa extensão.

**Exemplo:** uma empresa de logística que só quer arquivos dos últimos 3 anos; o resto fica no tenant antigo como arquivo morto.

**Padrão que uso:** desmarcado. Filtro só com decisão escrita do cliente.

#### Archiving Options (tela 8)

![Archiving Options](img/77-teams-archiving.png)

| Opção | O que faz | Quando usar |
|---|---|---|
| **Archive the source team after migration** | Deixa o Team da origem somente leitura depois de migrar | **Só no corte.** Na pré-carga, paralisa o trabalho do usuário. Exige o papel **Teams Administrator** na conta de serviço da origem; sem ele, a migração conclui, mas o arquivamento é pulado |
| **Archive target team if source team is archived** | Se o Team estava arquivado na origem, chega arquivado no destino | Sempre que a origem tiver Teams arquivados. Mantém o mesmo estado dos dois lados |

**Exemplo:** na fusão de dois bancos, no dia do corte os Teams do banco comprado ficam somente leitura. O usuário consulta o histórico, mas toda conversa nova acontece no tenant novo.

**Padrão que uso:** as duas desmarcadas na pré-carga e nos deltas. Na passada final, *Archive the source team* marcado (combinado com o cliente e com o papel já atribuído).

#### Filter Options (tela 9)

![Filter Options](img/78-teams-filter.png)

Diferente da SP Filter: esta filtra o lado Teams, canais e **mensagens**, por exemplo só mensagens a partir de uma data ou pulando certos canais.

**Exemplo:** um varejista com 8 anos de conversa que decide levar só os últimos 2 anos como mensagens nativas; o resto fica para consulta na origem ou vai pela opção Archive.

**Padrão que uso:** desmarcado. Levar todo o histórico é o padrão; filtro só com decisão do cliente e prazo apertado.

#### Notification, Reporting e Schedule (telas 10 a 12)

O mesmo padrão do e-mail (seção 8): aviso só em caso de falha para uma caixa do time, relatório de erros sempre ligado, resumo por IA desligado sem aprovação, *Run later* nas ondas e *Schedule* no corte.

#### Summary (tela 13)

Confira nome, tenants, prioridade e início. Marque **Save task settings as a template** com o nome **Teams - Conteúdo padrão**; o nome do template é obrigatório quando a caixa está marcada.

### Dicas e cuidados (Teams)

- Resolva os *Exists in target* antes da onda: cada um precisa de uma decisão (sufixo, merge ou renomear).
- Migre as contas antes do Team. O Team Membership e a autoria das mensagens dependem das contas casadas.
- Provisione com antecedência e confira donos e membros no destino com o Team ainda vazio.
- O assistente guarda escolhas da tentativa anterior. Se você cancelar e abrir de novo, confira cada tela, principalmente o conflito (Overwrite ou Skip) e o rótulo, que voltam marcados.

---

*As próximas telas do assistente vão entrando aqui.*
