# Guia geral: como funciona uma migração tenant-to-tenant

**Objetivo:** explicar, do começo ao fim, como um projeto de migração tenant-to-tenant (T2T) do Microsoft 365 acontece num cliente: as camadas que mudam de lugar, os produtos do Quest On Demand e a ordem entre eles, as fases do projeto, as estratégias de corte e os termos que aparecem em toda reunião. No final está o roteiro que estou seguindo no laboratório e as dicas que juntei no caminho.

**Para quem é:** quem vai participar do primeiro projeto de migração e quer entender o vocabulário e a lógica antes de abrir a ferramenta. Os detalhes de cada tela estão nos guias de cada produto, linkados ao longo do texto.

> [!NOTE]
> Este guia mistura duas coisas, e marca qual é qual: o que é **prática comum de mercado** (fases, estratégias, termos) e o que é **decisão minha no laboratório**. Quando uma recomendação é minha e não da Quest ou da Microsoft, o texto diz.

---

## Sumário

1. [O que muda de lugar numa migração](#1-o-que-muda-de-lugar-numa-migração)
2. [Os produtos do Quest On Demand e a ordem entre eles](#2-os-produtos-do-quest-on-demand-e-a-ordem-entre-eles)
3. [As fases do projeto](#3-as-fases-do-projeto)
4. [Estratégias: big bang, ondas e coexistência](#4-estratégias-big-bang-ondas-e-coexistência)
5. [O fim de semana de corte](#5-o-fim-de-semana-de-corte)
6. [O roteiro do laboratório](#6-o-roteiro-do-laboratório)
7. [Dicas](#7-dicas)
8. [Problemas comuns por fase](#8-problemas-comuns-por-fase)
9. [Glossário](#9-glossário)

---

## 1. O que muda de lugar numa migração

Uma migração T2T leva uma empresa (ou parte dela) de um tenant do Microsoft 365 para outro. Os motivos mais comuns:

| Motivo | O que acontece | Cenário no lab |
|---|---|---|
| **Carve-out (cisão)** | Uma empresa sai de um grupo e ganha tenant próprio | Cenário 1: a Nexus sai do grupo Acme |
| **Fusão ou aquisição** | Duas empresas passam a usar um tenant só | Cenário 2 (planejado) |
| **Reorganização** | O grupo junta ou separa tenants por decisão interna | |
| **Troca de domínio ou de marca** | A empresa muda de nome e aproveita para reorganizar o ambiente | |

O que se move, em quatro camadas:

```mermaid
flowchart LR
    ID["1 · Identidade<br/>contas, grupos,<br/>senhas e SID History"] --> DA["2 · Dados<br/>e-mail, OneDrive,<br/>Teams e Power Platform"] --> DV["3 · Dispositivos<br/>estações, servidores<br/>e ReACL"] --> CO["4 · Corte<br/>Switch, MX<br/>e clientes"]
    classDef c1 fill:#E6F1FB,stroke:#185FA5,color:#0C447C
    classDef c2 fill:#EAF3DE,stroke:#3B6D11,color:#27500A
    classDef c3 fill:#F1EFE8,stroke:#5F5E5A,color:#444441
    classDef c4 fill:#FAEEDA,stroke:#854F0B,color:#633806
    class ID c1
    class DA c2
    class DV c3
    class CO c4
```

A ordem não é por acaso: **os dados só podem ir para uma conta que já existe no destino**, e **o dispositivo só pode mudar de domínio depois que o usuário tem conta e dados do outro lado**. Cada camada depende da anterior.

---

## 2. Os produtos do Quest On Demand e a ordem entre eles

| Produto | O que faz | Precisa de agente local? |
|---|---|---|
| **Directory Sync** | Sincroniza objetos (usuários, grupos, contatos) entre ambientes: AD local para AD local, AD para nuvem ou nuvem para nuvem. Também sincroniza senha e grava SID History | Sim, quando um dos lados é AD local |
| **ODM M365** (*Accounts and User data*) | Casa ou cria as contas no destino e migra o conteúdo: e-mail, OneDrive, Teams, grupos, SharePoint, Power BI, Power Platform | Não, roda na nuvem |
| **ODM Active Directory** | Migra objetos do AD e, principalmente, **dispositivos**: tira a estação do domínio antigo, coloca no novo e refaz as permissões (ReACL) | Sim, um agente em cada estação |

### A ordem mais comum

```mermaid
flowchart LR
    A["Directory Sync<br/>contas existem e ficam<br/>iguais nos dois lados"] --> B["ODM M365<br/>conteúdo vai para<br/>contas que já existem"] --> C["ODM AD<br/>dispositivos mudam<br/>no corte"]
    classDef p fill:#EAF3DE,stroke:#3B6D11,color:#27500A
    class A,B,C p
```

**Por que essa ordem** (raciocínio de dependência, e não uma regra única da Quest; cada projeto ajusta):

1. **Primeiro as identidades.** O ODM M365 precisa de uma conta no destino para gravar o conteúdo. Em ambiente híbrido, quem cria e mantém essa conta é a sincronização de diretório. A sincronização de senha também precisa estar pronta antes do corte, senão o usuário chega na segunda-feira sem saber a senha nova.
2. **Depois o conteúdo.** É a parte mais demorada, então começa cedo, com pré-carga e deltas, semanas antes do corte.
3. **Por último os dispositivos.** A estação só muda de domínio no corte, quando o usuário já tem conta, senha e dados no destino. Se mudasse antes, o usuário perderia o acesso ao que ainda está na origem.

**Quando a ordem muda:**

- **Empresa só de nuvem** (sem AD local): não há Directory Sync nem ODM AD. O próprio ODM M365 cria ou casa as contas no destino.
- **Contas criadas por outro caminho**: no lab, quem cria as contas da Nexus no Tenant B é o segundo Entra Connect (`SRV-ADC-Nexus`), e o ODM M365 só casa por `immutableId`. O Directory Sync entra para o que o Entra Connect não faz: SID History entre as florestas e sincronização de senha.
- **Dispositivos fora do domínio** (Entra joined, Intune): a mudança de dispositivo segue outro caminho, e o ODM AD pode nem entrar.

### Dentro do ODM M365: por onde começar

A [visão geral do ODM M365](cenario-1-carve-out/guia-odm-m365.md) reúne o que vale para todos os módulos e liga cada guia.

| # | Workspace | Por que nesta posição | Guia |
|---|---|---|---|
| 1 | **Accounts** | Discovery e Match: tudo depende das contas casadas | [Contas](cenario-1-carve-out/guia-odm-m365-contas.md) |
| 2 | **Sensitivity Labels** | Rótulos com criptografia precisam estar casados **antes** de copiar conteúdo | [Rótulos](cenario-1-carve-out/guia-odm-m365-rotulos.md) |
| 3 | **Mailboxes** | O conteúdo mais usado e o que mais demora | [E-mail](cenario-1-carve-out/guia-odm-m365-email.md) |
| 4 | **OneDrive** | Depende da conta e do OneDrive provisionado no destino | Em breve |
| 5 | **M365 Groups, Teams e SharePoint** | Os membros só entram se as contas já estão casadas | [Teams e grupos](cenario-1-carve-out/guia-odm-m365-teams-grupos.md) |
| 6 | **Power Platform e Power BI** | Dependem das contas e, no Power Platform, do ambiente preparado no destino | [Power Platform](cenario-1-carve-out/guia-odm-m365-power-platform.md) |
| 7 | **Desktop Update Agent** | Ajusta Outlook, OneDrive e Teams no corte | |

---

## 3. As fases do projeto

```mermaid
flowchart TD
    subgraph ANTES["Antes do corte · o usuário vive na origem"]
        direction LR
        F1["Descoberta<br/>e assessment"] --> F2["Piloto"] --> F3["Pré-carga"] --> F4["Deltas"] --> F5["Freeze e<br/>Go/No-Go"]
    end
    subgraph DEPOIS["Corte e depois · o usuário vive no destino"]
        direction LR
        F6["Corte"] --> F7["Hypercare"] --> F8["Limpeza"]
    end
    ANTES --> DEPOIS
    classDef antes fill:#F1EFE8,stroke:#5F5E5A,color:#444441
    classDef corte fill:#FAEEDA,stroke:#854F0B,color:#633806
    classDef depois fill:#EAF3DE,stroke:#3B6D11,color:#27500A
    class F1,F2,F3,F4,F5 antes
    class F6 corte
    class F7,F8 depois
    style ANTES fill:#FAFAF8,stroke:#D3D1C7
    style DEPOIS fill:#FAFAF8,stroke:#D3D1C7
```

O usuário **vive na origem** até o corte. Tudo o que vem antes é preparação "por baixo", sem ele perceber. O corte é o momento em que ele muda de casa.

### 3.1 Descoberta e assessment

**O que é:** levantar o que existe e o que pode dar problema, antes de mexer em qualquer coisa.

**O que levantar:** quantidade e tamanho das caixas, arquivos mortos, caixas compartilhadas e de sala, retenção (*litigation hold*), rótulos com criptografia, OneDrives grandes, Teams e canais privados, apps do Power Platform, domínios, delegações, quem depende de quem.

**No ODM:** o Discovery das contas e a visão *Assessment* das caixas.

**Exemplo:** é aqui que aparece o diretor com 90 GB de e-mail, o rótulo que criptografa e a caixa compartilhada que ninguém sabia que existia. Descobrir isso no fim de semana do corte é o pior cenário.

### 3.2 Piloto

**O que é:** migrar um grupo pequeno de verdade, de ponta a ponta, antes de todo mundo.

**Quem entra:** normalmente o time de TI e alguns usuários que sabem descrever um problema.

**Para que serve:** descobrir o que o planejamento não previu, medir o tempo de cada etapa e fechar os padrões de cada tela. O resultado do piloto vira o plano das ondas.

**No lab:** Teste Nexus 1, 2 e 3, na coleção *Piloto - Onda 1*.

### 3.3 Pré-carga (pre-stage, seeding)

**O que é:** a primeira cópia grande do conteúdo, semanas antes do corte, enquanto o usuário segue na origem.

**Por que existe:** copiar dezenas de GB leva horas ou dias. Se tudo fosse copiado no fim de semana do corte, ele não terminaria a tempo.

**No lab:** a passada de e-mail de 27/11.

### 3.4 Deltas (incremental, remigração)

**O que é:** novas passadas que copiam só o que mudou desde a anterior: e-mail novo, item movido, reunião alterada.

**Por que existe:** a origem continua recebendo e-mail. Os deltas encurtam a distância, para que no corte falte pouco.

**No ODM:** rodar a migração de novo na mesma caixa já é incremental. A única opção que desfaz isso é *Reset Migration*, que copia tudo de novo.

**No lab:** a validação do kit depois de uma semana mostrou exatamente isso: tudo o que faltava no destino tinha chegado na origem depois de 27/11.

### 3.5 Freeze e Go/No-Go

**Freeze (congelamento):** um período perto do corte em que ninguém muda o que possa atrapalhar: conta nova, grupo novo, licença, regra de transporte.

**Go/No-Go:** a reunião de decisão, normalmente na véspera do corte. Cada responsável diz se a sua parte está pronta. Se algo crítico não estiver, o corte é adiado. Adiar um corte é chato; um corte que dá errado é muito pior.

### 3.6 Corte (cutover)

**O que é:** o momento em que o usuário passa a usar o destino. Normalmente num fim de semana. O roteiro está na [seção 5](#5-o-fim-de-semana-de-corte).

### 3.7 Hypercare (pós-corte)

**O que é:** os primeiros dias depois do corte, com suporte reforçado.

**O que se faz:** atender rápido os chamados ("minha regra sumiu", "não acho a caixa compartilhada"), rodar um delta pós-corte para o que chegou atrasado na origem e conferir os pontos sensíveis, como o X500 e os donos dos fluxos do Power Platform.

### 3.8 Limpeza (decommission)

**O que é:** desligar o que a migração deixou para trás, depois do aceite do cliente: encaminhamentos, contas de serviço, apps de consentimento, SID History e a liberação da trust, a floresta antiga no escopo do Entra Connect, licenças e, por fim, a origem.

**Até lá, a origem é o plano de volta (rollback).** Por isso o corte desativa e tranca, mas não apaga.

---

## 4. Estratégias: big bang, ondas e coexistência

### Big bang

Todo mundo muda **no mesmo corte**.

| Vantagens | Desvantagens |
|---|---|
| Sem período de convivência entre os dois tenants | Risco concentrado: se der errado, dá errado para todos |
| Um único fim de semana de estresse | Depende de muita pré-carga, porque o corte não pode atrasar |
| Comunicação simples | Suporte da segunda-feira lotado |

**Quando usar:** empresas pequenas ou médias, ou quando o **domínio inteiro** muda de tenant de uma vez (um domínio só pode estar verificado em um tenant por vez).

**Exemplo:** escritório de 300 pessoas comprado por um grupo, com o domínio próprio indo para o tenant do grupo.

### Por ondas (phased, waves)

Os usuários mudam **em grupos**, cada um com o seu corte.

| Vantagens | Desvantagens |
|---|---|
| Risco dividido | Período de coexistência, às vezes por meses |
| O time aprende a cada onda | Agenda, catálogo de endereços e Teams precisam funcionar entre os dois lados |
| Suporte distribuído | Projeto mais longo |

**Quando usar:** empresas grandes, ou quando o cliente não aceita parar tudo num fim de semana.

**Como montar as ondas:**
- Por setor, localidade ou tamanho.
- **Nunca separar quem depende um do outro.** Diretor e a secretária que cuida da agenda dele vão juntos, senão a delegação quebra. Dono e membros de uma caixa compartilhada também.
- VIPs numa onda própria, com atenção redobrada.
- A primeira onda depois do piloto pequena, para ganhar ritmo.

### Coexistência

O período em que as duas estruturas funcionam ao mesmo tempo. Aparece em todo projeto por ondas e, no lab, é a própria topologia: a Nexus existe nos dois tenants com o mesmo `immutableId` (ver [Topologia de coexistência](../README.md#topologia-de-coexistência)).

O que precisa funcionar: e-mail entre os dois lados, a disponibilidade da agenda do colega (*free/busy*), o colega no catálogo de endereços e, às vezes, o Teams entre os tenants.

### O mais comum na prática

Ondas para os usuários e **um big bang no final** para o domínio e o MX, quando a última onda termina.

---

## 5. O fim de semana de corte

Um roteiro típico, como exemplo (horários e duração dependem do volume e do cliente):

| Quando | O que acontece |
|---|---|
| **Semana anterior** | Deltas em dia, comunicação enviada aos usuários, suporte escalado, Go/No-Go |
| **Sexta, fim do expediente** | Freeze. Último delta "grande" agendado para a noite |
| **Sexta à noite** | **Passada final**, com as opções de estado da caixa: resposta automática e, se houver, retenção |
| **Sábado** | **Switch** (a origem passa a encaminhar para o destino). Se o domínio muda: sai da origem, entra no destino, MX e Autodiscover apontados para o destino |
| **Sábado e domingo** | Dispositivos (ODM AD), Desktop Update Agent, testes de fumaça com usuários-chave |
| **Domingo à noite** | Delta de segurança para o que chegou na origem durante o fim de semana |
| **Segunda** | Hypercare: equipe de plantão, canal de chamados aberto, acompanhamento de perto |

**O que o usuário sente na segunda:** login com a conta nova, Outlook pedindo para reconfigurar (ou já reconfigurado pelo agente), as pastas e os e-mails de sempre, os colegas no catálogo de endereços. Os chamados mais comuns são regra de caixa, caixa compartilhada que não aparece, assinatura de e-mail, arquivo do OneDrive "sumido" porque ainda está sincronizando e celular que precisa de nova conta.

---

## 6. O roteiro do laboratório

Onde o lab está nessa linha do tempo (o mapa visual completo está em [Objetivo e roteiro](../README.md#objetivo-e-roteiro)):

| # | Etapa | Fase | Status | Onde ver |
|---|---|---|---|---|
| 1 | Duas florestas, dois Entra Connect, `immutableId` igual nos dois tenants | Preparação | ✅ | [README, Fases 1 a 6](../README.md#passo-a-passo) |
| 2 | Agentes do Directory Sync e migração com SID History | Identidade | ✅ | [README, Fases 8 a 11](../README.md#fase-8-agentes-do-quest-directory-sync) |
| 3 | Discovery e Match das contas do piloto | Descoberta e piloto | ✅ | [README, Fase 12](../README.md#fase-12-piloto-do-odm-m365-preparação-discovery-e-match) |
| 4 | Power Platform, do Validate ao cutover | Piloto | ✅ | [Guia do Power Platform](cenario-1-carve-out/guia-odm-m365-power-platform.md) |
| 5 | Pré-carga de e-mail (27/11) e X500 pelo Entra Connect | Pré-carga | ✅ | [Guia do Entra Connect](cenario-1-carve-out/guia-entra-connect-regras.md) |
| 6 | Delta 1 de e-mail e nova validação com o kit | Deltas | 🟧 | |
| 7 | Passada final, Switch e teste do X500 de ponta a ponta | Corte e hypercare | ⬜ | |
| 8 | OneDrive | Pré-carga e deltas | ⬜ | |
| 9 | Teams, grupos e SharePoint | Pré-carga e deltas | ⬜ | |
| 10 | Sincronização de senha (filtro nos DCs) | Identidade | ⬜ | |
| 11 | ODM AD: estação Windows no `nexus.lab`, agente e ReACL | Corte | ⬜ | |
| 12 | Pós-corte e limpeza: donos, encaminhamentos, contas de serviço, SID History | Hypercare e limpeza | ⬜ | |
| 13 | Cenário 2: fusão | Novo projeto | ⬜ | |

---

## 7. Dicas

### Planejamento

- **Pergunte "quem depende de quem" antes de montar as ondas.** Delegação, caixa compartilhada, agenda de sala e dono de Team quebram quando um lado migra antes do outro.
- **Toda decisão de risco tem dono do lado do cliente.** Rótulos, retenção e troca de licença são decisões de segurança, compliance e financeiro, e não do migrador. Registre quem aprovou.
- **Meça no piloto, não adivinhe.** Tempo de cada passada, efeito de opções lentas (como a lista de remetentes confiáveis), tempo de propagação de permissões. O plano do corte sai desses números.

### Execução

- **Conteúdo conhecido vale mais que caixa cheia.** Um kit pequeno, criado por script antes da pré-carga, prova a migração pelo Message-ID e pelo hash, e não pela contagem de itens. Ver o [kit de validação](../scripts/odm-lab-toolkit/).
- **Toda conferência de "só esses mudaram" precisa de um controle**: um objeto que não devia mudar, conferido na mesma consulta.
- **Veja o que vai sair antes de sair.** No Entra Connect, Import e Sync separados do Export. No ODM, Test Mode quando existir.
- **O que vem destacado não é necessariamente o que você quer.** Janela de login, autocomplete do Outlook, lista de contas: confira antes de clicar.
- **Erro sem artigo na base de conhecimento se investiga por hipótese, uma de cada vez.** Foi assim no erro da BAP do Power Platform.

### Corte e pós-corte

- **A origem é o plano de volta até o aceite.** Desative e tranque; não apague.
- **A conta da migração vira dona de muita coisa.** Fluxos, registros do Dataverse e, às vezes, sites. Troque os donos antes de desativá-la.
- **Modo de administração tranca pessoas, não automações.** No cutover do Power Platform, desative os fluxos um por um.
- **Nova passada de regras depois do corte apaga as regras que o usuário criou no destino.** Cuidado com deltas pós-corte.

### Laboratório

- **Relógio é infraestrutura.** VM suspensa volta com a hora errada e derruba o Kerberos.
- **Snapshot antes de cada mudança de configuração**, e todas as VMs voltam juntas.
- **Teclado da VM em inglês** antes de colar comandos com `/ \ | ( ) =`.

---

## 8. Problemas comuns por fase

| Fase | Sintoma | Causa provável | O que fazer |
|---|---|---|---|
| Descoberta | Contas aparecem, mas sem tipo (*Source Type* vazio) | Discovery terminou com falha | Refresh das contas; conferir a aba Tasks ([README, problema 11](../README.md#problema-11-o-match-bloqueado-por-uma-descoberta-incompleta)) |
| Descoberta | Erro pedindo função de diretório que o app já tem | Propagação da função no Exchange Online | Conferir o estado atual e esperar antes de "corrigir" ([README, problema 10](../README.md#problema-10-o-discovery-pedia-uma-função-que-o-app-já-tinha)) |
| Piloto | OneDrive não recebe conteúdo | OneDrive não provisionado no destino | `Request-SPOPersonalSite` antes da migração |
| Pré-carga | Evento "unable to set the x500 on the target" | Conta do destino sincronizada do AD local | Levar o X500 pelo AD e pelo Entra Connect ([guia do Entra Connect](cenario-1-carve-out/guia-entra-connect-regras.md#6-o-caso-do-x500)) |
| Deltas | Itens "faltando" no destino na validação | Chegaram na origem depois da última passada | Conferir a data dos itens contra o *Last Synced*; rodar o delta |
| Corte | Resposta a e-mail antigo volta com NDR IMCEAEX | X500 ausente no destino | Conferir o X500 e se ele resolve para a caixa certa (o kit faz as duas coisas) |
| Corte | Fluxo continua rodando na origem depois do "congelamento" | Modo de administração não para automações | Desativar cada fluxo ([guia do Power Platform](cenario-1-carve-out/guia-odm-m365-power-platform.md)) |
| Hypercare | Registros do Dataverse sem dono útil | Owner ficou com a conta da migração | Reatribuir em massa antes de desativar a conta |

---

## 9. Glossário

| Termo | Em uma frase | Quando |
|---|---|---|
| **Tenant** | A "instância" do Microsoft 365 de uma organização, com o seu Entra ID | Sempre |
| **Origem e destino** | De onde e para onde se migra | Sempre |
| **Carve-out** | Uma empresa sai de um grupo e ganha tenant próprio | Tipo de projeto |
| **Fusão** | Duas empresas passam a usar um tenant só | Tipo de projeto |
| **Descoberta / Assessment** | Levantar o que existe e o que pode dar problema | Antes de tudo |
| **Match** | Ligar a conta da origem à conta certa do destino | Antes de migrar conteúdo |
| **Piloto** | Migrar poucos usuários de ponta a ponta para aprender | Antes das ondas |
| **Onda** | Um grupo de usuários que migra junto | Projeto por ondas |
| **Pré-carga** | A primeira cópia grande, sem o usuário perceber | Semanas antes do corte |
| **Delta** | Copiar só o que mudou desde a última passada | Entre a pré-carga e o corte |
| **Freeze** | Ninguém muda nada perto do corte | Dias antes |
| **Go/No-Go** | A reunião que decide se o corte acontece | Véspera |
| **Corte (cutover)** | O usuário passa a usar o destino | Normalmente num fim de semana |
| **Passada final** | O último delta, com o estado do dia | No corte |
| **Switch** | Inverte o encaminhamento: a origem passa a mandar para o destino | No corte |
| **MX** | O registro DNS que diz para onde vai o e-mail de fora | No corte, se o domínio muda |
| **Coexistência** | Os dois lados funcionando ao mesmo tempo | Durante as ondas |
| **X500** | O endereço interno antigo da caixa, guardado na caixa nova | Corte e para sempre |
| **SID History** | O SID antigo da conta, guardado na conta nova | Durante o projeto, removido no fim |
| **ReACL** | Refazer permissões de arquivos e pastas com as contas novas | Dispositivos e servidores |
| **Hypercare** | Suporte reforçado nos primeiros dias | Depois do corte |
| **Rollback** | O plano para voltar à origem | Do corte até o aceite |
| **Limpeza (decommission)** | Desligar o que sobrou da migração | Depois do aceite |
| **Big bang** | Todo mundo no mesmo corte | Empresas menores ou domínio inteiro |

---

Ver também: [README principal](../README.md) · [Guias do cenário 1](cenario-1-carve-out/) · [ODM Lab Toolkit](../scripts/odm-lab-toolkit/)
