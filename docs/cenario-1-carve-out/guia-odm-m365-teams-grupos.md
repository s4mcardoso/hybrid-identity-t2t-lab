# Guia ODM M365: Teams e grupos

**ODM M365:** [Visão geral](guia-odm-m365.md) · [Contas](guia-odm-m365-contas.md) · [Rótulos](guia-odm-m365-rotulos.md) · [E-mail](guia-odm-m365-email.md) · **Teams e grupos** · [Power Platform](guia-odm-m365-power-platform.md) · OneDrive *(em breve)* · SharePoint *(em breve)*

**Objetivo:** migrar Teams, grupos do Microsoft 365 e grupos de segurança, escolhendo o caminho certo para cada tipo e preparando o destino antes do conteúdo.

**Pré-requisitos:** contas casadas ([Contas](guia-odm-m365-contas.md)), porque membros, donos e a autoria das mensagens dependem do casamento; licença de Teams no destino.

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


---

**ODM M365:** [Visão geral](guia-odm-m365.md) · [Contas](guia-odm-m365-contas.md) · [Rótulos](guia-odm-m365-rotulos.md) · [E-mail](guia-odm-m365-email.md) · **Teams e grupos** · [Power Platform](guia-odm-m365-power-platform.md) · OneDrive *(em breve)* · SharePoint *(em breve)*
