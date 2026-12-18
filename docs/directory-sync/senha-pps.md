# Guia Directory Sync: sincronização de senha com o Password Propagation Service (PPS)

**Directory Sync:** [Visão geral](README.md) · [Agente](agente.md) · [Ambientes](ambientes.md) · [Template](template.md) · [Workflow](workflow.md) · **Senha (PPS)** · [Senha (Modern)](senha-modern.md)

**Objetivo:** mostrar como o Password Propagation Service (PPS) da Quest funciona no laboratório: quais peças existem, em qual máquina cada uma roda, por onde a senha passa da `acme.lab` até a `nexus.lab`, como foi montado e como foi resolvido o problema da senha que não chegava.

**Pré-requisitos:** agentes do Directory Sync nas duas florestas ([Agente](agente.md)), ambientes `Acme-AD` e `Nexus-AD` configurados ([Ambientes](ambientes.md)) e o workflow `Acme para Nexus - SID History` com o `teste.acme1` casado (*Matched*) ([Workflow](workflow.md)).

**Status no lab:** ✅ Concluído em 17/12/2026. Troca de senha no DC01 às 14:01 e `PasswordLastSet` atualizado no DC02 às 14:01:32. Login de `NEXUS\teste.acme1` com a senha nova testado com sucesso no mesmo dia.

> [!NOTE]
> Em 17 e 18/12/2026 o PPS foi **removido** do lab e trocado pelo Modern Password Sync. Este guia fica como registro de como o PPS funciona. A remoção e a montagem do Modern estão em [Senha (Modern)](senha-modern.md).

---

## 1. O que é o PPS

