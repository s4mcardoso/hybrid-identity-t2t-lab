# Guia Directory Sync: instalação do agente

**Directory Sync:** [Visão geral](README.md) · **Agente** · [Ambientes](ambientes.md) · [Template](template.md) · [Workflow](workflow.md) · [Senha (PPS)](senha-pps.md) · [Senha (Modern)](senha-modern.md)

**Objetivo:** instalar e conectar o agente do Quest Directory Sync em cada floresta, com os requisitos, as opções de cada tela do instalador, a conferência e os cuidados que valem em cliente.

**Pré-requisitos:** acesso ao Quest On Demand com o módulo Migration, um servidor membro em cada domínio que vai participar e uma conta com permissão de administrador no domínio para criar a conta de serviço.

---

## 1. O que o agente faz e quando ele é necessário

O agente é um serviço do Windows (`ODMDirectorySync`) instalado num servidor da floresta. Ele lê e grava no AD local em nome do Quest On Demand, que fica na nuvem: o portal manda as tarefas, o agente executa no AD e devolve o resultado pela porta 443.

Nem toda parte do ODM usa agente:

| Precisa de agente local | Não precisa |
|---|---|
| Directory Sync entre AD local e outro ambiente | Migração de e-mail, OneDrive, Teams e SharePoint (ODM M365) |
| Sincronização de senha | Power Platform |
| SID History | Sincronização só entre tenants (nuvem para nuvem) |
| Migração de computadores (ODM AD) | |

Para lembrar: o portal é o escritório central que dá as ordens; o agente é o funcionário que mora dentro de cada floresta e executa.

## 2. Requisitos

Conferidos na documentação da Quest (*Directory Sync Requirements*) na época do lab. Confira a versão atual antes de um projeto, porque os números mudam.

| Item | Mínimo |
|---|---|
| CPU | 4 núcleos |
| Memória | 4 GB **livres** (o Windows Server já consome perto de 2 GB, então a VM precisa de mais) |
| Disco | 40 GB livres além do sistema |
| Sistema | Windows Server 2016, 2019 ou 2022 |
| .NET | 4.7.2 (o instalador instala se faltar) |
| TLS | 1.2 ou superior |
| Onde instalar | Servidor **membro** do domínio, nunca em controlador de domínio de produção |
| Rede | Saída na porta 443 para o Quest On Demand e acesso aos DCs do domínio |

