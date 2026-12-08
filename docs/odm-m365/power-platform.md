# Guia ODM M365: Migração de Power Platform (Power Apps e Power Automate)

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · [Rótulos](rotulos.md) · [E-mail](email.md) · [Grupos e objetos](grupos-e-objetos.md) · [Teams e grupos](teams-grupos.md) · **Power Platform** · [OneDrive](onedrive.md) · SharePoint *(em breve)*

**Cenário 1: Carve-out (Acme → Nexus)** · lab concluído em 02/12/2026

> A Nexus fazia parte da estrutura da Acme: contas no AD `nexus.lab`, mas usando o tenant da Acme (origem). Agora ela está sendo separada e ganha o próprio tenant (destino). Este guia documenta a migração do Power Platform da Nexus para o tenant novo, do primeiro consentimento ao cutover. O cenário de fusão (as duas empresas num tenant só) será documentado separadamente.

> Base: User Guide do On Demand Migration (capítulo Power Platform Migration), Release Notes de out/nov 2026 e anúncio de GA (04/08/2026), validados na prática no lab. Domínios de tenant, IDs e e-mails aparecem como `<tenant-origem>`, `<tenant-destino>` e afins; os nomes de pessoas e empresas são fictícios.

---

## Resumo executivo

| | |
|---|---|
| **O que foi migrado** | O ambiente `LAB-Financeiro` (Developer, com Dataverse): uma solução com app model-driven, tabela, choice e dois fluxos (um automatizado com Dataverse e Outlook, um agendado que estava fora de solução), mais os registros da tabela |
| **Ferramenta** | Quest On Demand Migration, módulo Power Platform, com conta delegada dedicada nos dois tenants |
| **Resultado** | Tudo chegou ao destino e funciona: app, dados, fluxos e conexões. Um usuário comum foi validado com role própria, os donos foram corrigidos e a origem foi congelada no cutover |
| **Maior obstáculo** | O erro *"() BAP returned unusable environment metadata"* no Validate. Causa: o ambiente Default do destino sem Dataverse. Sete hipóteses testadas, uma confirmada ([Passo 7](#passo-7-validate-)) |
| **O que quase ninguém documenta** | Depois do Migrate, a conta da migração fica dona de tudo (fluxos e registros), o acesso a app model-driven não migra e o modo de administração não desliga fluxo |

### Os cinco alertas deste guia

| # | Alerta | Onde |
|---|---|---|
| 1 | Default do destino sem Dataverse quebra o Validate de soluções com componentes Microsoft | [Passo 7](#passo-7-validate-) |
| 2 | A conta da migração vira **dono primário** de todos os fluxos no destino | [Passo 12](#passo-12-pós-migração-) |
| 3 | Os **registros migrados** também ficam no nome da conta da migração | [Passo 12](#passo-12-pós-migração-) |
| 4 | O acesso a app model-driven **não migra**: são duas camadas (app e tabela) | [12.5](#125-acesso-de-usuário-comum-ao-app-) |
| 5 | O **modo de administração não para fluxos**: o cutover exige desativar cada um | [12.6](#126-cutover-congelar-a-origem-) |

### Linha do tempo

| Quando | O que aconteceu |
|---|---|
| Até 30/11 | Pré-requisitos (Passos 1 a 4): service principal, conta delegada, consentimentos e cenário de teste na origem |
| 30/11 | Connect, discovery, relatório e o primeiro Validate, com o erro BAP |
| 01/12 | Remediate, Provision, causa do erro BAP encontrada, conexões, Match, Migrate e teste ponta a ponta no destino |
| 02/12 | Acesso de usuário comum, reatribuição dos registros, cutover na origem e teste do modo de administração |

---

## Sumário

1. [Objetivo](#1-objetivo)
2. [O que migra e o que não migra](#2-o-que-migra-e-o-que-não-migra)
3. [Pré-requisitos](#3-pré-requisitos)
4. [Passo a passo](#4-passo-a-passo)
   - Preparação: Passos 1 a 5
   - Discovery e validação: Passos 6 a 8
   - Destino e migração: Passos 9 a 11
   - Pós-migração e cutover: Passo 12
5. [Resolução de problemas](#5-resolução-de-problemas-troubleshooting)
6. [Lições para o cliente real](#6-lições-para-o-cliente-real)

---

## 1. Objetivo

Migrar Power Apps (canvas e model-driven), fluxos do Power Automate, dataflows e soluções de um tenant de origem para o tenant de destino com o Quest ODM, preservando dependências, conexões mapeadas e permissões dos usuários já mapeados no projeto, e deixar o destino pronto para uso, com a origem congelada.

### Como o ODM pensa (o "pulo do gato")

O ODM **não migra app ou fluxo solto**. A unidade de migração é a **solução (solution) dentro de um ambiente com Dataverse**. Se um app ou fluxo está fora de solução, a validação marca como **Invalid**, e a remediação existe para empacotar esses itens numa solução nova.

```mermaid
flowchart TB
    A["Pré-requisitos<br/>service principal, conta delegada, consentimentos"] --> B["Connect e Configure Project"]
    B --> C["Discovery e relatório de pré-migração"]
    C --> D{"Validate"}
    D -- "item fora de solução" --> E["Remediate<br/>empacota em solução nova"]
    E --> D
    D -- "válido ou motivo conhecido" --> F["Provision<br/>cria o ambiente no destino"]
    F --> G["Conexões no destino + Match"]
    G --> H["Migrate<br/>soluções, permissões e dados"]
    H --> I["Pós-migração<br/>publicar, donos, acesso, registros"]
    I --> J["Cutover<br/>desativar fluxos e congelar a origem"]
```

O que cada etapa toca:

| Etapa | Altera a origem? | Altera o destino? |
|---|---|---|
| Discovery, Collect Statistics, Validate | Não | Não |
| Remediate | **Sim** (publica componentes e cria solução) | Não |
| Provision | Não | **Sim** (cria o ambiente) |
| Migrate | Não | **Sim** (importa soluções, permissões e dados) |
| Pós-migração | Não | Sim (manual) |
| Cutover | **Sim** (manual: fluxos desativados, ambiente congelado) | Não |

---

## 2. O que migra e o que não migra

| Migra | Não migra |
|---|---|
| Fluxos (cloud flows) | Power Pages, Copilot Studio / Power Virtual Agents |
| Canvas Apps (só a última versão publicada) | Power Automate Desktop (conexões refeitas à mão) |
| Model-driven Apps | Conexões (são criadas no destino e mapeadas) |
| Dataflows | Gateways on-premises |
| Soluções gerenciadas e não gerenciadas | Soluções padrão da Microsoft e de terceiros |
| Billing Policies e Environment Groups (precisam existir antes no destino) | Business Units, roles customizadas de ambiente |
| Dados das tabelas das soluções (cópia pontual; no lab, *Migrated 3 rows*) | Acesso a app model-driven (role associada ao app): refazer no destino |
| Permissões: compartilhamento de canvas app e de fluxo, security role customizada, atribuição de roles | Permissões de dataflow e de model-driven app |
| | Histórico de execuções dos fluxos (o destino começa do zero) |
| | Rótulos de sensibilidade (Purview) |

**Ambientes:** Default, Developer, Production e Sandbox são suportados. Trial vira Production ou Sandbox no destino. Ambientes Teams não são suportados. O Default da origem **não vira Default no destino**: vira Production ou Sandbox com outro nome.

**Limitações importantes:**
- Não há merge nem split de ambientes.
- Não há sincronização de dados depois da migração (cópia pontual).
- O "criador" dos objetos no destino vira a conta delegada.
- Subdomínio customizado não pode existir nos dois tenants ao mesmo tempo.
- Os fluxos chegam **ligados** e com a **conta da migração como dono primário**. Funcionam, mas param quando essa conta for desativada. Os registros migrados também ficam no nome dela. Ver os alertas no Passo 12.

---

## 3. Pré-requisitos

### 3.1 Contas e licenças
- **Conta delegada** (padrão de empresa, em vez do Global Admin): roles **Privileged Role Administrator** e **Power Platform Administrator** no Entra, nos dois tenants, com licença válida nos dois. Só é necessária se o Power Platform estiver no escopo: as outras migrações (caixas, OneDrive, Teams, grupos) usam o consentimento de admin.
- A conta delegada precisa da security role **System Administrator** do Dataverse **em cada ambiente** (origem e destino). Ser Power Platform Admin não garante isso.
- **Account mapping** do projeto concluído (usuários sem mapeamento são ignorados nas permissões e na troca de owner).
- Usuários que vão receber permissões precisam **existir no Dataverse** do ambiente (no destino, via consentimento UserManagement.Users.Apply).
- No ODM: para remediar, o operador precisa da role **Migration Power Platform Remediator**.
- Assinatura ODM com Power Platform habilitado.
- Licenciamento premium no destino quando os fluxos usam conectores premium (ex.: Dataverse).

### 3.2 Ambientes
- Ambientes de origem **precisam ter Dataverse**.
- Apps e fluxos dentro de soluções, com todas as dependências.
- Dependências de soluções gerenciadas instaladas no destino antes.
- Billing Policies e Environment Groups criados no destino antes do provisionamento.
- Billing policy obrigatória no destino se a conta tiver mais de 3 ambientes Developer.

### 3.3 Capacidade no lab (tenants Developer/CDX)
- O admin center **não oferece o tipo Developer** em *New environment* (só Trial, Production e Sandbox).
- Capacidade de Dataverse do tenant: **0 MB de 0 MB** (Licensing > Dataverse). Production e Sandbox exigem 1 GB livre, então não dá para criá-los.
- **Solução:** o próprio usuário se inscreve no **Power Apps Developer Plan** (powerapps.microsoft.com/developerplan), que cria um ambiente Developer com Dataverse em nome dele, sem consumir capacidade.
- Testado no lab: o ODM provisionou o ambiente Developer no destino (com a opção *Managed*) sem consumir capacidade, com o dono mapeado (Teste Nexus 1).
- ⚠️ **Prazo da Microsoft:** ambientes Developer **não gerenciados** (Managed = No) não podem mais ser criados desde 15/11/2026, serão **suspensos em 15/12/2026** e **excluídos em 15/01/2027**. O Validate do ODM avisa: *"Unmanaged Developer environments are deprecated. Please enable 'Managed Environments'..."*. Para manter o ambiente, um Power Platform Admin precisa habilitar **Managed Environments** nele (o Developer Plan sozinho não dá esse direito; exige licença premium). No Provision, a opção *Managed* cria o ambiente do destino já gerenciado.

---

## 4. Passo a Passo

### Passo 1: Service principal "Power Platform API" (origem E destino) ✅

Não existe por padrão em todo tenant. Executar com Global Admin, Application Admin ou Cloud Application Admin (o ODM não usa essa conta depois):

```powershell
Install-Module Microsoft.PowerApps.Administration.PowerShell -Scope CurrentUser
Install-Module Microsoft.Graph -Scope CurrentUser

Disconnect-MgGraph -ErrorAction SilentlyContinue
Connect-MgGraph -Scopes "Application.ReadWrite.All" -TenantId "<tenant>.onmicrosoft.com"
Get-MgContext | Select Account, TenantId   # SEMPRE conferir antes de executar

New-MgServicePrincipal -AppId "8578e004-a5c6-46e7-913e-12f58912df43" -DisplayName "Power Platform API"

# Verificação
Get-MgServicePrincipal -Filter "appId eq '8578e004-a5c6-46e7-913e-12f58912df43'" | Select DisplayName, AppId, Id
```

**Resultado no lab:** os dois tenants retornaram erro **409 Conflict** (`Request_MultipleObjectsWithSameKeyValue`), ou seja, o service principal já existia. A verificação confirmou o objeto "Power Platform API" na origem.

> Atalho: a opção **[2] Power Platform: Preparar** do [ODM Lab Toolkit](../../scripts/odm-lab-toolkit/) faz os Passos 1 e 2 com conferência de tenant, a **[3] Consentimentos opcionais** confere e concede os opcionais, e a **[4] Verificar** confere tudo sem alterar nada.

### Passo 2: Conta delegada `svc-odm-pp` (origem e destino) ✅

```powershell
Disconnect-MgGraph -ErrorAction SilentlyContinue
Connect-MgGraph -Scopes "User.ReadWrite.All","RoleManagement.ReadWrite.Directory","Organization.Read.All" -TenantId "<tenant>.onmicrosoft.com" -NoWelcome
Get-MgContext | Select Account, TenantId

# Criar a conta (UsageLocation é obrigatório para licenciar)
$dominio = "<tenant>.onmicrosoft.com"
$senha = @{ Password = "<senha-temporaria>"; ForceChangePasswordNextSignIn = $false }
$user = New-MgUser -DisplayName "SVC ODM Power Platform" -UserPrincipalName "svc-odm-pp@$dominio" `
  -MailNickname "svc-odm-pp" -AccountEnabled -PasswordProfile $senha -UsageLocation "BR"

# Ver licenças disponíveis
Get-MgSubscribedSku | Select SkuPartNumber, SkuId, ConsumedUnits, @{n="Total";e={$_.PrepaidUnits.Enabled}}

# Licença E5
$e5 = "18a4bd3f-0b5b-4887-b04f-61dd0ee15f5e"   # Microsoft_365_E5_(no_Teams) no lab
Set-MgUserLicense -UserId $user.Id -AddLicenses @(@{SkuId = $e5}) -RemoveLicenses @() | Out-Null

# Roles (IDs de template fixos da Microsoft)
$roles = @{
  "Privileged Role Administrator" = "e8611ab8-c189-46e8-94e1-60213ab1f814"
  "Power Platform Administrator"  = "11648597-926c-4cf3-9c36-bcebb0ba8dcc"
}
foreach ($r in $roles.GetEnumerator()) {
  New-MgRoleManagementDirectoryRoleAssignment -PrincipalId $user.Id -RoleDefinitionId $r.Value -DirectoryScopeId "/" | Out-Null
  Write-Host "OK: $($r.Key)"
}

# Verificação (rodar cada consulta separada para não misturar tabelas)
Get-MgUserLicenseDetail -UserId $user.Id | Select SkuPartNumber
Get-MgRoleManagementDirectoryRoleAssignment -Filter "principalId eq '$($user.Id)'" | Select RoleDefinitionId
```

**Para que serve cada role:**
- **Power Platform Administrator:** enxerga e gerencia todos os ambientes do tenant (discovery e provisionamento).
- **Privileged Role Administrator:** exigida pela Quest para que a conta possa conceder os consentimentos de escopo administrativo.

**Depois:** primeiro login em janela privativa (portal.office.com), registrar MFA e trocar a senha **antes** de consentir (troca de senha depois do consentimento obriga a reconsentir).

**Resultado no lab:**
- Origem: E5 estava **20 de 20** em uso. Solução: remover a E5 de um usuário de demonstração fora do escopo (Lidia Holloway) e atribuir à `svc-odm-pp`.
- Destino: 7 de 20 em uso, licença atribuída direto.
- MFA: a tela de registro não oferecia o Microsoft Authenticator (desativado na política de métodos do tenant Developer). Usado **SMS** no lab.

### Passo 3: Consentimentos no Quest On Demand ✅

Tenants > selecionar o tenant > **Edit Consents**:

| Consentimento | Origem | Destino | Com qual conta |
|---|---|---|---|
| Migration - Basic | Minimal ou Full | Full | Admin do tenant |
| Migration - Power Platform | Sim | Sim | **Conta delegada** (é a conta que o ODM usa nos ambientes) |
| PowerApps.Apps.Update (opcional) | Sim | - | Delegada. Só para remediação automática |
| user_impersonation Azure Storage (opcional) | Sim | - | Delegada. Só para pacotes de solução em Blob |
| UserManagement.Users.Apply | - | Sim | Depois do Power Platform. Cria usuários no Dataverse do destino |

**Resultado no lab:**
- O consentimento Power Platform já tinha sido concedido em 09/11 com o MOD Administrator. Foi usado o botão **Re-Grant Consent** nos dois tenants, entrando com a `svc-odm-pp` de cada um (janela privativa + "Use outra conta"). Não foi necessário excluir o app em Enterprise Applications.
- Depois, a senha da `svc-odm-pp` do **destino** foi trocada (padronização de senhas do lab), o que exigiu novo **Re-Grant** só no destino. O Re-Grant acompanha a conta: cada tenant tem a sua.

> Excluir o Enterprise App da Quest e consentir de novo é técnica de troubleshooting, para consentimento "travado". Se fizer, exclua **só** o app de Power Platform, nunca o Migration - Basic (que tem a role Exchange Administrator usada pelos outros módulos).

**Consentimentos opcionais (concluídos):** não aparecem na tela Edit Consents. O User Guide manda abrir um link de autorização da Microsoft, com o app da Quest `4078503c-d803-4056-8ee8-bf93f1b66fc6`, e aceitar com a conta de serviço de cada tenant:

```
https://login.microsoftonline.com/<TenantId>/oauth2/v2.0/authorize?client_id=4078503c-d803-4056-8ee8-bf93f1b66fc6&response_type=code&prompt=consent&scope=<escopo codificado>&login_hint=<conta de serviço>
```

| Escopo | Tenant | Para que serve |
|---|---|---|
| `https://api.powerplatform.com/PowerApps.Apps.Update` | Origem | Remediação automática |
| `https://api.powerplatform.com/UserManagement.Users.Apply` | Destino | Criar no Dataverse do destino os usuários de co-owners e compartilhamentos |
| `https://storage.azure.com/user_impersonation` | Origem | Só para pacotes de solução no Azure Blob (não usado no lab) |

- O guia da Quest escreve o comando como `StartProcess`; o cmdlet real é `Start-Process`. Melhor colar o link numa janela privativa para controlar a conta.
- `login_hint` no link já sugere a conta de serviço no login e evita escolher a conta errada.
- Depois de Aceitar, a página pode dar erro ou ficar em branco: o consentimento fica gravado mesmo assim.
- Resultado no lab: os dois concedidos pela `svc-odm-pp` de cada tenant, conferidos pelo ODM Lab Toolkit.

**Conferência final dos pré-requisitos (ODM Lab Toolkit, opção Verificar):** 12 itens OK na origem e no destino (service principal, conta, licença, roles, app da Quest, consentimento principal e opcionais). Resultado: **TUDO PRONTO**.

### Passo 4: Cenário de teste na origem ✅

**4.1 Ambiente Developer**
- Como o admin center não oferece Developer e a capacidade é 0 MB (ver 3.3), o **Teste Nexus 1** (usuário mapeado no projeto) se inscreveu no **Power Apps Developer Plan**, que criou o ambiente em nome dele.
- Por que o Teste Nexus 1 e não o admin: o ODM provisiona ambientes Developer no destino com o **owner mapeado**. O MOD admin é cloud-only e não está no account mapping.
- Renomeado no admin center (Details > Edit) para **`LAB-Financeiro`**. Campos da tela de edição:

| Campo | Valor | Motivo |
|---|---|---|
| Name | LAB-Financeiro | Nome padronizado, sem apóstrofo e sem espaço |
| URL | não alterar (<org-origem>) | Mudar quebra links e conexões; no destino o subdomínio precisa ser único |
| Refresh cadence | Frequent | Ritmo de atualizações da Microsoft, não afeta a migração |
| Purpose | Ambiente de teste da migração T2T | Documentação e inventário |
| Administration mode | Disabled | Bloqueia não admins; só para manutenção |

- Dados do ambiente: Type Developer, Dataverse 9.2, **Macro Region Geography North America** (usar a mesma no Configure Project do ODM).

**4.2 Acesso ao Dataverse**
- O MOD admin (Global Admin) **não tinha role nenhuma** no ambiente: *"You don't have any role in this organization"*. Solução: **Membership** na barra do ambiente, que adiciona o admin como System Administrator (fica registrado em auditoria).
- Depois: Access > Users > See all > **+ Add user** > `svc-odm-pp` com **System Administrator**. Conferido em ⋮ > Manage security roles.
- O nome da conta apareceu com **"#"** na frente e o Teste Nexus 1 como **"(No Name)"**: perfil ainda não sincronizado com o Entra. Botão **Refresh user** força a sincronização.

**4.3 Conteúdo (como Teste Nexus 1, em make.powerapps.com)**

| Componente | Detalhe | O que testa no ODM |
|---|---|---|
| Publisher | `Lab T2T Migration`, prefixo **lab**, choice value prefix 85117 | Publisher criado no destino se não existir |
| Solução | `Lab T2T` (LabT2T), não marcada como preferred | Unidade de migração |
| Tabela | `Despesa` (`lab_despesa`), coluna principal Descrição (`lab_Descricao`), Valor (Decimal), Situação (Choice) | Dependência de app e fluxo |
| Choice global | `Situação da Despesa` (Aberta 851170000, Paga 851170001) | Componente próprio; os valores numéricos se mantêm porque a solução migra inteira |
| App model-driven | `App Despesas` (+ Site Map), gerado por "Create an app" na tabela; formulário Information editado para incluir Valor e Situação | App dentro de solução (permissões de model-driven não migram) |
| Cloud flow | `Fluxo Nova Despesa`: Dataverse "When a row is added" (Added, Despesas, Organization, Run as Flow owner) + Office 365 Outlook "Send an email (V2)" | 2 connection references para mapear; owner primário no destino |
| Co-owner | Teste Nexus 2 no Fluxo Nova Despesa | Migração de permissão de fluxo pelo account mapping |
| Fluxo fora de solução | `Fluxo Solto` (Scheduled, semanal, Compose), criado pelo menu Flows | Validação Invalid e remediação |
| Dados | 3 registros (Notebook, Licença Office, Monitor) | Conferência de dados no destino |

Teste ponta a ponta: registro criado no app disparou o fluxo e o e-mail chegou (*"Your flow ran successfully"*, 2 passos em 1 s).

**Decisões e conceitos registrados no caminho:**
- Nome da coluna "Status" trocado por **Situação**: toda tabela já tem Status (statecode) e Status Reason (statuscode).
- Coluna Valor como **Decimal** e não Currency (moeda envolve câmbio, sem ganho para o teste).
- Enable attachments desmarcado na tabela (bug de tabela com anexos corrigido em 25/09/2026; menos variáveis no primeiro teste).
- Formulário de model-driven pertence à **tabela**, não ao app.
- Lista de **Apps** do menu mostra tudo do ambiente; **Solutions** mostra só o empacotado, que é o que o ODM usa.
- Conectores **Standard** vêm com M365; **Premium** (Dataverse, SQL, HTTP) exigem licença Power Apps/Automate.
- **Share** adiciona co-owner; **Set primary owner** transfere a propriedade (usado no destino, pós-migração).

### Passo 5: Connect e Configure Project ✅

**Objetivo:** ligar o projeto do ODM ao Power Platform dos dois tenants e definir os padrões que serão usados no provisionamento.

**5.1 Connect to Power Platform**

No Dashboard, **Connect to Power Platform** gera a task `TestPowerAppsConnection`. Resultado no lab:

| Item | Resultado |
|---|---|
| Task | Completed |
| Eventos | *Assigned roles* na origem e no destino, *Connected to Power Platform* |

> 💡 **Dica:** os avisos de tentativas anteriores continuam no card do Dashboard, porque ele mostra o histórico. O que vale é a task mais recente em **Tasks** e os eventos dela em **Events**. Não se assuste com warning antigo.

**5.2 Configure Project**

| Campo | Valor no lab | Explicação |
|---|---|---|
| Default Target Admin User | `svc-odm-pp@<tenant-destino>.onmicrosoft.com` | Conta que vira admin dos ambientes provisionados no destino. Precisa ser System Administrator no Dataverse |
| Prefixo / sufixo de ambiente | vazio | Usado quando já existe ambiente com o mesmo nome no destino. Sem espaços |
| Default Macro Region Geography | North America | Região padrão dos ambientes criados no destino |
| Etapa 2 (contas detectadas) | `svc-odm-pp` nos dois tenants | Confirma que o ODM enxerga a conta delegada de cada lado |

> 🏢 **Padrão de empresa:** a região **tem que bater com a região de dados do cliente** (Brasil, Europa etc.). Errar aqui cria ambiente no lugar errado, o que pode violar LGPD/GDPR e não se corrige depois sem recriar o ambiente. No lab usamos North America porque é a região dos tenants Developer. Prefixo/sufixo costuma ser algo como `-MIG` ou o nome da empresa compradora, para identificar o que veio da migração.

Ao final, o **Getting Started** mostra ✅ em Grant Consent Check, Connect to Power Platform e Configure Project. **Collect Statistics** fica cinza até a primeira discovery.

### Passo 6: Discovery e relatório ✅

**Menu Discovery** (aba Environments):

| Opção | O que faz | Quando usar |
|---|---|---|
| **Discover All Contents** | Varre a origem inteira: ambientes, soluções, apps, flows, conexões e templates | Primeira discovery do projeto |
| **Discover Target Environments** | Lê os ambientes do destino para mapear origem → destino | Libera depois da discovery da origem |
| **Discover Selected Environments** | Redescobre só os ambientes marcados na tabela | Quando algo mudou num ambiente específico |
| **Discover Environments From File** | Descobre só os ambientes listados num CSV | Escopo controlado em tenants grandes |

> 🏢 **Padrão de empresa:** num tenant com centenas de ambientes (muitos deles de Default ou de teste esquecidos), o comum é usar **From File** com a lista acordada com o cliente. Varre menos, termina mais rápido e o relatório só mostra o que entra no projeto. No lab, com poucos ambientes, **Discover All Contents** é o certo.

1. **Discover All Contents**, assistente de 3 etapas:
   - **Discovery Options > Discover Target** (marcado): lê também o destino e procura ambientes com o mesmo nome, que dariam conflito no Provision. Em empresa, sempre marcado.
   - **Schedule:** Run now.
   - **Summary:** conferir e Finish.
   Uma discovery por vez.

   **Resultado no lab (1ª execução):** *Completed with Issues*, 31 eventos (30 informativos, 1 warning). O warning foi *"Unable to access default target environment while discovering target catalog applications"* (Troubleshooting #19). Parecia falta de role da `svc-odm-pp` no Default do destino, mas, depois de dar Environment Admin à conta, a rediscovery (START na mesma task) repetiu o warning: o Default do destino não tem Dataverse, então não há catálogo para ler. Na hora ele foi aceito como esperado; no Passo 7 ficou claro que era a causa do erro BAP.

   > 💡 **Dica:** o filtro **Current** da aba Events mostra só os eventos da execução mais recente da task. Assim dá para saber se um warning é novo ou histórico.

   **Leitura dos 30 eventos informativos (origem):**

   | Evento | Valor | Interpretação |
   |---|---|---|
   | Environments | 2 (Contoso (default) e LAB-Financeiro) | Os dois ambientes da origem |
   | Connected to environments | 1 | Conexão ao Dataverse; só o LAB-Financeiro tem Dataverse |
   | Source environments that exist in the target | 1 | **Conflito de nome** com o destino: conferir qual na aba Environments antes do Provision |
   | Environment groups / billing policies | 0 na origem e no destino | Nada a recriar antes do Provision |
   | Solutions | 8 no LAB-Financeiro | A `Lab T2T` + soluções de sistema da Microsoft, que o ODM não migra |
   | Applications | 4 no LAB-Financeiro | O App Despesas + apps que vêm com o ambiente |
   | Flows | 6 (5 no LAB-Financeiro, 1 no Default) | O do Default é um fluxo de alerta do Defender for Cloud Apps (MCAS), fora do escopo |
   | Flow dependencies (Default) | não recuperadas | Só no fluxo MCAS do Default; sem impacto |
   | Connections | 4 (2 em cada ambiente) | No LAB-Financeiro: Dataverse e Office 365 Outlook, as do Fluxo Nova Despesa |
   | Custom connectors / dataflows / gateways | 0 | Gateway nem é analisado sem conexão que use gateway |
   | Catalog applications | 35 instaladas no LAB-Financeiro | Componentes da Microsoft instalados no Dataverse; não são migrados |
   | Business units | 1 | A BU raiz; business units não migram |

   > 🏢 **Padrão de empresa:** os números do discovery viram o **inventário** do assessment. O que o cliente tem de verdade (soluções próprias, fluxos com dono) costuma ser bem menos que o total, porque o total inclui itens de sistema e do Default.

   **Aba Environments depois da discovery:**

   | Nome | Tipo | Owner | Environment Status | Dataverse | Access | Apps / Flows |
   |---|---|---|---|---|---|---|
   | LAB-Financeiro | Developer | Teste Nexus 1 | Discovered | Enabled | Yes | 4 / 5 |
   | Contoso (default) | Default | SYSTEM | **Exists in Target** | Disabled | Disabled | 0 / 1 |

   O conflito de nome era o **Contoso (default)**, como esperado: os dois tenants Developer têm um Default com esse nome. Como o Default fica fora do escopo, não há impacto.

![Aba Environments depois da discovery](../img/pp-01-environments-descobertos.png)

   Colunas que importam na leitura:
   - **Migration Ready / Validated:** vazios até rodar o Validate (Passo 7).
   - **Environment Status:** *Discovered* (pronto para seguir) ou *Exists in Target* (nome já existe no destino; o Provision vai pular ou pedir prefixo/sufixo).
   - **Access:** se a conta delegada conseguiu entrar no Dataverse do ambiente. *Disabled* no Default porque ele não tem Dataverse.
   - **Owner:** no Developer é o dono mapeado (Teste Nexus 1), que vira owner do ambiente provisionado no destino.

   **Dashboard depois da discovery:** 2 Environments, **3 Solutions, 1 App, 3 Flows**, 4 Connections, Dataflows sem dados. Os cards mostram menos itens que os eventos (8 soluções, 4 apps, 6 fluxos) porque o Dashboard conta só o que entra na migração e deixa de fora os componentes de sistema da Microsoft.

   > 💡 **Dica:** o card **warnings** do Dashboard mistura execuções antigas. No lab, *Missing consent UserManagement.Users.Apply* e *PowerApps.Apps.Update* vinham do Test Connection das 14:27, anterior aos consentimentos opcionais. O Test Connection das 17:44 terminou sem warnings. Sempre confira a origem do warning em **Events**, pela task e pelo horário.

   > 💡 **Dica:** *Completed with Issues* não significa que falhou. Abra a task em **Tasks** e clique em **Events** para filtrar só os warnings dela. O painel lateral tem **Copy Diagnostics** (para chamado na Quest) e **Download Premigration Report**.
2. **Collect Statistics** e baixar o **premigration report** (Tasks > task Collect Statistics > **Download Premigration Report**). No lab, a task terminou em 2 minutos como *Completed with Issues* (8 info, 1 warning) e o relatório veio como **XLSX** com 22 abas.

   **Análise do relatório no lab:**

   | Aba | O que mostrou | Leitura do consultor |
   |---|---|---|
   | Summary | 2 ambientes (1 Developer, 1 Default), 8 soluções, 4 apps (todos model-driven), 6 fluxos, 4 conexões, 0 gateways, 0 custom connectors | Visão para o cliente. Conferir com as outras abas: aqui apareceu *Active Flows 0 / Stopped 3*, enquanto a aba Flows mostra os nossos dois fluxos como *Started* |
   | Environments | LAB-Financeiro: Migration Supported True, Exists In Target False, subdomínio `<org-origem>` | Ambiente pronto para provisionar. O subdomínio precisa estar livre no destino |
   | Solutions | 8 soluções; **Migration Supported True** só em `Lab T2T`, `Common Data Services Default Solution` e `AI Sample Data` | É daí que vem o "3 Solutions" do Dashboard. Default Solution, Power Apps Checker e Contextual Help são da Microsoft e ficam de fora |
   | Apps | App Despesas (soluções Default + Lab T2T) e 3 apps de sistema (owner SYSTEM) | Só o App Despesas importa. "Uses Premium Api" vem False em model-driven, mesmo usando Dataverse |
   | Flows | Fluxo Nova Despesa (Default + **Lab T2T**), Fluxo Solto (**só Default Solution**), 3 fluxos de sistema parados, 1 fluxo MCAS no Default | O Fluxo Solto está fora de solução: deve dar Invalid no Validate |
   | SourceConnections | No LAB-Financeiro: `shared_commondataserviceforapps` (Dataverse) e `shared_office365` (Outlook), de Teste Nexus 1 | São exatamente as conexões a criar no destino no Passo 10 |
   | Roles | Teste Nexus 1 (System Administrator), svc-odm-pp (System Administrator), Teste Nexus 2 (Basic User), co-owner do fluxo como **CanEdit** | Confirma que o compartilhamento do fluxo foi lido e será levado pelo account mapping |
   | TargetConnections | Sem dados | Normal: só aparece depois do *Discover Target Connections* (Passo 10) |
   | SourceCatalogSolutions | 35 componentes da Microsoft instalados | Não migram, são reinstalados pela própria plataforma no destino |
   | Billing policies / Environment groups | Vazios nos dois tenants | Nada a criar antes do Provision |

   > 🏢 **Padrão de empresa:** o relatório é o insumo do assessment. Antes de apresentar ao cliente, filtre o que é de sistema (owner SYSTEM, soluções managed da Microsoft), destaque o que está fora de solução e liste as conexões por tipo de conector, porque cada uma vai precisar de uma conexão equivalente no destino. Divergências entre abas (como o Summary dizendo que não há fluxos ativos) se confirmam na aba de detalhe ou no próprio portal, nunca se repassam sem checar.
3. Criar uma **collection** só com o `LAB-Financeiro`, para deixar o Default fora do escopo. ✅
   - Environments > marcar o ambiente > **Collections** > adicionar a uma collection nova (no lab, chamada `LAB-Financeiro`).
   - Com a collection escolhida em **Select Collection** (canto superior direito), todas as abas passam a mostrar só o que está nela: a lista caiu de 2 para 1 ambiente.

   > 🏢 **Padrão de empresa:** collections são as **ondas** da migração. Nomeie pelo critério do projeto (`Onda1-Financeiro`, `Piloto-TI`) e sempre confira qual collection está selecionada antes de clicar em Validate, Provision ou Migrate. A ação vale para o que está marcado na tela, e a collection é o que impede o Default ou outra área de entrar por engano.

### Passo 7: Validate ✅

> **Resumo do Passo 7**
>
> | | |
> |---|---|
> | **Sintoma** | *"Unexpected error while validating solution 'LabT2T'"*, com o detalhe *"() BAP returned unusable environment metadata"*. Só nas soluções com dependências de componentes da Microsoft |
> | **Causa** | Para conferir se essas dependências existem no destino, o ODM lê o catálogo do **ambiente Default do destino**. Ele não tinha Dataverse, e a BAP devolveu o ambiente sem os metadados que o ODM esperava |
> | **Correção** | Adicionar Dataverse ao Default do destino, garantir System Administrator da conta delegada nele, rodar **Discover All Contents** com Discover Target e validar de novo |
> | **Como chegou lá** | 7 hipóteses entre 30/11 18:20 e 01/12 12:54: 4 descartadas com teste, 2 não precisaram ser testadas, 1 confirmada |
> | **Pista que estava lá desde o início** | O warning *"Unable to access default target environment while discovering target catalog applications"* da primeira discovery (Troubleshooting #19 e #21) |

Environments > marcar o ambiente > **Validate**. Não altera nada, só verifica. O ambiente recebe o pior status dos itens. Ler a coluna *Failure Reason* do CSV.

**7.1 Primeiro resultado (30/11, 18:20)**

| Severidade | Evento | Objeto | Leitura |
|---|---|---|---|
| Error | *Flow Fluxo Solto does not belong to a solution* | Fluxo Solto | **Esperado**: fluxo fora de solução. Resolve com Remediate |
| Error | *Unexpected error while validating solution 'LabT2T'*, detalhe: **"() BAP returned unusable environment metadata"** | Lab T2T | **Inesperado**: é a solução principal. BAP é a API administrativa do Power Platform (`api.bap.microsoft.com`), que devolve os dados do ambiente. O ODM recebeu metadados que não conseguiu usar. Resolvido na H7 (7.3) |
| Error | *Unexpected error while validating solution 'msdyn_AIBuilderSampleData'* | AI Sample Data | Mesmo erro genérico, numa solução gerenciada da Microsoft |
| Warning | *Validated 2 flows in environment 'LAB-Financeiro' with 1 issues* | LAB-Financeiro | O issue é o Fluxo Solto |
| Warning | *Unmanaged Developer environments are deprecated...* | LAB-Financeiro | Ver prazo em 3.3 |
| Warning | *Environment validation did not complete successfully* | LAB-Financeiro | Consequência dos erros acima |

![Validate: erro "() BAP returned unusable environment metadata" na solução Lab T2T](../img/pp-02-validate-erro-bap.png)

**Repetição sem mudanças (18:30):** mesmos 3 erros e 3 warnings. Falha transitória descartada; a causa está no estado do ambiente.

**7.2 Managed Environments na origem**

Admin center > Environments > LAB-Financeiro > **Enable Managed Environments**. Necessário de qualquer forma por causa do prazo dos ambientes Developer não gerenciados (3.3). Opções do painel:

| Opção | Valor no lab | Explicação | Em empresa |
|---|---|---|---|
| Licensing details / Auto-claim | padrão | Todo usuário de ambiente gerenciado precisa de licença premium (Power Apps, Power Automate ou Dynamics 365). Se não houver política de auto-claim, uma é criada para distribuir licenças automaticamente | Validar com quem cuida de licenças antes: auto-claim consome licenças do pool |
| Manage sharing | **Don't set limits** | Limita com quantas pessoas apps, fluxos e agentes podem ser compartilhados | Comum limitar, mas **durante a migração** um limite pode barrar o compartilhamento que o ODM aplica no destino |
| Solution checker enforcement | **Warn** | Roda o solution checker ao **importar** solução: None, Warn (avisa) ou Block (bloqueia) | Block em produção; no destino de uma migração, Block pode barrar a importação do ODM |
| Usage insights | padrão | Resumo semanal por e-mail com apps e fluxos mais usados | Manter e incluir o time de governança como destinatário |
| Maker welcome content | vazio | Texto exibido ao maker ao abrir o Power Apps | Política de uso, contato do CoE |
| AI-generated app descriptions | **desmarcado** | IA preenche a descrição do app ao publicar | Depende da política de IA; no lab, desmarcado para não alterar metadados dos apps durante o teste |
| Privacy statement link | desmarcado | Link de privacidade em conversas com agentes | Só com Copilot Studio em uso |
| Data policies | só consulta | Atalho para as políticas DLP do ambiente | Conferir DLP **no destino**: um conector bloqueado impede o fluxo migrado de rodar |

Resultado:
- 18:39: Validate sem rediscovery repetiu tudo, inclusive o warning de *unmanaged*. O ODM ainda usava os metadados da discovery das 18:03.
- 19:17: **Discover Selected Environments** no LAB-Financeiro (Completed).
- 19:25: Validate de novo. O warning de *unmanaged* **sumiu** (o ODM leu a mudança), mas os erros *BAP returned unusable environment metadata* em `LabT2T` e `AI Sample Data` **continuaram**.
- Conclusão: Managed Environments era necessário, mas **não era a causa** do erro do BAP.

> 💡 **Dica:** depois de mudar algo na origem, rode **Discover Selected Environments** antes de validar. O Validate usa o que a última discovery guardou.

**7.3 Investigação do erro BAP**

O que a documentação diz:
- O User Guide (out/2026) descreve a validação de **soluções** como checagem de **dependências faltantes**: Valid quando nada falta, Invalid quando falta outra solução ou componente. Apps, fluxos e dataflows só são checados quanto a estarem dentro de solução.
- O User Guide admite validar antes ou depois do Provision (os status de Migration Ready incluem "validado, falta provisionar" e "provisionado, falta validar").
- Release notes de ago a nov/2026: nenhum known issue de Power Platform e nenhuma menção a BAP ou a ambientes Developer. A KB da Quest não tem artigo com o texto do erro.

Observações do lab que orientaram as hipóteses:
- Só falham as soluções **com componentes** (`LabT2T` e `AI Sample Data`). A `Common Data Services Default Solution`, vazia, não gera erro. App e fluxos validam normalmente.
- A mensagem começa com `()` vazio, o que sugere um identificador em branco na chamada.
- O erro sobreviveu a nova execução, a Managed Environments e a rediscovery.

| # | Hipótese | Teste | Custo | Resultado |
|---|---|---|---|---|
| H1 | Falha transitória da API | Repetir o Validate | 1 min | ❌ Descartada (18:30) |
| H2 | Ambiente Developer não gerenciado | Managed Environments + rediscovery + Validate | 10 min | ❌ Descartada (19:25); warning de unmanaged sumiu, erro ficou |
| H3 | Metadados do ambiente de **origem** incompletos na BAP Leitura dos metadados da BAP (só leitura) com a conta `svc-odm-pp`, hoje a opção **[6] Diagnóstico BAP** do [ODM Lab Toolkit](../../scripts/odm-lab-toolkit/) | 5 min | ⚠️ **Achado**: Dataverse, estados e governança completos, mas `createdBy` e `usedBy` (Teste Nexus 1) vêm com **displayName, email e userPrincipalName vazios**, só com o ID. Em ambiente Developer o ODM usa o dono para o mapeamento no destino, e um nome vazio explicaria o `()` da mensagem. ❌ **Descartada (01/12, 11:49)**: o Provision mapeou o dono pelo ID sem problema |
| H4 | A checagem de dependências consulta o ambiente de **destino**, que ainda não existe (`()` = ID vazio) | Remediate e depois Provision + Validate | 15 min, reversível | ❌ **Descartada (01/12, 12:25)**: com o ambiente provisionado e rediscovery, o erro continuou nas mesmas 2 soluções. Parecia forte porque o Remediate tinha apontado 2 dependências Dynamics CRM na `LabT2T` com o pedido de *garantir que o ambiente de destino tenha essas soluções* |
| H5 | Problema específico de ambiente do Developer Plan | Exportar a `Lab T2T` para um ambiente Trial e validar lá | 30 min | Não foi necessário testar |
| H6 | Defeito do ODM | Chamado na Quest com Copy Diagnostics | Espera do suporte | Não foi necessário: a causa foi encontrada antes |
| H7 | Para resolver as dependências de componentes Microsoft (CRM/catálogo), o ODM consulta o **ambiente Default do destino**, que **não tem Dataverse** (BAP sem `linkedEnvironmentMetadata`, daí *unusable environment metadata*) | Adicionar Dataverse ao Default do destino, rediscovery com Discover Target, Validate | 15 min, **irreversível** no tenant de lab | ✅ **Confirmada (01/12, 12:54)** |

Evidências coletadas no caminho (H3):

| Bloco do JSON da BAP (LAB-Financeiro) | Situação | Leitura |
|---|---|---|
| `linkedEnvironmentMetadata` | Completo: instanceUrl, instanceApiUrl, versão 9.2, `instanceState: Ready` | Dataverse da origem acessível |
| `states` | management Ready, runtime Enabled | Ambiente saudável |
| `governanceConfiguration` | `protectionLevel: Standard`, `disableAiGeneratedDescriptions: true` | Confirma Managed Environments e a opção de IA desmarcada |
| `createdBy` / `usedBy` | ID do Teste Nexus 1 com **nome, e-mail e UPN vazios** | Era o principal suspeito (H3). Descartado: o ODM mapeia pelo ID |
| `disallowedOperations: Provision` | *"no linked CDS instance or the CDS instance version is not supported"* | Operação da própria BAP de criar Dataverse no ambiente; bloqueada porque já existe um. Sem relação com o erro |

**Conferência do dono no Entra (origem):** `Get-MgUser` com o ID do `createdBy` retornou DisplayName *Teste Nexus 1*, o UPN `teste.nexus1@<tenant-origem>`, AccountEnabled True, **OnPremisesSyncEnabled True** (usuário sincronizado do AD local pelo Entra Connect) e UsageLocation BR. O usuário está completo no Entra; quem não tinha a identidade era o registro do ambiente na BAP.

> 💡 **Dica:** `Get-AdminPowerAppEnvironment` devolve o objeto bruto da BAP na propriedade `.Internal`. Exportar com `ConvertTo-Json -Depth 12` é a forma mais rápida de ver o que uma ferramenta de terceiros recebe da Microsoft. A opção **[6] Diagnóstico BAP** do toolkit faz isso para os ambientes escolhidos, marca os campos vazios e salva o JSON.

**Validate depois de Remediate, Provision e rediscovery (01/12, 12:25):**
- ✅ *Validated 2 flows in environment 'LAB-Financeiro'* (sem issues) e *All standalone components are validated*: o Fluxo Solto foi resolvido pela remediação.
- ✅ A solução nova `Lab T2T Remediacao` (só com o fluxo) **não gerou erro**.
- ❌ *Unexpected error while validating solution* continuou **só** em `LabT2T` e `AI Sample Data`, as duas soluções com dependências de componentes da Microsoft.
- Padrão: o erro acompanhava as dependências de componentes Microsoft, não o ambiente de destino. Foi isso que levou à H7.

**7.4 Correção (H7)**

O Default do destino estava sem Dataverse. A página do ambiente mostra o card **Add Dataverse**:

![Ambiente Default do destino sem Dataverse](../img/pp-03-default-destino-sem-dataverse.png)

Admin center > Environments > Default do destino > **Add Dataverse** (idioma e moeda padrão, sem apps de exemplo). A operação é **irreversível**: no lab foi aceitável; no cliente, só com aprovação de quem administra o tenant.

![Painel Add Dataverse no Default do destino](../img/pp-04-add-dataverse-default-destino.png)

Depois: conferir que a conta delegada ficou como System Administrator no Default do destino (veio automático, por ser Environment Admin), rodar **Discover All Contents** com Discover Target (o warning de catálogo sumiu) e validar de novo.

**Resultado (Validate `Validate LAB-Financeiro H7`, 12:54):**

| Evento | Leitura |
|---|---|
| *Dependency solution 'AppModuleWebResources' is found in the target environment* | ✅ Uma das 2 dependências CRM da `LabT2T`, agora encontrada |
| *Dependency solution 'msdyn_AppFrameworkInfraExtensions' is found in the target environment* | ✅ A outra dependência |
| *Validated 1 Power Apps* / *Validated 2 flows* / *All standalone components are validated* | ✅ App, fluxos e itens soltos ok |
| ⚠️ *Solution 'AI Sample Data' is Microsoft Solution and not supported for migration* | Esperado: solução da Microsoft, fora do escopo |
| ⚠️ *Environment validation has failed* | O ambiente fica com o pior status dos itens; aqui, por causa da AI Sample Data |

![Validate depois da correção: as duas dependências encontradas no destino](../img/pp-05-validate-dependencias-ok.png)

**Causa raiz:** a validação de dependências Microsoft usa o catálogo do **Default do destino**. Sem Dataverse nele, a consulta à BAP volta sem metadados e o ODM registra *"() BAP returned unusable environment metadata"*. O warning *"Unable to access default target environment..."* da primeira discovery era o sintoma, e foi classificado cedo demais como inofensivo.

**7.5 Lições da investigação**
- Warning "inofensivo" em discovery pode ser a causa de erro em outra etapa. Reavaliar quando surgir erro sem explicação.
- Mudar uma coisa por vez e registrar o resultado de cada teste: 7 hipóteses, cada uma descartada ou confirmada com evidência.
- Num cliente, a ordem certa é chamado na Quest primeiro; mudanças irreversíveis (como Dataverse no Default) só com aprovação.
- No assessment de um cliente, conferir se o **Default do destino tem Dataverse** quando houver apps model-driven no escopo. É um pré-requisito que a documentação não cita. As opções **[5] Ambientes** e **[6] Diagnóstico BAP** do [ODM Lab Toolkit](../../scripts/odm-lab-toolkit/) avisam quando ele falta.

### Passo 8: Remediate (opcional) ✅
Altera a **origem** (exige aceite). Exige a role **Migration Power Platform Remediator** no ODM. Em empresa, só com aprovação do dono do ambiente. Validar de novo depois.

**Etapa Start:** Task Name com o ambiente ou a onda (no lab, `Remediate LAB-Financeiro`); template e "Go to Summary" desmarcados na primeira vez.

**Remediation Options, com frequência de uso no mundo real:**

| Opção | O que faz | Frequência | Exemplo real | No lab |
|---|---|---|---|---|
| **Update unmanaged solutions** | Procura dependências faltantes nas soluções não gerenciadas e adiciona | Quase sempre | Um app usa a tabela *Fornecedores*, que o maker esqueceu de colocar na solução. Sem ela, a importação no destino falha | ✅ |
| **Publish most recent unmanaged solution components** | Publica customizações salvas e não publicadas | Frequente, com combinado | O analista mudou um formulário na sexta, salvou e não publicou. Sem publicar, migra a versão antiga | ✅ |
| **Publish most recent version of Canvas Apps** | Publica a última versão salva dos canvas apps | Frequente quando há canvas app | O app de *Solicitação de Férias* tem uma versão 12 salva e a 10 publicada. Só a publicada migra | ⬜ (sem canvas app) |
| **Create unmanaged solution** + New Solution Name | Cria uma solução com apps, fluxos e dataflows soltos ou só na Default | **A mais usada** | Cliente com 80 fluxos criados pelo menu *My flows*, nenhum em solução. A remediação empacota tudo numa solução `MIG-Remediacao-RH` | ✅ `Lab T2T Remediacao` |
| **Grant admin access to flows outside Dataverse** | Dá acesso de admin à conta de serviço em fluxos antigos guardados fora do Dataverse | Comum em tenant antigo | Fluxos de 2019 que não aparecem na Default Solution. Sem essa opção o ODM não consegue empacotá-los | ⬜ (o Fluxo Solto já está no Dataverse) |
| **Create Dataverse if missing** | Cria Dataverse em ambiente que não tem | Rara | Ambiente antigo só com canvas apps e fluxos, sem banco. Consome capacidade, exige aprovação de licenciamento | ⬜ |

![Remediation Options no assistente do Remediate](../img/pp-06-remediate-opcoes.png)

**Resultado no lab (01/12, 11:04):**
- 1ª tentativa (10:57): falhou porque o operador não tinha a role **Migration Power Platform Remediator** (Troubleshooting #20). Nem o Platform Administrator da organização inclui essa role; ela é atribuída explicitamente em Settings > Access Control.
- 2ª execução (START na mesma task): rodou, com 3 warnings:

| Evento | Objeto | Leitura |
|---|---|---|
| *Solution 'LabT2T' contains 2 Dynamics CRM dependencies that cannot be automatically remediated. Please ensure the target environment has the required CRM solutions installed.* | Lab T2T | O app model-driven e a tabela dependem de componentes de base do Dataverse (soluções gerenciadas da Microsoft). A remediação não instala isso; o **destino** precisa ter. Um ambiente provisionado com Dataverse já vem com os componentes de base |
| *The solution 'msdyn_AIBuilderSampleData' is managed and requires a solution package. Please use the Set Solution Package Location from File task.* | AI Sample Data | Solução gerenciada da Microsoft. Pelo User Guide, se o app de catálogo equivalente existir no destino, ele é instalado automaticamente; senão, é preciso subir o pacote num Azure Blob. Não faz parte do escopo do lab |
| *Environment remediation did not complete successfully* | LAB-Financeiro | Consequência dos dois warnings acima |

Eventos informativos da mesma execução: *Flow 'Fluxo Solto' was added to solution 'Lab T2T Remediacao'*, *All standalone components are validated* e *Published most recent solution components in source environment 'LAB-Financeiro'*. O item fora de solução foi resolvido.

**Leitura na época:** as duas soluções com erro BAP eram exatamente as que têm dependências da Microsoft, o que reforçou a hipótese H4 (o destino ainda não existia). O Provision mostrou que não era isso: a causa era o Default do destino sem Dataverse (Passo 7).

> 🏢 **Padrão de empresa:** publicar componentes e conceder acesso a fluxos de terceiros mexem no trabalho de outras pessoas. Combine com os donos dos ambientes, registre no plano de migração e rode numa janela acordada.

### Passo 9: Provision ✅
Environments > marcar o ambiente > **Provision**. Assistente de 7 etapas. Valores usados no lab (01/12):

| Etapa | Campo | Valor no lab | Explicação |
|---|---|---|---|
| Start | Task Name | `Provision LAB-Financeiro` | Nome com o ambiente ou a onda |
| Processing | If the subdomain name is not unique | **Allow Microsoft Power Platform to automatically generate a subdomain name** | O padrão é *Do not provision*. O subdomínio `crm.dynamics.com` é global e a origem continua usando `<org-origem>`, então o padrão faria o ambiente ser **pulado** |
| Processing | Source Default environment provisioned as | Production (sem efeito) | Só vale quando o Default da origem está no escopo |
| Settings | Macro Region Geography | Use the source environment location setting | Mesma região da origem (North America) |
| Settings | **Set target environment as Managed** | ✅ | Developer não gerenciado não pode mais ser criado desde 15/11/2026. Aplica o padrão da Microsoft, não copia as regras da origem |
| Provision | Use the source name or Set Target Environment Name | ✅ | Primeira criação. *Refresh permissions* é para rodadas futuras |
| Provision | Same name exists in target | **Skip** | Conflito tem que ser decidido por alguém, não resolvido em silêncio |
| Permissions | **Set the default target admin user** | ✅ `svc-odm-pp@<tenant-destino>` | Vira System Administrator no Dataverse do ambiente novo, necessário para o Migrate |
| Permissions | Environment access permissions | **Add from source** | Aditivo, não tira acesso de ninguém. *Update from source* sobrescreve |

![Provision: opção de gerar subdomínio automaticamente](../img/pp-07-provision-subdominio.png)

**Resultado no lab (11:48 a 11:49):**

| Evento | Leitura |
|---|---|
| *Target tenant uses macro regions. Using macro region 'north-america'* | Região aplicada |
| *Provisioned environment 'LAB-Financeiro'* | ✅ Ambiente Developer criado no destino em cerca de 1 minuto |
| *Added default target user 'SVC ODM Power Platform' with 'System Administrator' role* | ✅ Conta do ODM pronta para o Migrate |
| *Assigned 2 roles to user 'teste.nexus1@...<tenant-destino>'* | ✅ Dono mapeado (System Administrator + Basic User, como na origem) |
| *Assigned 1 role to user 'teste.nexus2@...<tenant-destino>'* | ✅ Basic User, que permitirá o co-owner do fluxo |
| ⚠️ *Could not migrate dataverse permission of user 'admin@...<tenant-origem>'* | Esperado: o MOD admin da origem não está no mapeamento de contas |
| ⚠️ *Could not migrate dataverse permission of user 'svc-odm-pp@...<tenant-origem>'* | Esperado: a conta de serviço da origem não é mapeada; no destino já existe a `svc-odm-pp` própria como admin |
| ⚠️ *Environment validation has failed* | O status de validação do ambiente ainda é o do último Validate (Fail). Precisa rodar de novo |

> 💡 **Dica:** o Provision **não copia conteúdo**. Ele cria o ambiente com Dataverse vazio e aplica as permissões. Soluções, apps, fluxos e dados só vão no Migrate.

> 🏢 **Padrão de empresa:** os warnings de permissão de contas não mapeadas são o retrato do account mapping. Antes do Provision, confira quem tem role na origem (aba Roles do relatório) e decida conta por conta: mapear, ignorar de propósito (contas de serviço e admins da origem) ou corrigir.

### Passo 10: Conexões no destino e mapeamento ✅

**Por que existe:** conexões **não migram**. Uma conexão é um "login salvo" (credencial OAuth de uma pessoa ou conta), e credencial não se copia entre tenants. O ODM liga as *connection references* das soluções a conexões criadas no destino (**Match**). Se uma connection reference ficar sem par, a solução é bloqueada no Migrate.

**10.1 Quais conexões recriar** (relatório de pré-migração):
- Aba **SourceConnections**: todas as conexões, com tipo (nome interno), dono e ambiente.
- Aba **Flows** (e **Apps**): coluna *Connection Id* mostra quem usa cada conexão.
- Regra: recriar quando a conexão está num ambiente do escopo **e** é usada por um fluxo ou app que vai migrar.

| Conexão na origem | Tipo | Usada por | Recriar? |
|---|---|---|---|
| teste.nexus1@... (LAB-Financeiro) | `shared_commondataserviceforapps` | Fluxo Nova Despesa | ✅ |
| teste.nexus1@... (LAB-Financeiro) | `shared_office365` | Fluxo Nova Despesa | ✅ |
| MCAS Connection (Default) | `shared_cloudappsecurity` | Fluxo do Default | ❌ fora do escopo |
| admin@... (Default) | `shared_teams` | nenhum migrável | ❌ fora do escopo |

> 💡 As conexões da origem foram criadas **automaticamente** pelo designer do Power Automate quando o Fluxo Nova Despesa foi montado (Passo 4), com o nome padrão igual ao e-mail da conta. É o normal no mundo real: quase ninguém cria conexão de propósito.

**10.2 Criar no destino:** make.powerapps.com com a `svc-odm-pp` do destino, ambiente LAB-Financeiro (do destino) > Connections > New connection.

| Conector | Atenção | Display name | Authentication Type |
|---|---|---|---|
| Microsoft Dataverse | Existem **dois** com o mesmo nome. Usar o de **ícone verde** (`shared_commondataserviceforapps`); o cinza é o legado (`shared_commondataservice`). Confirmar pelo nome interno na URL da conexão | `Dataverse - LAB-Financeiro (svc-odm-pp)` | Oauth |
| Office 365 Outlook | Precisa de caixa de correio na conta | `Outlook - LAB-Financeiro (svc-odm-pp)` | Oauth |

![Dois conectores Microsoft Dataverse com o mesmo nome: o verde é o atual](../img/pp-08-dois-conectores-dataverse.png)

**10.3 Discover Target Connections:** Environments > marcar o ambiente > More > **Discover Target Connections**. Resultado: *Discovered 2 target connections for environment 'LAB-Financeiro'*. A aba **TargetConnections** do relatório passa a listar os IDs.

**10.4 Match Connections From File:** More > **Match Connections From File** > **Download Example File** > montar o CSV > Browse > Run now.

```
Source Connection Id,Target Connection Id
shared-commondataser-<guid-da-conexão-na-origem>,<id-da-conexão-no-destino>
shared-office365-<guid-da-conexão-na-origem>,<id-da-conexão-no-destino>
```

- Os cabeçalhos são comparados ao pé da letra: **com espaços**. A primeira tentativa com `SourceConnectionId,TargetConnectionId` falhou com *"The following columns are missing in the .csv file: Source Connection Id..."* (Troubleshooting #22).

![Match Connections From File: erro de cabeçalho do CSV](../img/pp-09-match-erro-cabecalho.png)
- Os IDs podem vir em dois formatos (com prefixo `shared-...` ou GUID puro sem hífens), dependendo de como a conexão foi criada. Copiar sempre do relatório.
- A task confere se a conexão de origem existe, se o ambiente de destino está provisionado, se a conexão de destino existe e se as duas são do mesmo tipo.
- Resultado: *Found 2 valid connection mappings* e *Matched 2 connections*.

![Match Connections From File concluído](../img/pp-10-match-sucesso.png)

**Conexões em escala (cliente real):**

1. **Inventário:** filtrar SourceConnections pelos ambientes do escopo e cruzar com Flows/Apps. Duzentas conexões costumam virar vinte ou trinta relevantes.
2. **Decidir em nome de quem o fluxo vai agir** no destino. Quem cria a conexão define isso: um e-mail do fluxo sai da caixa do dono da conexão.

| Estratégia | Como | Quando |
|---|---|---|
| Conta de serviço do cliente (`svc-financeiro@`) | Usuário do Entra com licença, senha em cofre, MFA controlado pela TI; login OAuth ao criar a conexão | A mais comum; obrigatória para conectores que precisam de caixa de correio (Outlook, Teams) |
| Service principal (client secret) | App registration no Entra, segredo, Application User no Dataverse com security role; conexão com Tenant ID, Client ID e Secret | Conectores que aceitam (Dataverse). Sem licença e sem MFA, mas o segredo expira |
| Service principal (client certificate) | Igual, autenticando com certificado | Exigência alta de segurança |
| O próprio dono recria | Cada usuário cria a sua na janela de cutover | Fluxos pessoais |
| Conta da migração | Como no lab | Só piloto. Em produção, os fluxos param quando a conta for desativada no fim do projeto |

3. **CSV de Match** gerado no Excel cruzando SourceConnections e TargetConnections (tipo e dono), nunca digitado.
4. Planilha de coordenação para o cliente: conexão de origem, quem cria no destino, status. O Migrate só roda com tudo verde.

### Passo 11: Migrate ✅
Environments > marcar o ambiente > **Migrate**. Assistente de 6 etapas. Escreve no destino e **não altera a origem**; reexecutar é seguro (o que já migrou é pulado).

| Etapa | Campo | Valor no lab | Explicação |
|---|---|---|---|
| Start | Task Name | `Migrate LAB-Financeiro` | |
| Migration Options | **Migrate environments regardless of validation status** | ✅ | O ambiente estava *Fail* só por causa da AI Sample Data (Microsoft). Com essa opção, só as soluções **válidas** migram. *Migrate validated environments* pularia o ambiente inteiro; *Refresh permissions* só reaplica permissões em itens já migrados |
| Permissions | Set the default target admin user | ✅ `svc-odm-pp` (destino) | Plano B de dono quando o dono da origem não está mapeado |
| Permissions | **Set Target Content Access Permissions** | ✅ | Leva compartilhamentos e co-owners de apps e fluxos. As security roles do Dataverse já vieram no Provision |
| Permissions | Add from source / Update from source | **Add from source** | Aditivo |

![Migrate: Migrate environments regardless of validation status](../img/pp-11-migrate-opcoes.png)

> 🏢 **Padrão de empresa:** *regardless of validation status* é decisão consciente: cada item inválido precisa ter motivo conhecido e registrado. Se o cliente quer redesenhar acessos no destino (ex.: grupos do Entra no lugar de compartilhamento pessoa a pessoa), desmarcar *Set Target Content Access Permissions* e aplicar o modelo novo depois, com isso combinado antes.

> ⚠️ Depois do Migrate, os fluxos chegam com a **conta da migração como dono primário** e os registros migrados chegam com a **conta da migração como owner**. Corrigir os dois no pós-migração (ver alertas no Passo 12).

**Resultado no lab (15:20 a 15:27, 21 eventos, 1 warning):**

| Evento | Leitura |
|---|---|
| *Migrated solution 'LabT2T'* | ✅ Solução principal: tabela, choice, App Despesas e Fluxo Nova Despesa |
| *Migrated 3 rows from table 'lab_Despesa'* | ✅ **Os dados da tabela também migraram** (Notebook, Licença Office, Monitor) |
| *Table(lab_Despesa) components were skipped because they are unsupported* | Componentes da tabela não suportados foram pulados (informativo). Conferir no pós-migração o que faltou |
| *Default admin 'svc-odm-pp' set as Owner on flow 'Fluxo Nova Despesa'*, depois *Permission Owner for teste.nexus1... successfully set* | ⚠️ Apesar da mensagem, a conta delegada fica como **dono primário** e o dono mapeado entra só como co-owner (alerta no Passo 12) |
| *Permission CanEdit for teste.nexus2... successfully set on flow* | ✅ Co-owner migrado (o erro de "auto-creation" da origem não se repetiu porque o Provision já colocou o Teste Nexus 2 no Dataverse) |
| *No canvas app permissions to migrate* | Esperado: só há app model-driven, cujas permissões não migram |
| *Migrated solution 'LabT2TRemediacao'* + dono do Fluxo Solto | ✅ |
| *Migrated solution 'Credd0a'* | Solução padrão vazia, sem efeito |
| ⚠️ *Catalog application for managed solution 'msdyn_AIBuilderSampleData' was not found in target environment* | Esperado: solução Microsoft, fora do escopo |

![Eventos do Migrate: soluções, 3 registros e permissões](../img/pp-12-migrate-eventos.png)

### Passo 12: Pós-migração ✅

Conferência no destino com o **Teste Nexus 1** (dono mapeado), em make.powerapps.com, ambiente LAB-Financeiro do destino.

#### 12.1 Soluções e componentes
- `Lab T2T`: Unmanaged, versão 1.0.0.0, publisher **Lab T2T Migration** (criado pelo ODM no destino). Os 7 componentes chegaram com o prefixo `lab_` preservado: App Despesas (model-driven + site map), tabela Despesa, choice Situação da Despesa, Fluxo Nova Despesa e 2 connection references.
- `Lab T2T Remediacao`: chegou com o publisher **"Default Publisher for <org-origem>"**, o nome do publisher padrão do ambiente de **origem**. Item de reorganização para o cliente.

> ⚠️ **ALERTA: dono primário dos fluxos depois do Migrate**
>
> O ODM importa as soluções com a **conta delegada da migração** (`svc-odm-pp`), e por isso ela vira o **dono primário (primary owner)** de **todos os fluxos** no destino. O dono mapeado da origem entra só como **co-owner**, mesmo com o evento *"Permission Owner for ... successfully set"*. Comprovado no lab nos dois fluxos (Fluxo Nova Despesa e Fluxo Solto).
>
> **Por que é grave:**
> - A conta da migração é **temporária**. Quando ela for desativada no fim do projeto, os fluxos ficam **sem dono e param**, semanas depois do cutover, sem aviso.
> - O fluxo roda com a **licença do dono primário** (*This flow runs on owner's plan*). Conectores premium (ex.: Dataverse) exigem que esse dono tenha licença compatível.
>
> **O que fazer, fluxo por fluxo:** página do fluxo no destino > card **Co-owner** > **Set primary owner** > equivalente mapeado do dono da origem (ou a conta de serviço da área, se o cliente decidir) > **F5** e conferir em **Details > Primary owner**.
>
> **No cliente:** incluir no checklist de pós-migração com a lista de todos os fluxos migrados (aba Flows do relatório), marcar cada um como conferido e, no encerramento do projeto, **remover a conta da migração dos co-owners** antes de desativá-la.

#### 12.2 Fluxo Nova Despesa no destino

| Item | Encontrado | Ação |
|---|---|---|
| Status | **On** (chegou ligado) | Ver 12.3 |
| Connection references | Dataverse e Outlook com as conexões da `svc-odm-pp` do destino | ✅ Match confirmado |
| Co-owners | svc-odm-pp, Teste Nexus 1, **Teste Nexus 2** | ✅ Permissão de co-owner migrou |
| **Primary owner** | **SVC ODM Power Platform** (quem importou a solução) | Co-owner card > **Set primary owner** > Teste Nexus 1. Conferido no Details depois de F5: *Primary owner: Teste Nexus 1*, Modified 15:50 |

![Fluxo no destino com a conta da migração como dono primário](../img/pp-13-fluxo-dono-conta-migracao.png)

> 💡 Trocar o dono primário **não troca as conexões**: o fluxo continua agindo (mandando e-mail) pela conexão da `svc-odm-pp`. "De quem é o fluxo" e "em nome de quem ele age" são decisões separadas. O plano de licença usado é o do dono primário (*This flow runs on owner's plan*).

#### 12.3 Disparos causados pela migração de dados

Troubleshooting #23: o run history mostrou **3 execuções às 15:25**, o mesmo minuto do *Migrated 3 rows*. Cada registro migrado foi tratado como "linha nova" e disparou o e-mail.

#### 12.4 Teste ponta a ponta ✅
- App Despesas no destino: os 3 registros migrados aparecem (Licença Office, Monitor, Notebook).
- Novo registro *Teste pós-migração* (Valor 150, Aberta) às 15:56.
- Run history: **4ª execução às 15:56, Succeeded (529 ms)**. App, tabela, fluxo, conexões e dono funcionando no destino.

![Run history no destino: 3 disparos da migração de dados e o teste ponta a ponta](../img/pp-14-teste-ponta-a-ponta.png)

> 💡 **Created On** dos registros migrados mostra a data da **migração**, não a data original da origem. Campos de auditoria (Created On / Created By) são regravados na importação. Se o cliente depende dessas datas em relatórios, isso precisa estar combinado (ex.: coluna própria com a data original).

> ⚠️ **ALERTA: dono (owner) dos registros migrados**
>
> O problema do dono primário não fica só nos fluxos: **os dados também chegam no nome da conta da migração**. No lab, os 3 registros migrados (Licença Office, Monitor, Notebook) ficaram com o owner **# SVC ODM Power Platform**, e não com o dono mapeado da origem. Só o registro criado depois da migração (*Teste pós-migração*) tem o Teste Nexus 1 como dono.
>
> **Por que é grave:**
> - Com roles de nível **User** ou **Business Unit** (o padrão de menor privilégio), **ninguém da área consegue editar** esses registros, porque nenhum usuário comum é dono deles. Só admins.
> - Se a conta de serviço for **desativada** com registros no nome dela, eles continuam no ambiente e acessíveis para leitura, mas ficam **"órfãos"** para quem trabalha com permissão de User ou Business Unit: ninguém edita, ninguém fecha, ninguém reatribui sem um admin.
> - Relatórios e views do tipo "Minhas despesas" (filtro por owner) chegam **vazios** para os usuários.
>
> **O que fazer:** antes de remover a conta da migração, **checar o owner dos registros migrados** em cada tabela e **reatribuir** para os donos corretos:
> - **Em massa, pela view:** filtrar por Owner = conta da migração, selecionar os registros e usar **Assign** (para usuário ou time).
> - **Por script** (volume grande ou mapeamento por usuário): Web API / PowerShell (`Microsoft.Xrm.Data.PowerShell`), lendo o mapeamento de usuários da migração.
> - Conferir de novo com uma consulta por owner e só então desativar a conta.
>
> **No cliente:** incluir no checklist de pós-migração, junto com o dono primário dos fluxos. A pergunta para o cliente é: "quem deve ser o dono de cada registro?" (o dono original mapeado, um time da área ou a fila do processo).

#### 12.5 Acesso de usuário comum ao app ✅

O Teste Nexus 2 faz o papel do funcionário que só **usa** o app (nem dono, nem admin, nem maker). Testar com o admin esconde os problemas.

*Primeira tentativa:* pelo link do app, *"You do not have permission to access these records"*. Não é erro da migração: **permissão de app model-driven não migra junto com o app**.

*Diagnóstico:* um app model-driven exige **duas camadas** ao mesmo tempo:

| Camada | Pergunta | Se faltar |
|---|---|---|
| 1. Acesso ao app | A role do usuário está **associada ao app**? | O app não abre |
| 2. Acesso à tabela | A role dá **privilégio na tabela** (`lab_despesa`)? | O app abre e dá erro de permissão |

A **Basic User** não cobre nenhuma das duas: não está associada ao App Despesas e não dá privilégio em tabelas customizadas (toda tabela nova nasce sem acesso para quem não é admin).

*Solução (padrão de empresa: role própria do app, em vez de editar a Basic User):*
1. **Publish all customizations** na solução (o app tinha chegado como rascunho: Play e Share cinza). Ver Troubleshooting #24.
2. Admin center > LAB-Financeiro > Settings > Security roles > **New role** `Despesas - Usuário`, BU `<org-destino>`, **Include App Opener privileges** marcado (já traz Read nas tabelas de sistema que qualquer app model-driven precisa).
3. Privilégios na tabela **Despesa** (*Record ownership: User or Team*):

| Privilégio | Nível | Motivo |
|---|---|---|
| Create | User | Lança as próprias despesas |
| Read | **Organization** | App de time: vê todas as despesas |
| Write | User | Edita só o que criou |
| Delete | None | Lançamento financeiro não se apaga (rastreabilidade) |
| Append / Append To | User | Relacionar registros (ex.: notas) |
| Assign / Share | None | Não transfere nem compartilha registros |

![Role Despesas - Usuário com os privilégios na tabela Despesa](../img/pp-15-role-despesas-usuario.png)

Níveis do menor para o maior alcance: **User** (meus) → **Business Unit** (do meu departamento) → **Parent: Child BU** → **Organization** (todos). Escolher o menor que resolve (menor privilégio). Um gestor/aprovador receberia outra role, com Write em Business Unit.

4. Users > Teste Nexus 2 > **Manage security roles** > marcar `Despesas - Usuário`, **mantendo a Basic User** (as roles se somam).
5. make.powerapps.com > LAB-Financeiro > Apps > App Despesas > **Share** > Teste Nexus 2 + role `Despesas - Usuário` no campo de security role, **mantendo** System Administrator e System Customizer (esse campo define quais roles ficam associadas ao app). No cliente, compartilhar com **grupo do Entra**, não pessoa por pessoa.

![Share do App Despesas com a role Despesas - Usuário](../img/pp-16-share-app-role.png)

*Resultado do teste como Teste Nexus 2 (02/12):*
- Roles efetivas na sessão: `Despesas - Usuário` + `Basic User`.
- App abre direto na view *Active Despesas* e mostra os **4 registros** (Read Organization).
- **Create ✅**: criou *Teste T2 - permissões* (50,00, Aberta) às 13:04. Owner = Teste Nexus 2, com **cadeado** (sem Assign).
- **Write em registro de outro ✅ bloqueado**: o *Teste pós-migração* (do Teste Nexus 1) abre com a faixa *"Read only: You don't have access to edit this record."*
- Foi nessa conferência que apareceu o owner dos registros migrados (alerta acima).

![Usuário comum abre registro de outra pessoa em somente leitura](../img/pp-17-usuario-comum-somente-leitura.png)

> 💡 **Como testar o acesso de verdade:** pelo **link do app** (`https://<org>.crm.dynamics.com/main.aspx?appid=<id>`) ou pelo portal de apps, nunca pelo make.powerapps.com. O portal de maker não lista apps model-driven nem ambientes para quem não é maker, e isso parece falta de acesso quando não é (Troubleshooting #26). Pelo lado admin, o **app access checker** (Settings > Users) mostra se o usuário tem acesso ao app e qual role dá esse acesso.

**Conferências finais do Passo 12:**
- ~~Conferir o Fluxo Solto~~ ✅ Chegou com a svc-odm-pp como dono primário, tipo Scheduled, On, sem connection references (só Recurrence e Compose). Trocado para Teste Nexus 1 (16:12). Ao confirmar, o portal avisa que co-owners podem editar, excluir, gerenciar co-owners e ver o histórico de execuções: motivo para remover a conta da migração dos co-owners no encerramento.
- ~~Acesso do Teste Nexus 2 ao App Despesas~~ ✅ Ver 12.5.
- ~~Reatribuir os 3 registros migrados~~ ✅ (02/12, 13:24) Como Teste Nexus 1, view *Active Despesas* > selecionar Licença Office, Monitor e Notebook > **Assign** > *Assign to: Me*. Conferido por consulta: os 5 registros com owner Teste Nexus 1 ou Teste Nexus 2, **nenhum** com a conta da migração. Observações: com o painel estreito, o Assign some da barra de comandos (aparece só com a janela larga); o Assign **não** disparou o Fluxo Nova Despesa, porque o gatilho é só *Added*.
- ~~Conferir se a criação do T2 disparou o fluxo~~ ✅ Execução **Succeeded** às 13:04:55, gatilho *Automated*, segundos depois do registro *Teste T2 - permissões*. O fluxo roda quando um **usuário comum** cria o registro, não só o dono.

- ~~Desligar os fluxos da origem~~ ✅ Ver 12.6.

**Conferência por consulta (Xrm e Web API)**

A tela de sucesso do Assign não mostra o dono novo, e a view nem tem a coluna Owner. Para provar o resultado, as conferências foram feitas por consulta, **só de leitura**, com a sessão do usuário logado (a consulta enxerga exatamente o que ele tem permissão de ver):

```javascript
// Console do navegador (F12) com o app model-driven aberto
// 1. Quem está logado e com quais roles
Xrm.Utility.getGlobalContext().userSettings

// 2. Dono de cada registro e quando foi alterado
await Xrm.WebApi.retrieveMultipleRecords("lab_despesa",
  "?$select=lab_descricao,_ownerid_value,modifiedon&$orderby=createdon asc")

// 3. Execuções dos fluxos (tabela flowrun)
await Xrm.WebApi.retrieveMultipleRecords("flowrun",
  "?$select=status,starttime,triggertype,_workflow_value&$orderby=starttime desc&$top=20")
```

Sem código, a mesma consulta funciona pela barra de endereço, com o resultado em JSON:

```
https://<org-destino>.crm.dynamics.com/api/data/v9.2/lab_despesas?$select=lab_descricao,modifiedon&$expand=owninguser($select=fullname)
```

![Conferência pelo Xrm: usuário logado, roles e o owner de cada registro depois do Assign](../img/pp-18-conferencia-xrm.png)

| Quando usar | Quando não usar |
|---|---|
| Conferir uma ação logo depois (o Assign pegou? o fluxo disparou?) | Alterar dados em massa: sem log, sem revisão, sem desfazer. Isso vai por script versionado ou ferramenta oficial |
| Ver o que a tela esconde (owner, modifiedon, tabelas de sistema como `workflow` e `flowrun`) | Volume grande: a consulta traz até 5.000 registros por página. Para dezenas de tabelas, PowerShell ou Web API em script, gerando CSV |
| Testar o que um usuário alcança, logado como ele | Produção do cliente sem combinar, mesmo só lendo |

> 💡 A tabela **`flowrun`** pode não ter todas as execuções antigas: no lab ela mostrou 3 das 5 execuções do Fluxo Nova Despesa. Para auditoria completa, usar o run history do próprio fluxo.


#### 12.6 Cutover: congelar a origem ✅

Depois do Migrate existem **duas cópias** de tudo, as duas ligadas. Sem cutover acontecem três problemas:
- **Ação em dobro:** cada evento dispara o fluxo nos dois tenants (e-mail, aprovação, integração duplicados).
- **Dados divididos:** o ODM faz cópia pontual, sem sincronização. O que for lançado na origem depois da migração não chega ao destino.
- **Nenhum lado é o oficial:** o usuário abre o link antigo e trabalha na origem achando que está tudo certo.

**Por que o fluxo é desligado e o app é congelado (e não o contrário):**

| | Fluxo | App |
|---|---|---|
| Como age | Sozinho, em segundo plano (evento ou agenda) | Só quando alguém abre e clica |
| Risco se ficar ligado | Efeito invisível e automático | Dado lançado no lugar errado |
| Controle no cutover | **Desligar** (*Turn off*) | **Congelar**: tirar acesso ou deixar somente leitura, e comunicar |

**O que foi feito no lab (tudo na origem, conta `admin@<tenant-origem>`, tudo reversível):**

| # | Ação | Onde | Resultado | Como desfazer |
|---|---|---|---|---|
| 1 | Desativar o **Fluxo Nova Despesa** | Power Automate > Soluções > Lab T2T > ⋮ > **Desativar** | Detalhes: *Status: Desativado* | ⋮ > Ativar |
| 2 | Desativar o **Fluxo Solto** | Soluções > Lab T2T Remediacao > ⋮ > **Desativar** | Detalhes: *Status: Desativado* | ⋮ > Ativar |
| 3 | Ligar o **Modo de administração** no ambiente | Admin center > Ambientes > LAB-Financeiro > Detalhes > **Editar** > *Modo de administração: Habilitada*, *Operações em segundo plano: Habilitada* > Salvar | Operação *Edit* de 13:50:40 a 13:52:45 (cerca de 2 min), status Êxito. Faixa no ambiente: *"está no modo de administração, portanto, somente os administradores podem entrar nele"* | Editar > desligar o modo |

![Ambiente da origem em modo de administração](../img/pp-19-origem-modo-administracao.png)

**Decisões tomadas e por quê:**
- **Os dois fluxos foram desligados, não só o principal.** Todo fluxo migrado é desligado na origem, mesmo um agendado "inofensivo" como o Fluxo Solto.
- **Operações em segundo plano ficaram ligadas.** Desligar essa opção também pararia os fluxos, mas aí o desligamento fica implícito e some quando alguém desligar o modo de administração. Desligar cada fluxo de forma explícita deixa o estado claro e documentado.
- **Nada foi apagado na origem.** Ela é o plano de volta (rollback) até o aceite do cliente.

**Teste: o modo de administração para fluxos? (02/12/2026) ❌ Não para.**

Pergunta: se o ambiente já está em modo de administração, ainda é preciso desligar os fluxos? Para responder com evidência e não só pela teoria, o Fluxo Solto foi religado na origem **com o modo de administração ligado** e executado.

| Passo | Hora | Resultado |
|---|---|---|
| Estado inicial | 13:52 | Ambiente em modo de administração (faixa *"somente os administradores podem entrar nele"*), Fluxo Solto **Desativado**, histórico vazio, botão **Executar** cinza |
| Ativar o Fluxo Solto | 14:05 | Status **Ativado** (o portal permitiu ativar com o ambiente em modo de administração) |
| Executar manualmente | 14:05 | Execução **Êxito**, 73 ms |
| Desativar de novo | 14:06 | Status **Desativado**, a execução de teste fica no histórico |
| Conferência final | 14:07 | Ambiente continua em modo de administração |

![Fluxo executado com êxito com o ambiente em modo de administração](../img/pp-20-modo-admin-fluxo-rodou.png)

**Conclusão:** com o ambiente "trancado", o fluxo **rodou normalmente**. O modo de administração bloqueia **pessoas** que tentam abrir o ambiente, não as automações. O fluxo é executado pelo serviço do Power Automate, com a conexão e a licença do dono, e gatilhos como agenda (*Recurrence*), e-mail, SharePoint ou Forms nem passam pelo ambiente.

| Medida | Bloqueia pessoas? | Para fluxo por evento do Dataverse? | Para fluxo agendado ou de outros serviços? |
|---|---|---|---|
| Modo de administração | ✅ | ❌ | ❌ (comprovado no teste) |
| + Operações em segundo plano desligadas | ✅ | ✅ | ❌ |
| **Desativar cada fluxo** | ❌ | ✅ | ✅ |

Por isso o cutover usa as **duas** medidas: desativar os fluxos (a única que para todos) e o modo de administração (que impede as pessoas de lançar dado na origem).

> ⚠️ **Limites do teste:** foi uma execução **manual** de um fluxo **sem conexões** (Recurrence + Compose), disparada pelo MOD Administrator. Não foi testado o disparo pelo próprio agendamento nem um fluxo que grave no Dataverse do ambiente em modo de administração. A conclusão sobre "pessoas x automações" é a mesma, mas esses casos ficam como teste futuro.

> 💡 **Troca de conta no navegador:** cada portal (admin center, Power Automate, app do Dataverse) guarda a própria sessão. Ao trocar de tenant, o Power Automate continuou com a conta do destino e mostrou *"Você não tem permissão para criar fluxos neste ambiente"*. Se o menu da conta só oferecer "Sair" (que pode encerrar as outras sessões), uma janela anônima por tenant evita a confusão.

**Boas práticas de cutover (cliente real):**

1. **Combinar e comunicar a janela antes:** data, hora, o que para, o link novo e quem procurar se algo falhar.
2. **Inventário do que desligar:** todos os fluxos migrados (aba Flows do relatório do ODM), com dono e tipo de gatilho. Fluxos com gatilho automático ou agendado são prioridade.
3. **Congelar a origem antes da última carga:** somente leitura no app (role sem Write ou modo de administração) para ninguém lançar dado novo.
4. **Carga final:** se entrou dado na origem depois do Migrate, rodar o Migrate de novo para levar a diferença.
5. **Desligar os fluxos da origem de forma explícita**, um por um, e registrar quem desligou e quando.
6. **Ligar e conferir o destino:** fluxos ligados, conexões, dono primário, owner dos registros e acesso dos usuários (com um usuário comum).
7. **Liberar os usuários no destino** e redirecionar links e favoritos.
8. **Manter a origem congelada, sem apagar,** até o aceite formal. A exclusão é uma etapa separada, depois do período de garantia combinado.
9. **Plano de volta escrito:** o que religar na origem, em que ordem e quem decide.
10. **Evidência:** print ou consulta do estado de cada fluxo (origem desligado, destino ligado) anexada ao relatório do projeto.

---

## 5. Resolução de Problemas (Troubleshooting)

### 5.1 Ocorrências reais do lab

| # | Sintoma | Causa | Solução |
|---|---|---|---|
| 1 | `New-MgServicePrincipal` retorna **409 Conflict**, citando `https://api.gov.powerplatform.microsoft.us` | O service principal já existe. O app tem endereços de várias nuvens e o Graph mostra o primeiro em conflito; não significa tenant governamental | Ignorar e verificar com `Get-MgServicePrincipal -Filter "appId eq '...'"` |
| 2 | Janela de login: *"A conta de usuário selecionada não existe no locatário 'Contoso'..."* | `-TenantId` apontando para um tenant e conta escolhida de outro. Os dois tenants Developer se chamam "Contoso" e o WAM mostra todas as contas em cache | Conectar, conferir com `Get-MgContext` e só então executar. Rodar a conexão separada do resto do script |
| 3 | `Disconnect-MgGraph` imprime um bloco com a conta do outro tenant | Comportamento normal: mostra a sessão que está sendo encerrada | Nenhuma |
| 4 | Licença E5 **20 de 20** na origem | Tenant Developer com todas as licenças distribuídas | Remover a licença de um usuário de demonstração fora do escopo. Nunca dos usuários migrados |
| 5 | `Get-MgUserLicenseDetail` volta vazio logo após atribuir | Atraso de replicação de alguns segundos | Consultar de novo ou usar `(Get-MgUser -Property AssignedLicenses).AssignedLicenses` |
| 6 | Linhas em branco ao consultar licença e roles no mesmo bloco | O PowerShell formata objetos diferentes numa única tabela | Rodar cada consulta separadamente |
| 7 | `OnPremisesSyncEnabled` vazio para todos os usuários | `Get-MgUser` não traz a propriedade sem `-Property` | Usar `-Property OnPremisesSyncEnabled` quando precisar |
| 8 | Registro de MFA sem opção Microsoft Authenticator | Authenticator desabilitado na política de métodos do tenant | Lab: SMS. Empresa: habilitar Authenticator (Entra > Protection > Authentication methods) ou passkey |
| 9 | Consentimento Power Platform já concedido com o Global Admin | Consentimento antigo, antes da conta delegada | **Re-Grant Consent** com a conta delegada nos dois tenants |
| 10 | Tipo **Developer** não aparece em New environment | Licenças M365 não criam Developer pelo admin center | Developer Plan pelo próprio usuário (powerapps.microsoft.com/developerplan) |
| 11 | Capacidade Dataverse **0 MB / 0 MB** | Tenant Developer sem licenças com capacidade | Usar ambiente Developer; no cliente, planejar capacidade no destino |
| 12 | *"You don't have any role in this organization"* ao abrir Users do ambiente | Admin do tenant não tem role no Dataverse de cada ambiente | **Membership** no ambiente (autoelevação a System Administrator) |
| 13 | Usuário aparece com "#" ou "(No Name)" | Perfil ainda não sincronizado com o Entra | **Refresh user** no admin center |
| 14 | Formulário do app gerado só com Descrição e Owner | "Create an app" gera o form Main com a coluna principal | Edit form > Table columns > arrastar Valor e Situação > Save and publish |
| 15 | Owner vazio ao criar registro | Perfil do usuário não sincronizado | Escolher o owner na lupa |
| 16 | Faixa *"Your browser is blocking third-party cookies"* no designer de fluxo | Janela privativa do Zen bloqueia cookies de terceiros; pode quebrar o login das conexões | Desativar a proteção contra rastreamento para o site (escudo na barra) |
| 17 | *"Sharing with this AAD user failed because auto-creation of the user failed"* ao adicionar co-owner | O usuário não existe no Dataverse do ambiente Developer | Adicionar o usuário no ambiente (Users > Add user, role Basic User) e compartilhar de novo. É o mesmo motivo do consentimento UserManagement.Users.Apply no destino |
| 18 | Agendamento de fluxo sugerido "Every minute" | Padrão do assistente | Ajustar frequência e dias (lab: semanal, segunda) |
| 19 | Discover All Contents termina **Completed with Issues** com o warning *"Unable to access default target environment while discovering target catalog applications"* | O **ambiente Default do destino não tem Dataverse**, então não há catálogo para ler. A mensagem fala em permissão, mas dar Environment Admin à conta não resolve | **Não é inofensivo**: é a causa do erro #21 no Validate quando há apps model-driven. Adicionar Dataverse ao Default do destino (irreversível; no cliente, com aprovação), garantir System Administrator da conta delegada e rodar Discover All Contents com Discover Target |
| 20 | Remediate falha na hora com *"User '...' does not have the 'Migration Power Platform Remediator' role"* | O assistente abre normalmente; a role só é checada quando a task roda | Atribuir a role ao operador em On Demand (Settings > Access Control, ou equivalente da organização), com um administrador da organização Quest, e dar **START** na mesma task |
| 21 | Validate: *"Unexpected error while validating solution"* com detalhe *"() BAP returned unusable environment metadata"*, só em soluções com dependências de componentes Microsoft (no lab, 2 dependências Dynamics CRM do app model-driven). Na discovery aparece o warning *"Unable to access default target environment while discovering target catalog applications"* | Para checar se as dependências Microsoft existem no destino, o ODM lê o catálogo do **ambiente Default do destino**. Sem Dataverse no Default, a BAP devolve o ambiente sem metadados de Dataverse e a validação quebra. A mensagem genérica de permissão no warning engana | Adicionar Dataverse ao Default do destino (irreversível; no cliente, com aprovação), garantir System Administrator da conta delegada nele, rodar **Discover All Contents** com Discover Target e validar de novo. Investigação completa no Passo 7 |
| 22 | Match Connections From File falha com *"Failed to read connection file: The following columns are missing in the .csv file: Source Connection Id, One of the following target columns: Target Connection Id"* | Cabeçalhos do CSV sem espaço (`SourceConnectionId`) | Usar exatamente `Source Connection Id,Target Connection Id`, como no **Download Example File** |
| 23 | Logo depois do Migrate, o Fluxo Nova Despesa aparece com **3 execuções Succeeded** no destino (15:25), sem ninguém ter criado registro | O fluxo chegou **ligado** e o gatilho é *When a row is added*. O Migrate inseriu os 3 registros da tabela (*Migrated 3 rows*) e cada inserção disparou o fluxo, mandando e-mails de "nova despesa" para dados antigos | No lab, só registrar. No cliente: desligar os fluxos do destino antes de migrar dados (ou migrar dados antes de ligar fluxos) e só ligar depois da conferência. Avaliar fluxos com gatilho de inserção/alteração no assessment |
| 24 | App model-driven migrado com **Play** e **Share** cinza no menu ⋮ | A solução foi importada, mas as customizações não foram **publicadas**: o app ficou como rascunho | Solução > **Publish all customizations**. Incluir no checklist pós-migração |
| 25 | Usuário comum abre o link do app e recebe *"You do not have permission to access these records"* | Falta uma das duas camadas: role associada ao app e/ou privilégio na tabela. Basic User não dá acesso a tabelas customizadas | Role própria do app (com App Opener privileges + privilégios na tabela), atribuir ao usuário e compartilhar o app com essa role. Ver 12.5 |
| 26 | Usuário comum não vê o ambiente no seletor do make.powerapps.com e a lista de apps vem vazia | **Falso negativo**: o portal de maker só lista ambientes e apps para quem pode criar. Não é teste de acesso | Testar pelo link do app ou pelo app access checker |
| 27 | Login no make.powerapps.com falha com **AADSTS50011** (*redirect URI ... does not match*) citando `https://make.powerapps.com./auth-redirect.html` | URL digitada com **ponto depois do .com**. O Entra compara o redirect URI caractere por caractere | Digitar `https://make.powerapps.com` sem o ponto. Em app registration próprio, a causa típica é redirect URI diferente do cadastrado (http/https, barra final, porta) |
| 28 | Registros migrados não podem ser editados por nenhum usuário da área | Os registros chegam com **owner = conta da migração**. Com roles de nível User/BU, ninguém é dono | Reatribuir (Assign em massa ou script) antes de desativar a conta da migração. Ver alerta no Passo 12 |
| 29 | No Power Automate da origem: *"Você não tem permissão para criar fluxos neste ambiente"*, mesmo com o admin da origem logado no admin center | Cada portal guarda a própria sessão. O Power Automate continuou com a conta do **destino**, que não existe no ambiente da origem | Uma janela anônima por tenant. Se precisar trocar na mesma janela e o menu só oferecer "Sair", limpar só o armazenamento do site do Power Automate e recarregar, para ele pedir a conta de novo |
| 30 | Assign some da barra de comandos da view | Com a janela estreita, o app esconde comandos | Alargar a janela ou procurar no menu ⋮ |

### 5.2 Problemas conhecidos pela documentação

| Sintoma | Causa provável | Ação |
|---|---|---|
| Connect falha ou discovery não enxerga ambientes | Service principal "Power Platform API" ausente ou consentimento não concedido | Refazer Passos 1 e 3 no tenant que falhou |
| Discovery incompleta em um ambiente | Delegada sem System Administrator naquele ambiente | Adicionar a role e usar *Rediscover Selected Environments* |
| Acesso ao Dataverse falha sem detectar System Administrator | Bug corrigido em 16/10/2026 (770513) | Confirmar a role; se persistir, chamado |
| Tudo para de funcionar após trocar senha da delegada | Token invalidado | Reconceder Migration - Power Platform |
| Itens Invalid na validação | Item fora de solução ou dependência faltando | Remediate ou ajuste manual e validar de novo |
| Solução bloqueada na migração | Connection reference sem match | Criar conexão no destino e refazer o Match |
| Provisioning pulado | Nome/subdomínio já existe no destino ou tenant sem Macro Region Geography | *Set Target Environment Name* ou opção de subdomínio |
| Provisioning falha por capacidade | Sem 1 GB de Dataverse livre para Production/Sandbox | Developer no lab; no cliente, revisar licenciamento |
| Permissões não chegaram | Usuário sem mapeamento ou fora do Dataverse do destino | Mapear, conceder UserManagement.Users.Apply, *Refresh permissions* |
| Fluxos param semanas depois do projeto | O dono primário era a conta da migração, que foi desativada | **Set primary owner** em cada fluxo antes de desativar a conta (alerta no Passo 12) |
| Refazer uma solução | - | *Reset*, apagar no destino, Validate, Remediate, Migrate |
| Download do premigration report falhava | Bug corrigido em 27/11/2026 (789056) | Tentar de novo |

**Antes de abrir chamado na Quest:** Organization ID, Project ID e Task ID (na grade de Events, botão direito no link da task > Copiar endereço do link).

---

## 6. Lições para o cliente real

### Alertas (o que quebra semanas depois se ninguém olhar)
- ⚠️ **Dono primário dos fluxos:** depois do Migrate, todos os fluxos ficam com a conta da migração como dono primário. Trocar fluxo por fluxo para o dono mapeado e remover a conta da migração dos co-owners antes de desativá-la. Senão, os fluxos param quando a conta for desativada.
- ⚠️ **Dono dos registros migrados:** os dados também chegam no nome da conta da migração. Checar o owner dos registros migrados e reatribuir (em massa pela view com Assign, ou por script) para os donos corretos **antes** de remover a conta. Se ela for desativada com registros no nome dela, eles continuam acessíveis, mas ficam "órfãos" para quem trabalha com permissão de User ou Business Unit.
- ⚠️ **Modo de administração não desliga fluxo.** Comprovado no lab: com o ambiente em modo de administração, o Fluxo Solto foi ativado e executado com êxito. Ele tranca a porta para pessoas, não para automações. Desativar cada fluxo é obrigatório no cutover.
- ⚠️ **Default do destino sem Dataverse quebra o Validate** de soluções com componentes Microsoft (apps model-driven). Conferir no assessment e, se faltar, pedir aprovação antes: adicionar Dataverse é irreversível.

### Planejamento e assessment
- **Conta de serviço própria para a migração**, com licença prevista no planejamento. Em cliente a licença é comprada sob medida e não sobra.
- **Conta delegada com MFA forte** (Authenticator ou passkey). Privileged Role Administrator equivale, na prática, a poder virar Global Admin.
- **Trocar a senha da conta delegada antes de consentir**; troca posterior obriga reconsentimento (no tenant em que mudou).
- **Fazer discovery cedo:** Power Platform costuma ficar fora do escopo e cheio de apps "sem dono".
- **Definir o escopo com collections:** o Default de qualquer tenant vem cheio de itens que ninguém quer migrar.
- **Conectores premium no destino** exigem licença: levantar no assessment.
- **Planejar capacidade Dataverse e billing policies** no destino antes do provisionamento.
- **Fluxos com gatilho de inserção ou agendados com intervalo curto:** listar no assessment. Os primeiros disparam com a carga de dados; os segundos consomem cota de execuções.
- **Conexões:** decidir antes em nome de quem cada fluxo vai agir no destino (conta de serviço da área, service principal ou o próprio dono).

### Execução
- **Conectar, conferir (`Get-MgContext`) e só depois executar**, sempre que houver mais de um tenant na mesma máquina.
- **Admin do tenant não é admin do Dataverse:** em cada ambiente, use Membership e dê System Administrator à conta delegada.
- **Usuário precisa existir no Dataverse** para receber permissão (co-owner, compartilhamento). Planejar o consentimento UserManagement.Users.Apply no destino.
- **Warning de discovery também é pista.** O do catálogo do Default parecia inofensivo e era a causa do erro do Validate.
- **Os fluxos chegam ligados.** Para não disparar ações com a carga de dados, desligar no destino antes de migrar dados, ou combinar a janela com os donos.

### Pós-migração e cutover
- **Publicar depois do import** (Publish all customizations), senão os apps ficam como rascunho.
- **Permissão de app model-driven não migra:** planejar as roles de cada app (camada do app + camada da tabela), atribuir a grupos do Entra e testar com um usuário comum, nunca com o admin.
- **Conferir por consulta,** não pela tela de sucesso: owner dos registros, dono primário dos fluxos e execuções.
- **Cutover:** desligar explicitamente todos os fluxos migrados na origem, congelar o app (somente leitura ou modo de administração) e nunca apagar a origem antes do aceite. Fluxo age sozinho; app só age quando alguém usa.

### Checklist de pós-migração

- [ ] Publish all customizations em cada solução migrada
- [ ] Dono primário de cada fluxo trocado para o dono mapeado (ou conta da área)
- [ ] Owner dos registros migrados conferido e reatribuído
- [ ] Conexões do destino conferidas em cada connection reference
- [ ] Roles de cada app model-driven criadas, atribuídas a grupos e associadas ao app
- [ ] Teste com um usuário comum: abrir, criar, editar o que é dele e ser bloqueado no que não é
- [ ] Fluxos do destino ligados e com uma execução de teste
- [ ] Fluxos da origem desativados, um por um, com registro
- [ ] Origem congelada (somente leitura ou modo de administração) e usuários avisados
- [ ] Conta da migração removida dos co-owners antes de ser desativada

---

**ODM M365:** [Visão geral](README.md) · [Contas](contas.md) · [Rótulos](rotulos.md) · [E-mail](email.md) · [Grupos e objetos](grupos-e-objetos.md) · [Teams e grupos](teams-grupos.md) · **Power Platform** · [OneDrive](onedrive.md) · SharePoint *(em breve)*
