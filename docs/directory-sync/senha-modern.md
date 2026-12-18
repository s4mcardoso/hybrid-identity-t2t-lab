# Guia Directory Sync: troca do PPS pelo Modern Password Sync

**Directory Sync:** [Visão geral](README.md) · [Agente](agente.md) · [Ambientes](ambientes.md) · [Template](template.md) · [Workflow](workflow.md) · [Senha (PPS)](senha-pps.md) · **Senha (Modern)**

**Status no lab:** ✅ Concluído em 18/12/2026. Reset de senha do `teste.acme1` no DC01 às 15:01:03 e `PasswordLastSet` atualizado no DC02 às 15:02:59 (cerca de 2 minutos). Senha nova validada na `nexus.lab` com `ValidateCredentials` e com logon no console do `SRV-ODMAD-Nexus`.

## Como ler as marcações

| Marca | Significa |
|---|---|
| **[Quest]** | Está na documentação oficial da Quest (fontes no fim) |
| **[Microsoft]** | Está na documentação oficial da Microsoft |
| **[Lab]** | Aconteceu ou foi visto no lab |
| **[Dedução]** | Raciocínio meu a partir das fontes ou do que o lab mostrou. Não é garantia |
| **[Não confirmado]** | Procurei e não achei fonte oficial. Levar à Quest ou ao arquiteto |

---

## Objetivo

Trocar o método de sincronização de senha do Directory Sync no lab: sair do **Password Propagation Service (PPS)**, montado no [guia do PPS](senha-pps.md), e passar para o **Modern Password Sync** (*Modern Password Copy* no portal). O guia cobre:

1. Os conceitos que fazem a troca fazer sentido (seção 1).
2. A remoção completa do PPS, sem deixar filtro no DC01 (Passo 1).
3. As conferências antes da instalação: RC4, KDC, LSA Protection e versão dos agentes (Passos 2 e 3).
4. A instalação do filtro do Modern no DC01 e no DC02 (Passo 4).
5. A configuração no portal, na ordem certa (Passo 5).
6. O teste ponta a ponta (Passo 6).

---

## 1. Conceitos

### 1.1. Por que o Entra Connect não resolve a senha entre florestas

O Entra Connect (antigo AD Connect, ADC) sincroniza um AD local com **o próprio tenant**. No lab, o `SRV-ADC-Acme` leva a `acme.lab` para o tenant de origem e o `SRV-ADC-Nexus` leva a `nexus.lab` para o Tenant B. Nenhum dos dois copia senha de uma floresta para a outra **[Microsoft]** (o Password Hash Sync vai do AD local para o Entra ID, nunca de AD para AD).

Quem faz a ponte entre a `acme.lab` e a `nexus.lab` é o Directory Sync do Quest On Demand. Depois que a senha chega no AD da Nexus, o Entra Connect da Nexus leva o hash para o Tenant B, como em qualquer troca de senha local **[Dedução]**.

```mermaid
flowchart LR
    A["acme.lab"] -- "Entra Connect<br/>SRV-ADC-Acme" --> TA["Tenant de origem"]
    N["nexus.lab"] -- "Entra Connect<br/>SRV-ADC-Nexus" --> TB["Tenant B"]
    A == "Directory Sync (ODM)<br/>objetos, SID History e senha" ==> N
```

### 1.2. PPS x Modern

Os dois usam um filtro de senha no DC, mas o caminho da senha é diferente.

| Ponto | PPS | Modern |
|---|---|---|
| Peças além dos agentes | Relay no DC, *Password Change Service* com IIS, certificado e token **[Quest]** | Nenhuma. Usa os agentes do Directory Sync que já existem **[Quest]** |
| Onde vai o filtro | Só nos DCs graváveis da **origem** **[Quest]** | Na origem **e** no destino, pelo menos um DC por domínio **[Quest]** |
| Segredo combinado | Token do portal + passphrase entre filtro e serviço **[Quest]** | Passphrase do agente, igual à do filtro **[Quest]** |
| Quem grava no destino | O *Password Change Service*, por LDAPS 636, com uma conta da `nexus.lab` **[Quest]** | O agente do destino, por meio do filtro do DC de destino **[Quest]** (o caminho exato do hash entre os agentes é **[Não confirmado]**) |
| O que viaja | A senha capturada na troca **[Quest]** | O hash NTLM/RC4 **[Quest]**: *"it can only copy NTLM or RC4 Password Hash"* |
| RC4 | Não precisa **[Quest]** | A Quest diz que precisa, nos dois lados (seção 1.6) **[Quest]** |
| LDAPS | Obrigatório **[Quest]** | Não exigido nas fontes que li **[Dedução]**; no lab funcionou sem (Passo 5) **[Lab]** |
| Logs | `PsChangeAudit*.csv` no servidor do PPS **[Quest]** | `C:\ProgramData\Quest\PwCopy` nos DCs com filtro e *Password Logs* no portal **[Quest]** |
| Ligar os dois juntos | Não dá: *"we cannot enable both Password Copy and Password Propagation Service at the same time"* **[Quest]** | (mesma frase) |