No lab, as VMs `SRV-ODMAD-Acme` e `SRV-ODMAD-Nexus` foram para 6 GB e 4 vCPUs (detalhes na [Fase 7 do README](../../README.md#fase-7-preparação-das-vms-do-quest-odm)).

### Checklist antes de instalar

Rodar no servidor que vai receber o agente:

```powershell
Test-ComputerSecureChannel -Verbose              # relação com o domínio: True
nltest /dsgetdc:<dominio>                        # encontra um DC (e o nome do GC para o instalador)
Test-NetConnection quest-on-demand.com -Port 443 # saída para o ODM: TcpTestSucceeded True
Get-CimInstance Win32_ComputerSystem | Select-Object TotalPhysicalMemory, NumberOfLogicalProcessors
tzutil /g                                        # fuso horário correto
w32tm /query /status                             # hora sincronizada
```

| Conferência | Por quê |
|---|---|
| Canal seguro com o domínio | Sem ele, o agente não autentica no AD |
| DC encontrado pelo `nltest` | O instalador pede o nome do catálogo global (GC) |
| Porta 443 liberada | Sem saída, o agente nunca aparece como OK no portal |
| Memória e CPU | Abaixo do mínimo, o agente instala mas fica lento ou falha em jobs grandes |
| Fuso e hora | Hora errada quebra a autenticação e confunde os horários no portal |

## 3. Passo a passo

### 3.1. Conta de serviço em cada floresta

Uma conta só para o agente, em vez de usar o Administrator. Rodar no DC (os servidores membros não têm o módulo `ActiveDirectory` por padrão):

```powershell
$senha = Read-Host "Senha da svc-odm" -AsSecureString
New-ADUser -Name "svc-odm" -SamAccountName "svc-odm" -UserPrincipalName "svc-odm@<dominio>" `
    -AccountPassword $senha -Enabled $true -PasswordNeverExpires $true `
    -Description "Agente Directory Sync do Quest ODM" `
    -Path "OU=Contas-Servico,DC=<dominio>,DC=<sufixo>"
```

| Linha | O que faz |
|---|---|
| `Read-Host -AsSecureString` | Pede a senha sem mostrar na tela nem gravar no histórico |
| `New-ADUser ... -PasswordNeverExpires` | Cria a conta habilitada e com senha que não expira (senha expirada para o agente sem aviso) |
| `-Path "OU=Contas-Servico,..."` | Já cria a conta numa OU **fora** da sincronização do Entra Connect |

No lab, a conta foi para o **Domain Admins**, porque a sincronização de senha da Quest pedia esse nível. Em cliente, comece pelo mínimo que a documentação da Quest lista para cada função usada e só suba se precisar.

> [!WARNING]
> **Conta de serviço fora da sincronização desde o começo.** No lab, a `svc-odm` foi criada numa OU sincronizada e entrou no Domain Admins. O AdminSDHolder desligou a herança de permissões dela, e o Entra Connect passou a falhar no export com erro 8344 em todo ciclo, sem chamar atenção ([problema 9 do README](../../README.md#problema-9-o-export-para-o-ad-falhava-na-conta-de-serviço-do-odm)). Conta de serviço com privilégio não tem motivo para existir no Entra ID.

### 3.2. Ambiente local no portal

Em *Migrate > Directory Sync > Settings > Environments > New > Local*, um ambiente por floresta:

| Ambiente no lab | Agente | DC |
|---|---|---|
| `Acme-AD` | `SRV-ODMAD-Acme` | 192.168.150.10 |
| `Nexus-AD` | `SRV-ODMAD-Nexus` | 192.168.150.20 |

Ao salvar, o portal mostra *Deploy a new agent*, com o download, a **Registration URL** e a **Registration Key**. A chave liga o agente à sua organização no Quest On Demand: trate como senha.

As abas de configuração do ambiente (escopo de OUs, filtros, senhas, descoberta) estão no guia de [Ambientes](ambientes.md).

### 3.3. Download

Baixe o instalador **dentro do próprio servidor**, pelo navegador. Assim a URL e a chave são copiadas e coladas no mesmo lugar, sem passar por console remoto (no lab, o console do VMware trocava símbolos por causa do teclado ABNT2).

O navegador pode barrar o `ODMAD_DS_Agent.exe` pelo SmartScreen (*"isn't commonly downloaded"*). Se o arquivo veio da página autenticada do portal, confira a assinatura antes de executar:

```powershell
Get-AuthenticodeSignature "$env:USERPROFILE\Downloads\ODMAD_DS_Agent.exe" | Format-List Status, SignerCertificate
```

`Status : Valid` e o certificado em nome da Quest indicam que o arquivo é o original.

<img src="../img/15-smartscreen.png" alt="Aviso do SmartScreen para o instalador do agente" width="380">

### 3.4. Telas do instalador

| Tela | O que pede | No lab | Padrão em cliente |
|---|---|---|---|
| **Register Agent** | URL e chave do ambiente; proxy, se houver | URL e chave de cada ambiente, sem proxy | Se a rede do cliente sai por proxy, configurar aqui. É a causa mais comum de agente que não registra |
| **Domain and Credentials** | Domínio, catálogo global e conta que o agente usa no AD | `acme.lab`, `DC01-ACME.acme.lab`, `svc-odm@acme.lab` | Conta de serviço dedicada, nunca a conta pessoal do consultor |
| **Job Concurrency** | Quantos jobs o agente roda ao mesmo tempo | Automatic | Automatic. Só mexer se houver fila de jobs ou carga alta nos DCs |
| **Service Credential** | Conta do serviço do Windows na própria máquina | Run as System Account | Run as System Account. O acesso ao AD continua sendo pela conta da tela anterior |
| **Passphrase for Password Sync** | Segredo entre o agente e o filtro de senha dos DCs | Definida, a mesma nos dois agentes | Definir e guardar no cofre de senhas do projeto. Ela é digitada de novo quando o filtro for instalado |
| **SID History Migration** | Conta da origem para gravar SID History | Em branco | Só é necessária para SID History **sem** trust. Com trust entre as florestas, pode ficar em branco |

| Register Agent | Domain and Credentials |
|---|---|
| ![Tela Register Agent](../img/10-agente-register.png) | ![Tela Domain and Credentials](../img/11-agente-dominio.png) |

| Service Credential | Passphrase for Password Sync |
|---|---|
| ![Tela Service Credential](../img/12-agente-service-credential.png) | ![Tela da passphrase](../img/13-agente-passphrase.png) |

![Tela SID History Migration](../img/14-agente-sid-history.png)

**A passphrase, em poucas palavras.** A sincronização de senha instala um filtro no LSASS dos DCs. Quando o usuário troca a senha, o filtro captura a senha nova e entrega ao agente, que replica para o outro ambiente. A passphrase garante que o agente só aceite mensagens desse filtro. Preencher o campo não liga nada: a sincronização de senha só começa quando o filtro é instalado e a função é configurada no portal.

### 3.5. Conferência

No servidor:

```powershell
Get-Service ODMDirectorySync | Select-Object Status, StartType   # Running / Automatic
```

![Serviço do agente rodando](../img/16-servico-agente.png)

No portal, em *Environments*, cada ambiente deve mostrar **Agents: OK** e **Discovery: Discovered**:

![Ambientes com os agentes OK](../img/09-directory-sync-environments.png)

O Discovery roda sozinho a cada 24 horas. Depois de mudar algo no AD, o botão **DISCOVER** força uma leitura na hora.

Para ver as configurações gravadas sem expor senha nem chave (só o nome e o tamanho de cada valor):

```powershell
$k = 'HKLM:\SOFTWARE\Quest\On Demand Migration For Active Directory\ODMAD_DS\Agent0'
(Get-Item $k).GetValueNames() | ForEach-Object {
    $v = (Get-ItemProperty $k).$_
    [pscustomobject]@{ Nome = $_; Tamanho = ("$v").Length }
} | Sort-Object Nome | Format-Table -AutoSize
```

Se precisar trocar a conta principal depois (domínio, GC, usuário e senha), a ferramenta `ReconfigHelper.exe`, na pasta `bin` do agente, faz isso sem reinstalar.

## 4. Boas práticas em cliente

| Prática | Por quê |
|---|---|
| Servidor membro dedicado ao agente, nunca um DC | É requisito da Quest e isola o agente do papel crítico do DC |
| Conta de serviço dedicada, numa OU fora da sincronização | Evita o problema do AdminSDHolder e deixa claro o que é conta técnica |
| Privilégio mínimo para as funções usadas | Domain Admin só quando a função exigir (como a sincronização de senha no lab) |
| Registration Key, passphrase e senha da conta no cofre do projeto | São segredos que dão acesso ao AD do cliente |
| Liberação de rede validada antes da janela (443 e proxy) | Firewall e proxy são as causas mais comuns de agente que não registra |
| Snapshot ou backup do servidor antes de instalar | Facilita voltar atrás sem reinstalar o sistema |
| Fuso e hora corretos no servidor | Evita falha de autenticação e confusão de horários nos logs |
| Registrar no runbook: servidor, ambiente, conta e data de instalação | O próximo consultor (ou você daqui a três meses) precisa saber o que foi feito |
| Conferir *Agents: OK* e o Discovery antes de seguir para template e workflow | O resto do Directory Sync depende de o agente estar saudável |

## 5. Resolução de problemas

| Sintoma | Causa provável | O que fazer |
|---|---|---|
| Edge bloqueia o instalador (SmartScreen) | Arquivo pouco baixado, não é vírus | Conferir a assinatura com `Get-AuthenticodeSignature` e liberar em *Keep anyway* |
| Agente não registra ou fica fora de *OK* | Sem saída na 443, proxy não configurado ou chave errada | `Test-NetConnection quest-on-demand.com -Port 443`, revisar o proxy na tela Register Agent e gerar uma nova chave no portal se necessário |
| Serviço `ODMDirectorySync` parado | Senha da conta de serviço expirada ou alterada | Conferir a conta no AD e atualizar com o `ReconfigHelper.exe` |
| Instalador não encontra o domínio ou o GC | DNS do servidor não resolve o domínio | `nltest /dsgetdc:<dominio>` e conferir o DNS da placa de rede |
| Horários diferentes no portal conforme a máquina | Servidor em outro fuso (herdado do template) | `tzutil /s "E. South America Standard Time"` e `w32tm /resync /force` |
| Símbolos trocados ao colar a chave pelo console | Teclado ABNT2 no console da virtualização | Baixar e configurar pelo navegador dentro do próprio servidor |
| Entra Connect com erro 8344 na conta do agente | Conta em grupo protegido (AdminSDHolder) numa OU sincronizada | Mover a conta para uma OU fora do escopo do Entra Connect ([problema 9](../../README.md#problema-9-o-export-para-o-ad-falhava-na-conta-de-serviço-do-odm)) |

---

**Próximo:** [Ambientes](ambientes.md), as abas de configuração de cada ambiente. Os pré-requisitos de SID History (grupo `$$$`, auditoria e registro no PDC) estão na [Fase 9 do README](../../README.md#fase-9-pré-requisitos-do-sid-history).

**Directory Sync:** [Visão geral](README.md) · **Agente** · [Ambientes](ambientes.md) · [Template](template.md) · [Workflow](workflow.md) · [Senha (PPS)](senha-pps.md) · [Senha (Modern)](senha-modern.md)
