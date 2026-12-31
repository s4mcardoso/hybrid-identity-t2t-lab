# Guia ODM M365: E-mail (Mailboxes)

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · [Rótulos](rotulos.md) · **E-mail** · [Grupos e objetos](grupos-e-objetos.md) · [Teams e grupos](teams-grupos.md) · [Power Platform](power-platform.md) · [OneDrive](onedrive.md) · SharePoint *(em breve)*

**Objetivo:** migrar caixas de correio (e-mail, calendário, contatos, tarefas, regras e permissões) com pré-carga, deltas, passada final e Switch, entendendo cada tela do assistente Migrate Mail e provando o resultado com o kit de validação.

**Pré-requisitos:** contas casadas ([Contas](contas.md)), licença com Exchange Online nos dois lados, rótulos resolvidos se houver criptografia ([Rótulos](rotulos.md)) e a [foto do destino](README.md#4-validação-a-foto-do-destino-antes-de-migrar) tirada com o kit de validação. Em contas sincronizadas do AD local, o X500 precisa vir pelo Entra Connect ([guia do Entra Connect](../entra-connect/regras-e-x500.md#6-o-caso-do-x500)).

> [!CAUTION]
> **Antes da pré-carga e do Switch, confira nos DOIS tenants se o encaminhamento externo está liberado**, em *Remote domains* e na *política de spam de saída*. O ODM pode mostrar *Completed* e o e-mail não chegar. Prove com um envio real. Detalhes na [seção 7](#7-o-encaminhamento-entre-tenants-provar-que-o-e-mail-chega).

---

## 1. Migrate Mail: o assistente tela por tela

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

![Licensing Plan](../img/58-migrate-mail-licensing.png)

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

![Migration Options](../img/59-migrate-mail-options.png)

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

![Migration Settings](../img/60-migrate-mail-settings.png)

Esta tela cuida do que não é conteúdo: regras, delegações, permissões e configurações da caixa. É onde o usuário mais sente falta de algo depois do corte.

| Opção | O que faz | Cuidado |
|---|---|---|
| **Migrate Mailbox Rules** | Migra as regras da caixa | Apaga as regras que já existem no destino antes de copiar. O Autodiscover do destino precisa funcionar. Regras com condição não suportada precisam ser refeitas à mão |
| **Migrate Mailbox Delegation** | Migra os delegados (quem gerencia a agenda ou a caixa de outra pessoa) | O delegado precisa existir e estar casado no destino, senão dá erro |
| **Enable Automapping for shared mailboxes** | A caixa compartilhada aparece sozinha no Outlook de quem tem acesso total | O usuário não consegue fechar essa caixa no Outlook. Só o admin tira |
| **Migrate Folder Permissions** | Migra as permissões de pasta, como calendário compartilhado | Se a permissão já existir no destino, fica a mais aberta das duas |
| **Migrate Auto Reply** | Migra a resposta automática e a configuração dela | |
| **Migrate Litigation Hold Settings** | Liga a retenção no destino quando ela está ligada na origem | Precisa de licença que suporte retenção. A Quest recomenda usar só na última passada, para a pasta de itens recuperáveis não crescer a cada delta |
| **Synchronize x500 Addresses** | Copia e sincroniza os endereços X500 | Vem marcada. Sem ela, responder e-mail ou reunião antiga pode voltar com NDR, e o X500 teria que ser feito à mão. Em conta sincronizada do AD local, o ODM não consegue gravar e gera um aviso por caixa em toda passada, mesmo com o X500 já presente (ver [o delta no laboratório](#2-o-delta-no-laboratório)) |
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

![Sensitivity labels](../img/61-migrate-mail-labels.png)

O fluxo completo de rótulos, que vem antes da migração, está no [guia de rótulos](rotulos.md). Resumo:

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

![Mail Flow](../img/62-migrate-mail-flow.png)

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
| Nova passada em caixa que **já passou pelo Switch** | **Manage desmarcado**, para não inverter o encaminhamento ([o caso do lab](#72-o-encaminhamento-invertido-depois-do-switch)) |

### Mail Folders (tela 7)

![Mail Folders](../img/63-migrate-mail-folders.png)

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

![Date Range](../img/64-migrate-mail-date-range.png)

Ao marcar **Only migrate mail within specified date range**, aparecem dois campos: excluir e-mail antes de uma data e excluir e-mail depois de uma data. Sem marcar, vai todo o histórico.

> [!IMPORTANT]
> **Date Range não é o delta.** O incremental o ODM faz sozinho: ao rodar a migração de novo na mesma caixa, ele leva só o que é novo ou mudou desde a passada anterior. O Date Range é um **filtro que exclui e-mail**. Usar a data para "fazer o delta" perde mudanças em itens antigos (um e-mail antigo movido de pasta, por exemplo) e deixa o destino diferente da pré-carga.

#### Como a data é contada

| Ponto | Comportamento | Fonte |
|---|---|---|
| **Data de fim** | **Não entra** no intervalo. Com fim em 13/07, vai até 13/07 às 00:00, e nada do dia 13 | [Quest KB 231350](https://support.quest.com/on-demand-migration/kb/231350) |
| **Qual data do item** | O motor usa a data de recebimento; sem ela, a data de criação | [Quest KB 312277](https://support.quest.com/on-demand-migration/kb/312277) |
| **Contagem na tela** | A coluna de itens a migrar já é calculada com os filtros (data, tipo de conteúdo, pastas) | [Quest KB 312277](https://support.quest.com/on-demand-migration/kb/312277) |
| **Apagar uma data já preenchida** | Bug conhecido das notas de versão: o assistente não deixa terminar. A saída é fechar e criar a tarefa de novo | Release notes da Quest |

Para lembrar: **o fim é exclusivo**. Quem quer o dia 13 inteiro coloca 14 como fim.

#### Os desenhos mais comuns

| Desenho | Como fica | Quando usar |
|---|---|---|
| **Tudo** | Caixa desmarcada | O padrão, quando o cliente não tem regra de guarda e o prazo é confortável |
| **Só os últimos anos** | Excluir antes de uma data, por exemplo de 5 anos atrás | Cliente com política de guarda, ou que quer reduzir volume. O resto fica na origem ou num backup |
| **Recente primeiro** | Uma tarefa só com os últimos 30 a 90 dias; depois outra com o histórico antigo | Prazo apertado: o usuário entra no destino já com o que usa no dia a dia, e o histórico chega nos dias seguintes |
| **Antigo para o arquivo morto** | Cenário Primary → Archive, excluindo o que é mais novo que a data de corte | Caixa perto do limite: o histórico vai direto para o arquivo morto do destino |

#### O desenho "recente primeiro", passo a passo

Com o corte numa sexta, 30/01, e as caixas grandes demais para migrar tudo antes:

| Tarefa | Filtro | Quando roda |
|---|---|---|
| 1. Recente | Excluir antes de **01/11** | Semanas antes do corte, com deltas até o corte |
| 2. Histórico | Excluir depois de **01/11** | Depois do corte, com calma |

A **mesma data** é a fronteira das duas tarefas. Como o fim é exclusivo, a tarefa 2 vai até 01/11 às 00:00 e a tarefa 1 começa em 01/11 às 00:00: nada fica de fora e nada se repete. Usar datas diferentes nas duas tarefas é o jeito mais fácil de abrir um buraco no histórico.

Os deltas da tarefa 1 usam o **mesmo filtro** dela. Trocar o filtro entre as passadas de uma mesma tarefa deixa o destino inconsistente, e fica difícil explicar depois por que um item está ou não está lá.

#### Dicas e cuidados

- **O que fica de fora fica só na origem.** Quando a origem for desligada, esse e-mail some, a não ser que tenha sido exportado, retido ou migrado depois. A decisão de não levar o histórico precisa dizer também onde ele vai ficar guardado e por quanto tempo.
- **Registre a decisão e quem aprovou.** Filtro de data é decisão do cliente (jurídico, compliance, diretoria), não do migrador.
- **Avise o usuário.** "Seus e-mails anteriores a novembro chegam na semana seguinte ao corte" evita dezenas de chamados de "sumiu meu e-mail".
- **O filtro também é varredura.** Para saber o que está dentro do intervalo, a ferramenta lê a caixa inteira. Uma passada filtrada é mais leve na cópia, mas não pula a leitura.
- **Confira a agenda no piloto.** O texto da opção fala em *mail*. Antes de usar em produção, teste no piloto o que acontece com reuniões recorrentes e com reuniões antigas, e conte os itens do calendário dos dois lados.
- **Mail Sync.** A Quest lançou uma sincronização de mudanças entre origem e destino e diz que ela [reduz a necessidade de filtrar por data nas primeiras tarefas](https://www.quest.com/community/on-demand/f/forum/32937/on-demand-migration---mail-sync---new-feature-spotlight). Vale conferir se a região do cliente já tem esse recurso antes de desenhar um "recente primeiro".

**Exemplos:**
- Escritório de 80 pessoas, sem regra de guarda e com um mês até o corte: tudo.
- Distribuidora com política interna de guardar 5 anos de e-mail: excluir o que tem mais de 5 anos, com a decisão registrada e a origem retida pelo prazo combinado.
- Empresa comprada que precisa estar no tenant novo em duas semanas, com caixas de 30 GB: recente primeiro, e o histórico migra depois do corte.
- Diretor com a caixa perto do limite de 100 GB: Primary → Archive com o que tem mais de 2 anos, numa tarefa separada da principal.

**Padrão que uso:** caixa desmarcada, todo o histórico, em todas as passadas. Filtro de data só com pedido do cliente ou com prazo que não comporta a migração inteira antes do corte, e nunca como substituto do delta.

### Notification (tela 9)

![Notification](../img/66-migrate-mail-notification.png)

Manda um e-mail quando a tarefa termina (**Send notification email once the task is completed**), ou só quando ela falha (**Only in a case of failure**), para os endereços em **Recipients**. O campo já vem com o e-mail de quem está logado.

**Padrão que uso:** em projeto, aviso só em caso de falha, para uma caixa do time de migração e não para o e-mail pessoal de alguém. Numa onda com centenas de caixas, aviso de sucesso vira ruído. No lab, tanto faz.

### Reporting (tela 10)

![Reporting](../img/65-migrate-mail-reporting.png)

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

![Schedule](../img/67-migrate-mail-schedule.png)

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

## 2. O delta no laboratório

**Objetivo:** levar para o destino o que chegou na origem depois da pré-carga de 27/11 e provar, com o kit de validação, que o destino ficou igual à origem.

**Pré-requisitos:** a pré-carga feita, o X500 já resolvido pelo Entra Connect ([guia do Entra Connect](../entra-connect/regras-e-x500.md)) e um e-mail de teste do Teste Nexus 1 para o Teste Nexus 2, enviado na origem antes do delta, para o teste do X500 depois do Switch.

### 2.1 A validação antes do delta: o que faltava

Uma semana depois da pré-carga, o kit mostrou falhas nas camadas Pastas e Amostra. A data de cada e-mail não encontrado explicou todas:

| E-mail não encontrado no destino | Data | Depois do *Last Synced* (27/11, 23:50 UTC)? |
|---|---|---|
| Notificações *Nova despesa* do fluxo do Power Platform | 30/11 a 02/12 | Sim |
| *You've joined the Projeto Nexus - Grupo* | 30/11 | Sim |
| *You now have Audio Conferencing...* | 26/11 | Não, e **foi encontrado** |

Para lembrar: antes de tratar uma falha de validação como erro de migração, compare a data dos itens com o *Last Synced* da caixa. Item mais novo que a última passada é trabalho para o delta.

### 2.2 A tarefa

| Escolha | Valor |
|---|---|
| Nome | `Piloto \| Onda 1 \| E-mail delta 1` |
| Template | `Mail - Pré-carga padrão`, com *Go to Summary step* desmarcado para revisar tela por tela |
| Licensing Plan | Desmarcado (as contas já tinham licença) |
| Migration Options | Os quatro tipos de conteúdo e Refresh marcados; Recoverable Items, Safe Sender e Reset desmarcados |
| Migration Settings | Rules, Delegation, Automapping, Folder Permissions, x500 e Calendar Deletes marcados; Auto Reply e Litigation Hold desmarcados |
| Mail Flow | Manage, Apply, *From target to source* |
| Date Range | Desmarcado |

### 2.3 O resultado

| Item | Resultado |
|---|---|
| Duração | 15 minutos para as 3 caixas (cerca de 4 minutos por caixa, para copiar de 2 a 8 itens). Quase todo o tempo é preparação, não cópia |
| Caixas | 3 *Migrated*, nenhuma *Failed* ou *Migrated with Issues* |
| Eventos | 247 informativos, 3 resumos (um por caixa) e 3 avisos |

**Os 3 avisos:** *"The object is on-premise mastered and it is unable to set the x500 on the target."* Um por caixa, a mesma mensagem da pré-carga. O ODM **não confere se o X500 já existe** antes de tentar gravar: tenta, o Exchange Online recusa porque a conta é sincronizada, e ele registra o aviso. Nas 3 caixas o X500 já estava lá, vindo do AD, e o kit confirmou.

> [!TIP]
> Em projeto com contas sincronizadas, esse aviso aparece em toda passada e em toda caixa. Numa onda de 500 caixas, são 500 avisos iguais, e um aviso de verdade se perde no meio. O desenho que eu usaria: resolver o X500 pelo AD antes da pré-carga, conferir com o kit e desmarcar *Synchronize x500 Addresses* no template de delta, com o motivo registrado.

### 2.4 A validação depois do delta

| Usuário | Resultado |
|---|---|
| **Teste Nexus 2** | 100%: pastas, itens do kit e amostra. O e-mail *Teste X500 - responder depois do corte* chegou, achado pelo Message-ID |
| **Teste Nexus 3** | Tudo OK. A Inbox do destino tem 1 a mais: o aviso de grupo que o próprio destino gerou |
| **Teste Nexus 1** | Amostra toda encontrada e itens do kit OK, mas diferença na contagem da Inbox (26 x 20) e dos calendários |
| **X500 (os 3)** | Presente e resolvendo para a caixa certa no destino |

**O caso do Teste Nexus 1.** Ele foi a única conta aberta no Outlook na web, para enviar o e-mail de teste. O primeiro acesso configurou idioma e fuso e criou o calendário *United States holidays* (88 itens) na origem. A diferença nas contagens está nesses itens:

| Pasta | Estatística do Exchange (o que o kit compara) | Mensagens e eventos reais (Graph) |
|---|---|---|
| Inbox | 26 | 12 |
| Calendários | 99 | 87 |

A estatística de pasta conta também itens ocultos que o Outlook cria. Todos os e-mails reais da amostra foram encontrados no destino, e as duas contas que não foram abertas deram 100%. A conclusão é que a diferença está em itens de sistema criados pelo primeiro acesso, e não em e-mail perdido. É uma conclusão por evidência, e não uma conferência item por item.

### 2.5 Lições do delta

1. **Data antes de diagnóstico.** Item que falta e é mais novo que a última passada não é erro: é o delta.
2. **O template garante as mesmas escolhas em todas as passadas.** Mas revise tela por tela na primeira vez, porque ele pode ter escolhas de pré-carga que não servem para o delta.
3. **Aviso repetido em toda caixa costuma ser de configuração, não de conteúdo.** Leia um, entenda e decida se ele deve continuar aparecendo.
4. **Entrar na caixa do usuário muda a caixa.** O primeiro acesso cria itens. Num piloto, valide antes de entrar como o usuário, ou use uma conta só para testes de uso.
5. **Contagem de pasta não é contagem de mensagens.** Para comparar o que o usuário vê, conte mensagens e eventos, e não a estatística da pasta.

---

## 3. A passada final

**Objetivo:** fazer a última cópia antes do corte, levando também o que só faz sentido no dia da troca.

**Pré-requisitos:** o delta validado ([seção 2](#2-o-delta-no-laboratório)) e o corte combinado com o "cliente" (no lab, eu mesmo).

### 3.1 A tarefa

![Opções da passada final](../img/80-mail-final-opcoes.png)

| Escolha | Valor | Por quê |
|---|---|---|
| Nome | `Piloto \| Onda 1 \| E-mail passada final` | Nome que diz a onda e a etapa, para achar no histórico de tarefas |
| Migration Options | As mesmas do delta, mais **Migrate Safe Sender and Blocked List** | A lista de remetentes confiáveis e bloqueados é a última coisa que o usuário mexeu na origem. Levar no fim garante a versão do dia |
| Migration Settings | As mesmas do delta | Sem Auto Reply e Litigation Hold, porque nenhuma caixa do piloto usava |
| Mail Flow | Mantido **From target to source** | A inversão é trabalho do Switch, não da passada final |

O aviso da tela diz que o Safe Sender "deixa a migração bem mais lenta". Por isso a escolha comum é ligar essa opção só uma vez, na passada final. Isso é decisão de projeto, não regra da Quest ([seção sobre o Safe Sender](#safe-sender-só-na-passada-final-ou-também-antes)).

### 3.2 O resultado

![Resultado da passada final](../img/81-mail-final-resultado.png)

| Item | Delta 1 | Passada final |
|---|---|---|
| Duração | 15 minutos | **9 minutos** |
| Caixas | 3 *Migrated* | 3 *Migrated* |
| Eventos | 247 informativos, 3 resumos, 3 avisos | 246 informativos, 3 resumos, 3 avisos |
| Avisos | X500 em conta sincronizada | Os mesmos 3, já explicados na [seção 2.3](#23-o-resultado) |

Mesmo com o Safe Sender ligado, a passada final foi mais rápida que o delta, porque havia ainda menos para copiar. Com caixas pequenas, o custo do Safe Sender não aparece. Num projeto real, a forma de saber é medir numa caixa de piloto com uso de verdade, antes de decidir para a onda inteira.

---

## 4. O Switch: trocar o endereço de entrega

**Objetivo:** fazer o e-mail que ainda chega na caixa da origem seguir para a caixa do destino, que passa a ser a caixa de verdade do usuário.

**Pré-requisitos:** passada final concluída, o usuário avisado de que vai trabalhar no destino a partir de agora e o encaminhamento externo **liberado na origem** ([seção 7](#7-o-encaminhamento-entre-tenants-provar-que-o-e-mail-chega)).

### 4.1 Por que o Switch existe

O corte não desliga a origem. Durante dias, semanas ou meses, os remetentes continuam mandando e-mail para o endereço antigo: contatos externos com o endereço salvo, sistemas que mandam alerta, listas de distribuição, respostas a conversas antigas. Enquanto a caixa da origem existir, esse e-mail cai lá.

Pense nos Correios. Quem muda de casa não espera todo mundo atualizar o endereço: pede para os Correios redirecionarem a correspondência da casa antiga para a nova. O Switch é esse pedido. A casa antiga continua existindo, mas nada fica parado nela.

| | Antes do Switch | Depois do Switch |
|---|---|---|
| Caixa que o usuário usa | Origem | **Destino** |
| Encaminhamento | Destino → origem | **Origem → destino** |
| E-mail enviado para o endereço antigo | Fica na origem | Segue para o destino |
| Estado da caixa no ODM | *Migrated* | **Switched** |

Por que não apagar a origem de uma vez:

- **Rollback.** Se algo der errado no corte, voltar é inverter o encaminhamento. Com a caixa apagada, não há volta.
- **E-mail atrasado.** Mensagens em fila, sistemas que reenviam e servidores de terceiros com cache de rota continuam entregando na origem por um tempo.
- **Domínio.** Se o domínio próprio ainda está verificado na origem, o MX ainda aponta para lá. O Switch cobre esse intervalo até o domínio mudar de tenant.

O fim dessa história é a limpeza: no pós-corte, a caixa da origem é trocada por um contato de e-mail (*mail contact*) que aponta para o destino. O encaminhamento continua funcionando sem ocupar licença.

### 4.2 O assistente tela por tela

| Tela | Print |
|---|---|
| Start | ![Start](../img/82-switch-start.png) |
| Mail Flow | ![Mail Flow](../img/83-switch-mail-flow.png) |
| Notification | ![Notification](../img/84-switch-notification.png) |

| Tela | Opção | Escolha no lab | Explicação |
|---|---|---|---|
| Start | Task Name | `Piloto \| Onda 1 \| Switch` | Sem template: o Switch é feito poucas vezes e cada uma merece revisão |
| Mail Flow | Mail forwarding direction | **From source to target** | É a inversão. A origem passa a encaminhar para o destino |
| Mail Flow | Custom domain for forwarding | Em branco | Em branco, o ODM usa o SMTP principal da caixa no destino. No lab, é o `.onmicrosoft.com` do destino, que sempre roteia certo. Num projeto em que o domínio próprio muda de tenant no corte, informar aqui o `.onmicrosoft.com` do destino evita encaminhar para um domínio que ainda está na origem |
| Mail Flow | Mark "Mailbox State" column as Switched | Marcado | Muda o estado da caixa no ODM para *Switched*. É o que mostra, na lista, quem já foi cortado. Numa onda grande, é o controle do corte |
| Notification | Send notification to original mailboxes | Desmarcado | Manda um aviso para a caixa antiga depois do Switch |
| Notification | Send notification to new mailboxes | Desmarcado | Manda um aviso para a caixa nova |
| Schedule | Run now | Run now | |

**Sobre as notificações.** Num projeto real eu marcaria as duas, com o texto combinado com o cliente: a caixa antiga recebe "sua caixa mudou, use o novo endereço", e a nova recebe as boas-vindas com o que fazer no primeiro acesso. No lab, ninguém leria.

### 4.3 O resultado

![Tarefa do Switch](../img/85-switch-tarefa.png)

![Caixas como Switched](../img/86-switch-caixas-switched.png)

| Item | Resultado |
|---|---|
| Tarefa | *Completed*, com a operação *Mail delivery switched to the target mailbox* |
| Estado das caixas | 3 *Switched* |
| Coluna Mail Flow | *To target* nas 3 |

---

## 5. O teste do X500 de ponta a ponta

**Objetivo:** provar que responder a um e-mail antigo, migrado da origem, chega na caixa certa do destino. É o caso que dá o erro IMCEAEX quando o X500 falta ([guia do Entra Connect](../entra-connect/regras-e-x500.md#6-o-caso-do-x500)).

**Pré-requisitos:** um e-mail enviado **na origem** antes da migração (no lab, *Teste X500 - responder depois do corte*, do Teste Nexus 1 para o Teste Nexus 2, em 03/12), migrado pelo delta, e o Switch feito.

### 5.1 O teste

1. Entrar no Outlook na web do **destino** como Teste Nexus 2 (janela anônima, para não misturar contas).
2. Abrir o e-mail antigo e clicar em *Reply*. O remetente desse e-mail foi gravado na origem com o LegacyExchangeDN da origem, e não com um endereço SMTP.
3. Passar o mouse no destinatário. O cartão mostra para quem o Exchange do destino resolveu o endereço.
4. Enviar e conferir a chegada na caixa do Teste Nexus 1 no destino.

![Cartão do destinatário no destino](../img/87-x500-cartao-destino.png)

![Resposta recebida no destino](../img/88-x500-resposta-recebida.png)

### 5.2 O que o teste mostrou

| Conferência | Resultado |
|---|---|
| Cartão do destinatário | Teste Nexus 1 com o e-mail **do destino** |
| Entrega | A resposta chegou na caixa do Teste Nexus 1 no destino, sem NDR |
| Conversa | Agrupada com o e-mail original, que aparece como *You*: o original foi migrado e reconhecido como enviado pelo próprio usuário |

**Ressalva honesta.** O cartão sozinho não diz *por que* o endereço resolveu. Pode ter sido o X500, ou o ODM pode ter reescrito o endereço do remetente ao copiar o item. A prova de que o X500 funciona por si veio do kit de validação, que pergunta ao Exchange do destino quem tem aquele endereço X500 e recebe a caixa certa ([seção 6](#6-a-validação-depois-do-switch)). As duas evidências juntas fecham o caso.

---

## 6. A validação depois do Switch

**Objetivo:** conferir, por comando e não por clique, que o encaminhamento ficou do jeito certo e que o X500 resolve.

Kit de validação, camada **Caixa** apenas (toolkit, opção 11, depois 4 *Validar*, contas `teste.nexus1,teste.nexus2,teste.nexus3`, camadas personalizadas).

| Conferência | Nexus 1 | Nexus 2 | Nexus 3 |
|---|---|---|---|
| Encaminhamento da origem | Para a caixa do destino ✅ | Para a caixa do destino ✅ | Para a caixa do destino ✅ |
| Encaminhamento do destino | Nenhum ✅ | Nenhum ✅ | Nenhum ✅ |
| X500 da origem no destino | Presente ✅ | Presente ✅ | Presente ✅ |
| Endereço antigo resolve no destino | Na caixa certa ✅ | Na caixa certa ✅ | Na caixa certa ✅ |
| Permissões do calendário | Iguais ✅ | Iguais ✅ | Iguais ✅ |

As contagens de itens confirmam a lição do delta. O Teste Nexus 2, aberto no destino para o teste do X500, passou de 28 itens na origem para 119 no destino: o primeiro acesso configurou idioma e fuso e criou itens de sistema, como já tinha acontecido com o Teste Nexus 1 na origem. O Teste Nexus 3, que ninguém abriu, ficou em 27 contra 28. Por isso a contagem fica como informação no kit, e não como OK ou falha.

> [!IMPORTANT]
> **Esta validação confere a configuração, não a entrega.** Tudo acima estava certo, e mesmo assim o e-mail mandado para o endereço antigo não chegava, como um envio real mostrou em 29/12. O teste de envio faz parte da validação depois do Switch: [seção 7](#7-o-encaminhamento-entre-tenants-provar-que-o-e-mail-chega).

### 6.1 Lições do corte

1. **O Switch não desliga nada.** Ele troca o caminho do e-mail. A origem continua existindo até a limpeza.
2. **Encaminhamento confere-se nos dois lados.** A origem tem que apontar para o destino, e o destino não pode apontar de volta, ou o e-mail entra em laço.
3. **Domínio personalizado é decisão do corte.** Em branco funciona quando o SMTP principal do destino roteia sozinho. Se o domínio próprio muda de tenant, use o `.onmicrosoft.com`.
4. **Teste o X500 com e-mail criado na origem.** Um e-mail criado no destino não prova nada, porque já nasce com endereço do destino.
5. **Uma evidência visual e uma por comando.** O teste no Outlook mostra que funciona para o usuário; o kit mostra por que funciona.

---

## 7. O encaminhamento entre tenants: provar que o e-mail chega

**Status:** ✅ Origem para destino (depois do Switch) provado com envio real em 30/12/2026. 🟧 Destino para origem (antes do Switch): bloqueio provado e primeira trava liberada; **falta liberar a segunda e confirmar a entrega** ([seção 7.4](#74-o-sentido-contrário-destino-para-a-origem-em-andamento)).

### Objetivo

Garantir que o e-mail mandado para a caixa que o usuário **não** abre chegue na caixa que ele abre, nos dois momentos do projeto. A validação da [seção 6](#6-a-validação-depois-do-switch) conferiu a **configuração** e deu tudo certo. Semanas depois, um envio real mostrou que o e-mail não chegava.

> [!CAUTION]
> **ALERTA: confira antes da pré-carga e antes do Switch, nos DOIS tenants.**
>
> O ODM pode mostrar **Completed**, o encaminhamento pode aparecer ligado, e mesmo assim **o e-mail não chegar**. Quem barra é o Microsoft 365 do tenant de onde o e-mail **sai**, em duas travas independentes:
>
> 1. **Remote domains** (Exchange admin center): para **onde** se pode encaminhar.
> 2. **Política de spam de saída** (Microsoft Defender): **quem** pode encaminhar.
>
> No lab, o *Remote domains* dos **dois** tenants estava bloqueado. Na primeira trava, o e-mail some **sem aviso para ninguém**.
>
> **Depois de migrar o primeiro usuário, envie um e-mail de verdade para o endereço antigo dele e confirme que chegou na caixa nova**, antes de seguir com os outros.

### Pré-requisitos

- Acesso de administrador ao Exchange admin center e ao Microsoft Defender **nos dois tenants**.
- O acordo do time de segurança: liberar encaminhamento externo é uma exceção de segurança. O pedido é só para o domínio do outro tenant e só para as contas em migração.
- Uma conta para enviar e outra para receber, que não sejam a mesma pessoa.

### 7.1 Conceitos: quem encaminha e quem barra

**A regra do encaminhamento:** a caixa que a pessoa não abre manda para a caixa que ela abre. No Switch, a caixa que ela abre muda, e a direção inverte.

| Momento | O usuário abre | Quem encaminha | Onde liberar as travas | Domínio a liberar |
|---|---|---|---|---|
| Da pré-carga ao Switch | Origem | Destino → origem | No **destino** | O da origem |
| Depois do Switch | Destino | Origem → destino | Na **origem** | O do destino |

É uma ponte temporária. Ela só deixa de ser necessária quando o domínio da empresa muda de tenant e o e-mail passa a chegar direto na caixa nova.

**As duas travas.** Pense em dois seguranças na saída de um prédio: o primeiro pergunta *para onde vai a carta*, o segundo pergunta *quem está mandando*. Os dois precisam deixar. Na documentação da Microsoft, quando uma configuração permite e outra bloqueia, [normalmente vale o bloqueio](https://learn.microsoft.com/en-us/defender-office-365/outbound-spam-policies-external-email-forwarding).

| | Trava 1: Remote domains | Trava 2: política de spam de saída |
|---|---|---|
| **Onde fica** | Exchange admin center > Mail flow > Remote domains | Defender > Anti-spam policies (`security.microsoft.com/antispam`) |
| **Controla** | **Para onde** se pode encaminhar | **Quem** pode encaminhar |
| **No rastreio** | *Drop*, `RESOLVER.MSGTYPE.AF; handled AutoForward addressed to external recipient` | *Fail*, `550 5.7.520 ... Your organization does not allow external forwarding ... AS(7555)` |
| **Aviso a quem enviou** | Nenhum | O Exchange gera um aviso de não entrega (NDR), mas **ele pode não chegar** ([ver o caso em aberto](#resolução-de-problemas-do-encaminhamento)) |
| **A cada nova onda** | Não muda | **Precisa incluir as contas novas** |

> [!WARNING]
> **O valor *Automatic - System-controlled* engana.** Parece que permite, mas a Microsoft diz que ele equivale a *Off* em organizações novas e pode equivaler a *On* em algumas antigas. O resultado depende do tenant. Para as contas em migração, use **On** de forma explícita.

### 7.2 O encaminhamento invertido depois do Switch

O Teste Nexus 1 tinha passado pelo Switch em 07/12. Em 29/12, uma nova tarefa de e-mail para testar rótulos usou o template `Mail - Pré-carga padrão`. A tarefa terminou como *Completed*, e a caixa do **destino** passou a mostrar que encaminhava para a **origem**:

![Aviso de encaminhamento na caixa do destino, apontando para a origem](../img/93-encaminhamento-invertido.png)

**Causa provável, não confirmada:** o template foi feito para antes do corte e traz *Manage Mail Forwarding* com *From target to source*. A tela Mail Flow daquela tarefa não foi registrada antes do Finish.

**O conserto:** refazer o **Switch Mailboxes** só daquela caixa.

| Tela | Escolha |
|---|---|
| Start | Sem template, nome `Correcao encaminhamento Nexus 1` |
| Mail Flow | **From source to target**, domínio personalizado em branco, *Mark as Switched* marcado |

A tarefa levou cerca de 2 minutos. Depois, em **Settings > Mail > Forwarding** do Outlook, a origem aparecia encaminhando para o destino e o destino estava desligado.

**Para não repetir:** em caixa *Switched*, qualquer nova passada de e-mail vai com **Manage Mail Forwarding desmarcado**. Vale ter um template próprio para o pós-corte.

### 7.3 Passo a Passo: a origem não entregava para o destino

Com a direção certa, faltava provar a entrega. O método serve para qualquer problema de e-mail: **testar, procurar, rastrear, ler o motivo, corrigir o mínimo e testar de novo.**

**1. Testar com um envio real.** Do Teste Nexus 2 do destino para o endereço **antigo** do Teste Nexus 1 (`teste.nexus1@<origem>.onmicrosoft.com`), digitado inteiro: a sugestão do Outlook pode ser a caixa nova.

**2. Procurar nas duas caixas**, em *Focused*, *Other* e *Junk Email*. O e-mail não estava em nenhuma, e ninguém recebeu aviso.

**3. Rastrear no tenant que encaminha.** Exchange admin center da **origem** > **Mail flow > Message trace** > *Messages received by my primary domain in the last day*. O e-mail estava como **Failed**. Dois e-mails do dia anterior para o Teste Nexus 2 também: o bloqueio já existia **antes** do problema da seção 7.2.

**4. Ler o motivo** em **Message events**:

![Rastreio com o Drop por encaminhamento externo](../img/94-trace-remote-domains.png)

O *Redirect* mostra que o Switch funcionou. O *Drop* logo depois mostra que o tenant de origem descartou a mensagem por ser encaminhamento para fora.

**5. Corrigir a trava 1.** Em **Mail flow > Remote domains**, o *Default* (`*`, qualquer domínio) estava com *Not allow automatic forwarding*:

![Remote domain Default bloqueando o encaminhamento](../img/95-remote-domains-default.png)

O *Default* **não foi alterado**, porque isso abriria o encaminhamento para toda a internet. A correção foi uma exceção:

| Campo de **Add a remote domain** | Valor |
|---|---|
| Name | `Tenant destino ODM` |
| Remote domain | `<destino>.onmicrosoft.com` |
| Email reply types | **Allow automatic forwarding** marcado |
| Message reporting | *Allow non-delivery reports* marcado (já vem assim) |
| Text and character set | Padrão |

**6. Testar de novo.** O e-mail continuou sem chegar, mas o motivo **mudou**:

![Rastreio com o erro 5.7.520](../img/96-trace-spam-saida.png)

A primeira trava estava resolvida e revelou a segunda.

**7. Corrigir a trava 2.** No Defender da **origem**, **Anti-spam policies > Create policy > Outbound**:

| Tela | Valor |
|---|---|
| Name | `Encaminhamento contas migradas ODM` |
| Users | `teste.nexus1` e `teste.nexus2` da origem. *Groups* e *Domains* vazios, porque os campos se somam com **And** |
| Automatic forwarding rules | **On - Forwarding is enabled** |
| Limites | `0`, que usa o padrão da Microsoft |

![Encaminhamento ligado na política de saída](../img/97-politica-saida-encaminhamento.png)

A política padrão ficou como estava. Em projeto, use um **grupo** com as contas migradas no lugar de usuários soltos.

**8. Testar pela última vez.** Chegou. O campo *To* mostra o endereço **antigo**, e a mensagem está na caixa **nova**:

![E-mail entregue na caixa nova](../img/98-entrega-caixa-nova.png)

| Teste | Data | Resultado na origem | O que barrou |
|---|---|---|---|
| *Mandei para o antigo* | 29/12, 13h49 | Failed, sem aviso | Remote domains |
| *Teste depois da liberacao* | 30/12, 11h51 | Failed, 5.7.520 | Política de spam de saída |
| *Teste depois da segunda trava* | 30/12, 12h59 | **Entregue na caixa nova** | Nada |

> [!NOTE]
> O Teste Nexus 3 também passou pelo Switch, mas ficou fora da política de saída. O encaminhamento dele deve continuar bloqueado (dedução, não testado). É o que acontece com uma onda nova quando ninguém atualiza a política.

### 7.4 O sentido contrário: destino para a origem (em andamento)

É a direção usada **da pré-carga ao Switch**. O *Remote domains* do destino também só tinha o *Default*, bloqueado.

**A caixa do teste.** Os três usuários do piloto já tinham passado pelo Switch, e inverter o encaminhamento deles estragaria a seção 7.3. O teste usou a `LAB-Compartilhada-Cloud`, que não passou pelo Switch e encaminha do destino para a origem, como pedia a [migração dela em 08/12](grupos-e-objetos.md).

![Encaminhamento para a origem sem guardar cópia](../img/99-encaminhamento-sem-copia.png)

> [!CAUTION]
> **Repare em *Deliver message to both* desmarcado.** A caixa não guarda cópia do que encaminha. Se uma trava barrar, o e-mail **não fica em lugar nenhum**.

| Etapa | Data | Resultado |
|---|---|---|
| Envio *Teste sentido contrario* | 30/12, 13h52 | Failed: o mesmo *Drop* da trava 1, sem aviso e sem cópia. **E-mail perdido** |
| Trava 1 no destino: remote domain `Tenant origem ODM`, para `<origem>.onmicrosoft.com` | 30/12 | Criado |
| Envio *Teste contrario 2* | 30/12, 17h37 | Voltou o aviso *"Your email couldn't be forwarded"*: passou da trava 1 e foi barrado de novo |

**Pendente:**

- [ ] Confirmar o código do aviso. O esperado é `5.7.520`, da trava 2, mas ele não aparece no trecho registrado.
- [ ] Ver a política de spam de saída do destino e criar a exceção só para essa caixa.
- [ ] Repetir o envio e confirmar a **entrega na caixa da origem**.

### Resolução de Problemas do encaminhamento

| Sintoma | Causa | O que fazer |
|---|---|---|
| Caixa do destino mostra *Forwarding* para a origem depois do Switch | Provável tarefa com o template da pré-carga | Refazer o Switch só da caixa ([7.2](#72-o-encaminhamento-invertido-depois-do-switch)) |
| ODM *Completed*, encaminhamento ligado, e-mail não chega e ninguém recebe aviso | Trava 1, *Remote domains* | Exceção para o domínio do outro tenant |
| Rastreio com `550 5.7.520 ... AS(7555)` | Trava 2, política de spam de saída | Política *Outbound* só para as contas migradas |
| *Delivered* no tenant de quem enviou, mas o e-mail não chegou | Cada tenant só enxerga o próprio trecho | Rastrear também no tenant que **encaminha** |
| E-mail recente não aparece no Message trace | A busca terminava antes do envio | Conferir o **End date** e pesquisar de novo. *Refresh* pode repetir o intervalo antigo |
| Liberou e continua barrando | Outra trava, ou a mudança ainda não valeu | Ler o motivo de novo: se mudou, é a próxima trava |

**Em aberto: o aviso de erro que não chegou.** No teste de 30/12 às 11h51, o rastreio da origem diz que o NDR foi enviado ao Teste Nexus 2. No rastreio do destino, esse aviso (*Undeliverable*, 11h53) aparece como **Failed**. O motivo ainda não foi investigado. Até lá, não conte com o aviso para descobrir o problema.

### 7.5 Checklist para o projeto

**Antes da pré-carga:**

- [ ] Remote domains nos **dois** tenants: existe exceção para o domínio do outro?
- [ ] Política de spam de saída nos **dois** tenants: as contas da onda estão em uma política com **On**?
- [ ] Segurança do cliente de acordo com as exceções e com a data para removê-las.
- [ ] Envio real para o endereço do **destino** de uma conta de teste: chegou na origem?

**Depois do Switch do primeiro usuário:**

- [ ] Encaminhamento conferido dos dois lados: origem ligada, destino desligado.
- [ ] Envio real para o endereço **antigo**: chegou na caixa nova?

**A cada onda:** contas novas incluídas no grupo da política de saída.

**No fim do projeto:** remover o encaminhamento, os remote domains e as políticas criadas.

### 7.6 Lições

1. ***Completed* quer dizer que a ferramenta terminou, não que o e-mail chega.** O ODM fez a parte dele; quem barrou foi o tenant.
2. **Consertar uma trava pode revelar outra.** Por isso o teste se repete depois de cada correção.
3. **Libere o mínimo.** Um domínio e as contas em migração, nunca o *Default*.
4. **Template tem fase.** O da pré-carga não serve para uma caixa que já passou pelo corte.

### Fontes

- Microsoft: [Control external email forwarding and fix 5.7.520 errors](https://learn.microsoft.com/en-us/defender-office-365/outbound-spam-policies-external-email-forwarding)
- Microsoft: [Remote domains in Exchange Online](https://learn.microsoft.com/en-us/exchange/mail-flow-best-practices/remote-domains/remote-domains)

---

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · [Rótulos](rotulos.md) · **E-mail** · [Grupos e objetos](grupos-e-objetos.md) · [Teams e grupos](teams-grupos.md) · [Power Platform](power-platform.md) · [OneDrive](onedrive.md) · SharePoint *(em breve)*