Para lembrar: o Modern copia a chave já cortada (o hash). O PPS ouve o segredo na hora em que a pessoa escolhe a senha e corta uma chave nova do outro lado.

### 1.3. A caixa *Allow password changes from other environments*

É a **permissão de receber** senha. Vai marcada só no ambiente de **destino** (`Nexus-AD`) **[Quest]**. Na origem (`Acme-AD`) ela fica desmarcada, porque a Acme só manda senha, não recebe.

Ela vem desmarcada, ou seja, o ODM bloqueia a gravação de senha no destino até alguém liberar **[Dedução]** pelo comportamento da tela. É uma trava de segurança: sem ela, qualquer ambiente do mesmo portal poderia mandar senha para a Nexus.

### 1.4. O filtro LDAP do monitor

No ambiente de origem, o campo *Source Password Monitor LDAP Filter* diz **de quais usuários** o agente monitor vai pegar as trocas de senha. Vazio, ele olha todos os usuários do escopo **[Dedução]**. No lab ficou vazio.

Em um projeto com ondas, o filtro serve para mandar senha só de quem já está na onda. Exemplos fictícios, em sintaxe LDAP padrão:

| Objetivo | Filtro |
|---|---|
| Só o departamento Financeiro | `(&(objectCategory=person)(objectClass=user)(department=Financeiro))` |
| Só os membros de um grupo de onda | `(&(objectCategory=person)(objectClass=user)(memberOf=CN=GG-Onda01,OU=Grupos,DC=acme,DC=lab))` |

A sintaxe é a do LDAP. Como o ODM combina esse filtro com o escopo do workflow é **[Não confirmado]**: testar em Test Mode antes de usar num cliente.

### 1.5. O caminho de uma troca: eventos 1502 e 1503

```mermaid
sequenceDiagram
    autonumber
    actor U as Administrador
    participant DC01 as DC01-ACME<br/>QDSPwFilter
    participant AGA as SRV-ODM-ACME<br/>agente monitor
    participant ODM as Quest On Demand
    participant AGN as SRV-ODMAD-NEXUS<br/>agente do destino
    participant DC02 as DC02-NEXUS<br/>QDSPwFilter

    U->>DC01: Set-ADAccountPassword teste.acme1
    DC01->>DC01: LSA chama o filtro (DLL carregada no boot)
    AGA->>DC01: verifica trocas a cada 30 s
    Note over AGA,DC01: evento 1502: leitura da senha na origem
    AGA->>ODM: qual é o par casado de teste.acme1?
    ODM-->>AGN: grava na conta casada da nexus.lab
    AGN->>DC02: entrega o hash ao filtro do DC02
    Note over AGN,DC02: evento 1503: gravação no destino
    DC02-->>U: PasswordLastSet atualizado
```

- **[Quest]** O agente monitor *"checks for changes every 30 seconds"* e só pode existir **um** agente monitor por ambiente.
- **[Quest]** No log de exemplo do Quick Start, a leitura aparece como **1502** e a gravação como **1503**.
- **[Quest]** Os logs locais ficam em `C:\ProgramData\Quest\PwCopy`, nos DCs com filtro. No lab, os arquivos seguem o nome `PwCopyAAAAMMDD.log` **[Lab]**.
- **[Quest]** Sem conta casada (*matched*) no workflow, nada é gravado: *"If there is no match, passwords will not be synchronized."*
- **[Quest]** A senha não se liga no workflow: o Password Sync funciona *"without being directly tied to workflows"*. O workflow só casa as contas.
- **[Dedução]** Os passos 5 e 6 do diagrama (como o hash vai do agente da Acme ao da Nexus) são o meu entendimento. A Quest diz que os hashes ficam criptografados, mas não descreve o caminho exato.

