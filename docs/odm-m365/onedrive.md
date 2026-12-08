# Guia ODM M365: OneDrive

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · [Rótulos](rotulos.md) · [E-mail](email.md) · [Grupos e objetos](grupos-e-objetos.md) · [Teams e grupos](teams-grupos.md) · [Power Platform](power-platform.md) · **OneDrive** · SharePoint *(em breve)*

**Objetivo:** migrar o OneDrive dos usuários com pré-carga e deltas, entendendo cada tela do assistente Migrate OneDrive, e provar o resultado arquivo por arquivo, pelo hash, com o kit de validação.

**Pré-requisitos:** contas casadas ([Contas](contas.md)), licença com OneDrive nos dois lados, o OneDrive **já criado** no destino para cada usuário, rótulos resolvidos se houver criptografia ([Rótulos](rotulos.md)) e a [foto do destino](README.md#4-validação-a-foto-do-destino-antes-de-migrar) tirada com o kit.

---

## 1. O que muda em relação ao e-mail

A lógica de pré-carga e delta é a mesma do [e-mail](email.md). As diferenças são estas, e vale decorar:

| Ponto | E-mail | OneDrive |
|---|---|---|
| Corte | Switch: a origem passa a encaminhar para o destino | **Não há Switch.** Não existe encaminhamento de arquivo. O corte é avisar o usuário para usar o destino e, se o cliente quiser, deixar a origem como somente leitura |
| O que precisa existir no destino | Caixa com licença | Licença **e o OneDrive criado (provisionado)**. Ter licença não basta |
| Exclusões na origem | Tratadas pelas opções de calendário e itens | **Não são repetidas.** O ODM copia e atualiza, mas não apaga no destino o que foi apagado na origem ([seção 4.3](#43-o-resultado-do-delta-1)) |
| Data dos itens | Preservada | Preservada: a coluna *Modified* mostra a data da origem |
| Avisos repetidos | X500 em conta sincronizada, em toda passada | Nenhum: o OneDrive não mexe em atributo da conta |

**Sobre o provisionamento.** O OneDrive só passa a existir quando o usuário entra nele pela primeira vez, ou quando alguém manda criar. A Quest recomenda criar pelo menos 24 horas antes da migração, porque a criação pelo Microsoft 365 pode demorar. Num projeto real isso vira um passo do roteiro: licenciar e provisionar os OneDrives da onda (normalmente com `Request-SPOPersonalSite`) um ou dois dias antes da pré-carga. Se esquecer, a onda inteira aparece como *Failed*.

---

## 2. Migrate OneDrive: o assistente tela por tela

Na aba **ONEDRIVE**, selecione as contas e clique em **MIGRATE ONEDRIVE**. O assistente tem 12 telas. Antes da pré-carga, rode **COLLECT STATISTICS**: ele conta arquivos e tamanho na origem e preenche as colunas *Source Items* e *Source Size*, que servem para planejar as ondas.

![Aba ONEDRIVE](../img/od-01-aba-onedrive-migrated.png)

### Start (tela 1)

![Start](../img/od-03-start.png)

| Opção | O que faz | Padrão que uso |
|---|---|---|
| Task Name | Nome da tarefa no histórico | `Piloto \| Onda 1 \| OneDrive \| Delta 1`: projeto, onda, módulo e etapa |
| Use the settings from an existing template | Carrega as escolhas de um template | Marcado a partir do segundo delta. Na primeira vez, desmarcado, para revisar tela por tela |
| Go to Summary step | Pula direto para o resumo | Só com template já conferido |

> [!TIP]
> Crie a tarefa com o filtro de coleção (canto superior direito) já na onda certa. A tarefa fica ligada à coleção e aparece na aba TASKS com esse filtro. Uma tarefa criada sem coleção some da lista filtrada, mesmo com "Onda 1" no nome: o nome é só texto.

### Migration Options (tela 2)

![Migration Options](../img/od-04-migration-options.png)

Esta tela decide o que fazer quando o arquivo **já existe** no destino. É a tela mais importante do delta.

| Opção | O que faz | Quando usar |
|---|---|---|
| Overwrite target files | Sempre substitui o arquivo do destino | Quase nunca. Copia tudo de novo e apaga qualquer edição feita no destino |
| **Skip if the target file is the same version or newer** | Só copia se a origem for mais nova | **Pré-carga e deltas.** É o que faz o delta ser delta |
| Overwrite if the target file is older or make a copy if the target file is newer | Se o destino for mais novo, não apaga: cria uma cópia ao lado | Delta depois do corte, quando o usuário já pode ter editado no destino. Nada se perde, mas podem aparecer duplicados |
| Relative folder path | Coloca tudo numa subpasta do destino | Quando o destino já tem um OneDrive em uso (comum em fusão). Em branco nos outros casos, ou o delta cria cópias em outro lugar |

Nenhuma opção fala em exclusão. Já é uma pista de que o ODM não apaga no destino.

### Version Options (tela 3)

![Version Options](../img/od-05-version-options.png)

| Opção | O que faz | Quando usar |
|---|---|---|
| **Latest version only** | Leva só a versão atual | **O padrão.** Rápida e sem espaço extra |
| More versions | A atual mais as N últimas | Cliente quer um histórico recente para desfazer edições |
| All versions | Todo o histórico | Só com exigência clara (jurídico, auditoria). Demora muito mais e ocupa cota no destino |

Um documento editado todo dia pode ter centenas de versões. O histórico completo continua na origem enquanto ela existir.

### Attribute Options (tela 4)

![Attribute Options](../img/od-06-attribute-options.png)

**Quem aparece como autor no destino** (*Created by* e *Modified by*):

| Opção | Resultado | Quando usar |
|---|---|---|
| System Account | Uma conta de sistema | Quando autoria não importa |
| **Matching target account** | A conta do destino casada com o autor original | **O recomendado.** O usuário vê "criado por Fulano" como antes, e a auditoria faz sentido |

O lab comparou as duas no mesmo OneDrive ([seção 4.5](#45-system-account-x-matching-target-account)).

**Permissões (compartilhamentos)**, aplicadas na conta do colega no destino, pelo casamento de contas:

| Opção | O que faz | Quando usar |
|---|---|---|
| Do not migrate permissions | Copia sem compartilhamentos | Cliente quer começar do zero |
| **Update permissions for migrated content** | Permissões só nos arquivos copiados nesta passada | **Pré-carga e deltas** |
| Update permissions for all content | Reaplica em tudo, até nos arquivos pulados | **Passada final** |

Para decorar: **o delta pula o arquivo que não mudou, e junto pula a permissão dele.** Um arquivo antigo compartilhado depois da pré-carga só leva o compartilhamento com *all content*.

### Sensitivity Labels (tela 5)

![Sensitivity Labels](../img/od-07-sensitivity-labels.png)

Um rótulo com criptografia tranca o arquivo com uma chave do tenant de origem. Copiado como está, ninguém abre no destino. Marcado, o ODM tira a proteção da origem e aplica o rótulo equivalente do destino, pelo casamento de rótulos. Marcar só funciona com o Match dos rótulos feito antes ([Rótulos](rotulos.md)). No lab, desmarcado: nenhum arquivo tem rótulo e o Match ainda está pendente.

### Licensing Plan (tela 6)

![Licensing Plan](../img/od-08-licensing-plan.png)

O ODM pode dar a licença no destino. As duas notas da tela são as regras de ouro: **sem licença, falha; sem OneDrive provisionado, falha.** No lab, desmarcado: as contas já tinham licença e OneDrive.

### Filter Items (tela 7)

![Filter Items](../img/od-09-filter-items.png)

Esta tela decide **quais arquivos o ODM olha**. A tela 2 decide o que fazer com cada arquivo olhado.

| Opção | O que faz | Quando usar |
|---|---|---|
| All Items | Olha todos os arquivos e a tela 2 pula o que não mudou | Pré-carga e **passada final** |
| **All Items that were added or modified since the last successful migration** | Só olha o que tem data depois da última passada com sucesso | **Deltas.** Num OneDrive com 50 mil arquivos, não compara os 50 mil |
| Items to exclude | Deixa de fora o que bate com o filtro (extensão, tamanho, pasta, data) | `.pst`, `.exe`, vídeos enormes, backups pessoais |
| Items to include | Leva só o que bate com o filtro | Migrar por partes |

As notas da tela dizem duas coisas importantes:
- **Qualquer filtro desliga o Auto Re-run** (tela 10), inclusive o filtro por data.
- Se o OneDrive **nunca** foi migrado com sucesso, o filtro por data é ignorado e tudo vai. O filtro não deixa para trás um usuário que ficou fora da pré-carga.

**O cuidado com o filtro por data:** ele confia na data de alteração. Arquivo antigo enviado pelo aplicativo de sincronização ou movido de outro lugar pode manter a data original, anterior à pré-carga, e o filtro não o vê. Por isso a passada final volta para *All Items*.

### Notification (tela 8)

![Notification](../img/od-10-notification.png)

Aviso por e-mail para **quem opera** a migração, não para o usuário. Em projeto grande, *Only in a case of failure*, com a caixa da equipe como destinatária. No lab, desmarcado.

### Schedule (tela 9)

![Schedule](../img/od-11-schedule.png)

Igual ao e-mail: *Run now*, *Run later* (cria parada, para iniciar com START) ou *Schedule*. A prioridade só decide a ordem na fila quando o ODM segura migrações para evitar *throttling*.

### Auto Re-run (tela 10)

![Auto Re-run](../img/od-12-auto-rerun.png)

Quando a tarefa termina, o ODM confere se o destino ficou com todos os arquivos e pastas da origem. Se faltar algo (arquivo travado, falha momentânea), roda de novo só para o que faltou.

| Filter Items | Auto Re-run |
|---|---|
| All Items, sem caminho alternativo | Disponível. **Marcado** |
| Qualquer filtro ou *Relative folder path* | Desligado: faltar arquivo no destino é de propósito, e o ODM rodaria para sempre |

O Auto Re-run só olha o que **falta**. Arquivo que **sobra** no destino, como um excluído na origem, não o aciona.

### Reporting (tela 11)

![Reporting](../img/od-13-reporting.png)

| Opção | Padrão |
|---|---|
| Generate detailed report of migration errors | Sempre marcado. Fica 30 dias: baixe antes se for evidência |
| Generate AI summary | Útil para relatório de onda. Em projeto real, combinar com o cliente antes |

### Summary (tela 12)

![Summary](../img/od-14-summary.png)

Confira **a lista inteira**, rolando até o fim, antes do Finish. No lab, o Delta 1 rodou com duas escolhas diferentes das planejadas porque o resumo não foi conferido até o fim ([seção 4.2](#42-delta-1)). Marque **Save task settings as a template** na primeira vez que o desenho estiver certo, por exemplo `OneDrive - Delta padrão`.

### Padrão que uso

| Passada | Migration Options | Attribute Options | Filter Items | Auto Re-run |
|---|---|---|---|---|
| Pré-carga | Skip if same or newer | Matching target account · migrated content | All Items | Marcado |
| Deltas (template) | Skip if same or newer | Matching target account · migrated content | Só o que mudou | Desligado pelo filtro |
| Passada final | Skip if same or newer | Matching target account · **all content** | **All Items** | Marcado |
| Delta depois do corte | Overwrite if older **or make a copy** | Matching target account · migrated content | Só o que mudou | Desligado pelo filtro |

---

## 3. A pré-carga no laboratório

**Objetivo:** primeira cópia completa dos OneDrives do piloto.

![Tarefa da pré-carga](../img/od-02-precarga-tarefa.png)

| Data | Tarefa | O que fez |
|---|---|---|
| 30/11, 01:46 | Collect OneDrive Statistics Task | Contou arquivos e tamanho na origem |
| 30/11, 02:02 a 02:06 | `Piloto \| Onda 1 \| OneDrive \| Pré-carga` | 3 contas *Completed*, 25 eventos informativos, **nenhum aviso** |

**A validação com o kit (07/12):** nas 3 contas, os 2 arquivos (`Kit-Validacao.txt` e `Projeto Nexus/Planilha.csv`) chegaram com o **mesmo hash** da origem. O hash é a impressão digital do conteúdo: se um caractere mudar, ele muda. É prova de conteúdo idêntico, e não só de mesmo nome e tamanho.

Dois números que confundem:
- O ODM mostra **3 itens** e o kit **2 arquivos**: o ODM conta a pasta *Projeto Nexus* como item.
- O espaço usado é **108 KB** para arquivos de 51 bytes: inclui histórico de versões, metadados e a estrutura do site. O kit deixa esse número como informação.

---

## 4. O delta no laboratório

**Objetivo:** provar que o delta leva só o que mudou e descobrir o que o ODM faz com cada tipo de mudança.

### 4.1 As mudanças na origem

Só no OneDrive do Teste Nexus 1, na origem. O Nexus 2 e o Nexus 3 ficaram como **controle**: se o delta mexesse neles, havia algo errado.

![Origem depois das mudanças](../img/od-15-origem-mudancas.png)

| Mudança | Pergunta que responde |
|---|---|
| `Kit-Validacao.txt` alterado (28 para 69 bytes) | O delta leva a versão nova de um arquivo que já existe? |
| `Delta-Teste.docx` criado | O delta pega o que nasceu depois da pré-carga? |
| `Projeto Nexus/Planilha.csv` excluída | A exclusão é repetida no destino? |

O primeiro acesso como o usuário criou sozinho duas pastas vazias: *Microsoft Copilot Chat Files* (no login) e *Attachments* (ao criar o documento no Word na web). É a mesma lição do e-mail: **usar a conta muda a conta.**

### 4.2 Delta 1

![Tarefa do Delta 1](../img/od-16-delta1-tarefa.png)

| Item | Resultado |
|---|---|
| Contas | 3 (as 3 do piloto, com 2 de controle) |
| Duração | 4 minutos, igual à pré-carga: em volume pequeno o tempo é preparação, não cópia |
| Eventos | 25 informativos, nenhum aviso |

O resumo não foi conferido até o fim, e a tarefa rodou com *All Items* e *System Account*, e não com o filtro por data e *Matching target account*. O resultado de cópia é o mesmo (com *All Items*, a tela 2 pula o que não mudou), mas a lição ficou: **o Summary existe para pegar exatamente isso.**

### 4.3 O resultado do Delta 1

| Mudança na origem | No destino (kit) |
|---|---|
| `Kit-Validacao.txt` alterado | ✅ Versão nova, 69 bytes, **hash novo** |
| `Delta-Teste.docx` criado | ✅ Hash idêntico |
| `Planilha.csv` excluída | ⚠️ **Continua no destino.** O kit mostra em "Arquivos só no destino" |
| Pastas vazias criadas pelo primeiro acesso | Também foram |
| Nexus 2 e Nexus 3 (controle) | ✅ Iguais, com os mesmos hashes de antes |

![A Planilha.csv continua no destino](../img/od-17-destino-planilha-ficou.png)

O espaço usado ficou em 207 KB na origem e 120 KB no destino: a origem guarda 2 versões do `Kit-Validacao.txt`, e o destino recebeu só a última (*Latest version only*).

**O ODM copia e atualiza, mas não apaga.** Num projeto real:
- O usuário pode reclamar que "arquivos apagados voltaram". Vale avisar na comunicação da onda.
- Se a exclusão tinha motivo sério (dado que não podia estar ali), alguém precisa apagar também no destino.

### 4.4 Delta 2

Um arquivo novo (`Delta-Teste-2.docx`) na origem, e a tarefa só para o Teste Nexus 1, agora com *Matching target account* e o filtro por data. Arquivos já migrados não mudariam de autor: o delta pula o que não mudou. Por isso o teste precisou de arquivo novo.

![Tarefa do Delta 2](../img/od-18-delta2-tarefa.png)

![Eventos do Delta 2](../img/od-19-delta2-eventos.png)

Os 9 eventos mostram o filtro por data trabalhando:

| Evento | O que mostra |
|---|---|
| *Finished analysis of target OneDrive content: 3 files and 3 folders* | O ODM olhou o destino primeiro |
| *Finished analysis of source OneDrive content: 2 new files and 3 folders* | Na origem, **só os 2 arquivos novos**: os antigos nem entraram na conta |
| *Batch 1. 2 files and 0 folders, 2 file versions, 11.2KB* | Copiou só esses 2 |

O segundo arquivo novo é um `Document.docx` em branco, sobra de uma tentativa antes de renomear. Ele foi junto, como deveria.

### 4.5 System Account x Matching target account

![Autor no destino](../img/od-20-destino-autor-comparacao.png)

| Arquivo | Tarefa | Modified By no destino |
|---|---|---|
| `Delta-Teste.docx`, `Kit-Validacao.txt`, pastas | Delta 1 (*System Account*) | System Account |
| `Delta-Teste-2.docx`, `Document.docx` | Delta 2 (*Matching target account*) | **Teste Nexus 1** |

Nas duas opções, a coluna *Modified* mostra a data da **origem**, e não a da migração. O usuário continua ordenando os arquivos por data como antes.

### 4.6 Lições do OneDrive

1. **O ODM não apaga no destino.** Exclusão depois da pré-carga continua no destino. Avise o usuário e trate exclusões sensíveis à parte.
2. **Use contas de controle.** Contas que não mudaram provam que o delta não mexe no que não deve.
3. **Mudar a opção de autor não corrige o que já foi.** Decida *Matching target account* antes da pré-carga.
4. **Confira o Summary até o fim.** Foi o que faltou no Delta 1.
5. **Filtro por data nos deltas, All Items na final.** O filtro é rápido mas confia na data do arquivo e desliga o Auto Re-run. A passada final olha tudo.
6. **Hash é a prova.** Contagem e tamanho são referência. O hash de cada arquivo diz se o conteúdo é igual.

---

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · [Rótulos](rotulos.md) · [E-mail](email.md) · [Grupos e objetos](grupos-e-objetos.md) · [Teams e grupos](teams-grupos.md) · [Power Platform](power-platform.md) · **OneDrive** · SharePoint *(em breve)*