O PPS é um dos três métodos de sincronização de senha do Directory Sync (a comparação está em [Ambientes > Passwords](ambientes.md#passwords)). Ele foi feito para ambientes que já desligaram o RC4:

- Um **filtro de senha** no DC de origem captura a senha nova no momento em que o usuário troca.
- O filtro entrega a senha a um serviço da Quest, o **Password Change Service**, instalado num servidor membro com IIS.
- Esse serviço pergunta ao Quest On Demand qual é a conta correspondente no destino e grava a senha nela por **LDAPS**.

A senha em si não passa pela nuvem. O guia da Quest diz que o PPS funciona *"without transmitting passwords to On Demand Migration"*: a nuvem só informa o par de contas (origem e destino) que o workflow casou.

Para lembrar: o Modern Password Sync copia a chave já cortada (o hash). O PPS ouve o segredo na hora em que a pessoa escolhe a senha e corta uma chave nova do outro lado.

| Ponto | PPS |
|---|---|
| O que viaja | A senha capturada na troca, gravada no destino por LDAPS |
| RC4 | Não precisa |
| Filtro de senha | Só nos DCs graváveis da origem |
| Servidor extra | Password Change Service com IIS (portas 443 e 4433) e certificado |
| Senhas antigas | Não copia. Só a partir da próxima troca |
| Pode ligar junto com o Modern | Não. A Quest diz que não dá para ligar os dois ao mesmo tempo |

---

## 2. Arquitetura no laboratório

```mermaid
flowchart LR
    U(["Usuário teste.acme1<br/>troca a senha"])

    subgraph ACME["Floresta acme.lab (origem)"]
        direction TB
        DC01["<b>DC01-ACME</b><br/>192.168.150.10<br/>Filtro QDSPwFilter no LSA<br/>Relay QDSPwChangeRelayService<br/>Registro: HKLM\SOFTWARE\Quest\PwCopy<br/>ChangePropServer = SRV-ODM-ACME.acme.lab"]
        subgraph SRV["SRV-ODM-ACME · 192.168.150.12 (VM SRV-ODMAD-Acme)"]
            direction TB
            API["IIS · site <b>QDSPwChangeAPI</b><br/>https 443<br/>cert CN=SRV-ODM-ACME.acme.lab"]
            SVC["Serviço <b>QDSPwChangeService</b><br/>Password Change Service"]
            CFG["IIS · site <b>QDSPwChange</b><br/>http 4433 · Windows Auth<br/>página de configuração"]
            AGA["Agente Directory Sync<br/>Acme-AD"]
            LOG[("PsChangeAudit*.csv<br/>C:\ProgramData\Quest\<br/>DS Password Change Service")]
        end
    end

    subgraph NEXUS["Floresta nexus.lab (destino)"]
        direction TB
        DC02["<b>DC02-NEXUS</b><br/>192.168.150.20<br/>LDAPS 636 e GC 3269<br/>cert autoassinado E53774BF..."]
        AGN["SRV-ODMAD-NEXUS<br/>Agente Directory Sync<br/>Nexus-AD"]
    end

    subgraph CLOUD["Quest On Demand (nuvem)"]
        direction TB
        WF["Directory Sync<br/>workflow Acme para Nexus - SID History<br/>match por sAMAccountName"]
        PW["Acme-AD > Passwords<br/>Password Propagation Service (New)<br/>token de acesso"]
    end

    U --> DC01
    DC01 == "1. lê ChangePropServer<br/>2. manda a senha nova · HTTPS 443" ==> API
    API --> SVC
    CFG -. "floresta, domínio, GC,<br/>DC e cert LDAPS" .-> SVC
    SVC -- "3. qual é a conta no destino?<br/>HTTPS 443 + token" --> PW
    PW --- WF
    SVC == "4. grava a senha<br/>LDAPS 636 · svc-odm@nexus.lab" ==> DC02
    SVC --> LOG
    AGA -- "lê a acme.lab" --- WF
    AGN -- "lê e grava a nexus.lab" --- WF

    classDef dc fill:#E6F1FB,stroke:#185FA5,color:#0C447C
    classDef pps fill:#FAEEDA,stroke:#854F0B,color:#633806
    classDef agent fill:#F1EFE8,stroke:#5F5E5A,color:#444441
    classDef cloud fill:#EAF3DE,stroke:#3B6D11,color:#27500A
    class DC01,DC02 dc
    class API,SVC,CFG,LOG pps
    class AGA,AGN agent
    class WF,PW cloud
```

**Legenda:** azul, controladores de domínio · laranja, peças do PPS · cinza, agentes do Directory Sync · verde, nuvem da Quest. Linha grossa: caminho da senha. Linha fina: consulta ou configuração.

### O que cada peça faz

| Peça | Onde roda no lab | Papel |
|---|---|---|
| Filtro de senha `QDSPwFilter` | `DC01-ACME.acme.lab` | Carregado pelo LSA no boot. Recebe a senha nova de toda troca feita no DC |
| Relay (evento `QDSPwChangeRelayService`) | `DC01-ACME.acme.lab` | Envia a senha ao servidor do PPS e registra no log *Application* do DC: *"Relaying password change for teste.acme1@acme.lab ... to server SRV-ODM-ACME.acme.lab"* |
| Valor de registro `ChangePropServer` | `DC01-ACME.acme.lab`, em `HKLM\SOFTWARE\Quest\PwCopy` | Diz ao filtro para qual servidor mandar a senha. No lab: `SRV-ODM-ACME.acme.lab` (verificado no lab em 17/12). A zona `acme.lab` não tem registro SRV do PPS |
| Site IIS `QDSPwChangeAPI` | `SRV-ODM-ACME`, https 443 | Porta de entrada da senha vinda do DC01. O DC01 precisa confiar no certificado `CN=SRV-ODM-ACME.acme.lab` |
| Serviço `QDSPwChangeService` | `SRV-ODM-ACME`, `C:\Program Files\Quest\DS Password Change Service` | Consulta o par de contas na nuvem e grava a senha no destino |
| Site IIS `QDSPwChange` | `SRV-ODM-ACME`, http 4433 | Página *Quest Password Propagation Server Configuration*: onde se cadastra a floresta de destino. Exige autenticação do Windows |
| Logs `PsChangeAudit*.csv` | `SRV-ODM-ACME`, `C:\ProgramData\Quest\DS Password Change Service` | Auditoria das trocas que o serviço processou. Fica em **ProgramData**, não em Program Files |
| Agentes `Acme-AD` e `Nexus-AD` | `SRV-ODM-ACME` e `SRV-ODMAD-NEXUS` | Não carregam a senha. Leem as florestas para o workflow casar as contas |
| Workflow `Acme para Nexus - SID History` | Quest On Demand | Casa o `teste.acme1` da OU `Migrar-Nexus` com o da OU `Migrados-Acme`. Sem esse par o PPS não sabe em quem gravar |
| *Passwords* do `Acme-AD` | Quest On Demand | Liga o *Password Propagation Service (New)* e gera o token que o instalador do serviço pede |
| LDAPS no DC02 | `DC02-NEXUS.nexus.lab`, 636 e 3269 | Canal criptografado para gravar a senha. Certificado autoassinado, válido até 15/12/2028 |

---

## 3. Uma troca de senha, passo a passo

```mermaid
sequenceDiagram
    autonumber
    actor U as teste.acme1
    participant DC01 as DC01-ACME<br/>filtro + relay
    participant API as SRV-ODM-ACME<br/>QDSPwChangeAPI (443)
    participant SVC as SRV-ODM-ACME<br/>QDSPwChangeService
    participant ODM as Quest On Demand<br/>(nuvem)
    participant DC02 as DC02-NEXUS<br/>LDAPS 636

    U->>DC01: troca a senha (Ctrl+Alt+Del ou Set-ADAccountPassword)
    DC01->>DC01: LSA chama o QDSPwFilter com a senha nova
    DC01->>DC01: lê o servidor do PPS no registro (PwCopy\ChangePropServer)
    DC01->>API: relay da senha por HTTPS 443
    Note over DC01: evento QDSPwChangeRelayService<br/>"Relaying password change ... to server SRV-ODM-ACME"
    API->>SVC: entrega a troca ao serviço
    SVC->>ODM: qual é a conta de destino? (HTTPS 443 + token)
    ODM-->>SVC: par casado pelo workflow (sAMAccountName)
    SVC->>DC02: grava a senha com svc-odm@nexus.lab (LDAPS 636)
    DC02-->>SVC: OK, PasswordLastSet atualizado
    SVC->>SVC: registra em PsChangeAudit*.csv
```

No teste final do lab: troca no DC01 às 14:01 e `PasswordLastSet` no DC02 às 14:01:32.

Dois pontos que confundem:

- **O workflow não mostra a senha.** Na execução do workflow depois da troca, o *Stage* disse *"No object changes will be synced"*. É normal: o Stage só fala de atributos de objeto. A senha segue pelo caminho do PPS, fora das etapas do workflow.
- **O *Password Logs* do portal ficou vazio.** O guia da Quest manda olhar o CSV no servidor do PPS, não o portal. No lab o portal não mostrou nada mesmo com o PPS funcionando.

---

## 4. Portas

```mermaid
flowchart LR
    DC01["DC01-ACME"] -- "443 HTTPS<br/>senha" --> SRV["SRV-ODM-ACME"]
    ADM["Administrador"] -- "4433 HTTP<br/>configuração" --> SRV
    SRV -- "443 HTTPS<br/>token, par de contas" --> ODM["Quest On Demand"]
    SRV -- "636 LDAPS<br/>gravação" --> DC02["DC02-NEXUS"]
    SRV -- "3269 GC com SSL" --> DC02
```

| De | Para | Porta | Para quê |
|---|---|---|---|
| DC01 | SRV-ODM-ACME | 443 | Entregar a senha nova ao `QDSPwChangeAPI` |
| SRV-ODM-ACME | Quest On Demand | 443 | Consultar o par de contas com o token |
| SRV-ODM-ACME | DC02 | 636 | LDAPS para gravar a senha |
| SRV-ODM-ACME | DC02 | 3269 | Global Catalog com SSL, exigido no guia da Quest |
| Navegador no próprio servidor | SRV-ODM-ACME | 4433 | Página de configuração (http) |

No lab, a porta 445 (SMB) do DC01 para o servidor estava fechada, então o certificado do IIS foi pego pela própria conexão TLS na 443 (seção 5.2).

---

## 5. Passo a passo da montagem

Ordem seguida no lab, com snapshot de todas as VMs antes de começar (*Antes da fase de estacoes (PPS)*, 15/12/2026).

```mermaid
flowchart LR
    A["5.1 LDAPS<br/>no DC02"] --> B["5.2 Servidor PPS<br/>IIS, cert, serviço"] --> C["5.3 Filtro<br/>no DC01"] --> D["5.4 Portal<br/>PPS (New) e token"] --> E["5.5 Floresta de destino<br/>na página 4433"] --> F["5.6 Teste<br/>troca e conferência"]
    classDef ok fill:#EAF3DE,stroke:#3B6D11,color:#27500A
    classDef chave fill:#FAEEDA,stroke:#854F0B,color:#633806
    class A,B,C,D,F ok
    class E chave
```

O passo 5.5 está em laranja porque foi o que faltou no lab e segurou a senha por dois dias.

### 5.1. LDAPS no DC02

O PPS grava a senha por LDAPS, então o DC02 precisa de um certificado de servidor. O lab não tem CA, então foi um certificado autoassinado. Rodar no console do DC02:

```powershell
$cert = New-SelfSignedCertificate -DnsName "DC02-NEXUS.nexus.lab" `
    -CertStoreLocation "Cert:\LocalMachine\My" `
    -KeyUsage DigitalSignature, KeyEncipherment `
    -TextExtension @("2.5.29.37={text}1.3.6.1.5.5.7.3.1") `
    -NotAfter (Get-Date).AddYears(2)
Export-Certificate -Cert $cert -FilePath "C:\Temp\dc02-ldaps.cer"
Import-Certificate -FilePath "C:\Temp\dc02-ldaps.cer" -CertStoreLocation "Cert:\LocalMachine\Root"
Restart-Computer
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 a 5 | Cria o certificado com o nome completo do DC02, guardado no repositório Pessoal com a chave privada, com o uso "Autenticação de Servidor" (OID `1.3.6.1.5.5.7.3.1`) e validade de 2 anos | **Escrita** |
| 6 | Exporta só a parte pública para `C:\Temp\dc02-ldaps.cer` | **Escrita** (cria o arquivo) |
| 7 | Coloca o certificado nas Raízes Confiáveis do próprio DC02. Sem isso o DC não usa o certificado (evento 36886 do Schannel) | **Escrita** |
| 8 | Reinicia o DC02 para o LDAP carregar o certificado | **Escrita** (reinício) |

No `SRV-ODM-ACME`, depois de copiar o `.cer`:

```powershell
Import-Certificate -FilePath "C:\Temp\dc02-ldaps.cer" -CertStoreLocation "Cert:\LocalMachine\Root"
$tcp = New-Object System.Net.Sockets.TcpClient("DC02-NEXUS.nexus.lab", 636)
$ssl = New-Object System.Net.Security.SslStream($tcp.GetStream(), $false)
$ssl.AuthenticateAsClient("DC02-NEXUS.nexus.lab")
"Conexao LDAPS OK: " + $ssl.RemoteCertificate.Subject
$ssl.Dispose(); $tcp.Close()
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Faz o servidor do PPS confiar no certificado do DC02 | **Escrita** |
| 2 | Abre a conexão na porta 636 do DC02 | Leitura |
| 3 | Prepara uma camada TLS sobre essa conexão | Leitura |
| 4 | Faz o aperto de mão TLS e valida nome, validade e cadeia. Se algo estiver errado, o erro aparece aqui | Leitura |
| 5 | Mostra o nome do certificado apresentado. Esperado: `CN=DC02-NEXUS.nexus.lab` | Leitura |
| 6 | Fecha a conexão | Leitura |

O `ldp.exe` não existe no servidor do PPS (vem com o RSAT), por isso o teste em PowerShell.

### 5.2. Servidor do PPS: IIS, certificado e Password Change Service

No `SRV-ODM-ACME` (o mesmo servidor do agente `Acme-AD`):

1. Instalar o IIS **com o recurso de autenticação do Windows**. O lab esqueceu esse recurso e pagou caro na seção 6.
2. Criar o certificado do site `QDSPwChangeAPI` com o nome `SRV-ODM-ACME.acme.lab`.
3. Rodar o instalador do **Password Change Service** e colar o **token** do portal (passo 6 do assistente) e a **passphrase**, que precisa ser igual à do filtro do DC01 e ter pelo menos 15 caracteres.

```powershell
Install-WindowsFeature Web-Server, Web-Windows-Auth -IncludeManagementTools
New-SelfSignedCertificate -DnsName "SRV-ODM-ACME.acme.lab" -CertStoreLocation "Cert:\LocalMachine\My"
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Instala o IIS, o recurso *Windows Authentication* (exigido pela página de configuração na 4433) e o console de gerenciamento | **Escrita** |
| 2 | Cria o certificado do HTTPS com o nome completo do servidor, no repositório Pessoal | **Escrita** |

Depois da instalação ficam dois sites no IIS: `QDSPwChangeAPI` (https 443) e `QDSPwChange` (http 4433), e o serviço `QDSPwChangeService`.

O DC01 precisa confiar no certificado do `SRV-ODM-ACME`. Como a 445 estava fechada, o certificado foi pego pela própria 443. Comandos rodados no console do DC01 (tirados do histórico do PowerShell):

```powershell
Test-NetConnection SRV-ODM-ACME -Port 443
$tcp = New-Object Net.Sockets.TcpClient('SRV-ODM-ACME.acme.lab',443)
$ssl = New-Object Net.Security.SslStream($tcp.GetStream(),$false,{$true})
$ssl.AuthenticateAsClient('SRV-ODM-ACME.acme.lab')
[IO.File]::WriteAllBytes('C:\Temp\srv-odm-acme.cer',$ssl.RemoteCertificate.Export('Cert'))
Import-Certificate -FilePath C:\Temp\srv-odm-acme.cer -CertStoreLocation Cert:\LocalMachine\Root
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Testa se a porta 443 do servidor do PPS responde (`TcpTestSucceeded : True`) | Leitura |
| 2 | Abre a conexão na 443 do servidor do PPS | Leitura |
| 3 | Prepara o TLS aceitando qualquer certificado (`{$true}`), só para conseguir ler um certificado que o DC01 ainda não confia | Leitura |
| 4 | Faz o aperto de mão TLS e recebe o certificado. Sem esta linha o `RemoteCertificate` fica vazio. Ela não apareceu na busca do histórico (o filtro procurava `SslStream`, `443` e `Cert`, e ela não tem nenhum dos três), mas é obrigatória para a linha 5 funcionar | Leitura |
| 5 | Salva a parte pública do certificado em `C:\Temp\srv-odm-acme.cer` | **Escrita** (cria o arquivo) |
| 6 | Coloca o certificado nas Raízes Confiáveis do DC01 | **Escrita** |

> [!WARNING]
> O `{$true}` desliga a validação só nesse teste, para buscar o certificado. Antes de importar, confira se o thumbprint do arquivo é o mesmo que aparece no IIS do servidor. Em produção o certificado vem de uma CA e nada disso é necessário.

Sobre o registro SRV: o roteiro do lab previa um registro `_qdspwchange._https` na zona da `acme.lab`, mas ele **não existe** no lab e o PPS funcionou assim mesmo. Para conferir no DC01:

```powershell
Get-DnsServerResourceRecord -ZoneName acme.lab -RRType SRV | Where HostName -match 'qdspw' |
    Select HostName, Timestamp, @{n='Destino';e={$_.RecordData.DomainName}}
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Lista os registros SRV da zona `acme.lab` e fica com os que têm `qdspw` no nome | Leitura |
| 2 | Mostra o nome, a data e o servidor de destino de cada um. No lab não voltou nada | Leitura |

O filtro acha o servidor por um valor no registro do próprio DC01 (verificado no lab em 17/12):

```powershell
Get-ItemProperty HKLM:\SOFTWARE\Quest\PwCopy | Select ChangePropServer
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Lê a chave `HKLM\SOFTWARE\Quest\PwCopy` do registro do DC01 e mostra só o valor `ChangePropServer`, que é o servidor do PPS para onde o filtro manda a senha. Esperado no lab: `SRV-ODM-ACME.acme.lab` | Leitura |

Se esse valor estiver vazio ou apontar para outro servidor, o relay não chega ao `QDSPwChangeAPI`.

### 5.3. Filtro de senha no DC01

Instalar o filtro de senha do PPS no DC01, com a mesma passphrase do serviço, e reiniciar o DC (o LSA só carrega o filtro no boot). Conferência no console do DC01:

```powershell
(Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa")."Notification Packages"
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Lê a lista de pacotes que o LSA carrega no boot. Precisa aparecer `QDSPwFilter` | Leitura |

O filtro vai em **todos os DCs graváveis da origem**. No lab só existe o DC01.

### 5.4. Portal: ligar o PPS no ambiente de origem

No Quest On Demand, ambiente `Acme-AD` > *Passwords*: marcar **Password Propagation Service (New)** e copiar o **token** que o instalador do 5.2 pede. Nada foi marcado no `Nexus-AD`: o destino é configurado no servidor do PPS (5.5), não no portal.

O workflow precisa ter casado a conta. No lab, o match ficou só por `sAMAccountName`, porque o UPN muda de domínio (`acme.lab` x `nexus.lab`) e o `mail` estava vazio nas duas florestas. Execução das 13:06 de 17/12: `teste.acme1` *Matched* (`Migrar-Nexus` para `Migrados-Acme`).

### 5.5. Cadastrar a floresta de destino no servidor do PPS

É a seção *Configuring Password Propagation Server* do guia da Quest. Ela acontece **no servidor do PPS**, não no portal, e é onde o serviço aprende onde gravar.

No `SRV-ODM-ACME`, abrir **`http://localhost:4433`** (http, não https) e, em *Environment Configuration*:

| Tela | Valor no lab |
|---|---|
| **Add Forest** | `nexus.lab` |
| Default Credential | `svc-odm@nexus.lab` (precisa de escrita total nos usuários de destino) |
| **Add Domain** | `nexus.lab` |
| Global Catalog name | `DC02-NEXUS.nexus.lab` |
| **Select Domain Controller** | `DC02-NEXUS.nexus.lab` |
| Certificado LDAPS | **Load Certificate from Domain Controller**, conferir o thumbprint `E53774BF4925F245EE06396E4D9D867457224F0E` e **Accept** |
| | **Save** |

### 5.6. Teste ponta a ponta

No DC01, trocar a senha do `teste.acme1`. Depois, em qualquer máquina com o módulo do AD:

```powershell
Get-ADUser teste.acme1 -Server DC02-NEXUS.nexus.lab -Properties PasswordLastSet |
    Select-Object SamAccountName, DistinguishedName, PasswordLastSet
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Lê a conta `teste.acme1` direto no DC02, trazendo a data da última troca de senha | Leitura |
| 2 | Mostra o nome, a OU e o `PasswordLastSet`. Esperado: alguns segundos depois da troca no DC01 | Leitura |

A prova final é entrar no `SRV-ODMAD-NEXUS` como `NEXUS\teste.acme1` com a senha nova. No lab, em 17/12/2026, esse login funcionou com a senha trocada no DC01.

---

## 6. Resolução de problemas

### O caso do lab: senha relayada que nunca chegava

Entre 16 e 17/12, o DC01 relayava a senha e a API respondia 200, mas o `PasswordLastSet` no DC02 não mudava. Este foi o caminho até a causa:

```mermaid
flowchart TD
    S["Senha trocada no DC01<br/>não chega no DC02"] --> Q1{"Evento de relay<br/>no DC01?"}
    Q1 -- Não --> R1["Filtro, ChangePropServer no registro<br/>ou confiança no cert da 443"]
    Q1 -- "Sim (11:44)" --> Q2{"teste.acme1 Matched<br/>no workflow?"}
    Q2 -- "Não (Matched 0)" --> R2["UPN difere entre as florestas.<br/>Match só por sAMAccountName"]
    Q2 -- "Sim (13:06)" --> Q3{"Stage diz<br/>No object changes"}
    Q3 --> R3["Normal. Senha não passa<br/>pelo Stage. Seguir"]
    R3 --> Q4{"Página de configuração<br/>abre?"}
    Q4 -- "ERR_SSL" --> R4["Atalho abre https:4433.<br/>Usar http://localhost:4433"]
    Q4 -- "401.2" --> R5["Instalar Web-Windows-Auth<br/>e rodar iisreset"]
    R4 --> Q4
    R5 --> Q5{"Floresta nexus.lab<br/>cadastrada?"}
    Q4 -- Abre --> Q5
    Q5 -- "Não: causa raiz" --> R6["Add Forest, Add Domain,<br/>DC02 e cert LDAPS. Save"]
    R6 --> OK(["Troca 14:01<br/>DC02 14:01:32"])

    classDef raiz fill:#FAEEDA,stroke:#854F0B,color:#633806
    classDef ok fill:#EAF3DE,stroke:#3B6D11,color:#27500A
    class R6 raiz
    class OK ok
```

| Sintoma | Causa | Correção |
|---|---|---|
| Workflow com *Matched Objects 0* | O match usava UPN, que muda de `@acme.lab` para `@nexus.lab` | Casar só por `sAMAccountName` (em cliente, por um atributo único como `mail` ou `employeeID`, revisado em Test Mode) |
| Agente `Nexus-AD` offline, workflow *Not Ready* | VM `SRV-ODMAD-Nexus` com disco corrompido | Backup da pasta da VM e `vmware-vdiskmanager -R` no disco |
| Stage *"No object changes will be synced"* depois da troca | Normal: o Stage só trata atributos de objeto | Nada. Conferir a senha pelo CSV do PPS e pelo `PasswordLastSet` |
| *Password Logs* do `Acme-AD` vazio | O portal não mostra as trocas do PPS no lab | Olhar `C:\ProgramData\Quest\DS Password Change Service\PsChangeAudit*.csv` |
| Nenhum log na pasta do serviço | Os logs não ficam em Program Files | Mesma pasta acima, em **ProgramData** |
| Atalho *DS Password Change WebService* dá `ERR_SSL_PROTOCOL_ERROR` | O atalho abre `https://...:4433`, mas o site `QDSPwChange` é http | Abrir `http://localhost:4433` |
| `http://SRV-ODM-ACME.acme.lab:4433` dá **401.2** | O site exige autenticação do Windows, mas o recurso `Web-Windows-Auth` do IIS não estava instalado (a configuração dizia *enabled*, mas o módulo não existia) | Comando abaixo |
| Página abre sem nenhuma floresta e a senha não chega | **Causa raiz:** a etapa *Configuring Password Propagation Server* nunca foi feita, então o serviço não sabia onde gravar | Seção 5.5 |
| Teste TLS na 636 falha com *"connection forcibly closed"* | DC02 sem o próprio certificado nas Raízes Confiáveis (evento 36886 do Schannel) | Seção 5.1, linha 7, e reiniciar |

Correção do 401.2, no `SRV-ODM-ACME`:

```powershell
Get-WindowsFeature Web-Windows-Auth
Install-WindowsFeature Web-Windows-Auth
iisreset
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Mostra se o recurso de autenticação do Windows do IIS está instalado (`Installed` ou `Available`) | Leitura |
| 2 | Instala o recurso | **Escrita** |
| 3 | Reinicia o IIS para carregar o módulo. Derruba os sites por alguns segundos | **Escrita** (reinício do IIS) |

### Verificações rápidas (todas de leitura)

Rodar no `SRV-ODM-ACME`, PowerShell como administrador.

```powershell
Get-CimInstance Win32_Service | Where-Object Name -like "QDSPw*" | Select-Object Name, State, StartName, PathName
Import-Module WebAdministration
Get-Website | Select-Object Name, State, @{n="Bindings";e={$_.bindings.Collection.bindingInformation -join "; "}}
Get-ChildItem "C:\ProgramData\Quest\DS Password Change Service" -Filter "PsChangeAudit*.csv" |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1 | ForEach-Object { Get-Content $_.FullName -Tail 10 }
Test-NetConnection DC02-NEXUS.nexus.lab -Port 636 | Select-Object RemotePort, TcpTestSucceeded
Test-NetConnection DC02-NEXUS.nexus.lab -Port 3269 | Select-Object RemotePort, TcpTestSucceeded
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Mostra o serviço `QDSPwChangeService`: estado, conta e executável | Leitura |
| 2 | Carrega os comandos do IIS no PowerShell | Leitura (não muda nada) |
| 3 | Lista os sites com estado e portas. Esperado: `QDSPwChangeAPI` na 443 e `QDSPwChange` na 4433 | Leitura |
| 4 e 5 | Abre o CSV de auditoria mais recente e mostra as 10 últimas linhas | Leitura |
| 6 | Testa a porta 636 (LDAPS) do DC02 | Leitura |
| 7 | Testa a porta 3269 (Global Catalog com SSL) do DC02 | Leitura |

No DC01, o relay aparece no log *Application*:

```powershell
Get-WinEvent -LogName Application -MaxEvents 200 |
    Where-Object ProviderName -like "QDSPw*" | Select-Object TimeCreated, Id, Message -First 5
```

| Linha | O que faz | Tipo |
|---|---|---|
| 1 | Lê os 200 eventos mais recentes do log *Application* do DC01 | Leitura |
| 2 | Fica com os eventos do relay da Quest e mostra os 5 mais novos. Esperado: *"Relaying password change for ... to server SRV-ODM-ACME.acme.lab"* | Leitura |

---

## 7. Lições para um projeto

| Lição | Por quê |
|---|---|
| Cadastrar a floresta de destino na página 4433 logo depois de instalar o serviço | Sem ela tudo parece funcionar (relay, API 200) e a senha não chega |
| Incluir `Web-Windows-Auth` na instalação do IIS | A página de configuração exige e o erro 401.2 não diz o que falta |
| Casar contas por um atributo único e igual nos dois lados | UPN muda de domínio na migração |
| Usar o CSV do servidor e o `PasswordLastSet` do destino como prova | Stage e *Password Logs* do portal não mostram o PPS |
| Certificados de uma CA interna em produção | Evita os imports manuais de autoassinado no DC01, DC02 e servidor do PPS |
| Liberar 443 (DC para servidor e servidor para nuvem), 636 e 3269 antes da janela | São as únicas portas do caminho da senha |

## Fontes

- Quest, [Password Propagation Service User Guide (PDF, versão 20.12.17.5)](https://support-public.cfm.quest.com/76697_Password_Propagation_Service_User_Guide.pdf): seções *Installing Password Change Service*, *Configuring Password Propagation Server*, *Requirements* e *View Logs*.
- Quest, [PPS User Guide, requisitos (web)](https://support.quest.com/technical-documents/on-demand-migration/current/password-propagation-service-user-guide/3).

---

**Directory Sync:** [Visão geral](README.md) · [Agente](agente.md) · [Ambientes](ambientes.md) · [Template](template.md) · [Workflow](workflow.md) · **Senha (PPS)** · [Senha (Modern)](senha-modern.md)