### 1.6. RC4: o que a Quest diz e o que o lab viu

- **[Quest]** KB 4382776: a senha sincronizada funciona *"only if the Microsoft RC4 encryption protocol is enabled and used in both environments."*
- **[Quest]** Release notes de 11/12/2026, known issue: *"Disabling the use of the RC4 protocol enabled makes password syncing between environments impossible."*
- **[Microsoft]** KB5073381: as atualizações de 2026 mudam o padrão do KDC para AES e, a partir de julho de 2026, deixam de ler a chave temporária `RC4DefaultDisablementPhase`. RC4 continua possível só por configuração explícita, que a Microsoft não recomenda.
- **[Lab]** Nos dois DCs, `DefaultDomainSupportedEncTypes`, `RC4DefaultDisablementPhase` e `RunAsPPL` estavam vazios (padrão do Windows), e o Modern **funcionou** (Passo 6).

> [!IMPORTANT]
> O resultado do lab é uma observação, não uma garantia. A primeira validação foi com `ValidateCredentials`, que pode autenticar por NTLM, e o NTLM usa exatamente o hash NT que o Modern copia **[Dedução]**. Depois, o logon no console do `SRV-ODMAD-Nexus` como `NEXUS\teste.acme1` com a senha nova também funcionou **[Lab]**. Logon interativo em servidor membro normalmente usa Kerberos, mas o tipo de criptografia do ticket não foi conferido (evento 4768 no DC02, campo *Ticket Encryption Type*: `0x17` é RC4, `0x12` é AES256) **[Dedução]**. Para um cliente, vale o alerta da Quest: confirmar o RC4 com a Quest e com a segurança antes de escolher o Modern.

### 1.7. A troca de senha sempre passa por um DC

Toda troca ou reset de senha é processada por **um** DC, que grava e depois replica para os outros. Quando a troca chega, o LSA daquele DC chama os filtros registrados nele: *"the LSA calls the password filters registered on the system"* **[Microsoft]**. A réplica que chega nos outros DCs não passa pelos filtros deles **[Dedução]**. No lab só existe um DC por floresta, então não tem como errar.

Para contas de domínio, a regra geral da Microsoft para filtros de senha é *"install and register the DLL on each domain controller in the domain"* **[Microsoft]**. Num cliente com vários DCs, se a troca cair num DC sem filtro, a senha não é capturada **[Dedução]**. Por isso, em produção, o caminho seguro é o filtro em **todos os DCs graváveis** dos dois lados. A Quest pede no mínimo um DC por domínio **[Quest]**; o número certo para cada cliente é **[Não confirmado]**: confirmar com a Quest e perguntar a quantidade de DCs (e se há RODC) no assessment.

### 1.8. O que é uma DLL e o que é uma API

- **DLL** (*Dynamic Link Library*) é um arquivo com código pronto que outro programa carrega e usa. Não roda sozinha. O `QDSPwFilter.dll` é carregado pelo processo `lsass.exe` (o LSA) no boot do DC, e por isso a instalação exige reinício **[Quest]**.
- **API** é o contrato: a lista de "perguntas" que um programa aceita e o formato da resposta. O Windows tem uma API de filtros de senha: o LSA chama cada filtro duas vezes, primeiro para validar a senha nova e depois para avisar que a troca foi feita, e qualquer DLL registrada que implemente essas funções recebe a senha nova **[Microsoft]**.

Analogia: a API é o **formato da tomada** (o padrão que o Windows publica). A DLL é o **aparelho** que a Quest fabricou com o plugue certo. O registro `Notification Packages` é a lista de aparelhos que o LSA liga na tomada toda vez que o DC inicia.

Uma API não precisa de DLL: o **Microsoft Graph** é uma API acessada pela internet, com chamadas HTTPS, sem nenhum arquivo instalado na máquina de quem chama.

---

## 2. Pré-requisitos

