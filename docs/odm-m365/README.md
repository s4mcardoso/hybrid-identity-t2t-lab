# Guia ODM M365: visão geral

**ODM M365:** **Visão geral** · [Contas](contas.md) · [Rótulos](rotulos.md) · [E-mail](email.md) · [Grupos e objetos](grupos-e-objetos.md) · [Teams e grupos](teams-grupos.md) · [Power Platform](power-platform.md) · [OneDrive](onedrive.md) · SharePoint *(em breve)*

**Objetivo:** reunir o que vale para todos os módulos do Quest On Demand Migration para Microsoft 365 (*Accounts and User data*): a ordem do trabalho, o que preparar nos tenants, como acompanhar as tarefas e como validar. Cada módulo tem o seu guia, tela por tela.

**Pré-requisitos:** os dois tenants conectados ao Quest On Demand, com os consentimentos dados, e o projeto de migração criado. A ordem dos produtos da Quest e as fases de um projeto estão no [guia geral da migração](../00-guia-geral-migracao-t2t.md). O passo a passo do lab, com os problemas, está no [README](../../README.md#fase-12-piloto-do-odm-m365-preparação-discovery-e-match).

---

## Os módulos

Na ordem em que costumam entrar no projeto:

| # | Módulo | O que cobre | Status no lab | Guia |
|---|---|---|---|---|
| 1 | **Contas** | Discovery, Match e Map from File: ligar cada conta da origem à conta certa do destino | ✅ Concluído | [Contas](contas.md) |
| 2 | **Rótulos** | Rótulos de confidencialidade com criptografia, descobertos e casados antes do conteúdo | ✅ Match feito; arquivo e e-mail criptografados abertos no destino, com o rótulo | [Rótulos](rotulos.md) |
| 3 | **E-mail** | Caixas: pré-carga, deltas, encaminhamento e o assistente de 12 telas | ✅ Concluído até o Switch, com a entrega origem → destino provada; o sentido destino → origem está em teste e a troca da caixa antiga por contato fica para a limpeza | [E-mail](email.md) |
| 4 | **OneDrive** | Arquivos pessoais dos usuários | ✅ Pré-carga e 2 deltas validados pelo hash | [OneDrive](onedrive.md) |
| 4b | **Grupos e objetos** | Listas, grupos com e-mail, caixas compartilhadas e de sala, da nuvem e do AD: Match, Migrate, permissões e X500 | ✅ Validado lado a lado (membros, acessos e X500) | [Grupos e objetos](grupos-e-objetos.md) |
| 5 | **Teams e grupos** | Teams, grupos do M365 e grupos de segurança: Provision e Migrate | ✅ Teams validado em duas passadas (inclui canal privado) e grupo do M365 sem Team migrado e conferido | [Teams e grupos](teams-grupos.md) |
| 6 | **SharePoint** | Sites que não são de Team | ⬜ Planejado | Em breve |
| 7 | **Power Platform** | Ambientes, apps, fluxos e Dataverse, do Validate ao cutover | ✅ Concluído | [Power Platform](power-platform.md) |

```mermaid
flowchart LR
    C["Contas"] --> R["Rótulos"] --> E["E-mail"] --> O["OneDrive"] --> T["Teams e grupos"] --> S["SharePoint"] --> P["Power Platform"]
    classDef ok fill:#EAF3DE,stroke:#3B6D11,color:#27500A
    classDef doing fill:#FAEEDA,stroke:#854F0B,color:#633806
    classDef todo fill:#F1EFE8,stroke:#5F5E5A,color:#444441
    class C,R,E,O,P ok
    class T doing
    class S todo
```

**Legenda:** verde, concluído · laranja, em andamento · cinza, planejado

---

## 1. A ordem do trabalho

No projeto *Accounts and User data*, tudo segue a mesma ordem:

```
DISCOVERY  ->  MATCH  ->  MIGRATE
 (achar)      (casar)    (copiar)
```

Antes de migrar qualquer **conteúdo** (e-mail, OneDrive, Teams), entra mais uma decisão: os **rótulos de confidencialidade** da origem. Se existir conteúdo com rótulo que criptografa, o fluxo de rótulos vem primeiro ([guia de rótulos](rotulos.md)).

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

## 3. A aba Tasks como diário do projeto

![Tarefas do piloto](../img/55-odm-tasks.png)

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

## 4. Validação: a foto do destino antes de migrar

Antes da primeira migração rodei o modo de validação do [kit](../../scripts/kit-validacao-odm.ps1) (opção 4). Ele só lê os dois tenants e compara seis camadas: conta, caixa, pastas, itens do kit, uma amostra de e-mails reais e o OneDrive.

![Validação antes da migração](../img/57-validacao-antes.png)

- **24 conferências OK**: os 6 pré-requisitos de cada conta (conta no destino, Exchange e SharePoint na licença, usage location, caixa e OneDrive já criados) e duas propriedades da caixa.
- **60 pendentes**: tudo o que ainda tem que chegar. São 20 por conta: o X500, 4 pastas, 7 itens do kit, 6 e-mails da amostra e 2 arquivos do OneDrive.

O destino não estava vazio. A Caixa de Entrada tinha 2 ou 3 e-mails que a própria Microsoft manda quando a licença é atribuída. Por isso a contagem total de itens não prova nada. O que prova a migração é a identidade do item: o Message-ID do e-mail, o hash do anexo e do arquivo.

Esse relatório fica como evidência do "antes". Depois da migração roda de novo, e a meta é os 60 pendentes virarem OK.

---

**ODM M365:** **Visão geral** · [Contas](contas.md) · [Rótulos](rotulos.md) · [E-mail](email.md) · [Grupos e objetos](grupos-e-objetos.md) · [Teams e grupos](teams-grupos.md) · [Power Platform](power-platform.md) · [OneDrive](onedrive.md) · SharePoint *(em breve)*
