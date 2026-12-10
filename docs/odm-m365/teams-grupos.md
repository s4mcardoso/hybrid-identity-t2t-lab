# Guia ODM M365: Teams e grupos

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · [Rótulos](rotulos.md) · [E-mail](email.md) · [Grupos e objetos](grupos-e-objetos.md) · **Teams e grupos** · [Power Platform](power-platform.md) · [OneDrive](onedrive.md) · SharePoint *(em breve)*

**Objetivo:** migrar Teams, grupos do Microsoft 365 e grupos de segurança, escolhendo o caminho certo para cada tipo e preparando o destino antes do conteúdo.

**Pré-requisitos:** contas casadas ([Contas](contas.md)), porque membros, donos e a autoria das mensagens dependem do casamento; licença de Teams no destino.

---

## 1. Teams e grupos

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

![Teams descobertos](../img/69-teams-descoberta.png)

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

![Provision Options](../img/70-teams-provision-options.png)

Se o Team não existe no destino, ele é criado com o nome original. As opções abaixo só valem para os Teams que colidem com um nome que já existe no destino.

| Opção | O que faz | Quando usar |
|---|---|---|
| **Provision a new team... plus suffix** | Cria outro Team com o nome original mais um sufixo, por exemplo "Projeto Nexus Migrated" | **Padrão para Team novo** que colide com um nome do destino. Nunca mistura conteúdo sem querer |
| **Merge to the existing team** | Junta tudo no Team que já existe | Quando o cliente pedir a junção (fusão em que os dois lados tinham o "Comercial" e querem um só) **e** sempre que for **provisionar de novo um Team que nós mesmos já provisionamos**, como no caso do canal privado criado depois da primeira passada ([seção 2.3](#23-o-canal-privado-e-o-novo-provisionamento)). Com o padrão (sufixo), nasceria um "Projeto Nexus Migrated" duplicado |
| **New team display name suffix** | O sufixo usado na primeira opção | Combine com o cliente, porque o usuário vê. Alguns preferem "- Origem" ou o nome da empresa |
| **Teams location** | Região do Team em tenant multi-geo | Só em tenant multi-geo. Fora disso, *Default* |
| **Suppress Group Welcome Message** | Não manda o e-mail "Bem-vindo ao grupo" aos membros | **Sempre marcado.** Sem isso, o usuário recebe o e-mail antes do corte, estranha e abre chamado |

Para dar outro nome ao Team no destino (por exemplo, "Projeto Nexus" virar "PRJ - Nexus"), o caminho é o **Map from file**, e não o sufixo.

#### Filter Options (tela 2)

![Filtro do Provision](../img/71-teams-provision-filter.png)

Filtra o que é provisionado, por exemplo para pular canais arquivados ou com certo nome.

**Exemplo:** uma construtora com canais "Obra 2019" já encerrados que não quer levá-los para o tenant novo.

**Padrão que uso:** desmarcado. O normal é levar a estrutura inteira; filtro só com exclusão combinada e documentada com o cliente.

As telas seguintes (Notification e Schedule) seguem o mesmo padrão do e-mail.

**Nome da tarefa:** `Piloto | Onda 1 | Teams | Provisionamento`.

### Migrate: o assistente tela por tela

São 13 telas. As de SharePoint tratam o site que existe por trás de cada Team.

#### Start (tela 1)

![Start](../img/79-teams-migrate-start.png)

**Nome:** `Piloto | Onda 1 | Teams | Conteúdo`. Na primeira vez, as duas caixas ficam desmarcadas. No fim do assistente, salve a configuração como template (**Teams - Conteúdo padrão**). Nas ondas seguintes, marque **Use the settings from an existing template** e **Go to Summary step**, e a tarefa sai em segundos com o mesmo padrão.

#### Migration Options (tela 2)

![Migration Options](../img/72-teams-migration-options.png)

A tela mais importante do assistente. No print da primeira passada, Team Membership e o term group ainda estão desmarcados; o segundo print é o da segunda passada, com o Archive aberto. A tabela mostra o padrão final, revisado depois das duas passadas.

![Migration Options na segunda passada](../img/tm-03-migration-options.png)

| Opção | Marcar? | O que é e quando usar |
|---|---|---|
| **Channel Posts (Messages)** | Sim | As conversas dos canais. Sempre |
| **Archive** | Não, por padrão | As mensagens arquivadas viram **um arquivo HTML por canal**, exibido numa aba *Conversation History*, e **não chegam como conversa nativa**. As sub-opções definem o corte: *All messages* ou só as mais velhas que 15, 30 ou 60 dias; as mais novas que o corte migram normalmente. Depois de criado, o HTML não é refeito por migrações seguintes. Use só por decisão do cliente, em Team gigante com prazo apertado, e prefira um corte por idade a *All messages* |
| **Migrate Bot Messages** | Sim | Avisos de fluxos, aprovações e formulários. Custo baixo e evita perder histórico que o usuário consulta. Desmarque se o volume de bot for só ruído |
| **Use legacy channel post migration experience** | Não | O método antigo. Num delta, use **o mesmo método da passada anterior**, para não misturar os dois jeitos no destino (é o que diz a dica da própria tela) |
| **SharePoint Content** | Sim | Os arquivos dos canais |
| **Standard (Channel Files Only)** | Padrão | Arquivos dos canais e abas de Word, Excel, PowerPoint e OneNote |
| **Standard and Customized** | Exceção | O site inteiro (listas, páginas, bibliotecas extras). Use quando o painel do Team mostrar *SharePoint Customized: true* ou o Assessment apontar listas e páginas. Abre as telas de listas e versões do SharePoint |
| **Include site level term group** | Sim | Leva o grupo de termos do site (metadados gerenciados). Sem ele, colunas de metadado chegam vazias. Se o site não tiver grupo de termos, o ODM só pula |
| **Planner** | Sim | Os planos e tarefas do Team |
| **Group Mailbox** | Sim | A caixa e o calendário do grupo por trás do Team |
| **Team Membership** | **Sim, sempre** | **Vem desmarcado.** Sem ele, membros e mudanças de papel não migram. Nos deltas, é o que leva quem entrou, quem saiu e quem virou dono. As contas precisam estar casadas (Match) ou migradas antes |

**Padrão que uso:** posts com bots, SharePoint Standard (Customized quando o painel disser *true*) com term group, Planner, Group Mailbox e Team Membership. Archive e corte por idade só por decisão do cliente.

#### SP Permission Options (tela 3)

![SP Permission Options](../img/73-teams-sp-permission.png)

| Opção | Padrão | Por quê |
|---|---|---|
| **Migrate SharePoint user group membership** | Marcado | Leva quem está nos grupos do site (Proprietários, Membros, Visitantes) |
| **Migrate "Everyone" Permissions** | Depende do cenário | **Carve-out** (destino só com a empresa que saiu): marcado, porque "Everyone" no destino são as mesmas pessoas. **Fusão** ou destino com outra empresa: normalmente desmarcado, ou só depois de revisão com a segurança, porque "Everyone" passa a incluir gente da outra empresa. Os eventos confirmam a escolha com *Migration of permissions will include "Everyone" groups* |
| **Migrate permissions** | Marcado | Leva as permissões exclusivas, como uma pasta "Financeiro" que só duas pessoas acessam. Sem isso, a pasta fica aberta para o Team inteiro no destino: **risco de segurança** |
| **Do not migrate Sharing Links permissions** | Padrão | Links de compartilhamento apontam para o tenant antigo e não funcionam no novo |
| **Migrate Sharing Links permissions as direct permissions** | Exceção | Transforma quem tinha acesso por link em permissão direta. Mais lento e espalha acessos que ninguém lembra que deu. Só quando o cliente exigir, como numa área de diretoria que compartilhou muito por link |

#### SP Sensitivity Labels (tela 4)

![SP Sensitivity Labels](../img/74-teams-sp-labels.png)

**Confira sempre o estado desta caixa:** na primeira passada ela veio marcada; na segunda, desmarcada. **Process document sensitivity labels** só fica marcado quando o fluxo de [rótulos](rotulos.md) estiver pronto (consentimento AIP e Match dos rótulos). Marcado antes disso, gera erro ou deixa arquivo sem rótulo. Desmarcado num cliente que usa rótulos com criptografia, os arquivos podem chegar **ilegíveis** no destino, como avisa a própria tela: por isso "o cliente usa rótulos?" é pergunta obrigatória do levantamento.

Com o fluxo pronto:
- **Match and apply corresponding labels**: o padrão.
- **Remove sensitivity labels**: só quando o cliente decidir não levar a classificação, por exemplo na venda de uma divisão em que o comprador tem os próprios rótulos.

A própria tela avisa que só os rótulos aplicados a arquivos do SharePoint são processados.

#### SP List Options (tela 5)

![SP List Options](../img/75-teams-sp-list-options.png)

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

Escolhi Skip no lab, igual ao OneDrive, para manter as duas cargas coerentes. Em projeto, siga o padrão definido pelo time e use a mesma escolha no OneDrive e no Teams. A regra que resume: **destino ainda sem usuários, Overwrite é seguro; destino já em uso (piloto, coexistência), Skip.** Na segunda passada do lab rodei com Overwrite, sem diferença no resultado, porque ninguém usava o destino.

#### SP Version Options (tela 6)

![SP Version Options](../img/tm-07-sp-versoes.png)

| Opção | Quando usar |
|---|---|
| **Latest version only** | Padrão da Quest e o mais rápido. Só com o cliente aceitando perder o histórico de versões |
| **More versions** | **O meio-termo mais usado:** a atual e mais algumas (5 ou 10 é comum). Cobre o "preciso voltar a versão da semana passada" sem explodir tempo e espaço |
| **All versions** | Setores regulados (financeiro, saúde, jurídico) ou contrato que exija histórico completo. Muito mais lento, e cada versão ocupa espaço no destino |

A quantidade de versões é decisão de projeto: fica escrita no plano, igual no OneDrive e no Teams.

Com **More versions**, a tela pede também **quais** versões levar: *Latest version and preceding versions* (padrão) ou *Latest version and daily latest from preceding days*. O próprio assistente lembra que o AutoSave cria várias versões a cada sessão de edição, então "as 5 anteriores" podem ser 5 versões de minutos atrás, quase iguais. **Uso "daily latest"**: são 5 dias diferentes, que é o que o usuário procura quando pede "a versão de segunda-feira". O *Size limit* (80 MB por padrão) faz arquivos maiores levarem só a versão atual. Veja a tela na [seção 3](#3-grupo-do-microsoft-365-sem-team).

#### SP Filter Options (tela 7)

![SP Filter Options](../img/76-teams-sp-filter.png)

Filtra os itens de listas e bibliotecas, por exemplo só arquivos modificados depois de uma data ou sem certa extensão.

**Exemplo:** uma empresa de logística que só quer arquivos dos últimos 3 anos; o resto fica no tenant antigo como arquivo morto.

**Padrão que uso:** desmarcado. Filtro só com decisão escrita do cliente.

#### Archiving Options (tela 8)

![Archiving Options](../img/77-teams-archiving.png)

| Opção | O que faz | Quando usar |
|---|---|---|
| **Archive the source team after migration** | Deixa o Team da origem somente leitura depois de migrar | **Só no corte.** Na pré-carga, paralisa o trabalho do usuário. Exige o papel **Teams Administrator** na conta de serviço da origem; sem ele, a migração conclui, mas o arquivamento é pulado |
| **Archive target team if source team is archived** | Se o Team estava arquivado na origem, chega arquivado no destino | Sempre que a origem tiver Teams arquivados. Mantém o mesmo estado dos dois lados |

**Exemplo:** na fusão de dois bancos, no dia do corte os Teams do banco comprado ficam somente leitura. O usuário consulta o histórico, mas toda conversa nova acontece no tenant novo.

**Padrão que uso:** as duas desmarcadas na pré-carga e nos deltas. Na passada final, *Archive the source team* marcado (combinado com o cliente e com o papel já atribuído). Nunca num delta: **Team arquivado não pode mais ser atualizado nem migrado de novo**, e isso trava o resto da onda.

#### Filter Options (tela 9)

![Filter Options](../img/78-teams-filter.png)

Diferente da SP Filter: esta filtra o lado Teams, canais e **mensagens**. Funciona por **exclusão**: os canais privados e compartilhados **já entram por padrão**, e o filtro serve para tirá-los.

![Filter Options aberto](../img/tm-09-filtro-teams.png)

| Filtro | Para que serve |
|---|---|
| **Items to exclude / include** | Se a lista abaixo tira ou seleciona só aqueles itens. Quase sempre *exclude* |
| **Exclude Private Channels** | Deixa os canais privados para trás, por exemplo para tratá-los numa onda própria por sigilo (RH, jurídico) |
| **Exclude Shared Channels** | Deixa os canais compartilhados para trás. Os que envolvem gente de outras organizações costumam pedir tratamento à parte |
| **Exclude Teams inactive since** | Pula Teams sem atividade desde uma data. Limpeza, com aprovação do cliente |
| **Exclude Messages before** | Não leva mensagens anteriores a uma data. Exemplo: um varejista com 8 anos de conversa que decide levar só os últimos 2 |

**Padrão que uso:** desmarcado. Levar todo o histórico e todos os canais é o padrão; cada filtro é uma decisão de escopo do cliente.

#### Notification, Reporting e Schedule (telas 10 a 12)

O mesmo padrão do e-mail (seção 8): aviso só em caso de falha para uma caixa do time, *Run later* nas ondas e *Schedule* no corte.

![Reporting](../img/tm-10-reporting.png)

No **Reporting**, o *Generate detailed report of migration errors* vem marcado e fica assim: o relatório fica 30 dias na aba Reports, então baixe e guarde no projeto se precisar como evidência. O **Generate AI summary** é novo e fica desmarcado em cliente sem aprovação, porque processa dados da migração com IA. No lab marquei para conhecer.

#### Summary (tela 13)

Diferente do e-mail, **este Summary não lista as opções escolhidas**: só nome, tenants, prioridade e início. A conferência é tela por tela, e o template salvo é o registro do que foi usado. Marque **Save task settings as a template** (o nome é obrigatório). No lab ficaram dois: **Teams - Conteúdo padrão** (primeira passada) e **Teams - Padrão - Delta** (segunda). Nas passadas seguintes, marque *Use the settings from an existing template* e *Go to Summary step*.

**Cuidado com o Back:** ao voltar telas para corrigir uma opção, o assistente desfez escolhas em outras partes da mesma tela (o SharePoint voltou para Standard e o term group desmarcou). Depois de qualquer Back, confira a tela inteira de novo.

### Dicas e cuidados (Teams)

- Resolva os *Exists in target* antes da onda: cada um precisa de uma decisão (sufixo, merge ou renomear).
- Migre as contas antes do Team. O Team Membership e a autoria das mensagens dependem das contas casadas.
- Provisione com antecedência e confira donos e membros no destino com o Team ainda vazio.
- O assistente guarda escolhas da tentativa anterior. Se você cancelar e abrir de novo, confira cada tela, principalmente o conflito (Overwrite ou Skip) e o rótulo, que voltam marcados.

---

## 2. A segunda passada: delta, canal privado e conferência

A primeira passada (30/11) levou o Projeto Nexus com o canal General, 4 membros, 1 arquivo e as mensagens daquele dia. Depois disso a origem continuou em uso, como acontece entre a primeira passada e o corte num cliente. Esta seção mostra o que o delta leva, o que ele não consegue levar sozinho e como provar o resultado.

### 2.1 O que mudou na origem

Com a opção 8 do [toolkit](../../scripts/odm-lab-toolkit/README.md) (*Grupos e Teams do piloto*), o Team ganhou um canal padrão **Projetos** e um canal privado **Privado** (só o dono e o teste.nexus1), cada canal com uma conversa com resposta e um arquivo `.txt`. No Teams admin center, o teste.nexus1 passou de Member para **Owner**.

![Canais na origem](../img/tm-13-origem-canais.png)

O "antes" anotado: 2 canais padrão e 1 privado, 4 membros (2 donos), 2 membros no Privado, uma conversa com resposta em cada canal e um arquivo por canal.

**Lição do toolkit:** a opção 8 falhou no login do Graph no Windows PowerShell 5.1 (*RefreshCacheAsync ... não tem uma implementação*), mesmo numa janela nova e com uma só versão do módulo instalada. O Microsoft Graph 2.41 mudou o jeito de carregar as bibliotecas de login, e no 5.1 isso quebra. Rodando o toolkit no **PowerShell 7** (`pwsh -File .\odm-lab-toolkit.ps1`), funcionou de primeira. Graph e Exchange ficam no PowerShell 7; o 5.1 só para o que exige ele, como o ADSync dentro do servidor do Entra Connect.

### 2.2 Collect Statistics e o Delta 1

O ODM ainda mostrava a foto de 30/11 (1 canal, 1 arquivo). O **Collect Statistics** com *Include collection of statistics from Target tenant* e nível *Advanced* atualizou os números, e o **Download Comparison Report** mostrou a diferença lado a lado: 3 canais contra 1, 4 mensagens contra 2, 2 donos contra 1.

![Collect Statistics](../img/tm-01-collect-stats.png)

Dois detalhes do relatório: a contagem de arquivos da origem não incluiu o canal privado (ele tem um site do SharePoint próprio), e o dono no destino era o **admin do destino**, porque o admin da origem não foi casado com ninguém.

O **Delta 1** (`Piloto | Onda 1 | Teams | Delta 1`) rodou com as opções da [seção 1](#migrate-o-assistente-tela-por-tela) e levou **36 minutos**. Terminou como *Completed with Issues*. O que os eventos mostraram:

| Evento | O que significa |
|---|---|
| *The channel 'Projetos' was not found on the target. Creating...* | Canal **padrão** novo é criado no delta, sem provisionar de novo |
| *General: 2 objects migrated, 1 skipped* | Delta de verdade: levou a conversa nova e pulou a que já tinha ido |
| *Member(s) migrated: 1; skipped 3* | Só o teste.nexus1 mudou (virou dono) |
| *Documents: processed 3, migrated 2* | O arquivo novo e o alterado; o igual foi pulado |
| *Tab 'Notes' migration skipped ... not supported by Microsoft API* | Limite da API da Microsoft. A aba Notes do canal não migra |
| ⚠ *Private or shared channel 'Privado' cannot be migrated unless the team is re-provisioned* (4 vezes) | **O canal privado ficou para trás** |

### 2.3 O canal privado e o novo provisionamento

No provisionamento, a conta de serviço da migração é adicionada ao Team **e a cada canal privado e compartilhado que existe naquele momento**. O Privado nasceu depois de 30/11, então a conta de serviço nunca foi colocada nele e o ODM não consegue lê-lo. A saída é provisionar de novo, com **merge**:

![Provision com merge](../img/tm-11-provision-merge.png)

O padrão da tela (*new team ... plus suffix*) criaria um "Projeto Nexus Migrated" duplicado. Com *Merge to the existing team on target* e *Suppress Group Welcome Message*, os eventos confirmaram *Provisioning teams, merging into existing teams on target*, *Created channel 'Privado' on the target* e *Discovered Web 'Projeto Nexus-Privado'*: o site próprio do canal privado. O provisionamento levou **30 minutos**.

**Regra para cliente:** canal privado ou compartilhado criado depois do provisionamento exige provisionar de novo (com merge) antes do próximo delta. Entre a primeira passada e o corte o pessoal continua criando canais, então antes de cada delta compare o número de canais privados da origem com o do último provisionamento.

### 2.4 O Delta 2

Com o template salvo (`Teams - Padrão - Delta`, *Go to Summary step*), o **Delta 2** levou **42 minutos**:

![Delta 2](../img/tm-12-delta2-tarefa.png)

| Evento | O que significa |
|---|---|
| *Migration of channel 'Privado' succeeded, 2 objects migrated* | A conversa do Privado chegou |
| *Source URL: /sites/ProjetoNexus-Privado/Shared Documents ... Items migrated: 1* | O arquivo foi pelo **site próprio** do canal privado |
| *Migrate Members 'Projeto Nexus-Privado members'* | Os membros do canal privado migram à parte dos do Team |
| *General / Projetos: 0 objects migrated*, *Member(s) migrated: 0; skipped 4* | Nada novo nos outros canais: o delta não duplica |
| ⚠ *Unable to update the following site admins of the site .../ProjetoNexus-Privado because they are not mapped to target users - MOD Administrator* | O dono do canal privado era o admin da origem, sem par no destino |

O segundo aviso acontece em todo cliente: Teams e canais costumam ter contas de TI ou de admin como donas, e essas contas não migram. As saídas são casar o admin da origem com uma conta do destino (Map from file) na fase de contas, trocar o dono na origem por um usuário real antes da onda, ou aceitar o aviso e ajustar o dono no destino depois. A primeira é a mais limpa.

### 2.5 A conferência no destino

![Canais no destino](../img/tm-14-destino-canais.png)

![Membros do canal privado no destino](../img/tm-15-destino-privado-membros.png)

| Item | Origem | Destino |
|---|---|---|
| Canais (padrão / privado / compartilhado) | 2 / 1 / 0 | 2 / 1 / 0 ✅ |
| Membros e papéis | 4, teste.nexus1 Owner | 4, teste.nexus1 Owner ✅ |
| Membros do Privado | 2 | 2 ✅ (o 2 e o 3 de fora) |
| Conversas e threads | Resposta embaixo da mensagem | Igual ✅ |
| Horário das mensagens | 9:55 e 9:56 | 9:55 e 9:56 ✅ (não é a hora da migração) |
| Arquivos e data | 3 `.txt` | Os 3, com a data original ✅ |
| Autor | MOD Administrator da origem | ⚠ "Emprestado" (ver abaixo) |

O admin **do destino** aparece como dono do Team e do canal privado, no lugar do admin da origem. Na finalização da migração, remova as contas de admin dos Teams e deixe só os donos reais.

### 2.6 O autor "emprestado"

![Autor emprestado no destino](../img/tm-16-destino-autor-emprestado.png)

Quando o autor da mensagem não foi casado, o ODM não pode postar em nome dele: posta com a conta do destino e coloca o **nome do autor original em negrito no início do texto**. No lab parece certo porque os dois admins se chamam "MOD Administrator", mas não é a mesma pessoa. O mesmo vale para o *Modified By* dos arquivos.

![Arquivo do canal privado no destino](../img/tm-17-destino-privado-arquivo.png)

**Regra para cliente:** toda mensagem de quem não foi casado (ex-funcionários, contas de serviço, admins) chega emprestada. É normal, e vale avisar os usuários antes.

Para provar o outro lado, o teste.nexus1 (conta casada) postou na origem uma mensagem com assunto e corpo, levada pelo **Delta 3** (39 minutos):

![Mensagem do autor casado na origem](../img/tm-18-origem-autor-casado.png)

No destino, o mesmo print mostra os dois casos lado a lado:

![Autor casado e autor emprestado no destino](../img/tm-20-destino-autor-casado.png)

| | Mensagem do admin (sem par) | Mensagem do teste.nexus1 (casado) |
|---|---|---|
| Quem aparece como autor | MOD Administrator do destino | **Teste Nexus 1**, com a foto dele |
| Linha em negrito com o nome | Sim | **Não** |
| Horário | O original (9:55) | O original (4:03 PM) |
| Assunto do post | Não tinha | Chegou como título |

**Conclusão:** com a conta casada, a mensagem chega em nome do usuário de verdade, sem marca nenhuma. Casar as contas antes de migrar o Teams não é só para membros e donos: é o que preserva a autoria das conversas.

### 2.7 Outras lições da segunda passada

- **O texto das mensagens não é reescrito.** Endereços e links dentro das conversas (como `teste.nexus1@` com o domínio da origem) chegam iguais. Links para o SharePoint antigo param de funcionar: isso entra na comunicação aos usuários.
- **"Major Service Outage" não é motivo automático para parar.** No meio da segunda passada, a Quest marcou uma falha no Desktop Update Agent. O DUA reconfigura as estações depois do corte e não participa da migração de Teams, então o trabalho seguiu. Antes de qualquer janela, leia **qual componente** está fora.

![Outage do DUA](../img/tm-19-outage-dua.png)

- **Tempos no lab** (ordem de grandeza, não referência): Delta 1 em 36 minutos, novo provisionamento em 30, Delta 2 em 42, para um Team com 3 canais e meia dúzia de mensagens. Quase todo esse tempo é fila e preparação do ODM. Num cliente, o tempo depende do volume de mensagens, de arquivos e versões e do limite de requisições da Microsoft; anote os números reais dos projetos para montar uma tabela de estimativa.

---

## 3. Grupo do Microsoft 365 sem Team

O *Projeto Nexus - Grupo* é o caso de uma equipe que usa e-mail, calendário e arquivos do grupo, sem Teams (o "financeiro@" de muitas empresas). Ele fica na aba **M365 GROUPS** do workspace Teams e segue o mesmo fluxo: descobrir, provisionar e migrar. O Discover da aba TEAMS não traz esses grupos; cada aba tem o seu.

### 3.1 Discover e o "antes"

![Grupos descobertos](../img/gm-01-odm-lista.png)

Rodei o Discover All, que trouxe 3 grupos. Num cliente, use **Discover from file** (CSV com IDs e nomes dos grupos da onda): a lista fica limpa e o arquivo vira registro do escopo. Nem todo grupo descoberto deve migrar:

| Grupo | Estado | O que fazer |
|---|---|---|
| All Company | *Exists in target* | Não migrar. É o grupo padrão do Viva Engage; cada tenant tem o seu |
| Group for Answers in Viva Engage - DO NOT... | *Discovered* | Ignorar. Grupo de sistema |
| Projeto Nexus - Grupo | *Discovered* | O grupo do piloto |

O *Collect Statistics* (com o destino e nível *Advanced*) mostrou 1 dono e 3 membros. O Comparison Report baixado depois **não incluiu o grupo** e ainda trazia os números do Teams de outro dia: confira a data da coleta antes de usar o relatório como evidência.

**Dono não é membro.** O toolkit criou o grupo com o admin como dono e os Teste Nexus como membros. No Outlook da origem, o admin via "Request to join": a caixa do grupo só aparece para membros. Para ver o conteúdo sem mudar os membros antes da migração, entrei com um membro (teste.nexus1).

![Dono sem acesso à caixa do grupo](../img/gm-02-origem-dono-nao-membro.png)

![Caixa do grupo na origem](../img/gm-03-origem-email.png)

![Arquivos do grupo na origem](../img/gm-04-origem-files.png)

O "antes": 3 membros, 2 e-mails de 30/11 (o de boas-vindas e o "Teste de migracao do grupo") e o `Teste-Grupo.txt`. O arquivo aparece como modificado às 4:57 AM, mas foi criado perto das 9:57 de Brasília: o site do SharePoint estava com o fuso do Pacífico, padrão do tenant de demonstração. Num cliente brasileiro, fuso errado no site vira chamado ("meu arquivo foi editado de madrugada"); é configuração regional do site, não problema da migração.

No mesmo login apareceu o aviso de encaminhamento da caixa da origem (efeito do [Switch](email.md)). **Não clique em "Turn off"**: isso desfaz o encaminhamento. O aviso entra na comunicação aos usuários.

![Aviso de encaminhamento](../img/gm-12-origem-aviso-encaminhamento.png)

### 3.2 Provision

![Provision de grupos](../img/gm-05-provision-opcoes.png)

A tela é **diferente da do Teams**, e o padrão também:

| Se o grupo já existir no destino | O que faz |
|---|---|
| **Do not provision the group** (padrão) | Pula o grupo. Nada é criado nem misturado sem decisão |
| **Provision a new group** (sufixo) | Cria outro com o nome original mais um sufixo |
| **Merge with the existing group** | Junta no grupo existente |

Essas opções só valem para grupo que **já existe** no destino; o nosso estava *Discovered*, então foi criado com o nome original. Marquei **Suppress Group Welcome Message**. O Provision levou 14 minutos, sem avisos.

![Membros depois do Provision](../img/gm-06-destino-membros-provision.png)

**O Provision não leva os membros:** no destino ficou só o MOD Administrator do destino, como dono e como membro (é a conta de serviço que o ODM adiciona ao grupo para trabalhar). Diferente do Teams, aqui os membros só chegam no Migrate. O e-mail do grupo manteve o alias (`ProjetoNexusGrupo@`) com o domínio do destino.

### 3.3 Migrate

![Migration Options de grupos](../img/gm-07-migrate-opcoes.png)

| Opção | Marcar? | Observação |
|---|---|---|
| **Group Mailbox** | Sim | E-mails e calendário: o coração de um grupo sem Team |
| **SharePoint Content** | Sim | Aqui não existe a escolha Standard ou Customized |
| ↳ Include site level term group | Sim | Mesmo padrão do Teams |
| **Planner** | Sim | O grupo não tinha planos, mas o padrão é marcado |
| **Group Membership** | **Sim, sempre** | **Vem desmarcado**, igual ao Team Membership. Sem ele, os membros nunca chegam |

As telas de permissões, rótulos, listas, filtro, Notification, Reporting e Summary são as mesmas da [seção 1](#migrate-o-assistente-tela-por-tela), com o mesmo padrão (rótulos desmarcados até o Match, conflito em Skip, comentários e Enterprise Keyword marcados). Não existem as telas de arquivamento nem de filtro de canais, porque grupo sem Team não tem canais nem chat. Nas versões, *More versions* com 5 e *daily latest*:

![Versões](../img/gm-08-versoes.png)

Template salvo: **Grupos M365 - Padrão**. A migração levou **44 minutos** e terminou **Completed**, sem avisos.

### 3.4 Conferência no destino

![Membros depois do Migrate](../img/gm-09-destino-membros-migrate.png)

![Caixa do grupo no destino](../img/gm-10-destino-email.png)

![Arquivos do grupo no destino](../img/gm-11-destino-files.png)

| Item | Origem | Destino |
|---|---|---|
| Membros | 3 Teste Nexus | 3 Teste Nexus ✅ (mais o MOD Administrator do destino, conta do ODM) |
| "Teste de migracao do grupo" | MOD Administrator, 30/11 | Igual ✅ (em e-mail o remetente vem no cabeçalho, sem "autor emprestado") |
| Boas-vindas de 30/11 | Sim | Migrado ✅ |
| Boas-vindas novo | Não | ⚠ Criado na hora do Provision, mesmo com *Suppress*: a opção evita o envio às caixas dos membros, mas o grupo registra a mensagem na própria caixa |
| `Teste-Grupo.txt` | 4:57 AM, MOD Administrator | Igual ✅ |

Na finalização, como no Teams, remova o MOD Administrator do destino dos membros e donos do grupo e deixe só os donos reais.

---

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · [Rótulos](rotulos.md) · [E-mail](email.md) · [Grupos e objetos](grupos-e-objetos.md) · **Teams e grupos** · [Power Platform](power-platform.md) · [OneDrive](onedrive.md) · SharePoint *(em breve)*