| Item | Valor no lab | Fonte |
|---|---|---|
| Snapshot de DC01, DC02, `SRV-ODMAD-Acme` e `SRV-ODMAD-Nexus` | `2026-12-17 - PPS funcionando` | **[Lab]** |
| DCs com Windows Server 2016 ou superior | Windows Server 2022 | **[Quest]** |
| Agentes do Directory Sync **20.12.13 ou superior**, instalados **com passphrase** | `20.12.19.617` nos dois, passphrase da [Fase 8](../../README.md#fase-8-agentes-do-quest-directory-sync) | **[Quest]** |
| Agentes em servidor membro | `SRV-ODM-ACME` e `SRV-ODMAD-NEXUS` | **[Quest]** |
| Conta casada no workflow | `teste.acme1` *Matched* (`Migrar-Nexus` para `Migrados-Acme`), ver [Workflow](workflow.md) | **[Quest]** |
| Administrador nos DCs, PowerShell como administrador | | **[Quest]** |
| Instalador do filtro *Quest Directory Sync Password Filter* | `20.12.17.54113`, baixado no portal (*Passwords*) | **[Lab]** |

---

## 3. Passo a Passo

```mermaid
flowchart LR
    P1["1. Remover o PPS<br/>portal, DC01 e servidor"] --> P2["2. Conferir RC4,<br/>KDC e LSA"] --> P3["3. Agentes<br/>Online e versão"] --> P4["4. Filtro no<br/>DC01 e DC02"] --> P5["5. Portal<br/>DCs, depois Passwords"] --> P6["6. Teste"]
    classDef ok fill:#EAF3DE,stroke:#3B6D11,color:#27500A
    classDef chave fill:#FAEEDA,stroke:#854F0B,color:#633806
    class P1,P2,P3,P4,P6 ok
    class P5 chave
```

O passo 5 está em laranja porque a ordem das abas no portal é uma pegadinha (seção 3.5).

### 3.1. Remover o PPS

**[Dedução]** sobre a ordem. A Quest documenta só o caminho contrário, Modern para PPS (KB 4382776). O lab fez o inverso desse KB e funcionou **[Lab]**.

#### 3.1.1. Portal

1. Quest On Demand > Directory Sync > ambiente `Acme-AD` > *Settings* > *Passwords*.
2. Desmarcar **Password Propagation Service**.
3. Ao desmarcar o PPS, o portal marcou **Password Monitor** sozinho **[Lab]**. Desmarcar também e salvar. Nesse momento o ambiente fica sem nenhum método de senha.

#### 3.1.2. DC01: tirar o filtro e o relay do PPS

Antes, ver o que está instalado. No console do DC01:

```powershell
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
                 "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*" |
    Where-Object DisplayName -like "*Quest*" |
    Select-Object DisplayName, DisplayVersion
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 e 2 | Lê a lista de programas instalados, de 64 e de 32 bits | Leitura |
| 3 | Fica só com o que tem "Quest" no nome | Leitura |
| 4 | Mostra o nome e a versão de cada um | Leitura |

No lab apareceu só o **Quest Directory Sync Password Filter**. O relay do PPS (`QDSPwChangeRelayService`) não aparece como programa separado no *Programas e Recursos* **[Lab]**.

Desinstalar o **Quest Directory Sync Password Filter** pelo *Painel de Controle > Programas e Recursos* e **reiniciar o DC01**. O relay saiu junto com o filtro **[Lab]**. O reinício é necessário porque o LSA só solta a DLL no boot **[Dedução]** a partir da regra da Quest de que o filtro *"runs during startup"*.

Depois do boot, conferir:

```powershell
(Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa")."Notification Packages"
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Lê a lista de pacotes que o LSA carrega no boot | Leitura |

Esperado no lab: só `rassfm` e `scecli` (pacotes do próprio Windows). Se ainda aparecer `QDSPwFilter`, o filtro do PPS não saiu.

#### 3.1.3. Servidor do PPS (`SRV-ODMAD-Acme`)

1. Rodar o mesmo comando de leitura da seção 3.1.2 no `SRV-ODMAD-Acme` (hostname `SRV-ODM-ACME`).
2. Desinstalar o **Quest DS Password Change Service** pelo *Programas e Recursos*.
3. **Não** desinstalar o agente do Directory Sync, que fica no mesmo servidor. Ele aparece como **On Demand Migration Directory Sync Configuration**, sem "Quest" no nome, então o filtro do comando acima não mostra ele **[Lab]**.

O IIS e o certificado `CN=SRV-ODM-ACME.acme.lab` ficaram no servidor. Eles não atrapalham o Modern **[Dedução]**.

#### 3.1.4. Limpeza opcional

Ainda pendente no lab, e não necessária para o Modern funcionar:

- **Revogar o token do PPS** no portal (`Acme-AD` > *Passwords*), para que o token antigo não sirva para mais nada.
- **Registro SRV `_qdspwchange`** na zona `acme.lab`. Em 17/12 a consulta não voltou nada (ver [guia do PPS](senha-pps.md#52-servidor-do-pps-iis-certificado-e-password-change-service)), então no lab provavelmente não há o que apagar. Conferir antes de apagar, no DC01:

```powershell
Get-DnsServerResourceRecord -ZoneName "acme.lab" -RRType Srv | Where-Object HostName -like "_qdspwchange*"
Remove-DnsServerResourceRecord -ZoneName "acme.lab" -RRType Srv -Name "_qdspwchange._https" -Confirm
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Lista os registros SRV do PPS na zona `acme.lab` | Leitura |
| 2 | Apaga o registro. Só rodar se a linha 1 mostrou algo. O `-Confirm` pergunta antes de apagar | **Escrita** |

### 3.2. Conferir RC4, KDC e LSA Protection

Rodar no DC01 e no DC02:

```powershell
Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\KDC" -ErrorAction SilentlyContinue |
    Format-List DefaultDomainSupportedEncTypes, RC4DefaultDisablementPhase
Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -ErrorAction SilentlyContinue |
    Format-List RunAsPPL
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Lê a chave de registro do KDC (o serviço do Kerberos no DC). O `SilentlyContinue` evita erro se a chave não existir | Leitura |
| 2 | Mostra se alguém configurou na mão os tipos de criptografia padrão do KDC e a chave temporária de volta do RC4 | Leitura |
| 3 | Lê a chave do LSA | Leitura |
| 4 | Mostra se o LSA Protection (`RunAsPPL`) está ligado | Leitura |

Resultado no lab: os três valores **vazios** nos dois DCs **[Lab]**. Vazio quer dizer que ninguém mudou nada e o DC segue o padrão do Windows Update instalado.

> [!TIP]
> Use `Format-List` em vez de `Select-Object` nessa conferência. Com `Select-Object`, uma propriedade que não existe vira uma coluna vazia e a tabela pode sair sem nada, o que confunde. O `Format-List` mostra o nome de cada propriedade em uma linha, mesmo vazia, e deixa claro que o valor não existe.

### 3.3. Conferir os agentes

No portal, Directory Sync > *Agents*:

| Agente | Ambiente | Estado | Versão |
|---|---|---|---|
| `SRV-ODM-ACME` | `Acme-AD` | Online | `20.12.19.617` |
| `SRV-ODMAD-NEXUS` | `Nexus-AD` | Online | `20.12.19.617` |

Os dois acima de `20.12.13`, o mínimo da Quest **[Quest]**. Se um agente foi instalado sem passphrase, ele precisa ser reinstalado com passphrase antes do Modern **[Quest]**. No lab, a passphrase foi definida na [Fase 8](../../README.md#fase-8-agentes-do-quest-directory-sync) **[Lab]**.

### 3.4. Instalar o filtro do Modern no DC01 e no DC02

Mesmo instalador nos dois DCs: **Quest Directory Sync Password Filter** `20.12.17.54113`, baixado no portal.

| Tela do instalador | DC01 | DC02 | Por quê |
|---|---|---|---|
| *Custom Setup* | Só **Filter**. **ChangeService** com X (não instalar) | Igual | O *ChangeService* é o relay do PPS **[Dedução]** pelo nome e porque o Modern não usa relay |
| *Passphrase* | **Preserve Existing Passphrase** já vinha marcado (passphrase que sobrou do PPS) e foi mantido | Passphrase **digitada** | Precisa ser **igual** à dos agentes e ter no mínimo 15 caracteres **[Quest]** |
| *Service location* | Em branco | Em branco | Esse campo é o endereço do servidor do PPS. Com o Modern não há servidor **[Dedução]** |
| Fim | **Reiniciar** | **Reiniciar** | O LSA só carrega a DLL no boot **[Quest]** |

> [!WARNING]
> Se o *Preserve Existing Passphrase* aparecer marcado, ele só funciona se a passphrase antiga for a mesma dos agentes. No lab era, por isso funcionou **[Lab]**. Na dúvida, desmarque e digite de novo. A passphrase não vai para nenhum guia nem print.

Conferência depois do boot, em cada DC:

```powershell
(Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa")."Notification Packages"
(Get-Process lsass).Modules | Where-Object ModuleName -like "QDS*" | Select-Object ModuleName, FileName
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Lê a lista de pacotes que o LSA carrega no boot. Agora precisa aparecer `QDSPwFilter` junto com `rassfm` e `scecli` | Leitura |
| 2 | Lista as DLLs que estão carregadas dentro do processo `lsass.exe` e fica só com as da Quest. Prova que a DLL foi de fato carregada, não só registrada | Leitura |

Resultado no lab, nos dois DCs: `QDSPwFilter` na lista e o módulo `C:\Windows\system32\QDSPwFilter.DLL` carregado no `lsass` **[Lab]**.

A linha 2 só funciona com `RunAsPPL` desligado. Com o LSA Protection ligado, o Windows não deixa ler os módulos do `lsass` **[Dedução]**.

### 3.5. Portal: a ordem certa

> [!CAUTION]
> **Pegadinha do lab:** marcar **Modern** na aba *Passwords* e salvar antes de marcar o DC dá o erro *"Please check the Modern Password Copy for at least one Domain Controller..."* **[Lab]**. O portal exige que algum DC já esteja marcado.

Ordem que funcionou:

```mermaid
flowchart LR
    A["Filtro instalado<br/>e DC reiniciado<br/>(3.4)"] --> B["Aba Domain Controllers<br/>marcar Modern Password Copy<br/>e salvar"] --> C["Aba Passwords<br/>escolher Modern<br/>e salvar"]
```

Fazer nos dois ambientes:

**Aba *Domain Controllers***

| Ambiente | DC | Modern Password Copy | Secure LDAP |
|---|---|---|---|
| `Acme-AD` | `DC01-ACME.acme.lab` | ✅ | Desmarcado |
| `Nexus-AD` | `DC02-NEXUS.nexus.lab` | ✅ | Desmarcado |

O *Secure LDAP* ficou desmarcado nos dois. O DC01 não tem certificado de LDAPS, e o Modern funcionou sem ele **[Lab]**. O DC02 tem (foi feito para o PPS), mas não foi preciso.

**Aba *Passwords***

| Campo | `Acme-AD` (origem) | `Nexus-AD` (destino) |
|---|---|---|
| Método | **Modern** | **Modern** |
| Agente monitor | `SRV-ODM-ACME` | `SRV-ODMAD-NEXUS` |
| *Source Password Monitor LDAP Filter* | Vazio | Vazio |
| *Allow password changes from other environments* | ❌ Desmarcado | ✅ **Marcado** |

O `Allow` só no destino segue a seção 1.3 **[Quest]**.

### 3.6. Teste ponta a ponta

**1. Trocar a senha na origem.** No DC01:

```powershell
Set-ADAccountPassword -Identity teste.acme1 -Reset -NewPassword (Read-Host "Nova senha" -AsSecureString)
Get-Date
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Reseta a senha do `teste.acme1` na `acme.lab`. O `Read-Host -AsSecureString` pede a senha sem mostrar na tela e sem deixar no histórico do PowerShell | **Escrita** |
| 2 | Mostra a hora, para comparar com o destino | Leitura |

No lab: reset às **15:01:03** **[Lab]**.

**2. Ver se chegou no destino.** Esperar pelo menos 30 segundos (o intervalo do monitor) e rodar, em qualquer máquina com o módulo do AD:

```powershell
Get-ADUser teste.acme1 -Server DC02-NEXUS.nexus.lab -Properties PasswordLastSet |
    Select-Object SamAccountName, DistinguishedName, PasswordLastSet
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Lê a conta `teste.acme1` direto no DC02, trazendo a data da última troca de senha | Leitura |
| 2 | Mostra o nome, a OU e o `PasswordLastSet` | Leitura |

No lab: `PasswordLastSet` **15:02:59**, cerca de 2 minutos depois **[Lab]**.

**3. Provar que a senha nova vale na `nexus.lab`.** No DC02 ou em um servidor da Nexus:

```powershell
Add-Type -AssemblyName System.DirectoryServices.AccountManagement
$cred = Get-Credential "NEXUS\teste.acme1"
$ctx = New-Object System.DirectoryServices.AccountManagement.PrincipalContext("Domain", "nexus.lab")
$ctx.ValidateCredentials("teste.acme1", $cred.GetNetworkCredential().Password)
$ctx.Dispose()
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Carrega a biblioteca do .NET que valida contas do AD | Leitura (não muda nada) |
| 2 | Abre a janela de credencial e guarda o usuário e a senha digitados na memória, sem mostrar na tela | Leitura |
| 3 | Cria uma conexão com o domínio `nexus.lab` | Leitura |
| 4 | Pergunta ao DC se a senha está certa. Responde `True` ou `False` | Leitura (mas uma senha errada conta como tentativa e pode bloquear a conta) |
| 5 | Fecha a conexão | Leitura |

No lab: `True` **[Lab]**. Em seguida, o logon no console do `SRV-ODMAD-Nexus` (servidor membro) como `NEXUS\teste.acme1` com a senha nova também funcionou **[Lab]**.

> [!NOTE]
> Tentar entrar como `teste.acme1` na **tela de logon do DC02** falha com *"The sign-in method you're trying to use isn't allowed"*. É esperado: usuário comum não tem direito de logon local em controlador de domínio. Não é problema da senha. Por isso a validação foi feita com `ValidateCredentials`. Outra opção é logar numa estação ou servidor membro da `nexus.lab`, como foi feito no `SRV-ODMAD-Nexus`.

**4. Logs (opcional).** Nos DCs, os logs do filtro:

```powershell
Get-ChildItem "C:\ProgramData\Quest\PwCopy" -Filter "PwCopy*.log" |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1 |
    Select-String -Pattern "1502|1503" | Select-Object -Last 10
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Lista os logs do filtro na pasta `PwCopy` | Leitura |
| 2 | Fica com o log mais recente | Leitura |
| 3 | Procura as linhas com os eventos 1502 (leitura na origem) ou 1503 (gravação no destino) e mostra as 10 últimas | Leitura |

O formato das linhas segue o exemplo do Quick Start da Quest; no lab não foi conferido linha a linha **[Dedução]**. No portal, os *Password Logs* de cada ambiente também podem ser exportados **[Quest]**.

---

## 4. Resolução de Problemas

| Sintoma | Causa | Correção | Fonte |
|---|---|---|---|
| Erro *"Please check the Modern Password Copy for at least one Domain Controller..."* ao salvar *Passwords* | Nenhum DC marcado na aba *Domain Controllers* | Seção 3.5: marcar o DC primeiro, depois salvar *Passwords* | **[Lab]** |
| Ao desmarcar o PPS, o *Password Monitor* aparece marcado | O portal marca sozinho | Desmarcar também antes de salvar | **[Lab]** |
| `QDSPwFilter` continua em `Notification Packages` depois de desinstalar o PPS | DC não foi reiniciado ou o filtro não saiu | Conferir o *Programas e Recursos* e reiniciar | **[Lab]** / **[Dedução]** |
| Agente do Directory Sync some da lista ao procurar "Quest" | O nome dele é *On Demand Migration Directory Sync Configuration* | Não desinstalar por engano | **[Lab]** |
| Tabela de RC4 sai vazia e não dá para saber se a chave existe | `Select-Object` com propriedade inexistente | Usar `Format-List` (seção 3.2) | **[Lab]** |
| `QDSPwFilter` no registro, mas não aparece nos módulos do `lsass` | DC não reiniciado depois da instalação | Reiniciar | **[Quest]** |
| Nada no log 1502 | Filtro não carregou, agente monitor errado ou passphrase diferente | Seções 3.3 e 3.4 | **[Quest]** |
| 1502 aparece, 1503 não | Conta não casada, destino sem *Allow*, DC02 sem filtro ou sem *Modern Password Copy* | Workflow e seção 3.5 | **[Quest]** |
| Logon na tela do DC falha com *"sign-in method isn't allowed"* | Usuário comum não loga em DC | Validar com `ValidateCredentials` (seção 3.6) | **[Lab]** |
| Senha chega, mas o logon Kerberos falha no destino | RC4 fora do padrão no destino | Seção 1.6; confirmar com a Quest | **[Quest]** |
| Senha antiga não vale no destino | O Modern só copia a partir da próxima troca | Trocar de novo na origem | **[Quest]** |
| Stage do workflow diz *"No object changes will be synced"* | Normal: a senha não passa pelo Stage | Olhar `PasswordLastSet` e os logs | **[Quest]** |

### Lições para um projeto

| Lição | Por quê |
|---|---|
| Na troca PPS para Modern, desmarcar no portal primeiro e só depois desinstalar | Evita o PPS tentar mandar senha para um serviço que não existe mais **[Dedução]** |
| Ordem do portal: filtro, aba *Domain Controllers*, aba *Passwords* | Fora dessa ordem o portal recusa salvar **[Lab]** |
| `Allow` só no destino | Origem que recebe senha é risco sem ganho **[Dedução]** |
| Filtro em todos os DCs graváveis dos dois lados | A troca só é vista no DC que a processou (seção 1.7) **[Dedução]**, confirmar com a Quest |
| Validar RC4 com a Quest e com a segurança antes de escolher o Modern | O lab funcionou no padrão, mas a Quest diz que depende de RC4 (seção 1.6) |
| Perguntar no assessment: número de DCs, RODC, LSA Protection e EDR | Definem onde vai o filtro e quem libera a DLL **[Quest]** (EDR pode bloquear o acesso ao LSASS) |

---

## Fontes

- Quest, Modern Password Sync Setup Quick Start Guide: [visão geral e requisitos](https://support.quest.com/technical-documents/on-demand-migration/current/active-directory-modern-password-sync-setup-quick-start-guide), [p. 2](https://support.quest.com/technical-documents/on-demand-migration/current/active-directory-modern-password-sync-setup-quick-start-guide/2), [p. 3](https://support.quest.com/technical-documents/on-demand-migration/current/active-directory-modern-password-sync-setup-quick-start-guide/3), [p. 4](https://support.quest.com/technical-documents/on-demand-migration/current/active-directory-modern-password-sync-setup-quick-start-guide/4).
- Quest, [KB 4382776: Upgrade from Modern Password Sync to Password Propagation Service](https://support.quest.com/kb/4382776/upgrade-from-modern-password-sync-to-password-propagation-service-using-on-demand-migration-for-active-directory-odmad).
- Quest, [Fórum: Modern Password Sync, New Feature Spotlight](https://quest.com/community/on-demand/f/forum/33919/quest-on-demand---modern-password-sync---new-feature-spotlight).
- Quest, [On Demand Migration Active Directory User Guide (PDF)](https://support-public.cfm.quest.com/76750_On_Demand_Migration_Active_Directory_User_Guide.pdf): requisitos e FAQ de Password Sync.
- Quest, [Password Propagation Service User Guide (PDF)](https://support-public.cfm.quest.com/76697_Password_Propagation_Service_User_Guide.pdf).
- Quest, [Release notes do On Demand Migration (PDF)](https://support-public.cfm.quest.com/80829_OnDemandMigration_ReleaseNotes.pdf): known issue de RC4.
- Microsoft, [KB5073381: Kerberos KDC usage of RC4 (CVE-2026-20833)](https://support.microsoft.com/en-us/kb/5073381).
- Microsoft, [Password Filters](https://learn.microsoft.com/en-us/windows/win32/secmgmt/password-filters): como o LSA chama as DLLs de filtro de senha.
- Microsoft, [Installing and Registering a Password Filter DLL](https://learn.microsoft.com/en-us/windows/win32/secmgmt/installing-and-registering-a-password-filter-dll): `Notification Packages` e filtro em cada DC do domínio.
- Microsoft, [Password hash synchronization with Microsoft Entra Connect](https://learn.microsoft.com/en-us/entra/identity/hybrid/connect/how-to-connect-password-hash-synchronization).

---

**Directory Sync:** [Visão geral](README.md) · [Agente](agente.md) · [Ambientes](ambientes.md) · [Template](template.md) · [Workflow](workflow.md) · [Senha (PPS)](senha-pps.md) · **Senha (Modern)**
