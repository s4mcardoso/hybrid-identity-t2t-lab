# Guia de consulta: Entra Connect Sync, regras de sincronização e X500

**Objetivo:** explicar, do zero, como o Entra Connect Sync transforma um usuário do AD num usuário do Microsoft 365, como as regras de sincronização funcionam e como o lab usou essas regras para ajustar UPN, e-mail e endereços no Tenant B e, depois, para levar o X500 das caixas migradas.

**Para quem é:** quem já instalou o Entra Connect pelo assistente, mas nunca abriu o Synchronization Rules Editor, ou abriu e não entendeu a ordem das coisas.

---

## Sumário

1. [Como o Entra Connect funciona por dentro](#1-como-o-entra-connect-funciona-por-dentro)
2. [Os atributos de identidade e de e-mail](#2-os-atributos-de-identidade-e-de-e-mail)
3. [Anatomia de uma regra de sincronização](#3-anatomia-de-uma-regra-de-sincronização)
4. [`NULL` x `AuthoritativeNull`](#4-null-x-authoritativenull)
5. [As regras do lab (Regras 1, 2 e 3)](#5-as-regras-do-lab-regras-1-2-e-3)
6. [O caso do X500](#6-o-caso-do-x500)
7. [Passo a passo da Regra 3 com X500](#7-passo-a-passo-da-regra-3-com-x500)
8. [Resolução de problemas](#8-resolução-de-problemas)
9. [Resumo para consulta rápida](#9-resumo-para-consulta-rápida)

---

## 1. Como o Entra Connect funciona por dentro

O Entra Connect trabalha como uma fábrica com três salas. Cada objeto passa por todas elas, nesta ordem:

```mermaid
flowchart LR
    AD["AD nexus.lab"] --> CS1["Connector space<br/>do AD"]
    CS1 -- "regras INBOUND" --> MV(("Metaverso"))
    MV -- "regras OUTBOUND" --> CS2["Connector space<br/>do Tenant B"]
    CS2 --> TB["Tenant B"]
```

| Peça | O que é |
|---|---|
| **Connector space** | Uma cópia do que o Entra Connect leu de cada lado. Existe um para cada conector (um para o AD, um para o tenant). |
| **Metaverso** | A área central, onde o Entra Connect junta tudo o que sabe sobre uma pessoa, vindo de todos os conectores. |
| **Regra inbound** | Leva dados do connector space **para o metaverso**. |
| **Regra outbound** | Leva dados do metaverso **para o connector space de destino**, de onde saem no Export. |

> [!IMPORTANT]
> **Uma regra outbound só lê o metaverso.** Ela não enxerga o AD. Se um valor está no AD e uma regra de saída precisa dele, alguma regra inbound tem que trazê-lo antes para o metaverso.

Os perfis de execução seguem o mesmo caminho: **Import** (lê o lado de fora para o connector space), **Synchronization** (aplica as regras inbound e outbound) e **Export** (grava o connector space de destino no sistema de fora).

---

## 2. Os atributos de identidade e de e-mail

| Atributo | Para que serve | Formato | Analogia |
|---|---|---|---|
| `userPrincipalName` (UPN) | Login no Microsoft 365 | `usuario@dominio` | O crachá da catraca |
| `mail` | E-mail principal | Um valor só | O endereço no cartão de visita |
| `proxyAddresses` | Todos os endereços que entregam na caixa | Lista com prefixo de tipo | Todas as caixas postais da mesma casa |
| `LegacyExchangeDN` | Identificador interno da caixa no Exchange | `/o=ExchangeLabs/ou=.../cn=...` | O número interno do apartamento, que só o porteiro conhece |
| X500 | O `LegacyExchangeDN` antigo, guardado como apelido | `X500:/o=...` dentro dos `proxyAddresses` | O aviso na portaria: "o antigo apto 42 agora mora aqui" |

**Regras dos `proxyAddresses`:**

- `SMTP:` em maiúsculo marca o endereço **principal** (o que aparece como remetente). Só existe um.
- `smtp:` em minúsculo é apelido: só **recebe**.
- `X500:` é um endereço interno antigo. Não aparece para o usuário.

**Regra do UPN:** o domínio depois do `@` precisa estar verificado no tenant. Um domínio `.lab` não é público e nunca pode ser verificado.

**Regra do `LegacyExchangeDN`:** todo objeto que recebe e-mail tem o seu (caixas de usuário, compartilhadas, de sala, grupos e contatos), e cada tenant gera um valor diferente. O Outlook guarda esse valor no autocomplete, nas reuniões e nos e-mails antigos.

---

## 3. Anatomia de uma regra de sincronização

No **Synchronization Rules Editor**, toda regra tem as mesmas quatro telas:

| Tela | Pergunta que responde | Campos principais |
|---|---|---|
| **Description** | De onde para onde? Com que prioridade? | Connected System, tipos de objeto, Link Type, Precedence |
| **Scoping filter** | Quais objetos esta regra atinge? | Grupos (ligados por OU) de cláusulas (ligadas por E) |
| **Join rules** | Como ligar o objeto de fora à pessoa do metaverso? | Atributo de cada lado |
| **Transformations** | O que esta regra faz com os atributos? | FlowType, Target, Source, Apply Once, Merge Type |

### Campos que mais confundem

| Campo | Valores | O que significa |
|---|---|---|
| **Link Type** | `Join` | Acrescenta dados a um objeto que outra regra já ligou ou criou. |
| | `Provision` | Cria o objeto do outro lado se ele não existir. |
| **Precedence** | Número | **Menor ganha.** As regras padrão da Microsoft começam em 100; regras customizadas usam números abaixo disso, um diferente para cada regra. |
| **FlowType** | `Direct` | Copia o valor como está. |
| | `Constant` | Grava sempre o mesmo valor fixo. |
| | `Expression` | Calcula o valor com funções (`Left`, `InStr`, `IIF`, `IsPresent`...). |
| **Apply Once** | Marcado | Grava só na criação do objeto e nunca mais atualiza. |
| **Merge Type** | `Update` | Substitui o valor. É o tipo usado na maioria dos casos. |

> [!TIP]
> Para editar uma regra, selecione e clique em **Edit**. O duplo clique abre a regra só para leitura, com o botão Save desativado.

> [!TIP]
> Não altere as regras padrão (precedência 100 ou mais). Elas são substituídas em atualizações do Entra Connect. Crie uma regra nova, com precedência menor, que ganhe delas.

---

## 4. `NULL` x `AuthoritativeNull`

Para cada atributo, as regras "votam" num valor, e vale o voto da regra com precedência menor.

| O que a regra manda | Na votação | Resultado |
|---|---|---|
| Um valor | "Voto em X" | Vale X |
| `NULL` | **"Me abstenho"** | A próxima regra vota. Normalmente, a regra padrão manda o valor original. |
| `AuthoritativeNull` | **"Voto em vazio, e acabou"** | O atributo vai vazio, e nenhuma regra depois pode mudar. |

> [!WARNING]
> Para apagar um atributo, use **`AuthoritativeNull`**. Com `NULL`, o valor original continua indo, e o Export termina com *success*, porque o destino aceita o valor sem reclamar. No lab, esse erro só apareceu testando com um usuário que tinha e-mail e olhando o connector space (problema 5 do [README](../../README.md#problema-5-as-regras-com-null-não-removiam-o-e-mail)).

---

## 5. As regras do lab (Regras 1, 2 e 3)

**Por que existem:** o AD da Nexus usa o domínio `nexus.lab`, que não pode ser verificado no Tenant B. Sem regras, o tenant receberia login e endereços com um domínio que não existe.

**Onde ficam:** só no `SRV-ADC-Nexus`, no conector do Tenant B, todas **outbound**. O AD e o Tenant Origem não mudam.

| Regra | Precedência | Atributo | Valor | Efeito |
|---|---|---|---|---|
| 1 | 50 | `userPrincipalName` | `Left([userPrincipalName], InStr([userPrincipalName], "@")) & "<tenant-destino>.onmicrosoft.com"` | `teste.nexus1@nexus.lab` vira `teste.nexus1@<tenant-destino>.onmicrosoft.com` |
| 2 | 51 | `mail` | `AuthoritativeNull` | Nenhum e-mail principal sai do AD. O Exchange Online define o principal sozinho. |
| 3 | 52 | `proxyAddresses` | `AuthoritativeNull` | Nenhum endereço sai do AD. O Exchange Online cria a lista sozinho. |

**Lendo a Regra 1:** `InStr` devolve a posição do `@` (13 em `teste.nexus1@nexus.lab`), `Left` guarda os 13 primeiros caracteres (`teste.nexus1@`) e o `&` cola o domínio do Tenant B.

**Limite da Regra 3:** ela não olha o conteúdo da lista. Apaga tudo, inclusive um X500 que estivesse no AD. Esse é o ponto de partida do caso da próxima seção.

---

## 6. O caso do X500

### 6.1 O problema

Depois da migração, a caixa do destino tem outro `LegacyExchangeDN`. O Outlook dos colegas continua com o valor antigo no autocomplete, nas reuniões e nos e-mails antigos. Quem responde um e-mail antigo recebe uma NDR **IMCEAEX**.

A correção padrão é colocar o `LegacyExchangeDN` da origem como `X500:` nos `proxyAddresses` da caixa de destino.

### 6.2 Por que o ODM não resolveu

O ODM grava o X500 no destino quando consegue. No lab, as contas do Tenant B são **sincronizadas pelo Entra Connect**: o dono dos atributos é o AD, e o Exchange Online não deixa alterar os `proxyAddresses` direto na nuvem. O valor precisa sair do AD e passar pelo Entra Connect.

### 6.3 Os caminhos avaliados

| Caminho | Resultado | Motivo |
|---|---|---|
| X500 direto nos `proxyAddresses` do AD | **Descartado** | A Regra 3 apagaria o valor no caminho para o Tenant B. E, no lab, o mesmo objeto do AD também vai para o Tenant Origem pelo `SRV-ADC-Acme`, sem regra de bloqueio: a origem passaria a receber `proxyAddresses` do AD e o Exchange dela recalcularia os endereços das caixas que estão sendo migradas, sem nenhum benefício (o X500 é o nome da própria caixa da origem). |
| Valor no `extensionAttribute10` do AD | **Falhou** | `The specified directory service attribute or value does not exist`. Os `extensionAttribute1` a `15` são criados pela extensão de esquema do Exchange Server (`setup /PrepareSchema`). A floresta `nexus.lab` nunca teve Exchange. |
| Valor no `info` do AD + regra inbound + Regra 3 com exceção | **Escolhido** | O `info` (campo Notes) existe em todo AD e aceita até 1024 caracteres. As duas regras ficam só no `SRV-ADC-Nexus`, então os **endereços** da origem não mudam. |

> [!WARNING]
> **O `info` também é sincronizado.** Escolhi o `info` supondo que nenhuma regra padrão o enviava aos tenants, e não conferi. Na conferência dos pending exports ele apareceu: as regras padrão *Out to AAD - User ExchangeOnline* (117) e *Out to AAD - User SharePointOnline* (121) levam o `info` para o campo *Notes* do Exchange Online. Como o `SRV-ADC-Acme` tem as mesmas regras padrão, o *Notes* dos 3 usuários foi preenchido **também na origem**. O efeito é inofensivo (é um campo de anotação, sem relação com endereços, login ou entrega), mas a origem não ficou totalmente intocada. A conferência que deveria ter vindo antes da escolha:
>
> ```powershell
> # Quais regras de saída já usam este atributo?
> Get-ADSyncRule | Where-Object { $_.Direction -eq 'Outbound' -and
>     ($_.AttributeFlowMappings.Source -contains 'info') } | Select-Object Name, Precedence
> ```
>
> Rodar nos **dois** servidores de sincronização, antes de usar qualquer atributo como "gaveta".

> [!NOTE]
> Num cliente, origem e destino normalmente têm objetos diferentes no AD, e os `extensionAttribute` existem porque a empresa já teve Exchange. O desvio pelo `info` é uma particularidade do lab, onde o mesmo objeto alimenta os dois tenants. A lição vale para qualquer projeto: antes de gravar um atributo no AD, saber **quais servidores de sincronização leem aquele objeto e para onde mandam**.

### 6.4 O desenho final

```mermaid
flowchart LR
    I["AD: info<br/>/o=ExchangeLabs/..."] -- "In from AD - X500 legado (info)<br/>precedência 53" --> E(("Metaverso:<br/>extensionAttribute10"))
    E -- "Regra 3 alterada<br/>precedência 52" --> P["Tenant B:<br/>proxyAddresses<br/>X500:/o=ExchangeLabs/..."]
```

**Regra inbound nova (já criada):**

| Tela | Valor |
|---|---|
| Name | `In from AD - X500 legado (info)` |
| Connected System / tipos | `nexus.lab`, `user` → `person` |
| Link Type / Precedence | `Join` / `53` |
| Scoping filter | `info` `STARTSWITH` `/o=` |
| Join rules | vazio (as regras padrão já ligam a pessoa) |
| Transformation | `Direct`: `info` → `extensionAttribute10`, Merge `Update` |

O `extensionAttribute10` existe no **metaverso** mesmo sem o esquema do Exchange no AD, porque o metaverso espelha os atributos do Entra ID. O scoping filter impede que uma anotação comum no campo Notes vire um X500 falso.

**Regra 3 alterada:**

```
IIF(IsPresent([extensionAttribute10]), "X500:" & [extensionAttribute10], AuthoritativeNull)
```

Se o campo do metaverso tiver valor, a regra manda `X500:<valor>`. Se não tiver, continua mandando `AuthoritativeNull`. Ela não lê os `proxyAddresses` do AD, então o `@nexus.lab` continua bloqueado. Para quem não está no piloto, nada muda.

### 6.5 X500 x SID History

| | SID History | X500 |
|---|---|---|
| Identidade antiga | SID da conta na origem | `LegacyExchangeDN` da caixa na origem |
| Onde fica | `sIDHistory` | `proxyAddresses`, com o prefixo `X500:` |
| Quem ainda usa a antiga | Permissões de pastas (ACLs) | Outlook: autocomplete, reuniões, e-mails antigos |
| Protege | **Acesso** | **Entrega de e-mail** |
| No fim do projeto | **Removido** (risco de segurança), depois do ReACL | **Fica para sempre** (não dá acesso a nada, e o cache dos Outlooks não tem fim) |

---

## 7. Passo a passo da Regra 3 com X500

### Pré-requisitos

| Item | Status no lab |
|---|---|
| Snapshot do `SRV-ADC-Nexus` (`07 - Antes da regra X500`) | Feito |
| Teclado das VMs em inglês (EUA), porque o valor tem `/ ( ) =` | Feito |
| `LegacyExchangeDN` lido na origem | Feito |
| `info` gravado e conferido no `DC02-Nexus` (128 caracteres nos três) | Feito |
| Agendador pausado (`SyncCycleEnabled = False`) | Feito |
| Conector `nexus.lab` importando o `info` | Já importava (`True`) |
| Regra inbound criada | Feito |

### 7.1 Ler o `LegacyExchangeDN` na origem

No notebook, com o admin da origem:

```powershell
Connect-ExchangeOnline
Get-OrganizationConfig | Select-Object DisplayName, Name   # trava: tem que ser o tenant de origem

Get-Mailbox -Filter "DisplayName -like 'Teste Nexus*'" |
    Select-Object DisplayName, PrimarySmtpAddress, LegacyExchangeDN |
    Format-List

Disconnect-ExchangeOnline -Confirm:$false
```

### 7.2 Gravar no `info` (no `DC02-Nexus`)

```powershell
$x500 = [ordered]@{
    'teste.nexus1' = '<LegacyExchangeDN do Teste Nexus 1>'
    'teste.nexus2' = '<LegacyExchangeDN do Teste Nexus 2>'
    'teste.nexus3' = '<LegacyExchangeDN do Teste Nexus 3>'
}

# Antes: o campo precisa estar vazio (o -Replace sobrescreve)
Get-ADUser -Filter "SamAccountName -like 'teste.nexus*'" -Properties info |
    Where-Object { $x500.Contains($_.SamAccountName) } |
    Select-Object SamAccountName, @{ n = 'info atual'; e = { if ($_.info) { $_.info } else { '(vazio)' } } }

# Gravação
foreach ($u in $x500.Keys) { Set-ADUser $u -Replace @{ info = $x500[$u] } }

# Conferência: tamanho, começo e proxyAddresses vazio
Get-ADUser -Filter "SamAccountName -like 'teste.nexus*'" -Properties info, proxyAddresses |
    Where-Object info |
    Select-Object SamAccountName,
        @{ n = 'Tamanho'; e = { $_.info.Length } },
        @{ n = 'Começo';  e = { $_.info.Substring(0, 30) } },
        @{ n = 'proxyAddresses'; e = { $_.proxyAddresses -join ';' } } |
    Format-Table -AutoSize
```

O tamanho esperado é 128: `/o=ExchangeLabs` (15) + `/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)` (51) + `/cn=Recipients` (14) + `/cn=` com GUID de 32 e sufixo (48).

### 7.3 Pausar o agendador e conferir o conector (no `SRV-ADC-Nexus`)

```powershell
hostname   # tem que ser SRV-ADC-NEXUS

Set-ADSyncScheduler -SyncCycleEnabled $false
Get-ADSyncScheduler | Select-Object SyncCycleEnabled, NextSyncCycleStartTimeInUTC

$con = Get-ADSyncConnector | Where-Object Name -eq 'nexus.lab'
if ($con) { $con.AttributeInclusionList -contains 'info' } else { Write-Host "Conector nexus.lab não encontrado" -ForegroundColor Red }
```

### 7.4 Criar a regra inbound

Synchronization Rules Editor → Direction **Inbound** → **Add new rule**, com os valores da [seção 6.4](#64-o-desenho-final). Ao salvar, o aviso *"A full synchronization will be run on 'nexus.lab'"* é esperado.

Conferência da regra pelo PowerShell, mais rápida e confiável que a tela quando a janela da VM é pequena:

```powershell
$r = Get-ADSyncRule | Where-Object Name -eq 'In from AD - X500 legado (info)'
$r | Select-Object Name, Direction, Precedence, LinkType, Disabled
$r.ScopeFilter.ScopeConditionList | Select-Object Attribute, ComparisonOperator, ComparisonValue
$r.AttributeFlowMappings | Select-Object Source, Destination, FlowType, ExecuteOnce, ValueMergeType
```

Resultado no lab: `Inbound`, `53`, `Join`, ativa; `info STARTSWITH /o=`; `{info}` → `extensionAttribute10`, `Direct`, `Update`. O `Source` aparece entre chaves porque o campo aceita uma lista de atributos.

### 7.5 Alterar a Regra 3

1. Registrar o "antes" e fazer backup da regra:

```powershell
$r3 = Get-ADSyncRule | Where-Object { $_.Direction -eq 'Outbound' -and $_.Precedence -eq 52 }
$r3 | Select-Object Name, Direction, Precedence, LinkType, Disabled
$r3.AttributeFlowMappings | Select-Object Destination, FlowType, Expression, ValueMergeType
$r3 | Export-Clixml "$env:USERPROFILE\Desktop\backup-regra3-antes-x500.xml"
```

   No lab: `Outbound to Tenant B - ProxyAddresses`, precedência 52, `proxyAddresses` ← `AuthoritativeNull`.

2. Rules Editor → Direction **Outbound** → selecionar a regra → **Edit** → **Transformations** → trocar o Source por:

```
IIF(IsPresent([extensionAttribute10]),"X500:"&[extensionAttribute10],AuthoritativeNull)
```

3. **Save**. O editor valida a sintaxe ao salvar, mas não sabe se o atributo é o certo: um `extensionAttribute1` passaria. Por isso, conferir pelo PowerShell:

```powershell
(Get-ADSyncRule | Where-Object Name -eq 'Outbound to Tenant B - ProxyAddresses').AttributeFlowMappings |
    Select-Object Destination, FlowType, Expression, ValueMergeType
```

> [!TIP]
> Se o botão **Edit** não aparecer, a barra de tarefas da VM está cobrindo a parte de baixo da janela. Ative *Automatically hide the taskbar* nas configurações da barra.

### 7.6 Sincronizar em etapas e conferir antes de gravar

O `Start-ADSyncSyncCycle -PolicyType Initial` lê, aplica as regras e já grava no tenant. Para ver o que vai sair antes de sair, rodei os perfis um por um:

| Etapa | Comando | Grava no tenant? |
|---|---|---|
| Ler o AD | `Invoke-ADSyncRunProfile -ConnectorName 'nexus.lab' -RunProfileName 'Full Import'` | Não |
| Aplicar as regras | `Invoke-ADSyncRunProfile -ConnectorName 'nexus.lab' -RunProfileName 'Full Synchronization'` | Não |
| Conferir os pending exports | `csexport.exe` (abaixo) | Não |
| Gravar | `Invoke-ADSyncRunProfile -ConnectorName $aad -RunProfileName 'Export'` | **Sim** |

```powershell
$aad = (Get-ADSyncConnector | Where-Object Name -like '*- AAD').Name
$bin = "C:\Program Files\Microsoft Azure AD Sync\Bin"
& "$bin\csexport.exe" $aad "$env:TEMP\pendentes.xml" /f:x | Out-Null

[xml]$p = Get-Content "$env:TEMP\pendentes.xml"
$objs = @($p.'cs-objects'.'cs-object')
"Total de objetos com mudança pendente: $($objs.Count)"

$resumo = foreach ($o in $objs) {
    $d = $o.'unapplied-export'.delta
    [pscustomobject]@{
        Objeto    = ($o.'synchronized-hologram'.entry.attr | Where-Object name -eq 'displayName').value
        Operacao  = $d.operation
        Atributos = (@($d.attr.name) + @($d.'dn-attr'.name) | Where-Object { $_ }) -join ', '
        X500      = @(($d.attr | Where-Object name -eq 'proxyAddresses').value | Where-Object { $_ -like 'X500:*' }).Count
    }
}
$resumo | Format-Table -AutoSize
```

Resultado no lab, antes do Export:

| Objeto | Operação | Atributos | X500 |
|---|---|---|---|
| Teste Nexus 1 | update | `extensionAttribute10`, `info`, `proxyAddresses` | 1 |
| Teste Nexus 2 | update | `extensionAttribute10`, `info`, `proxyAddresses` | 1 |
| Teste Nexus 3 | update | `extensionAttribute10`, `info`, `proxyAddresses` | 1 |

Só os 3 usuários, só `update`, nenhum `userPrincipalName` ou `mail`. O `info` na lista foi a surpresa explicada no aviso da [seção 6.3](#63-os-caminhos-avaliados). Sinais para **não** exportar: objetos a mais, qualquer `delete` ou atributos inesperados.

Depois do Export (`success`), religar o agendador:

```powershell
Set-ADSyncScheduler -SyncCycleEnabled $true
Get-ADSyncScheduler | Select-Object SyncCycleEnabled, NextSyncCycleStartTimeInUTC
```

O `NextSyncCycleStartTimeInUTC` pode mostrar um horário antigo, de antes da pausa. Ele se corrige no próximo ciclo.

### 7.7 Conferir no Exchange Online

A replicação do Entra ID para o Exchange Online leva alguns minutos.

**Destino** (o X500 chegou?):

```powershell
Connect-ExchangeOnline
Get-OrganizationConfig | Select-Object Name | Format-Table   # tenant de destino

Get-Mailbox -Filter "DisplayName -like 'Teste Nexus*'" | ForEach-Object {
    [pscustomobject]@{
        Usuario   = $_.DisplayName
        Principal = $_.PrimarySmtpAddress
        X500      = ($_.EmailAddresses | Where-Object { $_ -like 'X500:*' }) -join ' | '
        Custom10  = if ($_.CustomAttribute10) { $_.CustomAttribute10.Substring(0, 30) + '...' } else { '(vazio)' }
    }
} | Format-List
Disconnect-ExchangeOnline -Confirm:$false
```

**Origem** (os endereços continuam iguais?):

```powershell
Connect-ExchangeOnline
Get-OrganizationConfig | Select-Object Name | Format-Table   # tenant de origem

Get-User -Filter "DisplayName -like 'Teste Nexus*'" |
    Select-Object DisplayName, @{ n = 'Notes'; e = { if ($_.Notes) { $_.Notes.Substring(0, 30) + '...' } else { '(vazio)' } } } |
    Format-Table -AutoSize
Get-Mailbox -Filter "DisplayName -like 'Teste Nexus*'" |
    Select-Object DisplayName, PrimarySmtpAddress, @{ n = 'Enderecos'; e = { $_.EmailAddresses.Count } } |
    Format-Table -AutoSize
Disconnect-ExchangeOnline -Confirm:$false
```

**Resultado no lab:**

| Tenant | Conferência | Resultado |
|---|---|---|
| Destino | X500 nas 3 caixas | `X500:` com o `LegacyExchangeDN` da origem, igual ao lido no passo 7.1 |
| Destino | Endereço principal | O mesmo `@<tenant-destino>.onmicrosoft.com` de antes |
| Destino | `CustomAttribute10` | Preenchido (o `extensionAttribute10` aparece com esse nome no Exchange) |
| Origem | *Notes* | Preenchido nos Teste Nexus 1, 2 e 3; vazio do 4 ao 10 (controle) |
| Origem | Endereço principal e quantidade de endereços | Inalterados: o mesmo principal e 3 endereços em cada caixa |

---

## 8. Resolução de problemas

| # | Sintoma | Causa | Solução |
|---|---|---|---|
| 1 | `Set-ADUser : The specified directory service attribute or value does not exist` (`extensionAttribute10`) | O AD não tem o esquema do Exchange Server | Usar um atributo do esquema base (no lab, o `info`), conferindo antes quais regras de saída já o usam, ou estender o esquema se o projeto já prevê Exchange |
| 2 | `Set-ADSyncScheduler`, `Get-ADSyncConnector` *is not recognized* | Comando rodado no DC; o módulo `ADSync` só existe no servidor do Entra Connect | Rodar no `SRV-ADC-*`. Começar o bloco com `hostname` |
| 3 | Resposta `False` mesmo com o cmdlet falhando | A variável ficou vazia e a comparação com uma lista vazia devolve `False` | Testar se a variável existe antes (`if ($con) { ... }`) |
| 4 | Símbolos trocados ao colar comandos na VM (`]` no lugar de `\`, `Ç` no lugar de `:`) | Teclado ABNT2 na VM | Trocar o layout da VM para inglês (EUA) e testar com `"/ ( ) = \ |"` |
| 5 | Regra com `NULL` não apaga o atributo | `NULL` é abstenção; a regra padrão manda o valor | Usar `AuthoritativeNull` |
| 6 | Regra abre sem o botão Save | Aberta com duplo clique (modo leitura) | Selecionar e clicar em **Edit** |
| 7 | `Set-ADSyncScheduler` falha com *"issue obtaining cloud sync intervals"* | O cmdlet consulta o tenant e a VM está sem internet | Rodar com rede, ou abrir o assistente do Entra Connect, que suspende o agendador |
| 8 | `An empty pipe element is not allowed` num bloco com `foreach (...) { } \| Format-Table` | `foreach (...)` é instrução, não comando, e não pode ser seguido de `\|`. O bloco inteiro é recusado antes de rodar | Guardar numa variável (`$r = foreach ...`) e formatar na linha seguinte |
| 9 | Script devolve linhas em branco no lugar dos resultados | Sem `Format-Table`, o PowerShell monta a tabela com as colunas do primeiro objeto. Os objetos seguintes, com outras propriedades, viram linhas vazias | Terminar cada consulta com `Format-Table` ou `Format-List` |
| 10 | Atributo usado como "gaveta" aparece nos pending exports | Uma regra padrão de saída já usava o atributo | Antes de escolher o atributo, listar as regras de saída que o usam (aviso da seção 6.3) |

---

## 9. Resumo para consulta rápida

1. **Inbound** leva para o metaverso; **outbound** leva do metaverso para fora. A saída só lê o metaverso.
2. **Precedência:** número menor ganha. Regras customizadas abaixo de 100, uma diferente para cada.
3. **`NULL`** = me abstenho. **`AuthoritativeNull`** = voto em vazio, e acabou.
4. **UPN** precisa de domínio verificado; **`mail`** é o principal; **`proxyAddresses`** é a lista, com `SMTP:` maiúsculo no principal.
5. **X500** = `LegacyExchangeDN` antigo como apelido. Evita a NDR IMCEAEX. Grupos e caixas compartilhadas também precisam.
6. **Conta sincronizada** só muda endereço pelo AD.
7. **`extensionAttribute1` a `15`** só existem com o esquema do Exchange.
8. **Antes de gravar no AD**, saber quais servidores de sincronização leem o objeto e quais regras de saída já usam o atributo (`Get-ADSyncRule`).
9. **Testar regra** com objeto que tenha o atributo preenchido e conferir os pending exports antes do Export, não no status do Export.
10. **Agendador pausado** durante a edição e **religado** no final.
11. **Sincronizar em etapas** (Full Import, Full Synchronization, conferência, Export) quando a mudança precisa ser vista antes de chegar ao tenant.
12. **Toda consulta de "só esses mudaram" precisa de um controle**: no lab, os Teste Nexus 4 a 10 com o *Notes* vazio.

---

Ver também: [README principal](../../README.md) (Fases 2 a 6 e problemas 3 a 5) · [Guia do ODM M365](../odm-m365/README.md)
