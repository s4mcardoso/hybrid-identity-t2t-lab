#Requires -Version 5.1
<#
.SYNOPSIS
    ODM Lab Toolkit: ferramentas do laboratório de migração tenant-to-tenant com o Quest On Demand Migration.

.DESCRIPTION
    Um menu único para preparar, popular, diagnosticar e validar os tenants do laboratório:

      DIAGNÓSTICO
        [1]  Diagnóstico do tenant       licenças, usuários, admins, sync do AD, Power Platform, apps da Quest
      POWER PLATFORM
        [2]  Preparar                    service principal, conta de serviço, licença e roles
        [3]  Consentimentos opcionais    PowerApps.Apps.Update (origem) e UserManagement.Users.Apply (destino)
        [4]  Verificar                   tudo o que o ODM precisa, com resumo Origem x Destino (só leitura)
        [5]  Ambientes                   tipo, Dataverse e alertas para a migração (só leitura)
        [6]  Diagnóstico BAP             metadados que a BAP devolve para um ambiente, com JSON (só leitura)
      POPULAR O LAB
        [7]  Usuários de teste           criar e remover em lote (cloud-only)
        [8]  Grupos e Teams do piloto    Team (canais padrão e privado), grupo M365 e SG
        [12] Objetos do Exchange         lista, grupo com e-mail, contato, caixa compartilhada e sala
      SENHAS
        [9]  Nuvem                       todas as contas de nuvem, com nível de risco e alerta
        [10] AD local                    rodar no controlador de domínio
      VALIDAR A MIGRAÇÃO
        [11] Kit de validação            conteúdo conhecido, OneDrive e relatório HTML
      LAB (VMWARE)
        [13] VMs do lab                  ligar, reiniciar e desligar as VMs na ordem certa (DCs primeiro)
      AD PELO HOST (via VMware Tools, sem rede nem WinRM)
        [14] Grupos de teste no AD       cria e lista grupos LAB-* no DC da floresta escolhida
        [15] Sincronizar Entra Connect   ciclo Delta nos SRV-ADC e resultado dos conectores

    Regras que valem para todas as opções:
      - Todo login confere se caiu no tenant certo antes de qualquer mudança.
      - Modo simulação ([S] no menu ou -Simular): lê o tenant e mostra o que faria, sem alterar nada.
      - Tudo que muda o tenant pede confirmação. Senhas são pedidas na hora e não ficam gravadas.
      - Cada execução grava um log em .\logs.

    Arquivo único: tudo (inclusive o kit de validação) está neste script.

    USE SÓ EM TENANT DE LABORATÓRIO OU COM APROVAÇÃO DO CLIENTE.

.PARAMETER Origem
    Domínio inicial (.onmicrosoft.com) do tenant de origem.

.PARAMETER Destino
    Domínio inicial (.onmicrosoft.com) do tenant de destino.

.PARAMETER ContaServico
    Prefixo da conta delegada que o ODM usa só na migração de Power Platform
    (padrão: svc-odm-pp). O toolkit completa com o domínio de cada tenant.
    As outras migrações (caixas, OneDrive, Teams, grupos) usam o consentimento
    de admin e não dependem dessa conta.

.PARAMETER Simular
    Começa em modo simulação.

.EXAMPLE
    .\odm-lab-toolkit.ps1

.EXAMPLE
    .\odm-lab-toolkit.ps1 -Simular

.EXAMPLE
    .\odm-lab-toolkit.ps1 -Origem contoso.onmicrosoft.com -Destino fabrikam.onmicrosoft.com
#>
[CmdletBinding()]
param(
    [string]   $Origem        = "__ORIGEM__",
    [string]   $Destino       = "__DESTINO__",
    [string]   $ContaServico  = "svc-odm-pp",
    [string]   $UsageLocation = "BR",
    [string[]] $Membros       = @("teste.nexus1", "teste.nexus2", "teste.nexus3"),
    [string]   $NomeTeam      = "Projeto Nexus",
    [string]   $NomeM365      = "Projeto Nexus - Grupo",
    [string]   $NomeSG        = "SG-Projeto-Nexus",
    [switch]   $Simular
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
try { $Host.UI.RawUI.WindowTitle = "ODM Lab Toolkit" } catch { }

# ================================================================== configuração
$script:Origem        = $Origem
$script:Destino       = $Destino
$script:ContaServico  = $ContaServico
$script:UsageLocation = $UsageLocation
$script:Membros       = $Membros
$script:NomeTeam      = $NomeTeam
$script:NomeM365      = $NomeM365
$script:NomeSG        = $NomeSG
$script:Simular       = [bool]$Simular
$script:Raiz          = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }


# ##################################################################################
#  FUNÇÕES COMUNS
#  Funções compartilhadas pelo ODM Lab Toolkit:
#  - visual (títulos, etapas, mensagens coloridas)
#  - perguntas e confirmações
#  - Microsoft Graph com novas tentativas
#  - conexão que confere o tenant antes de qualquer mudança
#  - modo simulação (lê o tenant, não altera nada)
#  - escolha de tenant, licenças, administradores e senhas
# ##################################################################################

# ================================================================== constantes
$script:LARG = 70
$script:ROLE_GLOBAL_ADMIN      = "62e90394-69f5-4237-9190-012177145e10"
$script:ROLE_PRIV_ROLE_ADMIN   = "e8611ab8-c189-46e8-94e1-60213ab1f814"
$script:ROLE_POWER_PLAT_ADMIN  = "11648597-926c-4cf3-9c36-bcebb0ba8dcc"
$script:APP_POWER_PLATFORM_API = "8578e004-a5c6-46e7-913e-12f58912df43"

# ================================================================== visual
function Linha([string]$c = "-", [string]$cor = "DarkGray") {
    Write-Host ("  " + ($c * $script:LARG)) -ForegroundColor $cor
}
function Titulo([string]$t, [string]$sub = "") {
    # cada opção começa com a tela limpa (o histórico completo fica no log em .\logs)
    Clear-Host
    Write-Host ""
    Linha "=" "DarkCyan"
    Write-Host "   $t" -ForegroundColor White
    if ($sub) { Write-Host "   $sub" -ForegroundColor Gray }
    if ($script:Simular) { Write-Host "   >>> MODO SIMULAÇÃO: lê o tenant, mas não altera nada <<<" -ForegroundColor Magenta }
    Linha "=" "DarkCyan"
}
function Etapa([string]$t) {
    Write-Host ""
    Write-Host ("  " + $t.ToUpper()) -ForegroundColor Cyan
    Linha
}
function Ok([string]$t)    { Write-Host "   [ OK ] $t" -ForegroundColor Green }
function Info([string]$t)  { Write-Host "   [ .. ] $t" -ForegroundColor Gray }
function Aviso([string]$t) { Write-Host "   [ !! ] $t" -ForegroundColor Yellow }
function Falha([string]$t) { Write-Host "   [ XX ] $t" -ForegroundColor Red }
function Sim([string]$t)   { Write-Host "   [SIM ] $t" -ForegroundColor Magenta }
function Campo([string]$rotulo, [string]$valor, [string]$cor = "White") {
    Write-Host ("   {0,-18}" -f $rotulo) -ForegroundColor DarkGray -NoNewline
    Write-Host $valor -ForegroundColor $cor
}
function Tabela($objetos, [string[]]$Colunas) {
    if (-not @($objetos).Count) { Info "(nada para mostrar)"; return }
    if ($Colunas) { $objetos | Format-Table $Colunas -AutoSize -Wrap | Out-Host }
    else { $objetos | Format-Table -AutoSize -Wrap | Out-Host }
}

# ================================================================== perguntas
function Pergunta([string]$t) {
    Write-Host ""
    Write-Host "   $t " -ForegroundColor White -NoNewline
    return ([string](Read-Host)).Trim()
}
# S ou N; qualquer outra resposta pergunta de novo
function Confirmar([string]$t) {
    while ($true) {
        $r = Pergunta "$t (S/N):"
        if ($r -match '^[sS]') { return $true }
        if ($r -match '^[nN]') { return $false }
        Aviso "responda S ou N."
    }
}
# Opção de menu: repete até vir uma opção válida; 0 volta
function Ler-Opcao([string]$Prompt, [string[]]$Validas) {
    while ($true) {
        $r = Pergunta $Prompt
        if ($r -eq "0") { Encerrar "Voltando." }
        foreach ($v in $Validas) { if ($r -ieq $v) { return $v } }
        Aviso ("opção inválida. Escolha {0}, ou 0 para voltar." -f ($Validas -join ", "))
    }
}
# Confirmação digitada (ex.: CONFIRMO): repete se vier diferente; 0 volta
function Ler-Palavra([string]$Palavra, [string]$Motivo) {
    while ($true) {
        $r = Pergunta "$Motivo, digite $Palavra (ou 0 para voltar):"
        if ($r -ceq $Palavra) { return }
        if ($r -eq "0") { Encerrar "Cancelado antes de qualquer mudança." }
        Aviso "texto diferente de $Palavra (em maiúsculas). Tente de novo."
    }
}
# Interrompe a ação atual e volta ao menu (o launcher trata essa exceção como cancelamento)
function Encerrar([string]$motivo) {
    throw [System.OperationCanceledException]::new($motivo)
}
function Escolher-Lista($itens, [string]$Titulo, [switch]$Varios) {
    $modo = if ($Varios) { "Multiple" } else { "Single" }
    Info "uma janela vai abrir. Selecione$(if ($Varios) { ' (Ctrl + clique para vários)' }) e clique em OK."
    return @($itens | Out-GridView -Title $Titulo -OutputMode $modo)
}

# ================================================================== utilitários
function Url([string]$v) { return [uri]::EscapeDataString($v) }
function SN($v) { if ($null -eq $v) { "-" } elseif ($v) { "Sim" } else { "Não" } }
function ParaData($v) {
    if ($null -eq $v -or "$v" -eq "") { return $null }
    if ($v -is [datetime]) { if ($v.Kind -eq "Local") { return $v.ToUniversalTime() } return $v }
    $estilo = [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal
    try { return [datetime]::Parse([string]$v, [Globalization.CultureInfo]::InvariantCulture, $estilo) } catch { return $null }
}
function Dt($v) { $d = ParaData $v; if ($d) { return $d.ToLocalTime().ToString("dd/MM/yyyy HH:mm") } else { return "-" } }

function Garantir-Modulo([string]$Nome) {
    if (-not (Get-Module -ListAvailable -Name $Nome)) {
        Info "instalando o módulo $Nome (só na primeira vez)..."
        Install-Module $Nome -Scope CurrentUser -Force -AllowClobber -ErrorAction Stop
    }
    # -WarningAction: o módulo do Power Apps avisa sobre verbos fora do padrão; é só cosmético
    Import-Module $Nome -DisableNameChecking -WarningAction SilentlyContinue -ErrorAction Stop
}

# ================================================================== modo simulação
# Toda alteração passa por aqui. Em simulação, só descreve o que faria.
function Mudar([string]$Descricao, [scriptblock]$Acao) {
    if ($script:Simular) { Sim $Descricao; return $null }
    return (& $Acao)
}

# ================================================================== Microsoft Graph
function Graph {
    param(
        [string]$Metodo,
        [string]$Uri,
        $Corpo,
        [string]$Tipo = "application/json",
        [int]$Tentativas = 4,
        [hashtable]$Cabecalhos
    )
    for ($i = 1; $i -le $Tentativas; $i++) {
        try {
            $p = @{ Method = $Metodo; Uri = $Uri; ErrorAction = "Stop" }
            if ($Cabecalhos) { $p.Headers = $Cabecalhos }
            if ($null -ne $Corpo) {
                $p.Body = if ($Tipo -eq "application/json" -and $Corpo -isnot [string]) { $Corpo | ConvertTo-Json -Depth 10 } else { $Corpo }
                $p.ContentType = $Tipo
            }
            return Invoke-MgGraphRequest @p
        } catch {
            $m = $_.Exception.Message
            if ($i -lt $Tentativas -and $m -match '429|503|504|TooManyRequests|ServiceUnavailable|GatewayTimeout') {
                Info "Graph ocupado, nova tentativa em $(10 * $i) s ($i/$Tentativas)..."
                Start-Sleep -Seconds (10 * $i)
            } else { throw }
        }
    }
}
# Lista com paginação
function Todos([string]$Uri) {
    $itens = New-Object System.Collections.Generic.List[object]
    $prox = $Uri
    while ($prox) {
        $r = Graph GET $prox
        foreach ($x in @($r.value)) { if ($null -ne $x) { $itens.Add($x) } }
        $prox = $r.'@odata.nextLink'
    }
    return $itens.ToArray()
}
# GET que devolve $null quando o objeto não existe
function Obter([string]$Uri) {
    try { return (Graph GET $Uri -Tentativas 2) }
    catch {
        if ($_.Exception.Message -match '404|NotFound|Request_ResourceNotFound|does not exist') { return $null }
        throw
    }
}
function Eh-Conflito($erro) {
    return ([string]$erro.Exception.Message -match '409|Conflict|already in use|already exists|ObjectConflict|MultipleObjectsWithSameKeyValue')
}

# ================================================================== conexão
function Tentar-Login([string]$nome, [scriptblock]$acao) {
    while ($true) {
        try { & $acao; return }
        catch {
            Aviso "o login do $nome não foi concluído: $($_.Exception.Message)"
            Info "a janela de login às vezes abre atrás das outras: confira com Alt+Tab."
            if (-not (Confirmar "Tentar o login de novo?")) { throw }
        }
    }
}

# Conecta no Graph e CONFERE se o login caiu no tenant pedido.
# Lição do lab: os dois tenants Developer se chamam "Contoso" e o Windows (WAM)
# mostra todas as contas em cache; é fácil escolher a conta do tenant errado.
function Conectar-Tenant {
    param(
        [Parameter(Mandatory)][string]$Tenant,
        [string[]]$Escopos = @(),
        [string]$Papel = "ADMIN"
    )
    Garantir-Modulo "Microsoft.Graph.Authentication"
    $Escopos = @(@($Escopos) + "Organization.Read.All" | Select-Object -Unique)
    Disconnect-MgGraph -ErrorAction SilentlyContinue | Out-Null
    Info "login de $Papel do tenant $Tenant."
    Info "se a janela sugerir a conta de outro tenant, clique em 'Usar outra conta'."
    # -WarningAction: esconde o aviso amarelo do WAM; o toolkit já explica o login acima
    Tentar-Login "Microsoft Graph" { Connect-MgGraph -TenantId $Tenant -Scopes $Escopos -NoWelcome -ErrorAction Stop -WarningAction SilentlyContinue }

    $org = @((Graph GET "v1.0/organization?`$select=id,displayName,verifiedDomains,onPremisesSyncEnabled,onPremisesLastSyncDateTime").value)[0]
    $inicial = @($org.verifiedDomains | Where-Object { $_.isInitial })[0].name
    $conta = (Get-MgContext).Account
    Write-Host ""
    Campo "Organização" $org.displayName
    Campo "Tenant" $inicial
    Campo "Conta" $conta
    if ($inicial -ne $Tenant) {
        Disconnect-MgGraph -ErrorAction SilentlyContinue | Out-Null
        Encerrar "Login no tenant errado: esperado $Tenant, conectado em $inicial. Nada foi alterado."
    }
    return [pscustomobject]@{ Dominio = $inicial; Nome = $org.displayName; Id = $org.id; Conta = $conta; Org = $org }
}
function Desconectar {
    Disconnect-MgGraph -ErrorAction SilentlyContinue | Out-Null
}

# ID do tenant a partir do domínio, sem login (metadados públicos do Entra)
function TenantId-DoDominio([string]$Dominio) {
    $r = Invoke-RestMethod "https://login.microsoftonline.com/$Dominio/v2.0/.well-known/openid-configuration" -ErrorAction Stop
    return ($r.issuer -split '/')[3]
}

# ================================================================== tenants do lab
function Escolher-Tenants([switch]$Unico) {
    Write-Host ""
    Write-Host "   Em qual tenant?" -ForegroundColor White
    Write-Host "     [1]  Origem   " -ForegroundColor Cyan -NoNewline; Write-Host $script:Origem -ForegroundColor Gray
    Write-Host "     [2]  Destino  " -ForegroundColor Cyan -NoNewline; Write-Host $script:Destino -ForegroundColor Gray
    if (-not $Unico) { Write-Host "     [3]  Os dois  " -ForegroundColor Cyan -NoNewline; Write-Host "um de cada vez, com um login para cada" -ForegroundColor Gray }
    Write-Host "     [0]  Voltar" -ForegroundColor DarkGray
    $validas = if ($Unico) { @("1", "2") } else { @("1", "2", "3") }
    switch (Ler-Opcao "Opção:" $validas) {
        "1" { return @($script:Origem) }
        "2" { return @($script:Destino) }
        "3" { return @($script:Origem, $script:Destino) }
    }
}

# ================================================================== usuários, admins e licenças
function Listar-Usuarios {
    $sel = "id,displayName,userPrincipalName,userType,accountEnabled,onPremisesSyncEnabled,assignedLicenses,usageLocation"
    return (Todos "v1.0/users?`$select=$sel&`$top=999")
}
# id do objeto -> nomes das roles administrativas
function Ids-Admins {
    $h = @{}
    foreach ($r in (Todos "v1.0/directoryRoles")) {
        foreach ($m in (Todos "v1.0/directoryRoles/$($r.id)/members?`$select=id")) {
            if ($h.ContainsKey($m.id)) { $h[$m.id] = $h[$m.id] + ", " + $r.displayName } else { $h[$m.id] = $r.displayName }
        }
    }
    return $h
}
function Listar-Licencas {
    $l = foreach ($s in @((Graph GET "v1.0/subscribedSkus").value)) {
        if ($s.appliesTo -ne "User" -or $s.capabilityStatus -ne "Enabled") { continue }
        $total = [int]$s.prepaidUnits.enabled
        $uso = [int]$s.consumedUnits
        [pscustomobject]@{ Licenca = $s.skuPartNumber; Em_uso = $uso; Total = $total; Livres = ($total - $uso); SkuId = [string]$s.skuId }
    }
    return @($l | Sort-Object Livres -Descending)
}
function Nomes-Licencas($assigned, $licencas) {
    $mapa = @{}
    foreach ($l in @($licencas)) { $mapa[$l.SkuId] = $l.Licenca }
    return (@($assigned | ForEach-Object { $k = [string]$_.skuId; if ($mapa.ContainsKey($k)) { $mapa[$k] } else { $k } }) -join ", ")
}
function Escolher-Licenca([string]$Titulo) {
    $l = Listar-Licencas
    Tabela $l @("Licenca", "Em_uso", "Total", "Livres")
    return @(Escolher-Lista $l $Titulo)[0]
}
function Atribuir-Licenca([string]$UserId, [string]$SkuId) {
    Graph POST "v1.0/users/$UserId/assignLicense" @{ addLicenses = @(@{ skuId = $SkuId; disabledPlans = @() }); removeLicenses = @() } | Out-Null
}
function Remover-Licenca([string]$UserId, [string]$SkuId) {
    Graph POST "v1.0/users/$UserId/assignLicense" @{ addLicenses = @(); removeLicenses = @($SkuId) } | Out-Null
}

# ================================================================== senhas
function Ler-Senha([string]$Rotulo = "Nova senha") {
    while ($true) {
        $s1 = Read-Host "   $Rotulo" -AsSecureString
        $s2 = Read-Host "   Confirme a senha" -AsSecureString
        $p1 = [System.Net.NetworkCredential]::new("", $s1).Password
        $p2 = [System.Net.NetworkCredential]::new("", $s2).Password
        if ($p1 -cne $p2) { Aviso "as senhas não conferem, digite de novo."; continue }
        $cat = 0
        if ($p1 -cmatch '[a-z]') { $cat++ }
        if ($p1 -cmatch '[A-Z]') { $cat++ }
        if ($p1 -match '\d') { $cat++ }
        if ($p1 -match '[^a-zA-Z0-9]') { $cat++ }
        if ($p1.Length -lt 8 -or $cat -lt 3) {
            Aviso "a senha precisa de 8 ou mais caracteres e 3 destes 4 tipos: minúscula, maiúscula, número e símbolo."
            continue
        }
        return $p1
    }
}


# ##################################################################################
#  DIAGNÓSTICO
#  Raio X de um tenant do laboratório, só leitura:
#  sincronização do AD, licenças, usuários, administradores, Power Platform,
#  apps da Quest e sobras de execuções anteriores dos scripts.
# ##################################################################################

function Invoke-Diagnostico {
    Titulo "DIAGNÓSTICO DO TENANT" "Só leitura: nada é alterado"
    foreach ($t in (Escolher-Tenants)) { Diagnosticar-Tenant $t }
}

function Diagnosticar-Tenant([string]$Tenant) {
    Etapa "Conectar: $Tenant"
    $c = Conectar-Tenant $Tenant @("Directory.Read.All", "Application.Read.All", "RoleManagement.Read.Directory", "User.Read.All")
    $org = $c.Org

    # ---- sincronização do AD
    Etapa "Sincronização do AD (Entra Connect)"
    if ($org.onPremisesSyncEnabled) {
        $ultimo = ParaData $org.onPremisesLastSyncDateTime
        Ok "sincronização ativa"
        Campo "Último sync" (Dt $ultimo)
        if ($ultimo -and ((Get-Date).ToUniversalTime() - $ultimo).TotalHours -gt 3) {
            Aviso "último sync há mais de 3 horas. Confira o servidor do Entra Connect (VM ligada? agendador ativo?)."
        }
    } else {
        Info "sem sincronização do AD: o tenant só tem contas de nuvem."
    }

    # ---- licenças
    Etapa "Licenças"
    $licencas = Listar-Licencas
    Tabela $licencas @("Licenca", "Em_uso", "Total", "Livres")
    foreach ($l in @($licencas | Where-Object { $_.Livres -le 0 -and $_.Total -gt 0 })) {
        Aviso "$($l.Licenca) sem unidades livres. Para licenciar alguém novo, libere uma antes."
    }

    # ---- usuários
    Etapa "Usuários"
    $us = @(Listar-Usuarios)
    $membros = @($us | Where-Object { $_.userType -eq "Member" })
    $sync = @($membros | Where-Object { $_.onPremisesSyncEnabled })
    Campo "Membros" $membros.Count
    Campo "Sincronizados" ("{0} (vêm do AD pelo Entra Connect)" -f $sync.Count)
    Campo "Só de nuvem" ($membros.Count - $sync.Count)
    Campo "Convidados" (@($us | Where-Object { $_.userType -eq "Guest" }).Count)
    Campo "Sem licença" (@($membros | Where-Object { -not @($_.assignedLicenses).Count }).Count)
    Campo "Desabilitados" (@($membros | Where-Object { -not $_.accountEnabled }).Count)
    if ($sync.Count) {
        $amostra = (@($sync | Select-Object -First 10 | ForEach-Object { $_.userPrincipalName })) -join ", "
        if ($sync.Count -gt 10) { $amostra += ", ..." }
        Info ("sincronizados: " + $amostra)
    }

    # ---- administradores
    Etapa "Administradores globais"
    $ga = Obter "v1.0/directoryRoles(roleTemplateId='$($script:ROLE_GLOBAL_ADMIN)')"
    if ($ga) {
        foreach ($m in (Todos "v1.0/directoryRoles/$($ga.id)/members?`$select=displayName,userPrincipalName")) {
            Ok ("{0}  ({1})" -f $m.userPrincipalName, $m.displayName)
        }
    } else { Info "nenhum (a role não está ativa?)" }

    # ---- Power Platform
    Etapa "Power Platform e Quest ODM"
    Mostrar-Status (PP-Status $c)

    # ---- apps da Quest
    Etapa "Apps da Quest e permissões concedidas"
    $cons = @(Mostrar-ConsentsQuest $c)
    Write-Host ""
    Mostrar-Status $cons

    # ---- sobras
    Etapa "Sobras de execuções anteriores"
    $sobras = @(Todos ("v1.0/applications?`$filter=" + (Url "startswith(displayName,'Kit-Validacao-ODM')") + "&`$select=displayName,createdDateTime"))
    if ($sobras.Count) {
        foreach ($s in $sobras) { Aviso ("app temporário do kit ficou no tenant: {0} (criado em {1})" -f $s.displayName, (Dt $s.createdDateTime)) }
        Info "o kit de validação (opção [11]) oferece apagar na próxima execução, ou apague em Entra ID > App registrations."
    } else { Ok "nenhum app temporário esquecido" }

    Desconectar
}


# ##################################################################################
#  POWER PLATFORM
#  Prepara e confere um tenant para a migração de Power Platform com o Quest ODM:
#  - service principal "Power Platform API" (exigido pela Quest, nem todo tenant tem)
#  - conta de serviço delegada (padrão: svc-odm-pp), cloud-only
#  - licença (com opção de liberar uma de usuário de demonstração quando acabam)
#  - roles Power Platform Administrator e Privileged Role Administrator
#  - lista de ambientes com tipo, Dataverse e alertas para a migração
#
#  O que continua manual (não há API simples e segura para isso):
#  - primeiro login da conta, MFA e consentimento "Migration - Power Platform" no On Demand
#  - security role System Administrator da conta dentro de cada ambiente (Dataverse)
# ##################################################################################

# ================================================================== status (só leitura)
function PP-Status($c) {
    $linhas = New-Object System.Collections.Generic.List[object]
    $add = {
        param($item, $estado, $detalhe)
        [void]$linhas.Add([pscustomobject]@{ Item = $item; Status = $estado; Detalhe = $detalhe })
    }
    $licencas = Listar-Licencas

    $sp = Obter "v1.0/servicePrincipals(appId='$($script:APP_POWER_PLATFORM_API)')?`$select=id,displayName"
    if ($sp) { & $add "Service principal Power Platform API" "OK" "presente" }
    else     { & $add "Service principal Power Platform API" "FALTA" "use a opção Preparar" }

    $upn = "$($script:ContaServico)@$($c.Dominio)"
    $u = Obter "v1.0/users/$($upn)?`$select=id,accountEnabled,usageLocation,assignedLicenses,onPremisesSyncEnabled"
    if (-not $u) {
        & $add "Conta de serviço" "FALTA" "$upn não existe"
    } else {
        & $add "Conta de serviço" "OK" $upn
        & $add "Conta habilitada" $(if ($u.accountEnabled) { "OK" } else { "FALTA" }) (SN $u.accountEnabled)
        & $add "Conta só de nuvem" $(if ($u.onPremisesSyncEnabled) { "ATENÇÃO" } else { "OK" }) $(if ($u.onPremisesSyncEnabled) { "sincronizada do AD: prefira cloud-only" } else { "cloud-only" })
        & $add "Usage location" $(if ($u.usageLocation) { "OK" } else { "FALTA" }) $(if ($u.usageLocation) { $u.usageLocation } else { "vazio: a licença não pode ser atribuída" })
        $nomes = Nomes-Licencas $u.assignedLicenses $licencas
        & $add "Licença" $(if ($nomes) { "OK" } else { "FALTA" }) $(if ($nomes) { $nomes } else { "sem licença" })
        $roles = @(Todos ("v1.0/roleManagement/directory/roleAssignments?`$filter=" + (Url "principalId eq '$($u.id)'"))) | ForEach-Object { $_.roleDefinitionId }
        & $add "Role Power Platform Administrator" $(if ($roles -contains $script:ROLE_POWER_PLAT_ADMIN) { "OK" } else { "FALTA" }) "-"
        & $add "Role Privileged Role Administrator" $(if ($roles -contains $script:ROLE_PRIV_ROLE_ADMIN) { "OK" } else { "FALTA" }) "-"
    }

    $quest = @(Todos ("v1.0/servicePrincipals?`$filter=" + (Url "startswith(displayName,'Quest')") + "&`$select=displayName,appId"))
    $ppQuest = @($quest | Where-Object { $_.displayName -match 'Power Platform|Power Apps' })
    if ($ppQuest.Count) { & $add "App da Quest para Power Platform" "OK" ((@($ppQuest | ForEach-Object { $_.displayName })) -join "; ") }
    else { & $add "App da Quest para Power Platform" "FALTA" "consentimento Migration - Power Platform ainda não concedido neste tenant" }

    return $linhas.ToArray()
}
# ------------------------------------------------------------------ consentimentos da Quest
# App da Quest usado nos consentimentos opcionais (User Guide, Power Platform Setup)
$script:APP_QUEST_POWERAPPS = "4078503c-d803-4056-8ee8-bf93f1b66fc6"

# Lê todos os apps da Quest do tenant com as permissões delegadas e de aplicação
function Ler-ConsentsQuest {
    $quest = @(Todos ("v1.0/servicePrincipals?`$filter=" + (Url "startswith(displayName,'Quest')") + "&`$select=id,displayName,appId"))
    $nomes = @{}
    $nomeRecurso = {
        param($id)
        if (-not $nomes.ContainsKey("r$id")) {
            $r = Obter "v1.0/servicePrincipals/$($id)?`$select=displayName,appRoles"
            $nomes["r$id"] = $r
        }
        $nomes["r$id"]
    }
    $nomeConta = {
        param($id)
        if (-not $id) { return "todos os usuários (consentimento de admin)" }
        if (-not $nomes.ContainsKey("u$id")) {
            $u = Obter "v1.0/users/$($id)?`$select=userPrincipalName"
            $nomes["u$id"] = $(if ($u) { $u.userPrincipalName } else { $id })
        }
        $nomes["u$id"]
    }
    $apps = New-Object System.Collections.Generic.List[object]
    $planas = New-Object System.Collections.Generic.List[object]
    foreach ($q in ($quest | Sort-Object { [string]$_.displayName })) {
        $del = @(); $apl = @()
        foreach ($g in @(Todos ("v1.0/oauth2PermissionGrants?`$filter=" + (Url "clientId eq '$($q.id)'")))) {
            $r = & $nomeRecurso $g.resourceId
            $rec = $(if ($r) { [string]$r.displayName } else { [string]$g.resourceId })
            $conta = & $nomeConta $g.principalId
            $esc = @(([string]$g.scope).Trim() -split '\s+' | Where-Object { $_ })
            $del += [pscustomobject]@{ Recurso = $rec; Escopos = $esc; Conta = $conta }
            foreach ($e in $esc) { [void]$planas.Add([pscustomobject]@{ App = [string]$q.displayName; Escopo = $e; Conta = $conta }) }
        }
        $roles = @(Todos "v1.0/servicePrincipals/$($q.id)/appRoleAssignments")
        foreach ($grupo in ($roles | Group-Object { [string]$_.resourceId })) {
            $r = & $nomeRecurso $grupo.Name
            $mapa = @{}
            if ($r) { foreach ($ar in @($r.appRoles)) { $mapa[[string]$ar.id] = $ar.value } }
            $vals = @($grupo.Group | ForEach-Object { $k = [string]$_.appRoleId; if ($mapa.ContainsKey($k)) { $mapa[$k] } else { $k } })
            $apl += [pscustomobject]@{ Recurso = $(if ($r) { [string]$r.displayName } else { $grupo.Name }); Valores = $vals }
        }
        [void]$apps.Add([pscustomobject]@{ Nome = [string]$q.displayName; Delegadas = $del; Aplicacao = $apl })
    }
    return [pscustomobject]@{ Apps = $apps.ToArray(); Delegadas = $planas.ToArray() }
}

function Lado-Tenant([string]$Dominio) {
    if ($Dominio -ieq $script:Origem) { return "Origem" }
    if ($Dominio -ieq $script:Destino) { return "Destino" }
    return "Outro"
}

# Conferências do Power Platform a partir dos consentimentos lidos
function Checagens-ConsentPP($c, $dados) {
    $linhas = New-Object System.Collections.Generic.List[object]
    $lado = Lado-Tenant $c.Dominio
    $svc = "$($script:ContaServico)@$($c.Dominio)"
    $pp = @($dados.Delegadas | Where-Object { $_.App -match 'Power Platform|Power Apps' })
    if (-not $pp.Count) {
        [void]$linhas.Add([pscustomobject]@{ Item = "Consentimento Power Platform"; Status = "FALTA"; Detalhe = "não concedido" })
    } elseif ($pp | Where-Object { $_.Conta -ieq $svc }) {
        [void]$linhas.Add([pscustomobject]@{ Item = "Consentimento Power Platform"; Status = "OK"; Detalhe = "concedido por $svc" })
    } else {
        [void]$linhas.Add([pscustomobject]@{ Item = "Consentimento Power Platform"; Status = "ATENÇÃO"; Detalhe = ("concedido por {0}, não pela conta de serviço" -f ((@($pp | ForEach-Object { $_.Conta }) | Select-Object -Unique) -join ", ")) })
    }
    foreach ($chk in @(
        @{ Nome = "PowerApps.Apps.Update";      Lado = "Origem";  Para = "remediação automática" },
        @{ Nome = "UserManagement.Users.Apply"; Lado = "Destino"; Para = "criar usuários no Dataverse do destino" }
    )) {
        $achou = @($dados.Delegadas | Where-Object { $_.Escopo -ieq $chk.Nome })
        if ($lado -ne "Outro" -and $lado -ne $chk.Lado) {
            $st = $(if ($achou.Count) { "OK" } else { "N/A" })
            [void]$linhas.Add([pscustomobject]@{ Item = $chk.Nome; Status = $st; Detalhe = "só é usado no tenant de $($chk.Lado.ToLower())" })
        } elseif ($achou.Count) {
            [void]$linhas.Add([pscustomobject]@{ Item = $chk.Nome; Status = "OK"; Detalhe = ("concedido por {0}" -f ((@($achou | ForEach-Object { $_.Conta }) | Select-Object -Unique) -join ", ")) })
        } else {
            [void]$linhas.Add([pscustomobject]@{ Item = $chk.Nome; Status = "FALTA"; Detalhe = $chk.Para })
        }
    }
    return $linhas.ToArray()
}

# Mostra os apps da Quest (detalhe só nos de Power Platform) e devolve as conferências
function Mostrar-ConsentsQuest($c, [switch]$Completo) {
    $dados = Ler-ConsentsQuest
    if (-not @($dados.Apps).Count) {
        Aviso "nenhum app da Quest neste tenant: nenhum consentimento do ODM foi concedido."
    }
    $outros = @()
    foreach ($a in $dados.Apps) {
        if (-not $Completo -and $a.Nome -notmatch 'Power Platform|Power Apps') { $outros += $a.Nome; continue }
        Write-Host ""
        Write-Host ("   {0}" -f $a.Nome) -ForegroundColor White
        foreach ($d in $a.Delegadas) {
            Write-Host ("     delegada  {0,-34} " -f $d.Recurso) -ForegroundColor Cyan -NoNewline
            Write-Host ($d.Escopos -join ", ") -ForegroundColor Gray
            Write-Host ("               concedida por: {0}" -f $d.Conta) -ForegroundColor DarkGray
        }
        foreach ($x in $a.Aplicacao) {
            Write-Host ("     aplicação {0,-34} " -f $x.Recurso) -ForegroundColor Magenta -NoNewline
            Write-Host ($x.Valores -join ", ") -ForegroundColor Gray
        }
        if (-not @($a.Delegadas).Count -and -not @($a.Aplicacao).Count) { Info "     nenhuma permissão encontrada" }
    }
    if ($outros.Count) {
        Write-Host ""
        Write-Host ("   Outros apps da Quest ({0}): " -f $outros.Count) -ForegroundColor DarkGray -NoNewline
        Write-Host ((($outros | ForEach-Object { $_ -replace '^Quest( On Demand)? - (Migration - )?', '' })) -join " · ") -ForegroundColor DarkGray
    }
    return (Checagens-ConsentPP $c $dados)
}

# ------------------------------------------------------------------ resumo final
function Acao-Pendencia([string]$Item) {
    switch -Wildcard ($Item) {
        "Service principal*"           { return "opção [2] Preparar" }
        "Conta só de nuvem"            { return "use uma conta criada só na nuvem (a opção [2] cria)" }
        "Conta*"                       { return "opção [2] Preparar" }
        "Usage location"               { return "opção [2] Preparar" }
        "Licença"                      { return "opção [2] Preparar (oferece liberar uma licença se faltar)" }
        "Role*"                        { return "opção [2] Preparar" }
        "App da Quest*"                { return "On Demand > Tenants > Edit Consents > Power Platform > Grant, entrando com a conta de serviço" }
        "Consentimento Power Platform" { return "On Demand > Tenants > Edit Consents > Power Platform > Re-Grant, entrando com a conta de serviço" }
        "PowerApps.Apps.Update"        { return "opção [3] Consentimentos opcionais" }
        "UserManagement.Users.Apply"   { return "opção [3] Consentimentos opcionais" }
        default                        { return "" }
    }
}

function Mostrar-ResumoPP($resultados) {
    $tenants = @($resultados.Keys)
    if (-not $tenants.Count) { return }
    $itens = New-Object System.Collections.Generic.List[string]
    foreach ($t in $tenants) { foreach ($l in @($resultados[$t])) { if (-not $itens.Contains($l.Item)) { [void]$itens.Add($l.Item) } } }

    Write-Host ""
    Write-Host ""
    Linha "=" "DarkCyan"
    Write-Host "   RESUMO  ·  POWER PLATFORM PRONTO PARA O ODM?" -ForegroundColor White
    Linha "=" "DarkCyan"
    Write-Host ("   {0,-40}" -f "") -NoNewline
    foreach ($t in $tenants) { Write-Host ("{0,-12}" -f (Lado-Tenant $t).ToUpper()) -ForegroundColor DarkCyan -NoNewline }
    Write-Host ""
    foreach ($i in $itens) {
        Write-Host ("   {0,-40}" -f $i) -ForegroundColor Gray -NoNewline
        foreach ($t in $tenants) {
            $l = @($resultados[$t] | Where-Object { $_.Item -eq $i })[0]
            $st = $(if ($l) { [string]$l.Status } else { "--" })
            $cor = switch ($st) { "OK" { "Green" } "FALTA" { "Red" } "ATENÇÃO" { "Yellow" } default { "DarkGray" } }
            Write-Host ("{0,-12}" -f $st) -ForegroundColor $cor -NoNewline
        }
        Write-Host ""
    }
    Linha

    $pend = @()
    foreach ($t in $tenants) {
        foreach ($l in @($resultados[$t] | Where-Object { $_.Status -in "FALTA", "ATENÇÃO" })) {
            $pend += [pscustomobject]@{ Lado = (Lado-Tenant $t); Item = $l.Item; Status = $l.Status; Detalhe = $l.Detalhe; Acao = (Acao-Pendencia $l.Item) }
        }
    }
    if (-not $pend.Count) {
        Write-Host ""
        Write-Host "   TUDO PRONTO" -ForegroundColor Green
        Write-Host "   Pode seguir para o Passo 5: Configure Project e Connect to Power Platform no ODM." -ForegroundColor Green
    } else {
        $nF = @($pend | Where-Object { $_.Status -eq "FALTA" }).Count
        $nA = $pend.Count - $nF
        Write-Host ""
        Write-Host ("   FALTA RESOLVER: {0} item(ns){1}" -f $nF, $(if ($nA) { " e $nA aviso(s)" } else { "" })) -ForegroundColor Yellow
        foreach ($p in $pend) {
            $cor = $(if ($p.Status -eq "FALTA") { "Red" } else { "Yellow" })
            Write-Host ("   [{0}] " -f $p.Lado) -ForegroundColor $cor -NoNewline
            Write-Host ("{0}: {1}" -f $p.Item, $p.Detalhe) -ForegroundColor White
            if ($p.Acao) { Write-Host ("            > {0}" -f $p.Acao) -ForegroundColor DarkCyan }
        }
    }
    Linha "=" "DarkCyan"
}

# ------------------------------------------------------------------ consentimentos opcionais
function Url-Consent([string]$TenantId, [string]$Escopo, [string]$Conta) {
    return ("https://login.microsoftonline.com/{0}/oauth2/v2.0/authorize?client_id={1}&response_type=code&prompt=consent&scope={2}&login_hint={3}" -f `
        $TenantId, $script:APP_QUEST_POWERAPPS, (Url $Escopo), (Url $Conta))
}

# Confere, com login de admin (só leitura), quais consentimentos opcionais já existem.
# Devolve um hashtable "Chave" -> @{ Ok = $true/$false; Conta = quem concedeu }
function Conferir-Opcionais($itens) {
    $estado = @{}
    foreach ($t in @($itens | ForEach-Object { $_.Tenant } | Select-Object -Unique)) {
        Etapa "Conferindo em $t"
        $c = Conectar-Tenant $t @("Directory.Read.All", "Application.Read.All")
        $dados = Ler-ConsentsQuest
        foreach ($i in @($itens | Where-Object { $_.Tenant -eq $t })) {
            $achou = @($dados.Delegadas | Where-Object { $_.Escopo -ieq $i.Nome })
            $estado[$i.Chave] = [pscustomobject]@{
                Ok    = [bool]$achou.Count
                Conta = ((@($achou | ForEach-Object { $_.Conta }) | Select-Object -Unique) -join ", ")
            }
            if ($achou.Count) { Ok ("{0}: já concedido por {1}" -f $i.Nome, $estado[$i.Chave].Conta) }
            else { Aviso ("{0}: ainda não concedido" -f $i.Nome) }
        }
        Desconectar
    }
    return $estado
}

function Conceder-Opcional($i) {
    $lado = Lado-Tenant $i.Tenant
    Etapa ("{0}  ·  {1}" -f $i.Nome, $lado)
    $tid = TenantId-DoDominio $i.Tenant
    $conta = "$($script:ContaServico)@$($i.Tenant)"
    $url = Url-Consent $tid $i.Escopo $conta
    Campo "Tenant" ("{0} ({1})" -f $i.Tenant, $tid)
    Campo "Entrar com" $conta "Yellow"
    Campo "Serve para" $i.Para
    if ($script:Simular) { Sim "copiaria o link de consentimento e esperaria você aceitar"; return }
    Write-Host ""
    try { Set-Clipboard -Value $url; Ok "link copiado para a área de transferência" } catch { Aviso "não consegui copiar; selecione e copie o link abaixo" }
    Write-Host ""
    Write-Host "   $url" -ForegroundColor DarkCyan
    Write-Host ""
    Info "1. Abra uma janela PRIVATIVA (Ctrl + Shift + P no Zen/Firefox, Ctrl + Shift + N no Edge/Chrome)."
    Info "2. Cole o link (Ctrl + V) e Enter. O login já vem sugerido com a conta acima; se não vier, use essa."
    Info "3. Clique em Aceitar. A página seguinte pode dar erro ou ficar em branco: é normal, o consentimento já foi gravado."
    Info "4. Feche a janela privativa antes do próximo, para não misturar as contas."
    Pergunta "Enter quando tiver aceitado" | Out-Null
}

function Invoke-PPConsents {
    Titulo "POWER PLATFORM · CONSENTIMENTOS OPCIONAIS" "Permissões extras do app da Quest, concedidas pela conta de serviço"
    Write-Host ""
    Write-Host "   O consentimento principal (Migration - Power Platform) é dado no On Demand, em Edit Consents." -ForegroundColor Gray
    Write-Host "   Estes ficam fora daquela tela: o User Guide da Quest manda abrir um link de autorização" -ForegroundColor Gray
    Write-Host "   da Microsoft e aceitar com a conta de serviço. O toolkit confere o que já existe, monta o" -ForegroundColor Gray
    Write-Host "   link do que falta e confere de novo no final." -ForegroundColor Gray

    $cat = @(
        [pscustomobject]@{ Chave = "1"; Nome = "PowerApps.Apps.Update"; Tenant = $script:Origem; Escopo = "https://api.powerplatform.com/PowerApps.Apps.Update"
                           Curto = "remediação automática (completa soluções na origem)"; Para = "a remediação adicionar componentes que faltam nas soluções da origem"; Recomendado = $true }
        [pscustomobject]@{ Chave = "2"; Nome = "UserManagement.Users.Apply"; Tenant = $script:Destino; Escopo = "https://api.powerplatform.com/UserManagement.Users.Apply"
                           Curto = "cria no Dataverse os usuários que recebem permissões"; Para = "o ODM criar no Dataverse do destino os usuários de co-owners e compartilhamentos"; Recomendado = $true }
        [pscustomobject]@{ Chave = "4"; Nome = "user_impersonation"; Tenant = $script:Origem; Escopo = "https://storage.azure.com/user_impersonation"
                           Curto = "só para pacotes de solução no Azure Blob"; Para = "ler pacotes de solução guardados no Azure Blob Storage"; Recomendado = $false }
    )

    # 1. o que já está concedido
    $estado = @{}
    Write-Host ""
    if (-not $script:Simular -and (Confirmar "Conferir antes o que já está concedido? (login de ADMIN de cada tenant, só leitura; recomendado)")) {
        $estado = Conferir-Opcionais $cat
    }
    $rotulo = {
        param($i)
        if (-not $estado.ContainsKey($i.Chave)) { return @("?", "DarkGray") }
        if ($estado[$i.Chave].Ok) { return @("JÁ CONCEDIDO", "Green") }
        return @("FALTA", "Red")
    }

    # 2. menu com o estado de cada um
    $faltam = @($cat | Where-Object { $_.Recomendado -and -not ($estado.ContainsKey($_.Chave) -and $estado[$_.Chave].Ok) })
    while ($true) {
        Write-Host ""
        $linhaItem = {
            param($i)
            $r = & $rotulo $i
            $corNome = $(if ($i.Recomendado) { "Cyan" } else { "DarkGray" })
            Write-Host ("     [{0}]  {1,-28} " -f $i.Chave, $i.Nome) -ForegroundColor $corNome -NoNewline
            Write-Host ("{0,-8} " -f (Lado-Tenant $i.Tenant).ToUpper()) -ForegroundColor DarkCyan -NoNewline
            Write-Host ("{0,-14} " -f $r[0]) -ForegroundColor $r[1] -NoNewline
            Write-Host $i.Curto -ForegroundColor Gray
        }
        foreach ($i in @($cat | Where-Object { $_.Recomendado })) { & $linhaItem $i }
        $txt3 = $(if ($estado.Count) { "Só o que falta ({0})" -f $faltam.Count } else { "Os dois acima" })
        Write-Host ("     [3]  {0,-28} " -f $txt3) -ForegroundColor Green -NoNewline
        Write-Host "recomendado" -ForegroundColor Gray
        foreach ($i in @($cat | Where-Object { -not $_.Recomendado })) { & $linhaItem $i }
        Write-Host "     [0]  Voltar" -ForegroundColor DarkGray

        $op = Ler-Opcao "Opção:" @("1", "2", "3", "4")
        if ($op -eq "3") {
            $fila = $(if ($estado.Count) { $faltam } else { @($cat | Where-Object { $_.Recomendado }) })
            if (-not $fila.Count) {
                Write-Host ""
                Ok "nada a fazer: os consentimentos recomendados já estão concedidos."
                Info "conceder de novo só é necessário se a senha da conta de serviço daquele tenant mudou."
                return
            }
        } else {
            $i = @($cat | Where-Object { $_.Chave -eq $op })[0]
            if ($estado.ContainsKey($i.Chave) -and $estado[$i.Chave].Ok) {
                Aviso ("{0} já foi concedido por {1}." -f $i.Nome, $estado[$i.Chave].Conta)
                Info "conceder de novo só é necessário se a senha da conta de serviço desse tenant mudou."
                if (-not (Confirmar "Conceder de novo mesmo assim?")) { continue }
            }
            $fila = @($i)
        }
        break
    }

    # 3. conceder e conferir
    foreach ($i in $fila) { Conceder-Opcional $i }
    if ($script:Simular) { return }
    Write-Host ""
    if (Confirmar "Conferir agora se ficou gravado? (login de ADMIN, só leitura)") {
        $final = Conferir-Opcionais $fila
        if (@($fila | Where-Object { -not $final[$_.Chave].Ok }).Count) {
            Info "se algum ainda não aparece, espere 1 ou 2 minutos e use a opção [4] Verificar."
        }
    }
}

function Mostrar-Status($linhas) {
    Write-Host ""
    foreach ($l in @($linhas)) {
        $cor = switch ($l.Status) { "OK" { "Green" } "FALTA" { "Red" } "ATENÇÃO" { "Yellow" } default { "Gray" } }
        Write-Host ("   {0,-9}" -f $l.Status) -ForegroundColor $cor -NoNewline
        Write-Host ("{0,-40}" -f $l.Item) -ForegroundColor White -NoNewline
        Write-Host $l.Detalhe -ForegroundColor DarkGray
    }
}

# ================================================================== verificar
function Invoke-PPVerificar {
    Titulo "POWER PLATFORM · VERIFICAR" "Só leitura: confere o que o ODM precisa em cada tenant"
    $resultados = [ordered]@{}
    try {
        foreach ($t in (Escolher-Tenants)) {
            Etapa "Tenant $t"
            $c = Conectar-Tenant $t @("Directory.Read.All", "Application.Read.All", "RoleManagement.Read.Directory", "User.Read.All")
            $linhas = @(PP-Status $c)
            Mostrar-Status $linhas
            Etapa "Consentimentos da Quest em $t"
            $cons = @(Mostrar-ConsentsQuest $c)
            Write-Host ""
            Mostrar-Status $cons
            $resultados[$c.Dominio] = @($linhas) + @($cons)
            Desconectar
        }
    } finally {
        Mostrar-ResumoPP $resultados
    }
}

# ================================================================== preparar
function Invoke-PPPreparar {
    Titulo "POWER PLATFORM · PREPARAR" "Service principal, conta de serviço, licença e roles"
    $tenants = Escolher-Tenants
    foreach ($t in $tenants) { PP-PrepararTenant $t }
    Proximos-PassosPP
}

function PP-PrepararTenant([string]$Tenant) {
    Etapa "1/5  Conectar: $Tenant"
    $c = Conectar-Tenant $Tenant @("Application.ReadWrite.All", "User.ReadWrite.All", "RoleManagement.ReadWrite.Directory", "Directory.Read.All")
    $upn = "$($script:ContaServico)@$($c.Dominio)"
    Campo "Conta de serviço" $upn
    if (-not (Confirmar "Preparar o Power Platform neste tenant?")) { Encerrar "Cancelado antes de qualquer mudança." }

    # ---- 2. service principal
    Etapa "2/5  Service principal 'Power Platform API'"
    $sp = Obter "v1.0/servicePrincipals(appId='$($script:APP_POWER_PLATFORM_API)')?`$select=id,displayName"
    if ($sp) {
        Ok "já existe ($($sp.displayName))"
    } else {
        try {
            Mudar "criaria o service principal 'Power Platform API'" {
                Graph POST "v1.0/servicePrincipals" @{ appId = $script:APP_POWER_PLATFORM_API } | Out-Null
            } | Out-Null
            if (-not $script:Simular) { Ok "criado" }
        } catch {
            if (Eh-Conflito $_) { Ok "já existe (o Graph respondeu 409 Conflict)" } else { throw }
        }
    }

    # ---- 3. conta
    Etapa "3/5  Conta de serviço"
    $u = Obter "v1.0/users/$($upn)?`$select=id,displayName,accountEnabled,usageLocation,assignedLicenses,onPremisesSyncEnabled"
    if ($u) {
        Ok "já existe"
        if ($u.onPremisesSyncEnabled) { Aviso "a conta é sincronizada do AD. Para conta de serviço, o padrão é cloud-only." }
        if (-not $u.accountEnabled) {
            if (Confirmar "A conta está desabilitada. Habilitar?") {
                Mudar "habilitaria a conta" { Graph PATCH "v1.0/users/$($u.id)" @{ accountEnabled = $true } | Out-Null } | Out-Null
                if (-not $script:Simular) { Ok "conta habilitada" }
            }
        }
        if (-not $u.usageLocation) {
            Mudar "definiria o usage location $($script:UsageLocation)" { Graph PATCH "v1.0/users/$($u.id)" @{ usageLocation = $script:UsageLocation } | Out-Null } | Out-Null
            if (-not $script:Simular) { Ok "usage location definido: $($script:UsageLocation)" }
        }
    } else {
        Info "a conta não existe e será criada (cloud-only, usage location $($script:UsageLocation))."
        $senha = $null
        if (-not $script:Simular) {
            Info "defina a senha agora e guarde num cofre. Trocar depois do consentimento obriga a reconceder no ODM."
            $senha = Ler-Senha "Senha da conta de serviço"
        }
        $u = Mudar "criaria a conta $upn" {
            Graph POST "v1.0/users" @{
                accountEnabled    = $true
                displayName       = "SVC ODM Power Platform"
                mailNickname      = $script:ContaServico
                userPrincipalName = $upn
                usageLocation     = $script:UsageLocation
                passwordProfile   = @{ password = $senha; forceChangePasswordNextSignIn = $false }
            }
        }
        $senha = $null
        if ($u) { Ok "conta criada"; Start-Sleep -Seconds 5 }
    }

    if (-not $u) {
        Sim "escolheria e atribuiria uma licença"
        Sim "atribuiria as roles Power Platform Administrator e Privileged Role Administrator"
        Desconectar
        return
    }

    # ---- 4. licença
    Etapa "4/5  Licença"
    $licencas = Listar-Licencas
    $nomes = Nomes-Licencas $u.assignedLicenses $licencas
    if ($nomes) {
        Ok "já licenciada: $nomes"
    } else {
        $sku = Escolher-Licenca "Escolha a licença da conta de serviço (recomendado: E5) e clique em OK"
        if (-not $sku) {
            Aviso "nenhuma licença escolhida. A Quest pede licença válida para a conta delegada."
        } elseif ($sku.Livres -gt 0) {
            Mudar "atribuiria $($sku.Licenca)" { Atribuir-Licenca $u.id $sku.SkuId } | Out-Null
            if (-not $script:Simular) { Ok "licença $($sku.Licenca) atribuída" }
        } else {
            Aviso "$($sku.Licenca) sem unidades livres ($($sku.Em_uso) de $($sku.Total) em uso)."
            if (Confirmar "Liberar uma unidade tirando de um usuário de demonstração?") {
                $doador = Escolher-Doador $sku.SkuId $u.id
                if ($doador) {
                    Aviso "$($doador.UPN) perde a licença. A caixa de correio dele fica inacessível (dados guardados por cerca de 30 dias)."
                    if (Confirmar "Confirmar a troca?") {
                        Mudar "removeria $($sku.Licenca) de $($doador.UPN) e atribuiria a $upn" {
                            Remover-Licenca $doador.Id $sku.SkuId
                            Atribuir-Licenca $u.id $sku.SkuId
                        } | Out-Null
                        if (-not $script:Simular) { Ok "licença trocada: $($doador.UPN) -> $upn" }
                    }
                }
            }
        }
    }

    # ---- 5. roles
    Etapa "5/5  Roles do Entra"
    $atuais = @(Todos ("v1.0/roleManagement/directory/roleAssignments?`$filter=" + (Url "principalId eq '$($u.id)'"))) | ForEach-Object { $_.roleDefinitionId }
    $roles = [ordered]@{
        "Power Platform Administrator"  = $script:ROLE_POWER_PLAT_ADMIN
        "Privileged Role Administrator" = $script:ROLE_PRIV_ROLE_ADMIN
    }
    foreach ($r in $roles.GetEnumerator()) {
        if ($atuais -contains $r.Value) { Ok "$($r.Key): já atribuída"; continue }
        try {
            Mudar "atribuiria a role $($r.Key)" {
                Graph POST "v1.0/roleManagement/directory/roleAssignments" @{ principalId = $u.id; roleDefinitionId = $r.Value; directoryScopeId = "/" } | Out-Null
            } | Out-Null
            if (-not $script:Simular) { Ok "$($r.Key): atribuída" }
        } catch {
            if (Eh-Conflito $_) { Ok "$($r.Key): já atribuída" } else { throw }
        }
    }
    Info "Power Platform Administrator: enxerga e gerencia todos os ambientes (discovery e provisionamento)."
    Info "Privileged Role Administrator: exigida pela Quest para conceder os consentimentos administrativos."

    if (-not $script:Simular) {
        Etapa "Conferência final"
        Start-Sleep -Seconds 5
        Mostrar-Status (PP-Status $c)
    }
    Desconectar
}

# Usuário de demonstração que pode ceder a licença: só de nuvem, sem role administrativa
function Escolher-Doador([string]$SkuId, [string]$ExcluirId) {
    Info "procurando usuários de demonstração com essa licença..."
    $admins = Ids-Admins
    $lista = foreach ($x in (Listar-Usuarios)) {
        if ($x.id -eq $ExcluirId -or $x.userType -ne "Member" -or $x.onPremisesSyncEnabled -or $admins.ContainsKey($x.id)) { continue }
        if ($x.userPrincipalName -like "$($script:ContaServico)@*") { continue }
        if (-not (@($x.assignedLicenses) | Where-Object { [string]$_.skuId -eq $SkuId })) { continue }
        [pscustomobject]@{ Nome = $x.displayName; UPN = $x.userPrincipalName; Id = $x.id }
    }
    $lista = @($lista | Sort-Object Nome)
    if (-not $lista.Count) { Aviso "nenhum usuário de nuvem sem role administrativa tem essa licença."; return $null }
    Info "a lista já exclui administradores, contas sincronizadas do AD e a própria conta de serviço."
    Info "escolha alguém que NÃO participa dos testes de migração."
    return @(Escolher-Lista $lista "Quem cede a licença? Escolha um usuário de demonstração e clique em OK")[0]
}

function Proximos-PassosPP {
    Etapa "Próximos passos"
    Info "1. Primeiro login da conta de serviço numa janela privativa (portal.office.com) e registro do MFA."
    Info "2. On Demand > Tenants > Edit Consents > Power Platform > Grant (ou Re-Grant) entrando com a conta de serviço."
    Info "3. Opção [3] Consentimentos opcionais: remediação na origem e criação de usuários no destino."
    Info "4. Em cada ambiente: dar System Administrator à conta de serviço (a opção [5] Ambientes mostra o link de cada um)."
    Info "5. Opção [4] Verificar: o resumo final diz se está tudo pronto."
}

# ================================================================== ambientes
function Invoke-PPAmbientes {
    Titulo "POWER PLATFORM · AMBIENTES" "Tipo, Dataverse e alertas para a migração (só leitura)"
    $t = @(Escolher-Tenants -Unico)[0]
    Garantir-Modulo "Microsoft.PowerApps.Administration.PowerShell"
    $tid = TenantId-DoDominio $t
    Campo "Tenant" $t
    Campo "ID do tenant" $tid
    Info "login de ADMIN do Power Platform. Confira se a conta é do tenant $t."
    Tentar-Login "Power Platform" { Add-PowerAppsAccount -Endpoint prod -TenantID $tid -ErrorAction Stop | Out-Null }

    $envs = @(Get-AdminPowerAppEnvironment -ErrorAction Stop)
    $lista = foreach ($e in $envs) {
        $p = $e.Internal.properties
        $dv = $p.linkedEnvironmentMetadata
        [pscustomobject]@{
            Nome      = $e.DisplayName
            Tipo      = $(if ($p.environmentSku) { [string]$p.environmentSku } else { "?" })
            Dataverse = $(if ($dv.instanceUrl) { "Sim" } else { "Não" })
            Estado    = $(if ($dv.instanceState) { [string]$dv.instanceState } else { [string]$p.provisioningState })
            Regiao    = $e.Location
            Url       = [string]$dv.instanceUrl
            Id        = $e.EnvironmentName
        }
    }
    $lista = @($lista | Sort-Object Nome)
    Tabela $lista @("Nome", "Tipo", "Dataverse", "Estado", "Regiao")

    Etapa "Leitura para a migração"
    foreach ($a in $lista) {
        $n = $a.Nome
        if ($a.Dataverse -eq "Não") { Aviso "$n : sem Dataverse. O ODM exige Dataverse nos ambientes de origem (a remediação pode criar)." }
        switch ($a.Tipo) {
            "Developer" { Ok "$n : Developer. No destino o ODM recria como Developer, com o owner mapeado." }
            "Trial"     { Aviso "$n : Trial. No destino precisa virar Production ou Sandbox, que exigem capacidade de Dataverse." }
            "Default"   {
                Info "$n : Default. No destino vira Production ou Sandbox com outro nome (cada tenant tem um só Default)."
                if ($a.Dataverse -eq "Não" -and $t -eq $script:Destino) {
                    Aviso "$n : Default do DESTINO sem Dataverse. Com app model-driven no escopo, o Validate do ODM falha com"
                    Aviso "  '() BAP returned unusable environment metadata' (o ODM lê o catálogo deste ambiente). Ver a opção [6]."
                }
            }
            "Production" { Info "$n : Production. O destino precisa de 1 GB de capacidade de banco livre." }
            "Sandbox"   { Info "$n : Sandbox. O destino precisa de 1 GB de capacidade de banco livre." }
        }
    }

    Etapa "System Administrator da conta de serviço"
    Info "a role é dada dentro de cada ambiente (é uma security role do Dataverse, não do Entra)."
    Info "Power Platform admin center > ambiente > Settings > Users + permissions > Users > Add user:"
    Info "$($script:ContaServico)@$t  com a role System Administrator."
    foreach ($a in @($lista | Where-Object { $_.Dataverse -eq "Sim" })) {
        Write-Host ("     {0,-28}" -f $a.Nome) -ForegroundColor White -NoNewline
        Write-Host ("https://admin.powerplatform.microsoft.com/environments/environment/{0}/hub" -f $a.Id) -ForegroundColor DarkCyan
    }
    try { Remove-PowerAppsAccount -ErrorAction SilentlyContinue | Out-Null } catch { }
}

# ================================================================== diagnóstico BAP
# Lê, sem alterar nada, o que a API administrativa do Power Platform (BAP) devolve
# para um ambiente, com a mesma conta que o ODM usa. Nasceu da investigação do erro
# "() BAP returned unusable environment metadata" no Validate do lab, cuja causa era
# o ambiente Default do DESTINO sem Dataverse.
function Invoke-PPDiagnosticoBAP {
    Titulo "POWER PLATFORM · DIAGNÓSTICO BAP" "Metadados que a BAP devolve para um ambiente, com JSON completo (só leitura)"
    $t = @(Escolher-Tenants -Unico)[0]
    Garantir-Modulo "Microsoft.PowerApps.Administration.PowerShell"
    $tid = TenantId-DoDominio $t
    Campo "Tenant" $t
    Campo "ID do tenant" $tid
    Info "entre com a conta de serviço ($($script:ContaServico)@$t) para ver o mesmo que o ODM vê."
    Tentar-Login "Power Platform" { Add-PowerAppsAccount -Endpoint prod -TenantID $tid -ErrorAction Stop | Out-Null }

    try {
        $envs = @(Get-AdminPowerAppEnvironment -ErrorAction Stop -WarningAction SilentlyContinue)
        if (-not $envs.Count) { Encerrar "Nenhum ambiente visível. A conta precisa ser Power Platform Administrator neste tenant." }

        # O ODM lê o catálogo do Default do destino para conferir dependências da Microsoft
        Etapa "Ambiente Default"
        $padrao = @($envs | Where-Object { $_.Internal.properties.isDefault -or $_.Internal.properties.environmentSku -eq "Default" })[0]
        if ($padrao) {
            $temDv = [bool]$padrao.Internal.properties.linkedEnvironmentMetadata.instanceUrl
            if ($temDv) { Ok "$($padrao.DisplayName): Default com Dataverse." }
            elseif ($t -eq $script:Destino) {
                Aviso "$($padrao.DisplayName): Default do DESTINO sem Dataverse."
                Aviso "foi a causa do erro '() BAP returned unusable environment metadata' no lab, em soluções com app model-driven."
                Info "correção: admin center > ambiente Default > Add Dataverse (irreversível: no cliente, só com aprovação),"
                Info "System Administrator da conta de serviço nele, Discover All Contents com Discover Target e Validate de novo."
            }
            else { Info "$($padrao.DisplayName): Default da origem sem Dataverse. Normal: fica fora do escopo na maioria dos projetos." }
        }

        $lista = foreach ($e in $envs) {
            $p = $e.Internal.properties
            [pscustomobject]@{
                Nome      = $e.DisplayName
                Tipo      = [string]$p.environmentSku
                Dataverse = $(if ($p.linkedEnvironmentMetadata.instanceUrl) { "Sim" } else { "Não" })
                Id        = $e.EnvironmentName
            }
        }
        $escolhidos = @(Escolher-Lista @($lista | Sort-Object Nome) "Ambientes para o diagnóstico da BAP" -Varios)
        if (-not $escolhidos.Count) { Encerrar "Nenhum ambiente escolhido." }

        $pasta = Join-Path $script:Raiz "diagnosticos"
        New-Item -ItemType Directory -Path $pasta -Force | Out-Null

        foreach ($sel in $escolhidos) {
            $e = @($envs | Where-Object { $_.EnvironmentName -eq $sel.Id })[0]
            $p = $e.Internal.properties
            $lm = $p.linkedEnvironmentMetadata
            Etapa "$($e.DisplayName)"
            $campos = [ordered]@{
                "displayName"                  = $p.displayName
                "environmentSku"               = $p.environmentSku
                "provisioningState"            = $p.provisioningState
                "isDefault"                    = $p.isDefault
                "azureRegion"                  = $p.azureRegion
                "createdBy.displayName"        = $p.createdBy.displayName
                "governance.protectionLevel"   = $p.governanceConfiguration.protectionLevel
                "states.management"            = $p.states.management.id
                "states.runtime"               = $p.states.runtime.id
                "dataverse.uniqueName"         = $lm.uniqueName
                "dataverse.domainName"         = $lm.domainName
                "dataverse.instanceUrl"        = $lm.instanceUrl
                "dataverse.instanceApiUrl"     = $lm.instanceApiUrl
                "dataverse.version"            = $lm.version
                "dataverse.instanceState"      = $lm.instanceState
                "dataverse.backgroundOpsState" = $lm.backgroundOperationsState
            }
            $vazios = 0
            foreach ($c in $campos.GetEnumerator()) {
                if ($null -eq $c.Value -or "$($c.Value)" -eq "") { Campo $c.Key "VAZIO" "Red"; $vazios++ }
                else { Campo $c.Key ([string]$c.Value) }
            }

            Write-Host ""
            if (-not $lm.instanceUrl) { Aviso "sem Dataverse: o ODM não migra este ambiente sem a remediação 'Create Dataverse if missing'." }
            if (-not $p.createdBy.displayName) { Info "createdBy sem nome: comum em ambiente Developer. No lab não atrapalhou: o ODM mapeia o dono pelo ID." }
            if ($p.governanceConfiguration.protectionLevel -ne "Standard" -and $p.environmentSku -eq "Developer") {
                Aviso "Developer sem Managed Environments: não gerenciados são suspensos e depois excluídos pela Microsoft."
            }
            if ($vazios -eq 0) { Ok "nenhum campo principal vazio." }
            else { Aviso "$vazios campo(s) vazio(s): compare com o JSON de um ambiente que valida sem erro." }

            $arq = Join-Path $pasta ("bap-{0}-{1}.json" -f (($e.DisplayName -replace '[^\w\-]', '_')), (Get-Date -Format "yyyyMMdd-HHmmss"))
            $e.Internal | ConvertTo-Json -Depth 12 | Out-File -FilePath $arq -Encoding utf8
            Info "JSON completo: $arq"
        }
        Info "o JSON tem o tenant e IDs internos: trate como dado do cliente (não anexe em chamado público)."
    }
    finally {
        try { Remove-PowerAppsAccount -ErrorAction SilentlyContinue | Out-Null } catch { }
    }
}


# ##################################################################################
#  USUÁRIOS DE TESTE
#  Usuários de teste só de nuvem (cloud-only), para cenários que não dependem do AD:
#  - criar em lote, com prefixo e numeração (ex.: cloud.teste1, cloud.teste2...)
#  - remover em lote pelo prefixo (vão para a lixeira do Entra por 30 dias)
#  Usuários sincronizados do AD (Teste Nexus, Teste Acme) se criam no AD, não aqui.
# ##################################################################################

function Invoke-Usuarios {
    Titulo "USUÁRIOS DE TESTE (NUVEM)" "Contas cloud-only criadas e removidas em lote"
    Write-Host ""
    Write-Host "     [1]  Criar    " -ForegroundColor Cyan -NoNewline; Write-Host "lote com prefixo e numeração, licença opcional" -ForegroundColor Gray
    Write-Host "     [2]  Remover  " -ForegroundColor Cyan -NoNewline; Write-Host "lote pelo prefixo (lixeira do Entra, 30 dias)" -ForegroundColor Gray
    Write-Host "     [0]  Voltar" -ForegroundColor DarkGray
    switch (Ler-Opcao "Opção:" @("1", "2")) {
        "1" { Usuarios-Criar }
        "2" { Usuarios-Remover }
    }
}

function Ler-Prefixo([string]$Padrao) {
    while ($true) {
        $p = Pergunta "Prefixo dos usuários (Enter = $Padrao, 0 para voltar):"
        if ($p -eq "0") { Encerrar "Voltando." }
        if (-not $p) { $p = $Padrao }
        $p = $p.ToLower()
        if ($p -match '^[a-z0-9][a-z0-9._-]{1,30}$') { return $p }
        Aviso "prefixo inválido: use letras, números, ponto, hífen ou sublinhado (2 a 31 caracteres)."
    }
}

function Usuarios-Criar {
    $t = @(Escolher-Tenants -Unico)[0]
    $prefixo = Ler-Prefixo "cloud.teste"
    $qtd = 0
    while ($true) {
        $r = Pergunta "Quantos usuários? (1 a 50, 0 para voltar):"
        if ($r -eq "0") { Encerrar "Voltando." }
        if ([int]::TryParse($r, [ref]$qtd) -and $qtd -ge 1 -and $qtd -le 50) { break }
        Aviso "digite um número de 1 a 50."
    }
    $nomeBase = (Get-Culture).TextInfo.ToTitleCase(($prefixo -replace '[._-]', ' '))

    $c = Conectar-Tenant $t @("User.ReadWrite.All", "Directory.Read.All")

    Etapa "Plano"
    $plano = foreach ($i in 1..$qtd) {
        $upn = "$prefixo$i@$($c.Dominio)"
        $existe = Obter "v1.0/users/$($upn)?`$select=id"
        [pscustomobject]@{ Nome = "$nomeBase $i"; UPN = $upn; Apelido = "$prefixo$i" -replace '[^a-zA-Z0-9._-]', ''; Situacao = $(if ($existe) { "já existe" } else { "criar" }) }
    }
    $plano = @($plano)
    Tabela $plano @("Nome", "UPN", "Situacao")
    $novos = @($plano | Where-Object { $_.Situacao -eq "criar" })
    if (-not $novos.Count) { Ok "todos já existem, nada a fazer."; Desconectar; return }

    $sku = $null
    if (Confirmar "Atribuir licença aos $($novos.Count) novos usuários?") {
        $sku = Escolher-Licenca "Escolha a licença dos usuários de teste e clique em OK"
        if ($sku -and $sku.Livres -lt $novos.Count) {
            Aviso "$($sku.Licenca) tem só $($sku.Livres) unidade(s) livre(s): os primeiros recebem, os demais ficam sem licença."
        }
    }
    if (-not (Confirmar "Criar $($novos.Count) usuário(s) em $($c.Dominio)?")) { Encerrar "Cancelado antes de qualquer mudança." }

    $senha = $null
    if (-not $script:Simular) { $senha = Ler-Senha "Senha dos usuários de teste" }
    $livres = if ($sku) { [int]$sku.Livres } else { 0 }
    $resultado = foreach ($n in $novos) {
        $status = "criado"
        try {
            $u = Mudar "criaria $($n.UPN)" {
                Graph POST "v1.0/users" @{
                    accountEnabled    = $true
                    displayName       = $n.Nome
                    mailNickname      = $n.Apelido
                    userPrincipalName = $n.UPN
                    usageLocation     = $script:UsageLocation
                    passwordProfile   = @{ password = $senha; forceChangePasswordNextSignIn = $false }
                }
            }
            if ($sku -and $livres -gt 0) {
                if ($u) { Start-Sleep -Seconds 2 }
                Mudar "atribuiria $($sku.Licenca) a $($n.UPN)" { Atribuir-Licenca $u.id $sku.SkuId } | Out-Null
                $livres--
                $status += " + licença"
            }
            if (-not $script:Simular) { Ok "$($n.UPN): $status" }
        } catch {
            $status = "ERRO: $($_.Exception.Message)"
            Falha "$($n.UPN): $status"
        }
        [pscustomobject]@{ UPN = $n.UPN; Status = $status }
    }
    $senha = $null
    if (-not $script:Simular) {
        Write-Host ""
        Ok ("concluído: {0} de {1}" -f @($resultado | Where-Object { $_.Status -notlike "ERRO*" }).Count, $novos.Count)
        Info "a caixa de correio e o OneDrive dos licenciados levam alguns minutos para existir."
    }
    Desconectar
}

function Usuarios-Remover {
    $t = @(Escolher-Tenants -Unico)[0]
    $prefixo = Ler-Prefixo "cloud.teste"
    $c = Conectar-Tenant $t @("User.ReadWrite.All", "Directory.Read.All", "RoleManagement.Read.Directory")

    Etapa "Usuários com o prefixo '$prefixo'"
    $filtro = Url "startswith(userPrincipalName,'$prefixo')"
    $achados = @(Todos "v1.0/users?`$filter=$filtro&`$select=id,displayName,userPrincipalName,onPremisesSyncEnabled&`$top=999")
    $admins = Ids-Admins
    $alvo = @(); $ignorados = @()
    foreach ($x in $achados) {
        $motivo = $null
        if ($x.onPremisesSyncEnabled) { $motivo = "sincronizado do AD (remova no AD)" }
        elseif ($admins.ContainsKey($x.id)) { $motivo = "tem role administrativa: $($admins[$x.id])" }
        elseif ($x.userPrincipalName -like "$($script:ContaServico)@*") { $motivo = "conta de serviço do ODM" }
        if ($motivo) { $ignorados += [pscustomobject]@{ UPN = $x.userPrincipalName; Motivo = $motivo } }
        else { $alvo += [pscustomobject]@{ Nome = $x.displayName; UPN = $x.userPrincipalName; Id = $x.id } }
    }
    if ($ignorados.Count) { Aviso "ignorados:"; Tabela $ignorados }
    if (-not $alvo.Count) { Ok "nenhum usuário para remover."; Desconectar; return }
    Tabela $alvo @("Nome", "UPN")

    Aviso "os $($alvo.Count) usuário(s) acima vão para a lixeira do Entra (Usuários excluídos) e somem de vez em 30 dias."
    if (-not $script:Simular) {
        Ler-Palavra "EXCLUIR" "Para confirmar a remoção"
    }
    foreach ($x in $alvo) {
        try {
            Mudar "removeria $($x.UPN)" { Graph DELETE "v1.0/users/$($x.Id)" | Out-Null } | Out-Null
            if (-not $script:Simular) { Ok "removido: $($x.UPN)" }
        } catch { Falha "$($x.UPN): $($_.Exception.Message)" }
    }
    Desconectar
}


# ##################################################################################
#  SENHAS
#  Padroniza senhas no LABORATÓRIO (nunca usar em produção).
#
#  Todas as contas aparecem, separadas por nível de risco:
#    COMUM    usuário de nuvem sem role administrativa
#    ADMIN    tem alguma role administrativa no Entra (ou adminCount = 1 no AD)
#    CRÍTICA  a conta que você está usando agora, a conta delegada do ODM
#             (trocar a senha obriga a reconceder o consentimento do Power Platform)
#             e os Global Administrators
#  Contas críticas só entram com escolha explícita e confirmação digitada.
#
#  Nunca alteradas, porque não é possível ou quebra o ambiente:
#    nuvem: sincronizados do AD (a senha vem do Password Hash Sync) e convidados
#    AD:    krbtgt e contas do Entra Connect (MSOL_, AAD_, Sync_)
# ##################################################################################

function Cor-Nivel([string]$n) {
    switch ($n) { "Comum" { "Green" } "Admin" { "Yellow" } "Crítica" { "Red" } default { "Gray" } }
}

function Mostrar-Niveis($lista, [string]$Coluna) {
    foreach ($n in "Comum", "Admin", "Crítica") {
        $g = @($lista | Where-Object { $_.Nivel -eq $n } | Sort-Object $Coluna)
        if (-not $g.Count) { continue }
        Write-Host ""
        Write-Host ("   {0} ({1})" -f $n.ToUpper(), $g.Count) -ForegroundColor (Cor-Nivel $n)
        foreach ($x in $g) {
            Write-Host ("     {0,-48}" -f $x.$Coluna) -ForegroundColor (Cor-Nivel $n) -NoNewline
            Write-Host $x.Alerta -ForegroundColor DarkGray
        }
    }
}

# Menu de seleção por nível e confirmação reforçada para contas críticas
function Escolher-PorNivel($lista, [string]$Coluna, [string]$Onde) {
    while ($true) {
    $nC = @($lista | Where-Object { $_.Nivel -eq "Comum" }).Count
    $nA = @($lista | Where-Object { $_.Nivel -eq "Admin" }).Count
    $nX = @($lista | Where-Object { $_.Nivel -eq "Crítica" }).Count
    Write-Host ""
    Write-Host "     [1]  Só as comuns            " -ForegroundColor Green  -NoNewline; Write-Host "($nC)" -ForegroundColor Gray
    Write-Host "     [2]  Comuns e admins         " -ForegroundColor Yellow -NoNewline; Write-Host ("({0}) sem as críticas" -f ($nC + $nA)) -ForegroundColor Gray
    Write-Host "     [3]  Todas                   " -ForegroundColor Red    -NoNewline; Write-Host ("({0}) inclusive as críticas" -f ($nC + $nA + $nX)) -ForegroundColor Gray
    Write-Host "     [4]  Escolher numa lista     " -ForegroundColor Cyan   -NoNewline; Write-Host "com o nível e o alerta de cada conta" -ForegroundColor Gray
    Write-Host "     [0]  Voltar" -ForegroundColor DarkGray
    $alvo = switch (Ler-Opcao "Opção:" @("1", "2", "3", "4")) {
        "1" { @($lista | Where-Object { $_.Nivel -eq "Comum" }) }
        "2" { @($lista | Where-Object { $_.Nivel -ne "Crítica" }) }
        "3" { @($lista) }
        "4" { @(Escolher-Lista @($lista | Sort-Object Nivel, $Coluna) "Escolha as contas (veja as colunas Nivel e Alerta) e clique em OK" -Varios) }
    }
    $alvo = @($alvo | Where-Object { $_ })
    if ($alvo.Count) { break }
    Aviso "nenhuma conta nessa escolha. Escolha de novo."
    }

    $adm = @($alvo | Where-Object { $_.Nivel -eq "Admin" })
    $crit = @($alvo | Where-Object { $_.Nivel -eq "Crítica" })
    Write-Host ""
    Campo "Selecionadas" ("{0} conta(s): {1} comum(ns), {2} admin, {3} crítica(s)" -f $alvo.Count, ($alvo.Count - $adm.Count - $crit.Count), $adm.Count, $crit.Count)
    if ($adm.Count) { Aviso "a seleção inclui $($adm.Count) conta(s) com role administrativa." }
    if ($crit.Count) {
        Write-Host ""
        Write-Host "   ATENÇÃO: CONTAS CRÍTICAS NA SELEÇÃO" -ForegroundColor Red
        foreach ($x in $crit) {
            Write-Host ("     {0}" -f $x.$Coluna) -ForegroundColor Red
            Write-Host ("       {0}" -f $x.Alerta) -ForegroundColor Yellow
        }
        Info "a mesma senha em contas críticas e de teste só é aceitável em laboratório."
        if (-not $script:Simular) { Ler-Palavra "CONFIRMO" "Para incluir as contas críticas" }
    } elseif (-not (Confirmar "Trocar a senha de $($alvo.Count) conta(s) em $Onde?")) {
        Encerrar "Cancelado antes de qualquer mudança."
    }
    # a conta em uso fica por último, para não atrapalhar as outras trocas
    return @($alvo | Sort-Object { if ($_.EuMesmo) { 1 } else { 0 } })
}

# ================================================================== nuvem
function Invoke-SenhasNuvem {
    Titulo "SENHAS DO LABORATÓRIO · NUVEM" "Todas as contas de nuvem, separadas por nível de risco"
    $tenants = Escolher-Tenants
    $script:senhaLote = $null
    try { foreach ($t in $tenants) { Senhas-NuvemTenant $t } }
    finally { $script:senhaLote = $null }
}

function Senhas-NuvemTenant([string]$Tenant) {
    Etapa "Tenant $Tenant"
    $c = Conectar-Tenant $Tenant @("User.ReadWrite.All", "User-PasswordProfile.ReadWrite.All", "Directory.AccessAsUser.All", "RoleManagement.Read.Directory", "Directory.Read.All")
    $eu = Graph GET "v1.0/me?`$select=id"
    $admins = Ids-Admins

    $lista = @(); $fora = @()
    foreach ($u in (Listar-Usuarios)) {
        $upn = $u.userPrincipalName
        if ($u.userType -ne "Member" -or $upn -like "*#EXT#*") { $fora += [pscustomobject]@{ Usuario = $upn; Motivo = "convidado: a senha fica no tenant de origem dele" }; continue }
        if ($u.onPremisesSyncEnabled) { $fora += [pscustomobject]@{ Usuario = $upn; Motivo = "sincronizado do AD: trocar no AD (opção [10], no DC)" }; continue }
        $nivel = "Comum"; $alertas = @()
        $roles = [string]$admins[$u.id]
        if ($roles) { $nivel = "Admin"; $alertas += "roles: $roles" }
        if ($roles -match 'Global Administrator') { $nivel = "Crítica" }
        if ($upn -like "$($script:ContaServico)@*") {
            $nivel = "Crítica"
            $alertas = @("conta delegada do ODM: depois da troca, faça Re-Grant Consent do Power Platform no On Demand") + $alertas
        }
        $euMesmo = ($u.id -eq $eu.id)
        if ($euMesmo) {
            $nivel = "Crítica"
            $alertas = @("é a conta que você está usando agora: o próximo login já pede a senha nova") + $alertas
        }
        $lista += [pscustomobject]@{ Nivel = $nivel; Nome = $u.displayName; UPN = $upn; Alerta = ($alertas -join " | "); Id = $u.id; EuMesmo = $euMesmo }
    }

    if ($fora.Count) {
        Etapa "Fora do alcance desta opção ($($fora.Count))"
        Tabela @($fora | Sort-Object Motivo, Usuario)
    }
    Etapa "Contas de nuvem ($($lista.Count))"
    if (-not $lista.Count) { Ok "nenhuma conta de nuvem para alterar."; Desconectar; return }
    Mostrar-Niveis $lista "UPN"

    $alvo = Escolher-PorNivel $lista "UPN" $c.Dominio
    if (-not $script:Simular -and -not $script:senhaLote) { $script:senhaLote = Ler-Senha "Nova senha (vale para todas)" }

    $ok = @(); $erros = 0
    foreach ($u in $alvo) {
        try {
            Mudar "trocaria a senha de $($u.UPN) [$($u.Nivel)]" {
                Graph PATCH "v1.0/users/$($u.Id)" @{ passwordProfile = @{ password = $script:senhaLote; forceChangePasswordNextSignIn = $false } } | Out-Null
            } | Out-Null
            if (-not $script:Simular) { Write-Host ("   [ OK ] {0}" -f $u.UPN) -ForegroundColor (Cor-Nivel $u.Nivel); $ok += $u }
        } catch {
            $erros++
            Falha "$($u.UPN): $($_.Exception.Message)"
            if ($u.EuMesmo) { Info "para a sua própria conta, troque em mysignins.microsoft.com > Senha." }
        }
    }
    if ($script:Simular) { Desconectar; return }
    Write-Host ""
    Ok ("concluído: {0} de {1}" -f $ok.Count, $alvo.Count)
    if ($ok | Where-Object { $_.UPN -like "$($script:ContaServico)@*" }) {
        Aviso "a senha da conta delegada do ODM mudou: On Demand > Tenants > Edit Consents > Power Platform > Re-Grant Consent, entrando com ela. Refaça também a opção [3] Consentimentos opcionais."
    }
    if ($ok | Where-Object { $_.EuMesmo }) { Aviso "a senha da conta que você está usando mudou: o próximo login já usa a nova." }
    Desconectar
}

# ================================================================== AD local
function Invoke-SenhasAD {
    Titulo "SENHAS DO LABORATÓRIO · AD LOCAL" "Rode no controlador de domínio. Com Password Hash Sync, a nuvem recebe em cerca de 2 minutos."
    if (-not (Get-Module -ListAvailable -Name ActiveDirectory)) {
        Falha "módulo ActiveDirectory não encontrado nesta máquina."
        Info "copie o toolkit para o DC (ex.: DC02 para o nexus.lab) e rode lá a mesma opção."
        return
    }
    Import-Module ActiveDirectory -ErrorAction Stop
    $dom = Get-ADDomain
    Campo "Domínio" $dom.DNSRoot
    Campo "Máquina" $env:COMPUTERNAME

    $filtro = Pergunta "Filtro do SamAccountName (Enter = * para todas):"
    if (-not $filtro) { $filtro = "*" }
    if ($filtro -match "'") { Encerrar "Filtro inválido." }
    $todos = @(Get-ADUser -Filter "SamAccountName -like '$filtro'" -Properties adminCount, Enabled, PasswordNeverExpires, UserPrincipalName, MemberOf)

    # nunca: trocar quebra o domínio ou o Entra Connect
    $bloqueadas = '^(krbtgt|MSOL_.*|AAD_.*|Sync_.*|ADSync.*)$'
    $daMaquina = "$env:USERNAME"
    $lista = @(); $fora = @()
    foreach ($u in $todos) {
        $sam = $u.SamAccountName
        if ($sam -match $bloqueadas) {
            $m = if ($sam -eq "krbtgt") { "krbtgt: troca fora de hora quebra os tickets Kerberos do domínio" } else { "conta do Entra Connect: trocar a senha para a sincronização" }
            $fora += [pscustomobject]@{ Conta = $sam; Motivo = $m }; continue
        }
        if ($sam -match '^(Guest|Convidado|DefaultAccount|WDAGUtilityAccount)$') { $fora += [pscustomobject]@{ Conta = $sam; Motivo = "conta interna do Windows" }; continue }
        $nivel = "Comum"; $alertas = @()
        if ($u.adminCount -eq 1) { $nivel = "Admin"; $alertas += "conta protegida (adminCount = 1)" }
        if ($sam -match '^(Administrator|Administrador)$' -or @($u.MemberOf | Where-Object { $_ -match '^CN=(Domain Admins|Enterprise Admins|Admins\. do domínio|Administradores de empresa),' }).Count) {
            $nivel = "Crítica"; $alertas = @("administrador do domínio") + $alertas
        }
        $euMesmo = ($sam -eq $daMaquina)
        if ($euMesmo) { $nivel = "Crítica"; $alertas = @("é a conta que você está usando agora") + $alertas }
        $lista += [pscustomobject]@{ Nivel = $nivel; Conta = $sam; UPN = $u.UserPrincipalName; Alerta = ($alertas -join " | "); Obj = $u; EuMesmo = $euMesmo }
    }

    if ($fora.Count) { Etapa "Nunca alteradas ($($fora.Count))"; Tabela $fora }
    Etapa "Contas do AD ($($lista.Count))"
    if (-not $lista.Count) { Ok "nenhuma conta para alterar."; return }
    Mostrar-Niveis $lista "Conta"

    $alvo = Escolher-PorNivel $lista "Conta" $dom.DNSRoot
    $nunca = Confirmar "Marcar 'a senha nunca expira' nessas contas (conveniência de laboratório)?"
    $seg = $null
    if (-not $script:Simular) { $seg = ConvertTo-SecureString (Ler-Senha "Nova senha (vale para todas)") -AsPlainText -Force }
    foreach ($x in $alvo) {
        try {
            Mudar "trocaria a senha de $($x.Conta) [$($x.Nivel)]" { Set-ADAccountPassword -Identity $x.Obj -Reset -NewPassword $seg -ErrorAction Stop } | Out-Null
            if ($nunca) { Mudar "marcaria 'senha nunca expira' em $($x.Conta)" { Set-ADUser -Identity $x.Obj -PasswordNeverExpires $true -ErrorAction Stop } | Out-Null }
            if (-not $script:Simular) { Write-Host ("   [ OK ] {0}" -f $x.Conta) -ForegroundColor (Cor-Nivel $x.Nivel) }
        } catch { Falha "$($x.Conta): $($_.Exception.Message)" }
    }
    $seg = $null
    Info "com Password Hash Sync a senha chega na nuvem em cerca de 2 minutos, sem rodar ciclo de sync."
    Info "contas do nexus.lab vão para os dois tenants, porque os dois Entra Connect leem essa floresta."
}

# ##################################################################################
#  GRUPOS E TEAMS DO PILOTO
#  Cria os grupos de teste do piloto ODM M365, um de cada tipo
#  (cada tipo migra por um caminho diferente no ODM):
#  - Team privado: membros, uma mensagem e um arquivo no canal Geral
#  - Grupo do Microsoft 365 sem Team: membros, uma conversa e um arquivo
#  - Grupo de segurança: membros
#  Pode rodar de novo sem duplicar grupos: completa só o que falta.
# ##################################################################################

function Invoke-GruposTeams {
    Titulo "GRUPOS E TEAMS DO PILOTO" "Team com canal padrão e privado, grupo do Microsoft 365 sem Team e grupo de segurança"
    $t = @(Escolher-Tenants -Unico)[0]
    $r = Pergunta ("Membros (Enter = {0}):" -f ($script:Membros -join ","))
    $membros = if ($r) { @($r -split '\s*,\s*' | Where-Object { $_ }) } else { @($script:Membros) }
    $nomes = [ordered]@{ Team = $script:NomeTeam; M365 = $script:NomeM365; SG = $script:NomeSG }

    $c = Conectar-Tenant $t @("Team.Create", "TeamMember.ReadWrite.All", "Channel.Create", "ChannelMember.ReadWrite.All", "ChannelMessage.Send", "Files.ReadWrite.All", "Group.ReadWrite.All", "User.Read.All")

    Etapa "Membros"
    $ids = [ordered]@{}
    foreach ($m in $membros) {
        $upn = if ($m -like "*@*") { $m } else { "$m@$($c.Dominio)" }
        $u = Obter "v1.0/users/$($upn)?`$select=id"
        if ($u) { $ids[$upn] = $u.id; Ok $upn } else { Aviso "$upn não existe neste tenant: ignorado" }
    }
    if (-not $ids.Count) { Encerrar "Nenhum membro válido." }
    $eu = Graph GET "v1.0/me?`$select=id"

    Etapa "Plano"
    Campo "Team" $nomes.Team
    Campo "Grupo M365" $nomes.M365
    Campo "Grupo segurança" $nomes.SG
    Campo "Membros" ($ids.Keys -join ", ")
    Campo "Dono" $c.Conta
    if (-not (Confirmar "Criar ou completar os grupos?")) { Encerrar "Cancelado antes de qualquer mudança." }

    Grupos-Team $nomes.Team $ids $eu.id
    Grupos-M365 $nomes.M365 $ids $eu.id
    Grupos-SG $nomes.SG $ids

    Etapa "Pronto"
    Ok ("Team '{0}', grupo do Microsoft 365 '{1}' e grupo de segurança '{2}' com {3} membro(s)" -f $nomes.Team, $nomes.M365, $nomes.SG, $ids.Count)
    Info "os grupos do Microsoft 365 levam alguns minutos para aparecer no Outlook e no SharePoint."
    Desconectar
}

function Grupo-PorNome([string]$Nome) {
    $f = Url "displayName eq '$($Nome.Replace("'", "''"))'"
    return @((Graph GET "v1.0/groups?`$filter=$f&`$select=id,displayName,groupTypes,mailEnabled,securityEnabled,resourceProvisioningOptions").value)
}

function Garantir-MembrosGrupo([string]$GrupoId, $Ids, [string]$Nome) {
    $atuais = @(Todos "v1.0/groups/$GrupoId/members?`$select=id") | ForEach-Object { $_.id }
    foreach ($upn in $Ids.Keys) {
        if ($atuais -contains $Ids[$upn]) { continue }
        Mudar "adicionaria $upn em '$Nome'" {
            Graph POST "v1.0/groups/$GrupoId/members/`$ref" @{ "@odata.id" = "https://graph.microsoft.com/v1.0/directoryObjects/$($Ids[$upn])" } | Out-Null
        } | Out-Null
    }
    if (-not $script:Simular) { Ok "membros de '$Nome' conferidos" }
}

# ------------------------------------------------------------------ Team
function Grupos-Team([string]$Nome, $Ids, [string]$MeuId) {
    Etapa "Team '$Nome'"
    $grupo = @(Grupo-PorNome $Nome | Where-Object { $_.resourceProvisioningOptions -contains "Team" })[0]
    $novo = $false
    if (-not $grupo) {
        if ($script:Simular) {
            Sim "criaria o Team privado '$Nome' com você como dono"
            Sim "adicionaria $($Ids.Count) membro(s), postaria uma mensagem e enviaria Teste-Teams.txt ao canal Geral"
            return
        }
        $corpo = @{
            "template@odata.bind" = "https://graph.microsoft.com/v1.0/teamsTemplates('standard')"
            displayName           = $Nome
            description           = "Team de teste do piloto de migracao"
            visibility            = "private"
            members               = @(@{
                "@odata.type"     = "#microsoft.graph.aadUserConversationMember"
                roles             = @("owner")
                "user@odata.bind" = "https://graph.microsoft.com/v1.0/users('$MeuId')"
            })
        }
        Graph POST "v1.0/teams" $corpo | Out-Null
        Info "Team pedido; esperando a criação terminar (1 ou 2 minutos)..."
        for ($i = 0; $i -lt 30 -and -not $grupo; $i++) {
            Start-Sleep -Seconds 10
            $grupo = @(Grupo-PorNome $Nome | Where-Object { $_.resourceProvisioningOptions -contains "Team" })[0]
        }
        if (-not $grupo) { throw "O Team não apareceu em 5 minutos. Confira no Teams e rode de novo: o script completa o que faltar." }
        Ok "Team criado"
        $novo = $true
    } else { Ok "já existe, vou completar o que faltar" }
    $teamId = $grupo.id

    $atuais = @(Todos "v1.0/teams/$teamId/members") | ForEach-Object { $_.userId }
    foreach ($upn in $Ids.Keys) {
        if ($atuais -contains $Ids[$upn]) { continue }
        Mudar "adicionaria $upn ao Team" {
            Graph POST "v1.0/teams/$teamId/members" @{
                "@odata.type"     = "#microsoft.graph.aadUserConversationMember"
                roles             = @()
                "user@odata.bind" = "https://graph.microsoft.com/v1.0/users('$($Ids[$upn])')"
            } | Out-Null
        } | Out-Null
    }
    if (-not $script:Simular) { Ok "membros do Team conferidos" }

    # canal Geral: mensagem com resposta e arquivo
    $geral = Graph GET "v1.0/teams/$teamId/primaryChannel"
    if ($novo -or (Confirmar "Postar outra conversa de teste no canal '$($geral.displayName)'?")) {
        Canal-Conversa $teamId $geral "Teste de migracao do Teams (canal Geral). Se voce esta lendo isto no destino, a mensagem migrou."
    }
    Canal-Arquivo $teamId $geral "Teste-Teams.txt"

    # canal padrão extra: o ODM precisa criar canais além do Geral
    $padrao = Canal-Garantir $teamId "Projetos" "standard" $null
    if ($padrao) {
        if ($padrao.Novo) { Canal-Conversa $teamId $padrao "Teste de migracao do canal padrao Projetos." }
        Canal-Arquivo $teamId $padrao "Teste-Projetos.txt"
    }

    # canal privado: tem site do SharePoint próprio e membros próprios
    $primeiro = @($Ids.Keys)[0]
    $privado = Canal-Garantir $teamId "Privado" "private" @{ Dono = $MeuId; Membro = $Ids[$primeiro]; Upn = $primeiro }
    if ($privado) {
        if ($privado.Novo) { Canal-Conversa $teamId $privado "Teste de migracao do canal privado. So o dono e $primeiro deveriam ver isto." }
        Canal-Arquivo $teamId $privado "Teste-Privado.txt"
    }
}

function Canal-Garantir([string]$TeamId, [string]$Nome, [string]$Tipo, $Membros) {
    $f = Url "displayName eq '$Nome'"
    $c = @((Graph GET "v1.0/teams/$TeamId/channels?`$filter=$f").value)[0]
    if ($c) {
        Ok "canal '$Nome' ($Tipo) já existe"
        $c | Add-Member -NotePropertyName Novo -NotePropertyValue $false -Force
        return $c
    }
    $corpo = @{ displayName = $Nome; description = "Canal de teste do piloto ($Tipo)"; membershipType = $Tipo }
    if ($Tipo -eq "private") {
        $corpo.members = @(@{
            "@odata.type"     = "#microsoft.graph.aadUserConversationMember"
            roles             = @("owner")
            "user@odata.bind" = "https://graph.microsoft.com/v1.0/users('$($Membros.Dono)')"
        })
    }
    $c = Mudar "criaria o canal $Tipo '$Nome'" { Graph POST "v1.0/teams/$TeamId/channels" $corpo }
    if (-not $c) { return $null }
    Ok "canal '$Nome' ($Tipo) criado"
    if ($Tipo -eq "private" -and $Membros.Membro) {
        try {
            Graph POST "v1.0/teams/$TeamId/channels/$($c.id)/members" @{
                "@odata.type"     = "#microsoft.graph.aadUserConversationMember"
                roles             = @()
                "user@odata.bind" = "https://graph.microsoft.com/v1.0/users('$($Membros.Membro)')"
            } | Out-Null
            Ok "$($Membros.Upn) adicionado ao canal privado (os outros membros do Team ficam de fora)"
        } catch { Aviso "não consegui pôr $($Membros.Upn) no canal privado: $($_.Exception.Message)" }
    }
    $c | Add-Member -NotePropertyName Novo -NotePropertyValue $true -Force
    return $c
}

function Canal-Conversa([string]$TeamId, $Canal, [string]$Texto) {
    $m = Mudar "postaria uma mensagem com resposta no canal '$($Canal.displayName)'" {
        Graph POST "v1.0/teams/$TeamId/channels/$($Canal.id)/messages" @{ body = @{ contentType = "html"; content = $Texto } }
    }
    if (-not $m) { return }
    try {
        Graph POST "v1.0/teams/$TeamId/channels/$($Canal.id)/messages/$($m.id)/replies" @{
            body = @{ contentType = "html"; content = "Resposta de teste: confira se continua na mesma conversa no destino." }
        } | Out-Null
        Ok "conversa com resposta postada em '$($Canal.displayName)'"
    } catch { Aviso "mensagem postada em '$($Canal.displayName)', mas a resposta falhou: $($_.Exception.Message)" }
}

function Canal-Arquivo([string]$TeamId, $Canal, [string]$Arquivo) {
    if ($script:Simular) { Sim "enviaria $Arquivo para a aba Arquivos de '$($Canal.displayName)'"; return }
    # a pasta do SharePoint do canal pode levar um tempo para existir (no privado, o site é criado na hora)
    $pasta = $null
    for ($i = 0; $i -lt 18 -and -not $pasta; $i++) {
        try { $pasta = Graph GET "v1.0/teams/$TeamId/channels/$($Canal.id)/filesFolder" -Tentativas 1 } catch { Start-Sleep -Seconds 10 }
    }
    if (-not $pasta) { Aviso "a pasta de arquivos de '$($Canal.displayName)' ainda não existe. Abra a aba Arquivos no Teams e rode de novo."; return }
    $texto = "Arquivo de teste do canal $($Canal.displayName). Criado em $(Get-Date -Format 'dd/MM/yyyy HH:mm')."
    Graph PUT "v1.0/drives/$($pasta.parentReference.driveId)/items/$($pasta.id):/$($Arquivo):/content" $texto "text/plain" | Out-Null
    Ok "$Arquivo na aba Arquivos de '$($Canal.displayName)'"
}

# ------------------------------------------------------------------ grupo do Microsoft 365 sem Team
function Grupos-M365([string]$Nome, $Ids, [string]$MeuId) {
    Etapa "Grupo do Microsoft 365 '$Nome'"
    $g = @(Grupo-PorNome $Nome | Where-Object { $_.groupTypes -contains "Unified" })[0]
    $novo = $false
    if (-not $g) {
        $g = Mudar "criaria o grupo do Microsoft 365 privado '$Nome'" {
            Graph POST "v1.0/groups" @{
                displayName         = $Nome
                description         = "Grupo do Microsoft 365 sem Team, para o piloto de migracao"
                groupTypes          = @("Unified")
                mailEnabled         = $true
                mailNickname        = ($Nome -replace '[^A-Za-z0-9]', '')
                securityEnabled     = $false
                visibility          = "Private"
                "owners@odata.bind" = @("https://graph.microsoft.com/v1.0/users('$MeuId')")
            }
        }
        if (-not $g) { Sim "adicionaria $($Ids.Count) membro(s), criaria uma conversa e enviaria Teste-Grupo.txt"; return }
        Ok "grupo criado"
        $novo = $true
    } else { Ok "já existe" }
    Garantir-MembrosGrupo $g.id $Ids $Nome

    if ($novo -or (Confirmar "Criar outra conversa de teste no grupo?")) {
        try {
            Mudar "criaria uma conversa no grupo" {
                Graph POST "v1.0/groups/$($g.id)/threads" @{
                    topic = "Teste de migracao do grupo"
                    posts = @(@{ body = @{ contentType = "html"; content = "Conversa de teste do grupo do Microsoft 365. Se aparecer no destino, a conversa migrou." } })
                } | Out-Null
            } | Out-Null
            if (-not $script:Simular) { Ok "conversa criada" }
        } catch { Aviso "a caixa do grupo ainda está sendo criada; rode de novo em alguns minutos para criar a conversa." }
    }

    $drv = $null
    for ($i = 0; $i -lt 12 -and -not $drv; $i++) {
        try { $drv = Graph GET "v1.0/groups/$($g.id)/drive?`$select=id" -Tentativas 1 } catch { Start-Sleep -Seconds 10 }
    }
    if (-not $drv) { Aviso "o site do grupo ainda não ficou pronto; rode de novo em alguns minutos para enviar o arquivo."; return }
    Mudar "enviaria Teste-Grupo.txt para os arquivos do grupo" {
        Graph PUT "v1.0/drives/$($drv.id)/root:/Teste-Grupo.txt:/content" "Arquivo de teste do grupo $Nome." "text/plain" | Out-Null
    } | Out-Null
    if (-not $script:Simular) { Ok "arquivo Teste-Grupo.txt nos arquivos do grupo" }
}

# ------------------------------------------------------------------ grupo de segurança
function Grupos-SG([string]$Nome, $Ids) {
    Etapa "Grupo de segurança '$Nome'"
    $g = @(Grupo-PorNome $Nome | Where-Object { $_.securityEnabled -and -not ($_.groupTypes -contains "Unified") })[0]
    if (-not $g) {
        $g = Mudar "criaria o grupo de segurança '$Nome'" {
            Graph POST "v1.0/groups" @{
                displayName     = $Nome
                description     = "Grupo de seguranca do piloto de migracao"
                mailEnabled     = $false
                mailNickname    = ($Nome -replace '[^A-Za-z0-9]', '')
                securityEnabled = $true
            }
        }
        if (-not $g) { Sim "adicionaria $($Ids.Count) membro(s)"; return }
        Ok "grupo criado"
    } else { Ok "já existe" }
    Garantir-MembrosGrupo $g.id $Ids $Nome
}

# ##################################################################################
#  OBJETOS DO EXCHANGE
#  Lista de distribuição, grupo de segurança com e-mail, contato, caixa
#  compartilhada (FullAccess e SendAs) e caixa de sala, criados na NUVEM.
#  Os nomes terminam em -Cloud. Os criados no AD terminam em -NexusAD e -AcmeAD,
#  e a conferência do fim mostra todos os LAB-* com a origem de cada um.
# ##################################################################################
function Conectar-ExchangeTenant([string]$Tenant) {
    Garantir-Modulo "ExchangeOnlineManagement"
    Info "login de ADMIN do Exchange Online do tenant $Tenant."
    Info "se a janela sugerir a conta de outro tenant, clique em 'Usar outra conta'."
    Tentar-Login "Exchange Online" { Connect-ExchangeOnline -ShowBanner:$false -ErrorAction Stop }
    $inicial = (Get-AcceptedDomain | Where-Object InitialDomain).DomainName
    Write-Host ""
    Campo "Organização" (Get-OrganizationConfig).DisplayName
    Campo "Tenant" $inicial
    if ($inicial -ne $Tenant) {
        Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue | Out-Null
        Encerrar "Login no tenant errado: esperado $Tenant, conectado em $inicial. Nada foi alterado."
    }
    return $inicial
}

function Exo-Existe([string]$Nome) {
    return [bool](Get-Recipient -Identity $Nome -ErrorAction SilentlyContinue)
}

function Exo-Origem($r) {
    if ($r.IsDirSynced) { return "AD (sincronizado)" } else { return "Nuvem" }
}

function Invoke-ObjetosExchange {
    Titulo "OBJETOS DO EXCHANGE" "lista, grupo com e-mail, contato, caixa compartilhada e sala, criados na nuvem"
    Write-Host ""
    Write-Host "     [1]  Criar ou completar os objetos -Cloud   " -ForegroundColor Cyan -NoNewline; Write-Host "num tenant, e depois conferir" -ForegroundColor Gray
    Write-Host "     [2]  Só conferir                            " -ForegroundColor Cyan -NoNewline; Write-Host "os LAB-* da nuvem e do AD, num tenant ou nos dois lado a lado (não cria nada)" -ForegroundColor Gray
    Write-Host "     [0]  Voltar" -ForegroundColor DarkGray
    $modoExo = Ler-Opcao "Opção:" @("1", "2")

    if ($modoExo -eq "2") {
        $tenants = @(Escolher-Tenants)
        $porTenant = [ordered]@{}
        foreach ($t in $tenants) {
            $dom = Conectar-ExchangeTenant $t
            try {
                $ref = "{0}@{1}" -f $script:Membros[0], $dom
                $linhas = @(Coletar-ObjetosLab $ref)
                $papel = if ($t -eq $script:Origem) { "ORIGEM" } else { "DESTINO" }
                Etapa ("{0} · {1}" -f $papel, $dom)
                Mostrar-ObjetosLab $linhas $dom
                $porTenant[$t] = $linhas
            } finally {
                Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue | Out-Null
            }
        }
        if ($porTenant.Count -eq 2) {
            Comparar-ObjetosLab $porTenant[$script:Origem] $porTenant[$script:Destino]
            if (@($script:X500Faltando).Count) { Corrigir-X500Destino @($script:X500Faltando) }
        }
        Info "grupo de segurança sem e-mail (ex.: LAB-SG-*) não aparece: o Exchange só lista o que tem e-mail."
        return
    }

    $t = @(Escolher-Tenants -Unico)[0]
    $membros = @($script:Membros)
    $r = Pergunta ("Membros (Enter = {0}):" -f ($script:Membros -join ","))
    if ($r) { $membros = @($r -split '\s*,\s*' | Where-Object { $_ }) }
    $dom = Conectar-ExchangeTenant $t
    try {
        Etapa "Membros"
        $upns = @()
        foreach ($m in $membros) {
            $upn = if ($m -like "*@*") { $m } else { "$m@$dom" }
            $rc = Get-Recipient -Identity $upn -ErrorAction SilentlyContinue
            if ($rc) { $upns += $upn; Ok ("{0}  ({1})" -f $upn, (Exo-Origem $rc)) } else { Aviso "$upn não existe neste tenant: ignorado" }
        }
        if ($upns.Count -lt 2) { Encerrar "São precisos pelo menos 2 membros válidos." }
        $m1 = $upns[0]; $m2 = $upns[1]; $m3 = if ($upns.Count -ge 3) { $upns[2] } else { $upns[1] }
        $c1 = ($m1 -split "@")[0]; $c2 = ($m2 -split "@")[0]; $c3 = ($m3 -split "@")[0]

        $plano = @(
            [pscustomobject]@{ Nome = "LAB-DL-Cloud";            Tipo = "Lista de distribuição";         Detalhe = "membros: $c1, $c2" }
            [pscustomobject]@{ Nome = "LAB-MESG-Cloud";          Tipo = "Grupo de segurança com e-mail"; Detalhe = "membros: $c2, $c3" }
            [pscustomobject]@{ Nome = "LAB-Contato-Cloud";       Tipo = "Contato de e-mail";             Detalhe = "contato.lab@exemplo.com" }
            [pscustomobject]@{ Nome = "LAB-Compartilhada-Cloud"; Tipo = "Caixa compartilhada";           Detalhe = "FullAccess: $c1 · SendAs: $c2" }
            [pscustomobject]@{ Nome = "LAB-Sala-Cloud";          Tipo = "Caixa de sala";                 Detalhe = "-" }
        )
        Etapa "Plano"
        foreach ($p in $plano) {
            $estado = if (Exo-Existe $p.Nome) { "já existe" } else { "criar" }
            Write-Host ("   {0,-25} {1,-31} {2,-10} {3}" -f $p.Nome, $p.Tipo, $estado, $p.Detalhe) -ForegroundColor Gray
        }
        if (-not (Confirmar "Criar ou completar os objetos?")) { Encerrar "Cancelado antes de qualquer mudança." }

        Etapa "Lista de distribuição"
        if (-not (Exo-Existe "LAB-DL-Cloud")) {
            Mudar "criaria LAB-DL-Cloud" {
                New-DistributionGroup -Name "LAB-DL-Cloud" -Alias "lab-dl-cloud" -PrimarySmtpAddress "lab-dl-cloud@$dom" -Type Distribution -Members $m1, $m2 | Out-Null
            } | Out-Null
            if (-not $script:Simular) { Ok "LAB-DL-Cloud criada" }
        } else { Ok "LAB-DL-Cloud já existe" }

        Etapa "Grupo de segurança com e-mail"
        if (-not (Exo-Existe "LAB-MESG-Cloud")) {
            Mudar "criaria LAB-MESG-Cloud" {
                New-DistributionGroup -Name "LAB-MESG-Cloud" -Alias "lab-mesg-cloud" -PrimarySmtpAddress "lab-mesg-cloud@$dom" -Type Security -Members $m2, $m3 | Out-Null
            } | Out-Null
            if (-not $script:Simular) { Ok "LAB-MESG-Cloud criado" }
        } else { Ok "LAB-MESG-Cloud já existe" }

        Etapa "Contato de e-mail"
        if (-not (Exo-Existe "LAB-Contato-Cloud")) {
            Mudar "criaria LAB-Contato-Cloud" {
                New-MailContact -Name "LAB-Contato-Cloud" -Alias "lab-contato-cloud" -ExternalEmailAddress "contato.lab@exemplo.com" | Out-Null
            } | Out-Null
            if (-not $script:Simular) { Ok "LAB-Contato-Cloud criado" }
        } else { Ok "LAB-Contato-Cloud já existe" }

        Etapa "Caixa compartilhada"
        $nova = $false
        if (-not (Exo-Existe "LAB-Compartilhada-Cloud")) {
            Mudar "criaria LAB-Compartilhada-Cloud" {
                New-Mailbox -Shared -Name "LAB-Compartilhada-Cloud" -Alias "lab-compartilhada-cloud" -PrimarySmtpAddress "lab-compartilhada-cloud@$dom" -WarningAction SilentlyContinue | Out-Null
            } | Out-Null
            if (-not $script:Simular) { Ok "LAB-Compartilhada-Cloud criada"; $nova = $true }
        } else { Ok "LAB-Compartilhada-Cloud já existe" }
        if (-not $script:Simular) {
            # a caixa recém-criada pode levar alguns segundos para aceitar permissões
            for ($i = 0; $i -lt 6 -and -not (Get-Mailbox -Identity "LAB-Compartilhada-Cloud" -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Seconds 10 }
            if ($nova) { Start-Sleep -Seconds 15 }
        }
        $fa = @(Get-MailboxPermission -Identity "LAB-Compartilhada-Cloud" -User $m1 -ErrorAction SilentlyContinue | Where-Object { $_.AccessRights -contains "FullAccess" })
        if (-not $fa.Count) {
            Mudar "daria FullAccess a $m1" { Add-MailboxPermission -Identity "LAB-Compartilhada-Cloud" -User $m1 -AccessRights FullAccess -InheritanceType All | Out-Null } | Out-Null
        }
        $sa = @(Get-RecipientPermission -Identity "LAB-Compartilhada-Cloud" -Trustee $m2 -ErrorAction SilentlyContinue | Where-Object { $_.AccessRights -contains "SendAs" })
        if (-not $sa.Count) {
            Mudar "daria SendAs a $m2" { Add-RecipientPermission -Identity "LAB-Compartilhada-Cloud" -Trustee $m2 -AccessRights SendAs -Confirm:$false | Out-Null } | Out-Null
        }
        if (-not $script:Simular) { Ok "FullAccess: $c1 · SendAs: $c2" }

        Etapa "Caixa de sala"
        if (-not (Exo-Existe "LAB-Sala-Cloud")) {
            Mudar "criaria LAB-Sala-Cloud" {
                New-Mailbox -Room -Name "LAB-Sala-Cloud" -Alias "lab-sala-cloud" -PrimarySmtpAddress "lab-sala-cloud@$dom" -WarningAction SilentlyContinue | Out-Null
            } | Out-Null
            if (-not $script:Simular) { Ok "LAB-Sala-Cloud criada" }
        } else { Ok "LAB-Sala-Cloud já existe" }

        Etapa "Conferência: de onde veio cada objeto"
        Mostrar-ObjetosLab @(Coletar-ObjetosLab $m1) $dom
    } finally {
        Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue | Out-Null
    }
}

# tipo do Exchange em português curto
function Tipo-Curto([string]$t) {
    switch ($t) {
        "UserMailbox"                    { "Usuário" }
        "SharedMailbox"                  { "Caixa compartilhada" }
        "RoomMailbox"                    { "Sala" }
        "EquipmentMailbox"               { "Equipamento" }
        "MailContact"                    { "Contato" }
        "MailUser"                       { "Usuário de e-mail" }
        "MailUniversalDistributionGroup" { "Lista de distribuição" }
        "MailUniversalSecurityGroup"     { "Grupo com e-mail" }
        "GroupMailbox"                   { "Grupo do M365" }
        "DynamicDistributionGroup"       { "Lista dinâmica" }
        default                          { $t }
    }
}
function Cortar([string]$t, [int]$n) {
    if ($t.Length -le $n) { return $t }
    return $t.Substring(0, $n - 1) + "…"
}

# todos os destinatários LAB-* do tenant conectado, mais um usuário de referência,
# com membros (listas e grupos), acessos (caixas) e endereços X500 para comparar entre tenants
function Antes-Arroba([string]$v) { return ([string]$v -split "@")[0].ToLower() }
function Coletar-ObjetosLab([string]$Referencia) {
    $lista = @(Get-Recipient -Filter "Name -like 'LAB-*' -or DisplayName -like 'LAB-*'" -ResultSize Unlimited -ErrorAction SilentlyContinue)
    if ($Referencia) { $lista += @(Get-Recipient -Identity $Referencia -ErrorAction SilentlyContinue) }
    $lista = @($lista | Sort-Object Guid -Unique)
    foreach ($x in ($lista | Sort-Object DisplayName)) {
        $tipo = [string]$x.RecipientTypeDetails
        $membros = $null; $fa = $null; $sa = $null
        # o Get-Recipient não traz o LegacyExchangeDN: busca pelo comando de cada tipo
        $id = $x.Guid.ToString()
        $leg = switch -Wildcard ($tipo) {
            "*Mailbox"     { (Get-Mailbox -Identity $id -ErrorAction SilentlyContinue).LegacyExchangeDN }
            "Mail*Group"   { (Get-DistributionGroup -Identity $id -ErrorAction SilentlyContinue).LegacyExchangeDN }
            "MailContact"  { (Get-MailContact -Identity $id -ErrorAction SilentlyContinue).LegacyExchangeDN }
            default        { $null }
        }
        if ($tipo -in "MailUniversalDistributionGroup", "MailUniversalSecurityGroup") {
            $membros = @(Get-DistributionGroupMember -Identity $x.Guid.ToString() -ResultSize Unlimited -ErrorAction SilentlyContinue |
                ForEach-Object { $_.DisplayName } | Sort-Object) -join ", "
        }
        if ($tipo -in "SharedMailbox", "RoomMailbox") {
            $fa = @(Get-MailboxPermission -Identity $x.Guid.ToString() -ErrorAction SilentlyContinue |
                Where-Object { -not $_.IsInherited -and $_.AccessRights -contains "FullAccess" -and $_.User -notlike "NT AUTHORITY*" } |
                ForEach-Object { Antes-Arroba $_.User } | Sort-Object -Unique) -join ", "
            $sa = @(Get-RecipientPermission -Identity $x.Guid.ToString() -ErrorAction SilentlyContinue |
                Where-Object { $_.AccessRights -contains "SendAs" -and $_.Trustee -notlike "NT AUTHORITY*" } |
                ForEach-Object { Antes-Arroba $_.Trustee } | Sort-Object -Unique) -join ", "
        }
        [pscustomobject]@{
            Nome        = $x.DisplayName
            Tipo        = Tipo-Curto $tipo
            TipoExo     = $tipo
            Id          = $x.Guid.ToString()
            IsDirSynced = [bool]$x.IsDirSynced
            Origem      = if ($x.IsDirSynced) { "AD" } else { "Nuvem" }
            Email       = [string]$x.PrimarySmtpAddress
            LegDN       = [string]$leg
            X500        = @($x.EmailAddresses | Where-Object { "$_" -like "X500:*" } | ForEach-Object { ("$_").Substring(5) })
            Membros     = $membros
            FullAccess  = $fa
            SendAs      = $sa
        }
    }
}

# grava no destino o X500 que falta em objetos de NUVEM (os do AD só pelo Entra Connect)
function Corrigir-X500Destino($Faltando) {
    Etapa "Corrigir o X500 que falta"
    Info "objetos de nuvem no destino aceitam o X500 por comando. É a correção padrão quando a ferramenta não grava."
    foreach ($f in $Faltando) { Write-Host ("   {0,-26} {1}" -f $f.Nome, (Cortar $f.X500 90)) -ForegroundColor Gray }
    if (-not (Confirmar ("Gravar o X500 nos {0} objeto(s) do DESTINO?" -f @($Faltando).Count))) { Info "nada foi alterado."; return }
    $null = Conectar-ExchangeTenant $script:Destino
    try {
        foreach ($f in $Faltando) {
            Mudar "gravaria $($f.X500) em $($f.Nome)" {
                if ($f.TipoExo -like "*Mailbox") {
                    Set-Mailbox -Identity $f.Id -EmailAddresses @{ Add = $f.X500 } -ErrorAction Stop
                } else {
                    Set-DistributionGroup -Identity $f.Id -EmailAddresses @{ Add = $f.X500 } -BypassSecurityGroupManagerCheck -ErrorAction Stop
                }
                Ok "$($f.Nome): X500 gravado"
            } | Out-Null
        }
    } catch {
        Falha "não consegui gravar: $($_.Exception.Message)"
    } finally {
        Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue | Out-Null
    }
    Info "rode a conferência de novo para ver as linhas do X500 ficarem verdes."
}

# tabela de um tenant: e-mail sem o domínio do tenant (o domínio vai no título)
function Mostrar-ObjetosLab($Linhas, [string]$Dominio) {
    if (-not @($Linhas).Count) { Info "(nenhum objeto LAB-* com e-mail)"; return }
    Write-Host ("   {0,-26} {1,-22} {2,-7} {3}" -f "Objeto", "Tipo", "Veio de", "E-mail (@$Dominio quando não indicado)") -ForegroundColor DarkGray
    foreach ($l in $Linhas) {
        $mail = if ($l.Email -like "*@$Dominio") { ($l.Email -split "@")[0] } else { $l.Email }
        $cor = if ($l.Origem -eq "AD") { "Cyan" } else { "White" }
        Write-Host ("   {0,-26} {1,-22} {2,-7} {3}" -f (Cortar $l.Nome 26), (Cortar $l.Tipo 22), $l.Origem, $mail) -ForegroundColor $cor
    }
    Write-Host ""
    Write-Host "   Veio de: Nuvem = criado no Microsoft 365 · AD = sincronizado pelo Entra Connect (IsDirSynced)" -ForegroundColor DarkGray
}

# lado a lado: onde cada objeto existe e o que isso quer dizer para a migração
function Comparar-ObjetosLab($Origem, $Destino) {
    Etapa "Lado a lado: origem x destino"
    $nomes = @(@($Origem) + @($Destino) | ForEach-Object { $_.Nome } | Where-Object { $_ } | Sort-Object -Unique)
    Write-Host ("   {0,-26} {1,-22} {2,-8} {3,-8} {4}" -f "Objeto", "Tipo", "Origem", "Destino", "O que significa") -ForegroundColor DarkGray
    foreach ($n in $nomes) {
        $o = @($Origem | Where-Object Nome -eq $n)[0]
        $d = @($Destino | Where-Object Nome -eq $n)[0]
        $tipo = if ($o) { $o.Tipo } else { $d.Tipo }
        $co = if ($o) { $o.Origem } else { "—" }
        $cd = if ($d) { $d.Origem } else { "—" }
        if ($o -and $d -and $o.Origem -eq "AD" -and $d.Origem -eq "AD") { $sig = "já sincronizado: o ODM só casa (Match)"; $cor = "Green" }
        elseif ($o -and $d)                                          { $sig = "existe nos dois (migrado ou criado nos dois)"; $cor = "Green" }
        elseif ($o -and $o.Origem -eq "Nuvem")                       { $sig = "falta migrar: trabalho do ODM M365"; $cor = "Yellow" }
        elseif ($o)                                                  { $sig = "do AD, mas fora do escopo do destino"; $cor = "Yellow" }
        else                                                         { $sig = "existe só no destino"; $cor = "Gray" }
        Write-Host ("   {0,-26} {1,-22} {2,-8} {3,-8} {4}" -f (Cortar $n 26), (Cortar $tipo 22), $co, $cd, $sig) -ForegroundColor $cor
    }
    Write-Host ""
    Write-Host "   Origem e Destino: Nuvem = criado no Microsoft 365 · AD = sincronizado · — = não existe" -ForegroundColor DarkGray

    $script:X500Faltando = @()
    # o que existe nos dois: chegou certo?
    $comuns = @($nomes | Where-Object { $n = $_; @($Origem | Where-Object Nome -eq $n).Count -and @($Destino | Where-Object Nome -eq $n).Count })
    if (-not $comuns.Count) { return }
    Etapa "Chegou certo? (o que existe nos dois)"
    foreach ($n in $comuns) {
        $o = @($Origem | Where-Object Nome -eq $n)[0]
        $d = @($Destino | Where-Object Nome -eq $n)[0]
        Write-Host ("   {0}" -f $n) -ForegroundColor White
        if (-not $o.LegDN -and $null -eq $o.Membros -and $null -eq $o.FullAccess) { Write-Host "      [ .. ] nada a comparar para este tipo" -ForegroundColor DarkGray }
        $itens = @()
        if ($null -ne $o.Membros)    { $itens += ,@("Membros",    $o.Membros,    $d.Membros) }
        if ($null -ne $o.FullAccess) { $itens += ,@("FullAccess", $o.FullAccess, $d.FullAccess) }
        if ($null -ne $o.SendAs)     { $itens += ,@("SendAs",     $o.SendAs,     $d.SendAs) }
        foreach ($it in $itens) {
            $vo = if ($it[1]) { $it[1] } else { "(nenhum)" }
            $vd = if ($it[2]) { $it[2] } else { "(nenhum)" }
            if ($vo -eq $vd) { Write-Host ("      [ OK ] {0,-11} iguais: {1}" -f $it[0], $vo) -ForegroundColor Green }
            else { Write-Host ("      [ XX ] {0,-11} origem: {1}  ·  destino: {2}" -f $it[0], $vo, $vd) -ForegroundColor Red }
        }
        # X500: o LegacyExchangeDN da origem precisa estar como X500 no destino
        if ($o.LegDN) {
            if (@($d.X500) -contains $o.LegDN) { Write-Host "      [ OK ] X500        o endereço antigo da origem está no destino" -ForegroundColor Green }
            elseif ($d.Origem -eq "AD") { Write-Host "      [ !! ] X500        falta no destino. Objeto do AD: o X500 tem que vir pelo Entra Connect (o ODM é recusado)" -ForegroundColor Yellow }
            else {
                Write-Host "      [ XX ] X500        falta no destino: respostas a e-mails antigos para este endereço vão voltar (IMCEAEX)" -ForegroundColor Red
                $cn = ($o.LegDN -split "cn=")[-1]
                Write-Host ("             origem: LegacyExchangeDN ...cn={0} · X500 que a origem já tinha: {1}" -f $cn, @($o.X500).Count) -ForegroundColor DarkGray
                Write-Host ("             destino: X500 que tem hoje: {0}" -f @($d.X500).Count) -ForegroundColor DarkGray
                $script:X500Faltando += [pscustomobject]@{ Nome = $n; Id = $d.Id; TipoExo = $d.TipoExo; X500 = "X500:$($o.LegDN)" }
            }
        }
    }
    Write-Host ""
    Write-Host "   Membros e acessos comparados pelo nome (antes do @), porque o domínio muda entre os tenants." -ForegroundColor DarkGray
}

# ##################################################################################
#  VMs DO LAB (VMWARE WORKSTATION)
#  Acha as VMs pela biblioteca do Workstation (inventory.vmls), mostra o estado
#  e liga, reinicia ou desliga na ordem certa: DCs primeiro na subida, por último
#  na descida. Liga em segundo plano (nogui) por padrão. Usa o vmrun.
#  Cuidados que vieram do lab: VM suspensa volta com a hora atrasada (Kerberos),
#  template não entra em ação em lote, RAM do PC conferida antes de ligar.
# ##################################################################################
function Achar-Vmrun {
    $cand = @(
        "${env:ProgramFiles(x86)}\VMware\VMware Workstation\vmrun.exe",
        "$env:ProgramFiles\VMware\VMware Workstation\vmrun.exe"
    )
    foreach ($c in $cand) { if ($c -and (Test-Path $c)) { return $c } }
    $cmd = Get-Command vmrun.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    Encerrar "Não achei o vmrun.exe. Ele vem com o VMware Workstation, normalmente em C:\Program Files (x86)\VMware\VMware Workstation."
}

function Papel-VM([string]$Nome) {
    if ($Nome -match 'template|modelo')  { return [pscustomobject]@{ Ordem = 9; Papel = "Template (fora do lote)" } }
    if ($Nome -match 'DC\d|^DC|-DC')     { return [pscustomobject]@{ Ordem = 1; Papel = "Controlador de domínio" } }
    if ($Nome -match 'ADC|AADC|Connect') { return [pscustomobject]@{ Ordem = 2; Papel = "Entra Connect Sync" } }
    if ($Nome -match 'ODM')              { return [pscustomobject]@{ Ordem = 3; Papel = "Agente do Quest ODM" } }
    return [pscustomobject]@{ Ordem = 4; Papel = "Outra" }
}

function Ler-Vmx([string]$Caminho) {
    $r = @{ MemMB = 0; Suspensa = $false; Trava = $false }
    try {
        foreach ($l in (Get-Content $Caminho -ErrorAction Stop)) {
            if ($l -match '^memsize\s*=\s*"(\d+)"') { $r.MemMB = [int]$Matches[1] }
            if ($l -match '^checkpoint\.vmState\s*=\s*"(.+)"') { $r.Suspensa = $true }
        }
    } catch { }
    $pasta = Split-Path $Caminho -Parent
    $r.Trava = [bool](Get-ChildItem $pasta -Filter "*.lck" -Directory -ErrorAction SilentlyContinue)
    return $r
}

function Rodar-Vmrun([string]$Vmrun, [string[]]$Argumentos) {
    # no Windows PowerShell 5.1, texto no stderr de um .exe vira erro fatal com ErrorActionPreference = Stop
    $ErrorActionPreference = "Continue"
    $saida = (& $Vmrun @Argumentos 2>&1 | ForEach-Object { "$_" }) -join " "
    $ok = ($LASTEXITCODE -eq 0) -and ($saida -notmatch '^\s*Error')
    return [pscustomobject]@{ Ok = $ok; Saida = $saida.Trim() }
}

function Listar-VMs([string]$Vmrun) {
    $ErrorActionPreference = "Continue"
    $vmx = [ordered]@{}
    $inv = Join-Path $env:APPDATA "VMware\inventory.vmls"
    $nomes = @{}
    if (Test-Path $inv) {
        $linhas = Get-Content $inv -ErrorAction SilentlyContinue
        foreach ($l in $linhas) { if ($l -match '^(vmlist\d+)\.DisplayName\s*=\s*"(.*)"') { $nomes[$Matches[1]] = $Matches[2] } }
        foreach ($l in $linhas) {
            if ($l -match '^(vmlist\d+)\.config\s*=\s*"(.+\.vmx)"') {
                $p = $Matches[2]
                if ((Test-Path $p) -and -not $vmx.Contains($p.ToLower())) { $vmx[$p.ToLower()] = @{ Caminho = $p; Nome = $nomes[$Matches[1]] } }
            }
        }
    }
    $arqPasta = Join-Path $script:Raiz "vm-pasta.txt"
    if (Test-Path $arqPasta) {
        $pasta = "$(Get-Content $arqPasta -TotalCount 1)".Trim()
        if ($pasta -and (Test-Path $pasta)) {
            Get-ChildItem $pasta -Recurse -Filter *.vmx -ErrorAction SilentlyContinue |
                Where-Object { $_.Extension -eq '.vmx' } |
                ForEach-Object { if (-not $vmx.Contains($_.FullName.ToLower())) { $vmx[$_.FullName.ToLower()] = @{ Caminho = $_.FullName; Nome = $null } } }
        }
    }
    $ligadas = @(& $Vmrun -T ws list 2>$null | Select-Object -Skip 1 | Where-Object { $_ -match '\.vmx$' })
    foreach ($l in $ligadas) { if (-not $vmx.Contains($l.ToLower())) { $vmx[$l.ToLower()] = @{ Caminho = $l; Nome = $null } } }
    $ligadasLc = @($ligadas | ForEach-Object { $_.ToLower() })

    $lista = foreach ($k in $vmx.Keys) {
        $v = $vmx[$k]
        $nome = if ($v.Nome) { $v.Nome } else { [IO.Path]::GetFileNameWithoutExtension($v.Caminho) }
        $pp = Papel-VM $nome
        $info = Ler-Vmx $v.Caminho
        $estado = if ($ligadasLc -contains $k) { "Ligada" } elseif ($info.Suspensa) { "Suspensa" } else { "Desligada" }
        [pscustomobject]@{
            Ordem   = $pp.Ordem
            Nome    = $nome
            Papel   = $pp.Papel
            Estado  = $estado
            MemMB   = $info.MemMB
            Trava   = ($info.Trava -and $estado -ne "Ligada")
            Caminho = $v.Caminho
        }
    }
    return @($lista | Sort-Object Ordem, Nome)
}

# histórico das ações, gravado em logs\vm-historico.log (aparece também nas próximas execuções)
function Arq-HistoricoVM { return (Join-Path (Join-Path $script:Raiz "logs") "vm-historico.log") }
function Registrar-VM([string]$Texto) {
    if ($script:Simular) { $Texto = "[simulação] $Texto" }
    $linha = "{0}  {1}" -f (Get-Date -Format "dd/MM HH:mm"), $Texto
    try { Add-Content -Path (Arq-HistoricoVM) -Value $linha -Encoding UTF8 } catch { }
}
function Duracao([datetime]$Inicio) {
    $t = (Get-Date) - $Inicio
    if ($t.TotalMinutes -ge 1) { return ("{0} min {1} s" -f [int][math]::Floor($t.TotalMinutes), $t.Seconds) }
    return ("{0} s" -f [int]$t.TotalSeconds)
}
function Zerar-Contagem { $script:VMRes = @{ Ok = 0; Falha = 0; Pulada = 0 } }
function Texto-Contagem([string]$Verbo) {
    $r = $script:VMRes
    return ("{0} {1}, {2} já estavam assim, {3} falha(s)" -f $r.Ok, $Verbo, $r.Pulada, $r.Falha)
}

function IP-VM([string]$Vmrun, $vm) {
    if ($vm.Estado -ne "Ligada") { return "-" }
    $r = Rodar-Vmrun $Vmrun @("-T", "ws", "getGuestIPAddress", $vm.Caminho)
    if ($r.Ok -and $r.Saida -match '^\d+\.\d+\.\d+\.\d+$') { return $r.Saida }
    return "subindo"
}

function Painel-VMs([string]$Vmrun, $vms) {
    Clear-Host
    Titulo "VMs DO LAB" "liga, reinicia e desliga as VMs do VMware Workstation na ordem certa"
    Write-Host ("   {0}  {1,-22} {2,-24} {3,-10} {4,-16} {5,7}" -f "#", "VM", "Papel", "Estado", "IP", "RAM") -ForegroundColor DarkGray
    foreach ($v in $vms) {
        $cor = switch ($v.Estado) { "Ligada" { "Green" } "Suspensa" { "Yellow" } default { "Gray" } }
        $ram = if ($v.MemMB) { "{0:N1} GB" -f ($v.MemMB / 1024) } else { "-" }
        $ordem = if ($v.Ordem -eq 9) { "-" } else { "$($v.Ordem)" }
        $ip = IP-VM $Vmrun $v
        Write-Host ("   {0}  {1,-22} {2,-24} {3,-10} {4,-16} {5,7}" -f $ordem, $v.Nome, $v.Papel, $v.Estado, $ip, $ram) -ForegroundColor $cor
    }
    $lig = @($vms | Where-Object Estado -eq "Ligada")
    $ramLig = ($lig | Measure-Object MemMB -Sum).Sum
    $livre = try { [int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1024) } catch { 0 }
    Write-Host ""
    Write-Host ("   Ligadas: {0} de {1}   ·   RAM das ligadas: {2:N1} GB   ·   RAM livre no PC: {3:N1} GB" -f $lig.Count, $vms.Count, ($ramLig / 1024), ($livre / 1024)) -ForegroundColor White
    $modo = if ($script:VMJanela) { "com a janela do VMware" } else { "em segundo plano" }
    Write-Host "   Modo de ligar: $modo   ·   IP 'subindo' = VM ligada, Windows ainda sem VMware Tools respondendo" -ForegroundColor DarkGray
    $susp = @($vms | Where-Object Estado -eq "Suspensa")
    if ($susp.Count) { Aviso ("suspensa(s): {0}. Ao retomar, a hora volta atrasada: confira com w32tm /query /status antes de usar o AD." -f (($susp.Nome) -join ", ")) }
    $trv = @($vms | Where-Object Trava)
    if ($trv.Count) { Aviso ("trava (.lck) de uma execução anterior em: {0}. Se não ligar, feche o VMware e apague a pasta .lck da VM." -f (($trv.Nome) -join ", ")) }

    Write-Host ""
    Write-Host "   ÚLTIMAS AÇÕES" -ForegroundColor DarkCyan
    $hist = @()
    if (Test-Path (Arq-HistoricoVM)) { $hist = @(Get-Content (Arq-HistoricoVM) -Encoding UTF8 -Tail 6) }
    if ($hist.Count) { foreach ($h in $hist) { Write-Host "     $h" -ForegroundColor Gray } }
    else { Write-Host "     (nenhuma ainda)" -ForegroundColor DarkGray }
}

# confere a RAM livre do PC antes de ligar
function Conferir-Memoria($alvo) {
    $novas = @($alvo | Where-Object Estado -ne "Ligada")
    if (-not $novas.Count) { return $true }
    $precisa = ($novas | Measure-Object MemMB -Sum).Sum
    try { $livre = [int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1024) } catch { return $true }
    Campo "RAM das VMs a ligar" ("{0:N1} GB" -f ($precisa / 1024))
    Campo "RAM livre no PC" ("{0:N1} GB" -f ($livre / 1024))
    if ($precisa -gt ($livre * 0.9)) {
        Aviso "a RAM das VMs passa da memória livre do PC: o Windows vai usar disco e tudo fica lento."
        return (Confirmar "Ligar mesmo assim?")
    }
    return $true
}

function Esperar-Windows([string]$Vmrun, $vm) {
    $inicio = Get-Date
    while (((Get-Date) - $inicio).TotalSeconds -lt 300) {
        $st = (Rodar-Vmrun $Vmrun @("-T", "ws", "checkToolsState", $vm.Caminho)).Saida
        if ($st -match 'running') { return "ok" }
        if ($st -match 'unknown' -and ((Get-Date) - $inicio).TotalSeconds -ge 60) { return "semtools" }
        Start-Sleep -Seconds 10
    }
    return "tempo"
}

function Ligar-VM([string]$Vmrun, $vm) {
    if ($vm.Estado -eq "Ligada") { Info "$($vm.Nome) já estava ligada: pulei"; $script:VMRes.Pulada++; return $false }
    $modo = if ($script:VMJanela) { "gui" } else { "nogui" }
    $acao = if ($vm.Estado -eq "Suspensa") { "retomaria" } else { "ligaria" }
    $r = Mudar "$acao $($vm.Nome)" { Rodar-Vmrun $Vmrun @("-T", "ws", "start", $vm.Caminho, $modo) }
    if ($null -eq $r) { return $false }
    if (-not $r.Ok) {
        $script:VMRes.Falha++
        Registrar-VM "falha ao ligar $($vm.Nome): $($r.Saida)"
        Falha "$($vm.Nome): $($r.Saida)"
        if ($r.Saida -match 'lock|in use|em uso') { Info "parece trava (.lck): feche o VMware e apague a pasta .lck da VM." }
        return $false
    }
    $script:VMRes.Ok++
    $onde = if ($script:VMJanela) { "" } else { " em segundo plano" }
    if ($vm.Estado -eq "Suspensa") { Ok "$($vm.Nome) retomada$onde"; Aviso "$($vm.Nome) voltou de suspensão: confira a hora com w32tm antes de usar o AD." }
    else { Ok "$($vm.Nome) ligando$onde" }
    return $true
}

function Desligar-VM([string]$Vmrun, $vm) {
    if ($vm.Estado -ne "Ligada") { $script:VMRes.Pulada++; return }
    $r = Mudar "desligaria $($vm.Nome) pelo Windows" { Rodar-Vmrun $Vmrun @("-T", "ws", "stop", $vm.Caminho, "soft") }
    if ($null -eq $r) { return }
    if ($r.Ok) { Ok "$($vm.Nome) desligada"; $script:VMRes.Ok++; return }
    Falha "$($vm.Nome): não desligou pelo Windows ($($r.Saida))"
    Info "isso acontece quando o VMware Tools não responde. Desligar à força é como tirar da tomada."
    if (Confirmar "Desligar $($vm.Nome) à força?") {
        $r2 = Rodar-Vmrun $Vmrun @("-T", "ws", "stop", $vm.Caminho, "hard")
        if ($r2.Ok) { Ok "$($vm.Nome) desligada à força"; $script:VMRes.Ok++; Registrar-VM "$($vm.Nome) desligada à força (o Windows não respondeu)" }
        else { Falha "$($vm.Nome): $($r2.Saida)"; $script:VMRes.Falha++; Registrar-VM "falha ao desligar $($vm.Nome): $($r2.Saida)" }
    } else { $script:VMRes.Falha++ }
}

function Ligar-EmOrdem([string]$Vmrun, $vms) {
    if (-not (Conferir-Memoria $vms)) { Info "nada foi ligado."; return }
    foreach ($ordem in 1, 2, 3, 4, 9) {
        $grupo = @($vms | Where-Object Ordem -eq $ordem)
        if (-not $grupo.Count) { continue }
        Etapa ("Ligando: {0}" -f $grupo[0].Papel)
        $novas = @()
        foreach ($vm in $grupo) { if (Ligar-VM $Vmrun $vm) { $novas += $vm } }
        if ($script:Simular -or -not $novas.Count) { continue }
        if ($ordem -eq 1) {
            foreach ($vm in $novas) {
                Info "esperando o Windows de $($vm.Nome) responder (VMware Tools, até 5 min)..."
                switch (Esperar-Windows $Vmrun $vm) {
                    "ok"       { Ok "$($vm.Nome) respondendo" }
                    "semtools" { Aviso "$($vm.Nome) sem VMware Tools: não dá para saber quando subiu. Espero 90 s."; Start-Sleep -Seconds 90 }
                    "tempo"    { Aviso "$($vm.Nome) não respondeu em 5 min; sigo mesmo assim." }
                }
            }
            if (@($vms | Where-Object { $_.Ordem -gt 1 }).Count) {
                Info "mais 60 s para os serviços do AD (DNS, Netlogon, KDC) ficarem prontos..."
                Start-Sleep -Seconds 60
            }
        } elseif (@($vms | Where-Object { $_.Ordem -gt $ordem }).Count) {
            Info "30 s antes da próxima etapa..."
            Start-Sleep -Seconds 30
        }
    }
}

# espera as VMs saírem da lista de ligadas (o desligamento pelo Windows pode levar um tempo)
function Esperar-Desligadas([string]$Vmrun, $vms) {
    if ($script:Simular) { return }
    $caminhos = @($vms | ForEach-Object { $_.Caminho.ToLower() })
    $inicio = Get-Date
    while (((Get-Date) - $inicio).TotalSeconds -lt 180) {
        $lig = @((Rodar-Vmrun $Vmrun @("-T", "ws", "list")).Saida -split '\s+(?=[A-Za-z]:\\)' | ForEach-Object { $_.Trim().ToLower() })
        if (-not @($caminhos | Where-Object { $lig -contains $_ }).Count) { return }
        Start-Sleep -Seconds 5
    }
    Aviso "alguma VM ainda aparece ligada depois de 3 min; vou seguir e ela será pulada ao ligar."
}

function Desligar-EmOrdem([string]$Vmrun, $vms) {
    foreach ($ordem in 9, 4, 3, 2, 1) {
        $grupo = @($vms | Where-Object { $_.Ordem -eq $ordem -and $_.Estado -eq "Ligada" })
        if (-not $grupo.Count) { continue }
        Etapa ("Desligando: {0}" -f $grupo[0].Papel)
        foreach ($vm in $grupo) { Desligar-VM $Vmrun $vm }
    }
}

function Escolher-VMs($vms, [string]$Titulo, [switch]$SoLigadas) {
    $base = if ($SoLigadas) { @($vms | Where-Object Estado -eq "Ligada") } else { @($vms) }
    if (-not $base.Count) { Info "nenhuma VM para escolher."; return @() }
    $esc = @(Escolher-Lista ($base | Select-Object Nome, Papel, Estado, Caminho) $Titulo -Varios)
    return @($base | Where-Object { $esc.Caminho -contains $_.Caminho })
}

# snapshots: tira de todas ou das escolhidas, de preferência desligadas
function Snapshot-VMs([string]$Vmrun, $alvo) {
    $padrao = "{0} - " -f (Get-Date -Format "yyyy-MM-dd")
    $nome = Pergunta "Nome do snapshot (ex.: ${padrao}antes dos grupos no AD):"
    if (-not $nome) { Info "sem nome, nada foi feito."; return }
    $lig = @($alvo | Where-Object Estado -eq "Ligada")
    $religar = $false
    if ($lig.Count) {
        Aviso ("{0} VM(s) ligada(s). Com a VM ligada, o snapshot salva também a memória: leva minutos e o vmrun não mostra progresso." -f $lig.Count)
        Info "desligado é mais rápido (segundos) e deixa as VMs consistentes entre si."
        if (Confirmar "Desligar na ordem certa antes do snapshot?") {
            Desligar-EmOrdem $Vmrun $lig
            Esperar-Desligadas $Vmrun $lig
            $religar = Confirmar "Ligar de novo na ordem do lab depois do snapshot?"
        }
    }
    Etapa "Snapshot '$nome'"
    foreach ($vm in $alvo) {
        $r = Mudar "tiraria o snapshot de $($vm.Nome)" { Rodar-Vmrun $Vmrun @("-T", "ws", "snapshot", $vm.Caminho, $nome) }
        if ($null -eq $r) { continue }
        if ($r.Ok) { Ok "$($vm.Nome)"; $script:VMRes.Ok++ } else { Falha "$($vm.Nome): $($r.Saida)"; $script:VMRes.Falha++ }
    }
    Registrar-VM ("snapshot '{0}': {1}" -f $nome, (Texto-Contagem "criado(s)"))
    if ($religar) {
        $caminhos = @($alvo.Caminho)
        Ligar-EmOrdem $Vmrun @(Listar-VMs $Vmrun | Where-Object { $caminhos -contains $_.Caminho })
    }
}

function Ver-Snapshots([string]$Vmrun, $vms) {
    $ErrorActionPreference = "Continue"
    Etapa "Snapshots de cada VM"
    foreach ($vm in $vms) {
        $linhas = @((& $Vmrun -T ws listSnapshots $vm.Caminho 2>$null) | Select-Object -Skip 1)
        Write-Host ("   {0}  ({1})" -f $vm.Nome, $linhas.Count) -ForegroundColor White
        if ($linhas.Count) { foreach ($l in $linhas) { Write-Host "      · $l" -ForegroundColor Gray } }
        else { Write-Host "      (nenhum)" -ForegroundColor DarkGray }
    }
    Info "para voltar um snapshot, volte todas as VMs para o mesmo ponto, pelo VMware. Os tenants não voltam junto."
}

function Invoke-VMs {
    $vmrun = Achar-Vmrun
    if ($null -eq $script:VMJanela) { $script:VMJanela = $false }
    while ($true) {
        $vms = @(Listar-VMs $vmrun)
        if (-not $vms.Count) {
            Titulo "VMs DO LAB" "liga, reinicia e desliga as VMs do VMware Workstation na ordem certa"
            Aviso "não achei VMs na biblioteca do VMware Workstation."
            $p = Pergunta "Pasta onde ficam as VMs (ex.: D:\VMs), ou Enter para voltar:"
            if (-not $p) { Encerrar "Voltando." }
            if (-not (Test-Path $p)) { Aviso "pasta não encontrada: $p"; continue }
            Set-Content (Join-Path $script:Raiz "vm-pasta.txt") $p -Encoding UTF8
            continue
        }
        $lote = @($vms | Where-Object Ordem -ne 9)
        Painel-VMs $vmrun $vms
        Write-Host ""
        Write-Host "   LIGAR       " -ForegroundColor DarkCyan -NoNewline
        Write-Host "[1] tudo na ordem   [2] só os DCs   [3] escolher   [4] todas de uma vez" -ForegroundColor Cyan
        Write-Host "   REINICIAR   " -ForegroundColor DarkCyan -NoNewline
        Write-Host "[5] tudo na ordem   [6] escolher" -ForegroundColor Cyan
        Write-Host "   DESLIGAR    " -ForegroundColor DarkCyan -NoNewline
        Write-Host "[7] tudo na ordem   [8] escolher" -ForegroundColor Cyan
        Write-Host "   SNAPSHOT    " -ForegroundColor DarkCyan -NoNewline
        Write-Host "[9] tirar           [V] ver os snapshots" -ForegroundColor Cyan
        Write-Host "               " -NoNewline
        Write-Host "[J] janela ou segundo plano   [A] atualizar   [0] voltar ao toolkit" -ForegroundColor DarkGray
        Write-Host ""
        Info "ordem do lab: 1 DCs · 2 Entra Connect · 3 agentes do ODM · 4 outras (pelo nome da VM)."
        $op = Ler-Opcao "Opção:" @("1", "2", "3", "4", "5", "6", "7", "8", "9", "V", "J", "A")
        if ($op -eq "A") { continue }
        if ($op -eq "J") { $script:VMJanela = -not $script:VMJanela; continue }

        Zerar-Contagem
        $inicio = Get-Date
        $registro = $null
        switch ($op) {
            "1" { Ligar-EmOrdem $vmrun $lote; $registro = "ligar tudo na ordem: " + (Texto-Contagem "ligada(s)") }
            "2" { Ligar-EmOrdem $vmrun @($lote | Where-Object Ordem -eq 1); $registro = "ligar só os DCs: " + (Texto-Contagem "ligado(s)") }
            "3" {
                $sel = @(Escolher-VMs $vms "Escolha as VMs para ligar")
                if ($sel.Count) { Ligar-EmOrdem $vmrun $sel; $registro = ("ligar {0}: {1}" -f (($sel.Nome) -join ", "), (Texto-Contagem "ligada(s)")) }
            }
            "4" {
                if (Conferir-Memoria $lote) {
                    Etapa "Ligando todas"
                    foreach ($vm in $lote) { Ligar-VM $vmrun $vm | Out-Null }
                    $registro = "ligar todas de uma vez: " + (Texto-Contagem "ligada(s)")
                }
            }
            "5" {
                $lig = @($lote | Where-Object Estado -eq "Ligada")
                if (Confirmar ("Reiniciar o lab? Desliga {0} VM(s) e liga as {1} na ordem." -f $lig.Count, $lote.Count)) {
                    Desligar-EmOrdem $vmrun $lote
                    Esperar-Desligadas $vmrun $lig
                    Zerar-Contagem
                    Ligar-EmOrdem $vmrun @(Listar-VMs $vmrun | Where-Object Ordem -ne 9)
                    $registro = "reiniciar o lab: " + (Texto-Contagem "religada(s)")
                }
            }
            "6" {
                $sel = @(Escolher-VMs $vms "Escolha as VMs para reiniciar" -SoLigadas)
                if ($sel.Count) {
                    if (@($sel | Where-Object Ordem -eq 1).Count) { Aviso "um DC na lista: enquanto ele reinicia, os servidores do domínio dele perdem o AD por alguns minutos." }
                    if (Confirmar ("Reiniciar {0} VM(s)?" -f $sel.Count)) {
                        Desligar-EmOrdem $vmrun $sel
                        Esperar-Desligadas $vmrun $sel
                        Zerar-Contagem
                        $caminhos = @($sel.Caminho)
                        Ligar-EmOrdem $vmrun @(Listar-VMs $vmrun | Where-Object { $caminhos -contains $_.Caminho })
                        $registro = ("reiniciar {0}: {1}" -f (($sel.Nome) -join ", "), (Texto-Contagem "religada(s)"))
                    }
                }
            }
            "7" {
                $lig = @($vms | Where-Object Estado -eq "Ligada")
                if (-not $lig.Count) { Info "nenhuma VM ligada." }
                elseif (Confirmar ("Desligar {0} VM(s) pelo Windows?" -f $lig.Count)) {
                    Desligar-EmOrdem $vmrun $lig
                    $registro = "desligar tudo na ordem: " + (Texto-Contagem "desligada(s)")
                }
            }
            "8" {
                $sel = @(Escolher-VMs $vms "Escolha as VMs para desligar" -SoLigadas)
                if ($sel.Count -and (Confirmar ("Desligar {0} VM(s) pelo Windows?" -f $sel.Count))) {
                    Desligar-EmOrdem $vmrun $sel
                    $registro = ("desligar {0}: {1}" -f (($sel.Nome) -join ", "), (Texto-Contagem "desligada(s)"))
                }
            }
            "9" {
                Write-Host ""
                Write-Host "     [1]  Todas do lab   [2]  Escolher quais   [0]  Voltar" -ForegroundColor Cyan
                $q = Pergunta "Opção:"
                $alvo = switch ($q) { "1" { $lote } "2" { @(Escolher-VMs $vms "Escolha as VMs para o snapshot") } default { @() } }
                if (@($alvo).Count) { Snapshot-VMs $vmrun @($alvo) }
            }
            "V" { Ver-Snapshots $vmrun $vms }
        }
        if ($registro) { Registrar-VM ("{0} ({1})" -f $registro, (Duracao $inicio)) }
        Write-Host ""
        Pergunta "Enter para voltar ao painel:" | Out-Null
    }
}

# ##################################################################################
#  AD PELO HOST
#  Roda PowerShell dentro das VMs pelo VMware Tools (vmrun runProgramInGuest):
#  não precisa de rede nem de WinRM entre o PC e o domínio.
#  O toolkit copia o script para C:\Windows\Temp da VM, roda, traz a saída e apaga.
#  A credencial de admin do domínio é pedida na hora e fica só na memória.
# ##################################################################################
function Credencial-Floresta([string]$Floresta) {
    if (-not $script:CredAD) { $script:CredAD = @{} }
    if (-not $script:CredAD.ContainsKey($Floresta)) {
        Info ("credencial de admin do domínio {0} (ex.: {1}\Administrator). Fica só na memória enquanto o toolkit estiver aberto." -f $Floresta, ($Floresta.Split(".")[0].ToUpper()))
        $c = Get-Credential -Message "Admin do domínio $Floresta"
        if (-not $c) { Encerrar "Sem credencial, nada foi feito." }
        $script:CredAD[$Floresta] = $c
    }
    return $script:CredAD[$Floresta]
}

function VM-Do([string]$Vmrun, [int]$Ordem, [string]$Floresta) {
    $vm = @(Listar-VMs $Vmrun | Where-Object { $_.Ordem -eq $Ordem -and $_.Nome -match $Floresta })[0]
    if (-not $vm) { Encerrar "Não achei a VM de ordem $Ordem da floresta $Floresta na biblioteca do VMware." }
    if ($vm.Estado -ne "Ligada") { Encerrar "$($vm.Nome) está $($vm.Estado.ToLower()). Ligue pela opção [13] e tente de novo." }
    if ((IP-VM $Vmrun $vm) -eq "subindo") { Encerrar "$($vm.Nome) ainda está subindo (VMware Tools sem responder). Espere um pouco e tente de novo." }
    return $vm
}

# roda um bloco de script dentro da VM e devolve o texto da saída
function Rodar-NaVM([string]$Vmrun, $vm, $Cred, [string]$Script, [string]$Descricao) {
    if ($script:Simular) { Sim "rodaria em $($vm.Nome): $Descricao"; return $null }
    $ErrorActionPreference = "Continue"
    $id = [guid]::NewGuid().ToString("N").Substring(0, 8)
    $localPs1 = Join-Path $env:TEMP "lab-$id.ps1"
    $localOut = Join-Path $env:TEMP "lab-$id.txt"
    $vmPs1 = "C:\Windows\Temp\lab-$id.ps1"
    $vmOut = "C:\Windows\Temp\lab-$id.txt"
    # try/catch: um erro fatal dentro do script (ex.: -ErrorAction Stop) para tudo antes de a mensagem chegar ao arquivo
    $corpo = "`$ErrorActionPreference = 'Continue'`r`ntry {`r`n& {`r`n$Script`r`n} *>&1 | Out-File -FilePath '$vmOut' -Encoding utf8 -Width 220`r`n} catch {`r`n" +
             "('[ XX ] ' + `$_.Exception.Message) | Out-File -FilePath '$vmOut' -Encoding utf8 -Width 220 -Append`r`n" +
             "('       em: ' + `$_.InvocationInfo.Line.Trim()) | Out-File -FilePath '$vmOut' -Encoding utf8 -Width 220 -Append`r`n" +
             "exit 1`r`n}"
    [IO.File]::WriteAllText($localPs1, $corpo, (New-Object System.Text.UTF8Encoding($true)))
    $u = $Cred.UserName
    $p = $Cred.GetNetworkCredential().Password
    $base = @("-T", "ws", "-gu", $u, "-gp", $p)
    try {
        Info "rodando em $($vm.Nome): $Descricao..."
        $r = Rodar-Vmrun $Vmrun ($base + @("copyFileFromHostToGuest", $vm.Caminho, $localPs1, $vmPs1))
        if (-not $r.Ok) {
            if ($r.Saida -match 'authentication|credential|password|senha|logon') {
                $script:CredAD.Remove(($vm.Floresta)) | Out-Null
                Encerrar "A VM recusou a credencial ($u). Confira usuário e senha e rode de novo."
            }
            Encerrar "Não consegui copiar o script para $($vm.Nome): $($r.Saida)"
        }
        $ps = "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe"
        # cada parâmetro do PowerShell vai separado: se for um texto só, a VM recebe um parâmetro inválido e não roda nada
        $exec = Rodar-Vmrun $Vmrun ($base + @("runProgramInGuest", $vm.Caminho, $ps, "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", $vmPs1))
        $r = Rodar-Vmrun $Vmrun ($base + @("copyFileFromGuestToHost", $vm.Caminho, $vmOut, $localOut))
        if ($r.Ok -and (Test-Path $localOut)) {
            $texto = Get-Content $localOut -Raw -Encoding UTF8
            if (-not "$texto".Trim()) { $texto = "(a VM devolveu a saída vazia)" }
            if (-not $exec.Ok) { Aviso "o script terminou com erro na VM: $($exec.Saida)" }
        } else {
            Falha "o script não gerou saída na VM."
            Campo "Execução" $(if ($exec.Saida) { $exec.Saida } else { "(o vmrun não respondeu nada)" })
            Campo "Cópia da saída" $r.Saida
            Info "se a execução falou de login ou senha, a credencial não serve para rodar programas na VM."
            Info "teste à mão, no seu PC: vmrun -T ws -gu NEXUS\Administrator -gp <senha> runProgramInGuest <vmx> C:\Windows\System32\cmd.exe /c whoami"
            $texto = $null
        }
        Rodar-Vmrun $Vmrun ($base + @("deleteFileInGuest", $vm.Caminho, $vmPs1)) | Out-Null
        Rodar-Vmrun $Vmrun ($base + @("deleteFileInGuest", $vm.Caminho, $vmOut)) | Out-Null
        return $texto
    } finally {
        Remove-Item $localPs1, $localOut -ErrorAction SilentlyContinue
        $p = $null
    }
}

function Escolher-Floresta {
    Write-Host ""
    Write-Host "   Em qual floresta?" -ForegroundColor White
    Write-Host "     [1]  nexus.lab   " -ForegroundColor Cyan -NoNewline; Write-Host "sincroniza para os DOIS tenants (SRV-ADC-Acme e SRV-ADC-Nexus)" -ForegroundColor Gray
    Write-Host "     [2]  acme.lab    " -ForegroundColor Cyan -NoNewline; Write-Host "sincroniza só para a origem (SRV-ADC-Acme)" -ForegroundColor Gray
    Write-Host "     [0]  Voltar" -ForegroundColor DarkGray
    switch (Ler-Opcao "Opção:" @("1", "2")) {
        "1" { return [pscustomobject]@{ Dominio = "nexus.lab"; Chave = "Nexus"; Sufixo = "NexusAD" } }
        "2" { return [pscustomobject]@{ Dominio = "acme.lab";  Chave = "Acme";  Sufixo = "AcmeAD" } }
    }
}

function Script-GruposAD([string]$Sufixo, [string[]]$Membros, [switch]$SoListar) {
    $lista = ($Membros | ForEach-Object { "'$_'" }) -join ", "
    $suf = $Sufixo.ToLower()
    $criar = if ($SoListar) { "" } else { @"
`$base = (Get-ADDomain).DistinguishedName
`$dns  = (Get-ADDomain).DNSRoot
`$ou   = "CN=Users,`$base"
`$membros = @($lista)
`$validos = @()
foreach (`$m in `$membros) {
    if (Get-ADUser -Filter "SamAccountName -eq '`$m'") { `$validos += `$m } else { Write-Output "[ !! ] usuário `$m não existe em `${dns}: ignorado" }
}
`$m1 = `$validos[0]; `$m2 = `$validos[1]; `$m3 = if (`$validos.Count -ge 3) { `$validos[2] } else { `$validos[1] }
`$plano = @(
    @{ Nome = 'LAB-DL-$Sufixo';   Cat = 'Distribution'; Esc = 'Universal'; Mail = "lab-dl-$suf@`$dns";   Membros = @(`$m1, `$m2) },
    @{ Nome = 'LAB-MESG-$Sufixo'; Cat = 'Security';     Esc = 'Universal'; Mail = "lab-mesg-$suf@`$dns"; Membros = @(`$m2, `$m3) },
    @{ Nome = 'LAB-SG-$Sufixo';   Cat = 'Security';     Esc = 'Global';    Mail = `$null;                 Membros = @(`$m1, `$m3) }
)
foreach (`$g in `$plano) {
    if (-not (Get-ADGroup -Filter "Name -eq '`$(`$g.Nome)'")) {
        `$extra = @{}
        if (`$g.Mail) { `$extra = @{ mail = `$g.Mail; proxyAddresses = "SMTP:`$(`$g.Mail)" } }
        if (`$extra.Count) { New-ADGroup -Name `$g.Nome -GroupCategory `$g.Cat -GroupScope `$g.Esc -Path `$ou -OtherAttributes `$extra }
        else { New-ADGroup -Name `$g.Nome -GroupCategory `$g.Cat -GroupScope `$g.Esc -Path `$ou }
        Write-Output "[ OK ] `$(`$g.Nome) criado"
    } else { Write-Output "[ .. ] `$(`$g.Nome) já existe" }
    `$m = @(`$g.Membros | Where-Object { `$_ } | Select-Object -Unique)
    if (`$m.Count) { Add-ADGroupMember -Identity `$g.Nome -Members `$m }
}
Write-Output ""
"@ }
    # a quebra de linha entre as duas partes é obrigatória: sem ela, a última linha de $criar gruda no Get-ADGroup
    return $criar + "`r`n" + @"
Get-ADGroup -Filter "Name -like 'LAB-*'" -Properties mail, proxyAddresses, member, whenCreated |
    Sort-Object Name |
    Select-Object Name, GroupCategory, GroupScope, mail,
        @{n='proxyAddresses'; e={ `$_.proxyAddresses -join '; ' }},
        @{n='Membros'; e={ (`$_.member | ForEach-Object { (`$_ -split ',')[0] -replace 'CN=' }) -join ', ' }},
        @{n='Criado'; e={ `$_.whenCreated.ToString('dd/MM HH:mm') }} | Format-List
"@
}

function Invoke-GruposAD {
    Titulo "GRUPOS DE TESTE NO AD" "lista, grupo de segurança com e-mail e grupo de segurança, criados no AD pelo host"
    $vmrun = Achar-Vmrun
    $f = Escolher-Floresta
    $dc = VM-Do $vmrun 1 $f.Chave
    $dc | Add-Member -NotePropertyName Floresta -NotePropertyValue $f.Dominio -Force
    Campo "DC" ("{0}  ({1})" -f $dc.Nome, (IP-VM $vmrun $dc))
    Write-Host ""
    Write-Host "     [1]  Criar ou completar os grupos   " -ForegroundColor Cyan -NoNewline; Write-Host ("LAB-DL-{0}, LAB-MESG-{0} e LAB-SG-{0}" -f $f.Sufixo) -ForegroundColor Gray
    Write-Host "     [2]  Só ver os grupos LAB-*" -ForegroundColor Cyan
    Write-Host "     [3]  Gravar o X500 da origem        " -ForegroundColor Cyan -NoNewline; Write-Host "lê o LegacyExchangeDN dos grupos na origem e grava X500 nos proxyAddresses do AD" -ForegroundColor Gray
    Write-Host "     [0]  Voltar" -ForegroundColor DarkGray
    $op = Ler-Opcao "Opção:" @("1", "2", "3")
    if ($op -eq "3") { Gravar-X500GruposAD $vmrun $dc $f; return }
    $cred = Credencial-Floresta $f.Dominio
    if ($op -eq "2") {
        $saida = Rodar-NaVM $vmrun $dc $cred (Script-GruposAD $f.Sufixo @() -SoListar) "listar os grupos LAB-*"
    } else {
        $padrao = if ($f.Chave -eq "Nexus") { $script:Membros -join "," } else { "" }
        $r = Pergunta ("Membros, pelo SamAccountName (Enter = {0}):" -f $(if ($padrao) { $padrao } else { "obrigatório na acme.lab" }))
        $membros = if ($r) { @($r -split '\s*,\s*' | Where-Object { $_ }) } else { @($padrao -split ',' | Where-Object { $_ }) }
        if ($membros.Count -lt 2) { Encerrar "São precisos pelo menos 2 membros." }
        Etapa "Plano"
        Campo "Onde" "CN=Users de $($f.Dominio) (no escopo do Entra Connect)"
        Campo "Lista" ("LAB-DL-{0}  · distribuição, universal, mail lab-dl-{1}@{2}" -f $f.Sufixo, $f.Sufixo.ToLower(), $f.Dominio)
        Campo "Com e-mail" ("LAB-MESG-{0} · segurança, universal, mail lab-mesg-{1}@{2}" -f $f.Sufixo, $f.Sufixo.ToLower(), $f.Dominio)
        Campo "Segurança" ("LAB-SG-{0}  · segurança, global, sem e-mail" -f $f.Sufixo)
        Campo "Membros" ($membros -join ", ")
        if (-not (Confirmar "Criar ou completar?")) { Encerrar "Cancelado antes de qualquer mudança." }
        $saida = Rodar-NaVM $vmrun $dc $cred (Script-GruposAD $f.Sufixo $membros) "criar os grupos de teste"
    }
    if ($saida) {
        Etapa "Saída do $($dc.Nome)"
        Write-Host $saida -ForegroundColor Gray
    }
    Info "o Entra Connect leva os grupos na próxima sincronização (a cada 30 min), ou agora pela opção [15]."
}

# X500 dos grupos do AD: o LegacyExchangeDN da origem vira X500 nos proxyAddresses do próprio grupo no AD.
# Funciona para grupos porque as regras customizadas do SRV-ADC-Nexus (UPN, mail, proxyAddresses) valem só para usuários.
function Gravar-X500GruposAD([string]$Vmrun, $dc, $f) {
    Etapa "1. LegacyExchangeDN dos grupos na ORIGEM"
    $null = Conectar-ExchangeTenant $script:Origem
    $grupos = @()
    try {
        # grupo sincronizado pode ter o Name trocado pelo ID do Entra: filtra e usa o DisplayName, que é o nome do AD
        # o filtro OPATH do Exchange Online só aceita o curinga no começo ou no fim: busca LAB-* e filtra o sufixo aqui
        $grupos = @(Get-DistributionGroup -Filter "Name -like 'LAB-*' -or DisplayName -like 'LAB-*'" -ResultSize Unlimited -ErrorAction SilentlyContinue |
            Where-Object { $_.IsDirSynced -and $_.DisplayName -like "*-$($f.Sufixo)" } | Sort-Object Guid -Unique |
            ForEach-Object { [pscustomobject]@{ Nome = $_.DisplayName; X500 = "X500:$($_.LegacyExchangeDN)" } })
    } finally {
        Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue | Out-Null
    }
    if (-not $grupos.Count) { Encerrar "Nenhum grupo LAB-*-$($f.Sufixo) sincronizado com e-mail na origem." }
    foreach ($g in $grupos) { Write-Host ("   {0,-22} {1}" -f $g.Nome, (Cortar $g.X500 95)) -ForegroundColor Gray }

    Etapa "2. Gravar no AD ($($f.Dominio))"
    Info "o X500 entra nos proxyAddresses do grupo, sem apagar o que já existe. O Entra Connect leva aos dois tenants."
    Info "na origem, o X500 aponta para o próprio grupo: não muda nada. No destino, é o que faz respostas antigas chegarem."
    if (-not (Confirmar ("Gravar o X500 em {0} grupo(s) no AD?" -f $grupos.Count))) { Encerrar "Nada foi alterado." }
    $linhas = ($grupos | ForEach-Object { "    @{ Nome = '$($_.Nome)'; X500 = '$($_.X500)' }" }) -join ",`r`n"
    $codigo = @"
`$lista = @(
$linhas
)
foreach (`$g in `$lista) {
    `$ad = Get-ADGroup -Filter "Name -eq '`$(`$g.Nome)'" -Properties proxyAddresses
    if (-not `$ad) { Write-Output "[ !! ] `$(`$g.Nome) não existe no AD"; continue }
    if (@(`$ad.proxyAddresses) -contains `$g.X500) { Write-Output "[ .. ] `$(`$g.Nome): X500 já estava gravado"; continue }
    Set-ADGroup -Identity `$ad -Add @{ proxyAddresses = `$g.X500 }
    Write-Output "[ OK ] `$(`$g.Nome): X500 gravado"
}
Write-Output ""
Get-ADGroup -Filter "Name -like 'LAB-*'" -Properties proxyAddresses | Sort-Object Name |
    Select-Object Name, @{n='proxyAddresses'; e={ (`$_.proxyAddresses | ForEach-Object { if (`$_.Length -gt 70) { `$_.Substring(0, 70) + '...' } else { `$_ } }) -join ' | ' }} | Format-List
"@
    $cred = Credencial-Floresta $f.Dominio
    $saida = Rodar-NaVM $Vmrun $dc $cred $codigo "gravar o X500 nos grupos"
    if ($saida) { Etapa "Saída do $($dc.Nome)"; Write-Host $saida -ForegroundColor Gray }
    Info "agora: [15] para sincronizar os dois Entra Connect, e [12] (Só conferir, Os dois) para ver o X500 no destino."
}

function Invoke-SincronizarADC {
    Titulo "SINCRONIZAR O ENTRA CONNECT" "ciclo Delta nos servidores do Entra Connect, pelo host"
    $vmrun = Achar-Vmrun
    $adcs = @(Listar-VMs $vmrun | Where-Object Ordem -eq 2)
    if (-not $adcs.Count) { Encerrar "Não achei VMs do Entra Connect (nome com ADC) na biblioteca." }
    Write-Host ""
    $i = 1
    foreach ($a in $adcs) { Write-Host ("     [{0}]  {1,-20} {2}" -f $i, $a.Nome, $a.Estado) -ForegroundColor Cyan; $i++ }
    Write-Host ("     [{0}]  Todos" -f $i) -ForegroundColor Cyan
    Write-Host "     [0]  Voltar" -ForegroundColor DarkGray
    $op = Ler-Opcao "Opção:" @(1..$i | ForEach-Object { "$_" })
    $alvos = if ([int]$op -eq $i) { $adcs } else { @($adcs[[int]$op - 1]) }
    $codigo = @'
# o PowerShell aberto pelo VMware Tools pode não achar o módulo pelo nome: tenta pela pasta do Entra Connect
try { Import-Module ADSync -ErrorAction Stop }
catch {
    $psd1 = Join-Path $env:ProgramFiles "Microsoft Azure AD Sync\Bin\ADSync\ADSync.psd1"
    if (-not (Test-Path $psd1)) { throw "módulo ADSync não encontrado (nem pelo nome, nem em $psd1)" }
    Import-Module $psd1 -ErrorAction Stop
    Write-Output "[ .. ] módulo ADSync carregado pela pasta do Entra Connect"
}
Write-Output ("[ .. ] rodando como {0}" -f [Security.Principal.WindowsIdentity]::GetCurrent().Name)
$sch = Get-ADSyncScheduler
if ($sch.SyncCycleInProgress) { Write-Output "[ .. ] já havia um ciclo rodando; vou esperar ele terminar." }
else { Start-ADSyncSyncCycle -PolicyType Delta | Out-Null; Write-Output "[ OK ] ciclo Delta iniciado" }
Start-Sleep -Seconds 10
$fim = (Get-Date).AddMinutes(5)
while ((Get-ADSyncScheduler).SyncCycleInProgress -and (Get-Date) -lt $fim) { Start-Sleep -Seconds 10 }
if ((Get-ADSyncScheduler).SyncCycleInProgress) { Write-Output "[ !! ] o ciclo passou de 5 min e ainda está rodando" }
else { Write-Output "[ OK ] ciclo terminado" }
$sch = Get-ADSyncScheduler
Write-Output ("Agendador ligado: {0} · próximo ciclo: {1}" -f $sch.SyncCycleEnabled, $sch.NextSyncCycleStartTimeInUTC.ToLocalTime().ToString('dd/MM HH:mm'))
Write-Output ""
if (Get-Command Get-ADSyncRunProfileResult -ErrorAction SilentlyContinue) {
    Get-ADSyncRunProfileResult -NumberRequested 8 |
        Select-Object @{n='Início'; e={ $_.StartDate.ToLocalTime().ToString('HH:mm:ss') }}, ConnectorName, RunProfileName, Result |
        Format-Table -AutoSize
}
'@
    foreach ($a in $alvos) {
        if ($a.Estado -ne "Ligada") { Aviso "$($a.Nome) está desligada: pulei."; continue }
        $dom = if ($a.Nome -match 'Acme') { "acme.lab" } else { "nexus.lab" }
        $a | Add-Member -NotePropertyName Floresta -NotePropertyValue $dom -Force
        $cred = Credencial-Floresta $dom
        $saida = Rodar-NaVM $vmrun $a $cred $codigo "ciclo Delta do Entra Connect"
        if ($saida) { Etapa "Saída do $($a.Nome)"; Write-Host $saida -ForegroundColor Gray }
    }
    Info "Result 'success' em todos os conectores é o esperado. 'completed-export-errors' ou 'stopped-*' merecem olhar no Synchronization Service."
}

# ##################################################################################
#  KIT DE VALIDAÇÃO
#  Cria conteúdo conhecido nas contas de teste da origem (e-mails, pasta, anexo,
#  reunião, contato e OneDrive) e valida a migração em 6 camadas, com relatório HTML.
#
#  Roda dentro de uma função: as funções internas do kit (Graph, Etapa, Encerrar...)
#  existem só enquanto ele roda e não se misturam com as do toolkit.
#  O corpo fica sem recuo de propósito: os here-strings do relatório HTML (@" ... "@)
#  precisam fechar no início da linha.
# ##################################################################################
function Invoke-KitValidacao {
param(
    [string]   $Tenant        = "__ORIGEM__",
    [string]   $TenantDestino = "__DESTINO__",
    [string[]] $Usuarios,
    [string]   $CsvUsuarios,
    [string]   $Modo,
    [ValidateRange(1, 50)]
    [int]      $QtdEmails = 3,
    [switch]   $SemProvisionar,
    # Mostra tudo o que seria feito, sem login e sem mudar nada (o mesmo que -WhatIf)
    [switch]   $Simular,
    [int]      $EsperaOneDriveMin = 40,
    # Validação: camadas a conferir (padrão: escolher no menu)
    [string[]] $Camadas,
    # Validação: CSV SourceUPN,TargetUPN quando os UPNs mudam entre os tenants
    [string]   $MapaCsv,
    # Validação: quantos e-mails reais por conta procurar no destino
    [ValidateRange(0, 500)]
    [int]      $Amostra = 25,
    # Validação: limite de arquivos por OneDrive no inventário
    [ValidateRange(10, 200000)]
    [int]      $MaxArquivos = 5000
)

$ErrorActionPreference = "Stop"
if ($WhatIfPreference) { $Simular = $true; $WhatIfPreference = $false }
try { $Host.UI.RawUI.WindowTitle = "Kit de validação · piloto ODM M365" } catch { }

# =============================================================== visual
$LARG = 66
function Linha([string]$c = "─", [string]$cor = "DarkGray") { Write-Host ("  " + ($c * $LARG)) -ForegroundColor $cor }
function Banner {
    Clear-Host
    Write-Host ""
    Linha "═" "DarkCyan"
    Write-Host "   KIT DE VALIDAÇÃO  ·  PILOTO QUEST ODM M365" -ForegroundColor White
    Write-Host "   Conteúdo conhecido nas contas de teste, para conferir a migração" -ForegroundColor Gray
    Linha "═" "DarkCyan"
    Write-Host "   Use só em tenant de laboratório ou com aprovação do cliente." -ForegroundColor DarkYellow
    if ($Simular) {
        Write-Host ""
        Write-Host "   >>> MODO SIMULAÇÃO: nenhum login, nenhuma mudança <<<" -ForegroundColor Magenta
    }
}
function Sim([string]$t) { Write-Host "   [SIM ] $t" -ForegroundColor Magenta }
function Etapa([int]$n, [string]$texto, [int]$total = 6) {
    Write-Host ""
    Write-Host ("  {0}/{1}  {2}" -f $n, $total, $texto.ToUpper()) -ForegroundColor Cyan
    Linha
}
function Ok([string]$t)    { Write-Host "   [ OK ] $t" -ForegroundColor Green }
function Info([string]$t)  { Write-Host "   [ .. ] $t" -ForegroundColor Gray }
function Aviso([string]$t) { Write-Host "   [ !! ] $t" -ForegroundColor Yellow }
function Falha([string]$t) { Write-Host "   [ XX ] $t" -ForegroundColor Red }
function Campo([string]$rotulo, [string]$valor) {
    Write-Host ("   {0,-14}" -f $rotulo) -ForegroundColor DarkGray -NoNewline
    Write-Host $valor -ForegroundColor White
}
function Pergunta([string]$t) {
    Write-Host ""
    Write-Host "   $t " -ForegroundColor White -NoNewline
    return (Read-Host).Trim()
}
function Encerrar([string]$motivo) {
    Write-Host ""
    Aviso $motivo
    throw "ENCERRADO"
}

# =============================================================== Graph
function Graph {
    param([string]$Metodo, [string]$Uri, $Corpo, [string]$Tipo = "application/json", [int]$Tentativas = 6)
    for ($i = 1; $i -le $Tentativas; $i++) {
        try {
            if ($null -eq $Corpo) { return Invoke-MgGraphRequest -Method $Metodo -Uri $Uri }
            if ($Tipo -eq "application/json") { $Corpo = $Corpo | ConvertTo-Json -Depth 10 }
            return Invoke-MgGraphRequest -Method $Metodo -Uri $Uri -Body $Corpo -ContentType $Tipo
        } catch {
            if ($i -lt $Tentativas -and $_.Exception.Message -match "403|401|Forbidden|Unauthorized|429|503|ErrorAccessDenied") {
                Info "aguardando as permissões valerem ($i/$Tentativas)..."
                Start-Sleep -Seconds 20
            } else { throw }
        }
    }
}
function Todos([string]$Uri) {
    $itens = @(); $prox = $Uri
    while ($prox) { $r = Graph GET $prox; $itens += $r.value; $prox = $r.'@odata.nextLink' }
    return $itens
}

# =============================================================== validação
$DESC_CAMADAS = [ordered]@{
    "Conta"    = "conta e licença nos dois tenants: os pré-requisitos para migrar"
    "Caixa"    = "propriedades da caixa: tipo, tamanho, arquivo morto, retenção, encaminhamento, X500 (presença e resolução) e permissões"
    "Pastas"   = "todas as pastas da caixa, com quantidade de itens e tamanho"
    "Itens"    = "itens do kit um a um: e-mails, anexo com hash, pasta de origem, reunião e contato"
    "Amostra"  = "e-mails reais da origem (fora do kit) procurados no destino pelo Message-ID"
    "OneDrive" = "inventário do OneDrive arquivo por arquivo, com hash de integridade"
}
$ROTULO_CAMADA = @{ Conta = "Conta"; Caixa = "Caixa"; Pastas = "Pastas"; Itens = "Itens do kit"; Amostra = "Amostra"; OneDrive = "OneDrive" }
$IGNORAR_PASTA = '^(Root|RecoverableItems\w*|Audits|CalendarLogging|SyncIssues|Conflicts|LocalFailures|ServerFailures|RecipientCache|PersonMetadata|ConversationActions|SearchFolders|Files|GraphFiles|QuickContacts|ImContactList|OrganizationalContacts|MyContactsExtended|ExternalContacts|SubstrateHolds|DiscoveryHolds|Versions|Purges|Deletions|DeferredAction|RssSubscription|TeamsMessagesData|SwssItems|BirthdayCalendar|Yammer\w*|Social\w*|CommunicatorHistory|ScheduledActions|SharePointNotifications|FreeBusyData|ProtectedFolder\w*)$'
$PASTA_SINAL   = '^(User Created|Inbox|SentItems|Calendar|Contacts|Tasks|Notes|Drafts|Archive)$'
$EXT_OFFICE    = '\.(docx|docm|xlsx|xlsm|pptx|pptm|dotx|xltx|potx|vsdx)$'
$NIVEIS        = @("Falha", "Atenção", "Pendente", "OK", "Info")

# ---------------------------------------------------------------- utilitários
function Bytes($s) {
    if ($null -eq $s) { return $null }
    $m = [regex]::Match([string]$s, '\(([\d,\.\s]+) bytes\)')
    if ($m.Success) { return [int64]($m.Groups[1].Value -replace '[^\d]', '') }
    return $null
}
function Tam($b) {
    if ($null -eq $b -or "$b" -eq "") { return "-" }
    $b = [double]$b
    if ($b -ge 1GB) { return "{0:N2} GB" -f ($b / 1GB) }
    if ($b -ge 1MB) { return "{0:N1} MB" -f ($b / 1MB) }
    if ($b -ge 1KB) { return "{0:N0} KB" -f ($b / 1KB) }
    return "{0} B" -f $b
}
function Pct($a, $b) {
    if ($null -eq $a -or $null -eq $b -or [double]$b -eq 0) { return "-" }
    return "{0:N0}% da origem" -f ([double]$a / [double]$b * 100)
}
function Prefixo([string]$u) { if ($u) { return $u.Split("@")[0].Trim().ToLower() } else { return "" } }
function Url([string]$v) { return [uri]::EscapeDataString($v) }
function SN($v) { if ($null -eq $v) { "-" } elseif ($v) { "Sim" } else { "Não" } }
function Curto([string]$s, [int]$n) {
    if (-not $s) { return "(sem assunto)" }
    if ($s.Length -le $n) { return $s }
    return $s.Substring(0, $n - 3) + "..."
}
function Sha([byte[]]$b) {
    $h = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($h.ComputeHash($b)) -replace '-', '').Substring(0, 16) } finally { $h.Dispose() }
}
function ParaData($v) {
    if ($null -eq $v -or "$v" -eq "") { return $null }
    if ($v -is [datetime]) { if ($v.Kind -eq "Local") { return $v.ToUniversalTime() } return $v }
    $estilo = [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal
    try { return [datetime]::Parse([string]$v, [Globalization.CultureInfo]::InvariantCulture, $estilo) } catch { return $null }
}
function Dt($v) { if ($v) { return $v.ToString("dd/MM/yyyy HH:mm") + " UTC" } else { return "-" } }
function Perto($a, $b) {
    if (-not $a -or -not $b) { return $false }
    return ([math]::Abs(($a - $b).TotalMinutes) -le 2)
}
function Soma($lista) { $s = ($lista | Measure-Object Bytes -Sum).Sum; if ($s) { return [int64]$s } else { return [int64]0 } }
function Esc([string]$s) { return [System.Net.WebUtility]::HtmlEncode($s) }

# Registra uma conferência.
#   -Dados : depende da migração ter acontecido (vira "Pendente" antes dela)
#   -Sinal : prova forte de que algo migrou (usado para descobrir a fase)
#   -Prereq: pré-requisito para migrar
function Reg($conta, $camada, $item, $origem, $destino, $nivel, $sit, [string]$detalhe = "", [switch]$Dados, [switch]$Sinal, [switch]$Prereq) {
    $script:ordemVal++
    $script:linhasVal.Add([pscustomobject]@{
        Conta = $conta; Camada = $camada; Item = [string]$item; Origem = [string]$origem; Destino = [string]$destino
        Nivel = $nivel; Situacao = $sit; Detalhe = $detalhe
        Dados = [bool]$Dados; Sinal = [bool]$Sinal; Prereq = [bool]$Prereq; Ordem = $script:ordemVal
    })
}
function Contagem($ls) {
    $h = @{ "OK" = 0; "Atenção" = 0; "Falha" = 0; "Pendente" = 0; "Info" = 0 }
    foreach ($l in $ls) { $h[$l.Nivel]++ }
    return $h
}
function Placar($h) {
    $t = $h["OK"] + $h["Atenção"] + $h["Falha"] + $h["Pendente"]
    if ($t -eq 0) { return "só informativo" }
    $s = "{0}/{1} OK" -f $h["OK"], $t
    if ($h["Falha"])    { $s += " · {0} falha(s)" -f $h["Falha"] }
    if ($h["Atenção"])  { $s += " · {0} atenção" -f $h["Atenção"] }
    if ($h["Pendente"]) { $s += " · {0} pendente(s)" -f $h["Pendente"] }
    return $s
}
function Cor-Placar($h) {
    if ($h["Falha"]) { "Red" } elseif ($h["Atenção"]) { "Yellow" } elseif ($h["Pendente"]) { "DarkCyan" } elseif ($h["OK"]) { "Green" } else { "DarkGray" }
}
function Cor-Fase([string]$f) {
    switch ($f) { "Migrado" { "Green" } "Migrado com avisos" { "Green" } "Migração parcial" { "Yellow" } "Antes da migração" { "Cyan" } default { "Gray" } }
}
function Classe([string]$n) {
    switch ($n) { "OK" { "ok" } "Atenção" { "at" } "Falha" { "fa" } "Pendente" { "pe" } default { "in" } }
}

# ---------------------------------------------------------------- contas e camadas
function Par([string]$o, [string]$d, [string]$fonte) {
    [pscustomobject]@{ Nome = (Prefixo $o); Origem = $o.Trim(); Destino = $d.Trim(); Fonte = $fonte }
}
function Escolher-Pares {
    if ($MapaCsv) {
        return @(Import-Csv $MapaCsv | Where-Object { $_.SourceUPN -and $_.TargetUPN } | ForEach-Object { Par $_.SourceUPN $_.TargetUPN "mapa" })
    }
    if ($Usuarios) {
        return @($Usuarios | ForEach-Object { $x = Prefixo $_; Par "$x@$Tenant" "$x@$TenantDestino" "parâmetro" })
    }
    if ($Simular) {
        return @(1..3 | ForEach-Object { Par "exemplo$_@$Tenant" "exemplo$_@$TenantDestino" "simulação" })
    }
    $lista = @{}
    foreach ($m in @(Get-ChildItem $pastaBase -Filter "kit-validacao-*.csv" -ErrorAction SilentlyContinue)) {
        foreach ($l in @(Import-Csv $m.FullName)) {
            if ($l.Usuario -and $l.Usuario -like "*@$Tenant") {
                $x = Prefixo $l.Usuario
                $lista[$l.Usuario.ToLower()] = Par $l.Usuario "$x@$TenantDestino" "manifesto do kit"
            }
        }
    }
    foreach ($m in @(Get-ChildItem $pastaBase -Filter "*.csv" -ErrorAction SilentlyContinue)) {
        $cab = [string](Get-Content $m.FullName -TotalCount 1)
        if ($cab -match 'SourceUPN' -and $cab -match 'TargetUPN') {
            foreach ($l in @(Import-Csv $m.FullName)) {
                if ($l.SourceUPN -and $l.TargetUPN) { $lista[$l.SourceUPN.ToLower()] = Par $l.SourceUPN $l.TargetUPN $m.Name }
            }
        }
    }
    if ($lista.Count) {
        Info "uma janela vai abrir com as contas dos manifestos do kit e dos mapas (SourceUPN,TargetUPN) desta pasta."
        Info "Selecione as contas (Ctrl + clique) e clique em OK."
        $sel = @($lista.Values | Sort-Object Origem | Select-Object Origem, Destino, Fonte |
                 Out-GridView -Title "Validação: escolha as contas e clique em OK" -OutputMode Multiple)
        return @($sel | ForEach-Object { Par $_.Origem $_.Destino $_.Fonte })
    }
    $r = Pergunta "Contas (ex.: teste.nexus1,teste.nexus2) ou caminho de um CSV SourceUPN,TargetUPN:"
    if ($r -match '\.csv$' -and (Test-Path $r)) {
        return @(Import-Csv $r | Where-Object { $_.SourceUPN -and $_.TargetUPN } | ForEach-Object { Par $_.SourceUPN $_.TargetUPN "mapa" })
    }
    return @($r -split "\s*,\s*" | Where-Object { $_ } | ForEach-Object { $x = Prefixo $_; Par "$x@$Tenant" "$x@$TenantDestino" "digitado" })
}
function Escolher-Camadas {
    $todas = @($DESC_CAMADAS.Keys)
    if ($Camadas) { return @($todas | Where-Object { $_ -in $Camadas }) }
    if ($Simular) { return $todas }
    Write-Host ""
    Write-Host "   Que validação você quer?" -ForegroundColor White
    Write-Host ""
    Write-Host "     [1]  Completa       " -ForegroundColor Cyan -NoNewline; Write-Host "as 6 camadas; 4 logins (Graph e Exchange em cada tenant)" -ForegroundColor Gray
    Write-Host "     [2]  Rápida         " -ForegroundColor Cyan -NoNewline; Write-Host "caixa e pastas pelo Exchange Online; 2 logins" -ForegroundColor Gray
    Write-Host "     [3]  Personalizada  " -ForegroundColor Cyan -NoNewline; Write-Host "escolher as camadas numa lista" -ForegroundColor Gray
    switch (Pergunta "Opção:") {
        "2" { return @("Caixa", "Pastas") }
        "3" {
            $sel = @($todas | ForEach-Object { [pscustomobject]@{ Camada = $_; "O que confere" = $DESC_CAMADAS[$_] } } |
                     Out-GridView -Title "Escolha as camadas e clique em OK" -OutputMode Multiple)
            if (-not $sel) { Encerrar "Nenhuma camada escolhida." }
            return @($sel | ForEach-Object { $_.Camada })
        }
        default { return $todas }
    }
}

# ---------------------------------------------------------------- acesso
function Tentar-Login([string]$nome, [scriptblock]$acao) {
    while ($true) {
        try { & $acao; return }
        catch {
            Aviso "o login do $nome não foi concluído: $($_.Exception.Message)"
            Info "a janela de login às vezes abre atrás das outras janelas: confira com Alt+Tab."
            if ((Pergunta "Tentar o login de novo? (S/N):") -notmatch "^[sS]") { throw }
        }
    }
}
function Limpar-AppsEsquecidos {
    # roda com o login de admin: procura apps temporários que ficaram de execuções interrompidas
    $velhos = @()
    try { $velhos = @((Graph GET ("v1.0/applications?`$filter=" + (Url "startswith(displayName,'Kit-Validacao-ODM')") + "&`$select=id,displayName,createdDateTime") -Tentativas 2).value) } catch { return }
    if (-not $velhos.Count) { return }
    Write-Host ""
    Aviso ("encontrei {0} app(s) temporário(s) de execuções anteriores que ficaram no tenant:" -f $velhos.Count)
    foreach ($v in $velhos) { Write-Host ("        {0}  (criado em {1})" -f $v.displayName, (Dt (ParaData $v.createdDateTime))) -ForegroundColor Yellow }
    Info "se outra pessoa estiver rodando o kit neste tenant agora, responda N."
    if ((Pergunta "Apagar esses apps? (S/N):") -match "^[sS]") {
        foreach ($v in $velhos) {
            try { Graph DELETE "v1.0/applications/$($v.id)" -Tentativas 2 | Out-Null; Ok "apagado: $($v.displayName)" }
            catch { Aviso "não consegui apagar $($v.displayName): $($_.Exception.Message)" }
        }
    }
}
function Conectar-Exchange([string]$t, [string]$papel) {
    Info "login de ADMIN do Exchange Online do $papel ($t). Use 'Usar outra conta' se precisar."
    Tentar-Login "Exchange Online" { Connect-ExchangeOnline -ShowBanner:$false -ErrorAction Stop }
    $inicial = (Get-AcceptedDomain | Where-Object InitialDomain).DomainName
    Campo "Organização" (Get-OrganizationConfig).DisplayName
    Campo "Tenant"      $inicial
    if ($inicial -ne $t) {
        Disconnect-ExchangeOnline -Confirm:$false | Out-Null
        Encerrar "Login no tenant errado: esperado $t, conectado em $inicial."
    }
}
function Criar-AppLeitura([string]$t, [string]$papel, $camadas) {
    $perms = @("User.Read.All", "Application.ReadWrite.OwnedBy")
    if ("Conta" -in $camadas)                            { $perms += "Organization.Read.All", "MailboxSettings.Read", "Files.Read.All" }
    if ("Itens" -in $camadas)                            { $perms += "Mail.Read", "Calendars.Read", "Contacts.Read" }
    if ("Amostra" -in $camadas)                          { $perms += "Mail.Read" }
    if ("OneDrive" -in $camadas)                         { $perms += "Files.Read.All" }
    $perms = @($perms | Select-Object -Unique)

    Info "login de ADMIN do Microsoft Graph do $papel ($t). Use 'Usar outra conta' se precisar."
    Tentar-Login "Microsoft Graph" { Connect-MgGraph -TenantId $t -NoWelcome -Scopes "Application.ReadWrite.All", "AppRoleAssignment.ReadWrite.All", "Organization.Read.All" -ErrorAction Stop }
    $org = (Graph GET "v1.0/organization?`$select=displayName,verifiedDomains").value[0]
    $inicial = ($org.verifiedDomains | Where-Object { $_.isInitial }).name
    Campo "Organização" $org.displayName
    Campo "Tenant"      $inicial
    Campo "Conta"       (Get-MgContext).Account
    if ($inicial -ne $t) {
        Disconnect-MgGraph | Out-Null
        Encerrar "Login no tenant errado: esperado $t, conectado em $inicial."
    }
    Limpar-AppsEsquecidos
    $graphSp = Graph GET "v1.0/servicePrincipals(appId='00000003-0000-0000-c000-000000000000')"
    $roles   = $graphSp.appRoles | Where-Object { $_.value -in $perms -and $_.allowedMemberTypes -contains "Application" }
    $app = Graph POST "v1.0/applications" @{
        displayName            = "Kit-Validacao-ODM leitura (temporario, apagar se encontrar)"
        requiredResourceAccess = @(@{ resourceAppId = $graphSp.appId; resourceAccess = @($roles | ForEach-Object { @{ id = $_.id; type = "Role" } }) })
    }
    $script:appsVal += @{ Tenant = $t; Id = $app.id; Nome = $app.displayName }
    $sp = Graph POST "v1.0/servicePrincipals" @{ appId = $app.appId }
    foreach ($r in $roles) { Graph POST "v1.0/servicePrincipals/$($sp.id)/appRoleAssignments" @{ principalId = $sp.id; resourceId = $graphSp.id; appRoleId = $r.id } | Out-Null }
    Graph POST "v1.0/applications/$($app.id)/owners/`$ref" @{ "@odata.id" = "https://graph.microsoft.com/v1.0/directoryObjects/$($sp.id)" } | Out-Null
    $segredo = Graph POST "v1.0/applications/$($app.id)/addPassword" @{
        passwordCredential = @{ displayName = "kit"; endDateTime = (Get-Date).ToUniversalTime().AddHours(2).ToString("o") }
    }
    Disconnect-MgGraph | Out-Null
    Ok "app só de leitura criado (segredo válido por 2 horas)"
    Info ("permissões: " + ($perms -join ", "))
    return @{
        App    = $app
        Criado = Get-Date
        Cred   = New-Object System.Management.Automation.PSCredential($app.appId, (ConvertTo-SecureString $segredo.secretText -AsPlainText -Force))
    }
}
function Apagar-AppLeitura($info) {
    try {
        Graph DELETE "v1.0/applications/$($info.App.id)" -Tentativas 2 | Out-Null
        $script:appsVal = @($script:appsVal | Where-Object { $_.Id -ne $info.App.id })
        Ok "app de leitura apagado"
    } catch { Aviso "o app de leitura não conseguiu se apagar sozinho" }
    Disconnect-MgGraph | Out-Null
}

# ---------------------------------------------------------------- leitura: Exchange Online
function Chaves-Pastas($fs) {
    # pastas conhecidas mudam de nome conforme o idioma da caixa ("Inbox" ou "Caixa de Entrada"),
    # então a chave usa o tipo da pasta no lugar do nome
    $raiz = @{}
    foreach ($f in $fs) {
        $partes = @($f.FolderPath.Trim("/").Split("/"))
        if ($partes.Count -eq 1 -and $f.FolderType -and $f.FolderType -ne "User Created") { $raiz[$partes[0]] = "[" + $f.FolderType + "]" }
    }
    foreach ($f in $fs) {
        if (-not $f.FolderPath -or $f.FolderPath -eq "/" -or $f.FolderPath -like "/Recoverable Items*" -or [string]$f.FolderType -match $IGNORAR_PASTA) { continue }
        $partes = @($f.FolderPath.Trim("/").Split("/"))
        if ($raiz.ContainsKey($partes[0])) { $partes[0] = $raiz[$partes[0]] }
        [pscustomobject]@{
            Chave   = ($partes -join "/").ToLower()
            Caminho = $f.FolderPath
            Tipo    = [string]$f.FolderType
            Itens   = [int]$f.ItemsInFolder
            Bytes   = Bytes $f.FolderSize
        }
    }
}
function Ler-Exchange($pares, [string]$lado, $camadas) {
    $i = 0
    foreach ($p in $pares) {
        $i++
        $upn = $p.$lado
        $d = $script:dados[$p.Nome][$lado]
        Write-Progress -Activity "Lendo o $($lado.ToLower()) pelo Exchange Online" -Status "$upn ($i de $($pares.Count))" -PercentComplete ((($i - 1) / $pares.Count) * 100)
        try { $mbx = Get-EXOMailbox -Identity $upn -PropertySets All -ErrorAction Stop }
        catch { $d.Caixa = @{ Existe = $false }; Aviso "$upn : caixa não encontrada"; continue }
        $st = Get-EXOMailboxStatistics -Identity $upn -ErrorAction Stop
        $fs = @(Get-MailboxFolderStatistics -Identity $upn -ErrorAction Stop)
        if ("Pastas" -in $camadas) { $d.Pastas = @(Chaves-Pastas $fs) }
        if ("Caixa" -in $camadas) {
            $temArquivo = [bool]([string]$mbx.ArchiveGuid -and [string]$mbx.ArchiveGuid -notmatch '^0{8}-0{4}')
            $arq = $null
            if ($temArquivo) { try { $arq = Get-EXOMailboxStatistics -Identity $upn -Archive -ErrorAction Stop } catch { } }
            $cal = @($fs | Where-Object FolderType -eq "Calendar")[0]
            $calPerm = @()
            if ($cal) {
                $idCal = "{0}:{1}" -f $upn, ($cal.FolderPath -replace '/', '\')
                $calPerm = @(Get-EXOMailboxFolderPermission -Identity $idCal -ErrorAction SilentlyContinue |
                             ForEach-Object { "{0}={1}" -f (Prefixo ([string]$_.User)), ($_.AccessRights -join ",") })
            }
            $reg = $null
            try { $reg = Get-MailboxRegionalConfiguration -Identity $upn -ErrorAction Stop } catch { }
            $enc = if ($mbx.ForwardingSmtpAddress) { [string]$mbx.ForwardingSmtpAddress } elseif ($mbx.ForwardingAddress) { [string]$mbx.ForwardingAddress } else { "" }
            $perm = @(Get-EXOMailboxPermission -Identity $upn -ErrorAction SilentlyContinue |
                      Where-Object { -not $_.IsInherited -and [string]$_.User -notmatch '^NT AUTHORITY|^S-1-|DiscoverySearchMailbox' } |
                      ForEach-Object { "{0} ({1})" -f (Prefixo ([string]$_.User)), ($_.AccessRights -join ",") })
            $sendAs = @(Get-EXORecipientPermission -Identity $upn -ErrorAction SilentlyContinue |
                        Where-Object { [string]$_.Trustee -notmatch '^NT AUTHORITY|^S-1-' } |
                        ForEach-Object { Prefixo ([string]$_.Trustee) })
            $d.Caixa = @{
                Existe    = $true
                Tipo      = [string]$mbx.RecipientTypeDetails
                Smtp      = [string]$mbx.PrimarySmtpAddress
                LegacyDN  = [string]$mbx.LegacyExchangeDN
                X500      = @($mbx.EmailAddresses | Where-Object { $_ -like "x500:*" } | ForEach-Object { ([string]$_).Substring(5) })
                Arquivo   = $temArquivo
                ArqItens  = $(if ($arq) { [int]$arq.ItemCount } else { $null })
                ArqBytes  = $(if ($arq) { Bytes $arq.TotalItemSize } else { $null })
                Hold      = [bool]$mbx.LitigationHoldEnabled
                Encaminha = ($enc -replace '^smtp:', '')
                Idioma    = $(if ($reg -and $reg.Language) { [string]$reg.Language } else { "não configurado" })
                Fuso      = $(if ($reg -and $reg.TimeZone) { [string]$reg.TimeZone } else { "não configurado" })
                Itens     = [int]$st.ItemCount
                Bytes     = Bytes $st.TotalItemSize
                Excluidos = [int]$st.DeletedItemCount
                Perm      = $perm
                SendAs    = $sendAs
                CalPerm   = $calPerm
            }
            # X500: o diretório do destino encontra a caixa pelo LegacyExchangeDN da origem?
            # É a mesma busca que o Exchange faz quando chega um e-mail para o endereço antigo.
            $dnO = if ($lado -eq "Destino") { [string]$script:dados[$p.Nome]["Origem"].Caixa.LegacyDN } else { "" }
            if ($dnO) {
                $filtro = "EmailAddresses -eq 'X500:{0}'" -f $dnO.Replace("'", "''")
                $d.Caixa.X500Testado = $true
                $d.Caixa.X500Resolve = @(Get-Recipient -Filter $filtro -ResultSize 10 -ErrorAction SilentlyContinue |
                                         ForEach-Object { "{0} ({1})" -f $_.PrimarySmtpAddress, $_.RecipientTypeDetails })
            }
        }
        Ok ("{0} : {1} itens em {2} pastas" -f $upn, $st.ItemCount, $fs.Count)
    }
    Write-Progress -Activity "Lendo o $($lado.ToLower()) pelo Exchange Online" -Completed
}

# ---------------------------------------------------------------- leitura: Microsoft Graph
function Item-Kit([string]$tipo, [string]$chave) {
    [pscustomobject]@{ Tipo = $tipo; Chave = $chave; Pasta = ""; Rascunho = $false; Anexos = 0; AnexoHash = ""; Data = $null; Fim = $null; Email = "" }
}
function Nome-Pasta([string]$upn, [string]$id, $cache) {
    if (-not $cache.ContainsKey($id)) {
        try { $cache[$id] = (Graph GET "v1.0/users/$upn/mailFolders/$($id)?`$select=displayName" -Tentativas 2).displayName } catch { $cache[$id] = "?" }
    }
    return $cache[$id]
}
function Procurar-Email([string]$upn, $s) {
    $sel = "&`$select=subject,hasAttachments,receivedDateTime&`$top=5"
    $achado = @()
    try { $achado = @((Graph GET ("v1.0/users/$upn/messages?`$filter=" + (Url ("internetMessageId eq '" + $s.Id.Replace("'", "''") + "'")) + $sel) -Tentativas 2).value) } catch { }
    $como = "Message-ID"
    if (-not $achado -and $s.Data) {
        $ini = $s.Data.AddMinutes(-1).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
        $fim = $s.Data.AddMinutes(1).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
        try {
            $achado = @((Graph GET ("v1.0/users/$upn/messages?`$filter=" + (Url "receivedDateTime ge $ini and receivedDateTime le $fim") + $sel) -Tentativas 2).value |
                        Where-Object { $_.subject -eq $s.Assunto })
        } catch { }
        $como = "data e assunto"
    }
    if ($achado) {
        $a = $achado[0]
        return [pscustomobject]@{ Id = $s.Id; Achado = $true; Como = $como; Copias = $achado.Count; Anexo = [bool]$a.hasAttachments; Data = ParaData $a.receivedDateTime }
    }
    return [pscustomobject]@{ Id = $s.Id; Achado = $false; Como = ""; Copias = 0; Anexo = $false; Data = $null }
}
function Inventario-Drive([string]$upn, $drv) {
    $arqs   = New-Object System.Collections.Generic.List[object]
    $pastas = New-Object System.Collections.Generic.List[string]
    $fila   = New-Object System.Collections.Queue
    $fila.Enqueue(@("root", ""))
    $truncado = $false
    while ($fila.Count -gt 0) {
        $atual = $fila.Dequeue()
        $base = if ($atual[0] -eq "root") { "v1.0/users/$upn/drive/root/children" } else { "v1.0/users/$upn/drive/items/$($atual[0])/children" }
        foreach ($f in (Todos ($base + "?`$select=id,name,size,file,folder,fileSystemInfo,shared&`$top=999"))) {
            $caminho = if ($atual[1]) { $atual[1] + "/" + $f.name } else { $f.name }
            if ($f.folder) { $pastas.Add($caminho); $fila.Enqueue(@($f.id, $caminho)) }
            elseif ($f.file) {
                if ($arqs.Count -ge $MaxArquivos) { $truncado = $true; break }
                $hash = ""
                if ($f.file.hashes) { $hash = [string]$f.file.hashes.quickXorHash }
                $mod = $null
                if ($f.fileSystemInfo) { $mod = ParaData $f.fileSystemInfo.lastModifiedDateTime }
                $arqs.Add([pscustomobject]@{ Caminho = $caminho; Bytes = [int64]$f.size; Hash = $hash; Modificado = $mod; Compartilhado = [bool]$f.shared })
            }
        }
        if ($truncado) { break }
    }
    $usado = $null
    if ($drv.quota) { $usado = [int64]$drv.quota.used }
    return [pscustomobject]@{ Usado = $usado; Arquivos = $arqs; Pastas = $pastas; Truncado = $truncado }
}
function Ler-Graph($pares, [string]$lado, $camadas) {
    $skus = @{}
    if ("Conta" -in $camadas) {
        try { foreach ($s in (Graph GET "v1.0/subscribedSkus?`$select=skuId,skuPartNumber" -Tentativas 3).value) { $skus[[string]$s.skuId] = $s.skuPartNumber } } catch { }
    }
    $i = 0
    foreach ($p in $pares) {
        $i++
        $upn = $p.$lado
        $d = $script:dados[$p.Nome][$lado]
        Write-Progress -Activity "Lendo o $($lado.ToLower()) pelo Microsoft Graph" -Status "$upn ($i de $($pares.Count))" -PercentComplete ((($i - 1) / $pares.Count) * 100)

        # conta e licença
        if ("Conta" -in $camadas) {
            try {
                $u = Graph GET ("v1.0/users/{0}?`$select=displayName,accountEnabled,usageLocation,assignedLicenses,assignedPlans,onPremisesSyncEnabled,onPremisesImmutableId" -f $upn) -Tentativas 2
                $planos = @($u.assignedPlans | Where-Object { $_.capabilityStatus -eq "Enabled" })
                $d.Conta = @{
                    Existe       = $true
                    Habilitada   = [bool]$u.accountEnabled
                    Usage        = [string]$u.usageLocation
                    Licencas     = (@($u.assignedLicenses | ForEach-Object { $k = [string]$_.skuId; if ($skus.ContainsKey($k)) { $skus[$k] } else { $k } }) -join ", ")
                    Exchange     = [bool](@($planos | Where-Object { $_.service -eq "exchange" }).Count)
                    SharePoint   = [bool](@($planos | Where-Object { $_.service -eq "SharePoint" }).Count)
                    Sincronizada = [bool]$u.onPremisesSyncEnabled
                    ImmutableId  = [string]$u.onPremisesImmutableId
                }
            } catch { $d.Conta = @{ Existe = $false } }
            try { Graph GET "v1.0/users/$upn/mailboxSettings" -Tentativas 2 | Out-Null; $d.CaixaGraph = $true } catch { $d.CaixaGraph = $false }
        }

        $inbox = $null
        if ("Itens" -in $camadas -or "Amostra" -in $camadas) {
            try { $inbox = Graph GET "v1.0/users/$upn/mailFolders/inbox?`$select=id" -Tentativas 2 } catch { }
        }

        # itens do kit
        if ("Itens" -in $camadas -and $inbox) {
            $kit = New-Object System.Collections.Generic.List[object]
            $cache = @{}
            $cache[$inbox.id] = "Caixa de Entrada"
            # busca sem $filter no servidor: lista os mais recentes e filtra aqui, porque o filtro por
            # assunto do Graph não encontrava itens migrados no destino
            $msgs = @((Graph GET "v1.0/users/$upn/messages?`$top=1000&`$orderby=receivedDateTime%20desc&`$select=id,subject,parentFolderId,isDraft,hasAttachments,receivedDateTime" -Tentativas 2).value |
                      Where-Object { [string]$_.subject -like "Teste migracao*" })
            foreach ($m in $msgs) {
                $it = Item-Kit "E-mail" $m.subject
                $it.Pasta    = Nome-Pasta $upn $m.parentFolderId $cache
                $it.Rascunho = [bool]$m.isDraft
                $it.Data     = ParaData $m.receivedDateTime
                if ($m.hasAttachments) {
                    $ax = @((Graph GET "v1.0/users/$upn/messages/$($m.id)/attachments" -Tentativas 2).value)
                    $it.Anexos = $ax.Count
                    $it.AnexoHash = (@($ax | ForEach-Object {
                        if ($_.contentBytes) { "{0} ({1})" -f $_.name, (Sha ([Convert]::FromBase64String($_.contentBytes))) } else { $_.name }
                    }) -join "; ")
                }
                $kit.Add($it)
            }
            $evs = @((Graph GET "v1.0/users/$upn/events?`$top=500&`$select=subject,start,end" -Tentativas 2).value |
                     Where-Object { [string]$_.subject -eq "Reuniao de validacao da migracao" })
            foreach ($e in $evs) {
                $it = Item-Kit "Reunião" $e.subject
                $it.Pasta = "Calendário"; $it.Data = ParaData $e.start.dateTime; $it.Fim = ParaData $e.end.dateTime
                $kit.Add($it)
            }
            $cts = @((Graph GET "v1.0/users/$upn/contacts?`$top=1000&`$select=displayName,surname,companyName,emailAddresses" -Tentativas 2).value |
                     Where-Object { [string]$_.surname -eq "Validacao" -or [string]$_.displayName -like "*Validacao*" })
            foreach ($c in $cts) {
                $it = Item-Kit "Contato" $c.displayName
                $it.Pasta = "Contatos"; $it.Email = (@($c.emailAddresses | ForEach-Object { $_.address }) -join ", ")
                $kit.Add($it)
            }
            $d.Kit = $kit
        }

        # amostra de e-mails reais
        if ("Amostra" -in $camadas -and $Amostra -gt 0 -and $inbox) {
            if ($lado -eq "Origem") {
                $r = (Graph GET "v1.0/users/$upn/messages?`$top=$Amostra&`$orderby=receivedDateTime%20desc&`$select=internetMessageId,subject,hasAttachments,receivedDateTime,isDraft" -Tentativas 2).value
                $d.Amostra = @($r | Where-Object { -not $_.isDraft -and $_.internetMessageId -and $_.subject -notlike "Teste migracao*" } | ForEach-Object {
                    [pscustomobject]@{ Id = $_.internetMessageId; Assunto = [string]$_.subject; Anexo = [bool]$_.hasAttachments; Data = ParaData $_.receivedDateTime } })
            } else {
                $lista = @($script:dados[$p.Nome]["Origem"].Amostra | Where-Object { $_ })
                $d.Amostra = @(foreach ($s in $lista) { Procurar-Email $upn $s })
            }
        }

        # OneDrive
        if ("OneDrive" -in $camadas -or "Conta" -in $camadas) {
            $drv = $null
            try { $drv = Graph GET "v1.0/users/$upn/drive?`$select=id,quota" -Tentativas 2 } catch { }
            $d.OneDriveExiste = [bool]$drv
            if ($drv -and "OneDrive" -in $camadas) {
                Info "$upn : inventariando o OneDrive..."
                $d.OneDrive = Inventario-Drive $upn $drv
            }
        }

        $resumo = @()
        if ($d.Conta)                { $resumo += $(if ($d.Conta.Existe) { "conta encontrada" } else { "conta não existe" }) }
        if ("Itens" -in $camadas)    { $resumo += $(if ($null -ne $d.Kit) { "{0} itens do kit" -f $d.Kit.Count } else { "sem caixa" }) }
        if ($null -ne $d.Amostra) {
            if ($lado -eq "Origem") { $resumo += "{0} e-mails na amostra" -f @($d.Amostra).Count }
            else { $resumo += "{0} de {1} e-mails da amostra achados" -f @($d.Amostra | Where-Object { $_.Achado }).Count, @($d.Amostra).Count }
        }
        if ($d.OneDrive)             { $resumo += "{0} arquivos no OneDrive" -f $d.OneDrive.Arquivos.Count }
        elseif ("OneDrive" -in $camadas) { $resumo += "sem OneDrive" }
        Ok ("{0} : {1}" -f $upn, ($resumo -join ", "))
    }
    Write-Progress -Activity "Lendo o $($lado.ToLower()) pelo Microsoft Graph" -Completed
}

# ---------------------------------------------------------------- leitura: simulação
function Dados-Simulados($p, [string]$lado) {
    $pref = $p.Nome
    $t = if ($lado -eq "Origem") { $Tenant } else { $TenantDestino }
    $v = "origem"
    if ($lado -eq "Destino") { $v = switch ($pref) { "exemplo1" { "completo" } "exemplo2" { "parcial" } default { "vazio" } } }
    $d = $script:dados[$pref][$lado]
    $base = (Get-Date).ToUniversalTime().Date.AddDays(-3).AddHours(13)
    $dnOrigem = "/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn=a1b2c3d4-$pref"
    $vazio = $v -eq "vazio"; $parcial = $v -eq "parcial"

    $d.Conta = @{ Existe = $true; Habilitada = ($lado -eq "Origem"); Usage = "BR"; Licencas = "SPE_E5"
                  Exchange = $true; SharePoint = (-not $vazio); Sincronizada = ($lado -eq "Origem"); ImmutableId = $(if ($v -eq "parcial") { "" } else { "mT3x9Qk$pref==" }) }
    $d.CaixaGraph = $true
    $d.OneDriveExiste = (-not $vazio)

    $pasta = { param($ch, $cam, $tipo, $n, $b) [pscustomobject]@{ Chave = $ch; Caminho = $cam; Tipo = $tipo; Itens = $n; Bytes = $b } }
    $d.Pastas = @(
        & $pasta "[inbox]"       "/Caixa de Entrada" "Inbox"        $(if ($vazio) { 0 } elseif ($parcial) { 3 } else { 4 }) $(if ($vazio) { 0 } else { 41200 })
        & $pasta "[sentitems]"   "/Itens Enviados"   "SentItems"    $(if ($vazio) { 0 } else { 2 }) $(if ($vazio) { 0 } else { 18400 })
        & $pasta "[calendar]"    "/Calendário"       "Calendar"     $(if ($vazio) { 0 } else { 1 }) $(if ($vazio) { 0 } else { 6100 })
        & $pasta "[contacts]"    "/Contatos"         "Contacts"     $(if ($vazio -or $parcial) { 0 } else { 1 }) $(if ($vazio -or $parcial) { 0 } else { 2900 })
    )
    if (-not $vazio) { $d.Pastas += & $pasta "projeto nexus" "/Projeto Nexus" "User Created" 1 9800 }

    $d.Caixa = @{
        Existe = $true; Tipo = "UserMailbox"; Smtp = "$pref@$t"
        LegacyDN = $(if ($lado -eq "Origem") { $dnOrigem } else { "/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn=e5f6a7b8-$pref" })
        X500 = $(if ($v -eq "completo") { @($dnOrigem) } else { @() })
        X500Testado = ($lado -eq "Destino")
        X500Resolve = $(if ($v -eq "completo") { @("$pref@$t (UserMailbox)") } else { @() })
        Arquivo = $false; ArqItens = $null; ArqBytes = $null; Hold = $false
        Encaminha = $(if ($lado -eq "Origem" -and $pref -eq "exemplo1") { "$pref@$TenantDestino" } else { "" })
        Idioma = "pt-BR"; Fuso = "E. South America Standard Time"
        Itens = $(if ($vazio) { 0 } elseif ($parcial) { 9 } else { 12 }); Bytes = $(if ($vazio) { 0 } elseif ($parcial) { 251000 } else { 328000 }); Excluidos = 0
        Perm = $(if ($v -in "origem", "completo") { @("exemplo2 (FullAccess)") } else { @() })
        SendAs = @()
        CalPerm = @("default=AvailabilityOnly", "anonymous=None")
    }

    $kit = New-Object System.Collections.Generic.List[object]
    if (-not $vazio) {
        foreach ($k in 1..3) {
            if ($parcial -and $k -eq 3) { continue }
            $it = Item-Kit "E-mail" ("Teste migracao {0:D2}" -f $k); $it.Pasta = "Caixa de Entrada"; $it.Data = $base.AddMinutes($k); $kit.Add($it)
        }
        $it = Item-Kit "E-mail" "Teste migracao - com anexo"; $it.Pasta = "Caixa de Entrada"; $it.Data = $base.AddMinutes(4)
        $it.Anexos = 1; $it.AnexoHash = "anexo-teste.txt (9F2C41A07B3E55D1)"; $kit.Add($it)
        $it = Item-Kit "E-mail" "Teste migracao - dentro da pasta"; $it.Pasta = "Projeto Nexus"; $it.Data = $base.AddMinutes(5); $kit.Add($it)
        $it = Item-Kit "Reunião" "Reuniao de validacao da migracao"; $it.Pasta = "Calendário"
        $it.Data = $base.Date.AddDays(10).AddHours(13); $it.Fim = $it.Data.AddHours(1); $kit.Add($it)
        if (-not $parcial) { $it = Item-Kit "Contato" "Contato Validacao"; $it.Pasta = "Contatos"; $it.Email = "contato.validacao@exemplo.com"; $kit.Add($it) }
    }
    $d.Kit = $kit

    if ($lado -eq "Origem") {
        $assuntos = "Proposta comercial revisada", "Ata da reunião de kickoff", "Teste migracao - com anexo", "Teste migracao 01", "Fatura de novembro", "Agenda da próxima semana"
        $j = 0
        $d.Amostra = @($assuntos | ForEach-Object { $j++
            [pscustomobject]@{ Id = "<sim-$pref-$j@contoso.prod.outlook.com>"; Assunto = $_; Anexo = ($j -eq 3); Data = $base.AddHours(-$j) } })
    } else {
        $j = 0
        $d.Amostra = @($script:dados[$pref]["Origem"].Amostra | ForEach-Object { $j++
            $achou = -not $vazio -and -not ($parcial -and $j -eq 5)
            $como = if ($parcial -and $j -eq 2) { "data e assunto" } else { "Message-ID" }
            [pscustomobject]@{ Id = $_.Id; Achado = $achou; Como = $(if ($achou) { $como } else { "" }); Copias = $(if ($achou) { 1 } else { 0 }); Anexo = $_.Anexo; Data = $(if ($achou) { $_.Data } else { $null }) } })
    }

    if ($vazio) { $d.OneDrive = $null } else {
        $arq = { param($c, $b, $h) [pscustomobject]@{ Caminho = $c; Bytes = $b; Hash = $h; Modificado = $base.AddDays(-20); Compartilhado = ($c -like "Documentos/*") } }
        $arqs = New-Object System.Collections.Generic.List[object]
        $arqs.Add((& $arq "Kit-Validacao.txt" 28 "q8XoA1"))
        $arqs.Add((& $arq "Projeto Nexus/Planilha.csv" 20 "b7RtZ2"))
        $arqs.Add((& $arq "Documentos/Proposta.docx" 48211 $(if ($parcial) { "zz91Kp" } else { "c3MmW9" })))
        if (-not $parcial) { $arqs.Add((& $arq "Fotos/evento.jpg" 1250331 "d4LpQ0")) }
        $pastas = New-Object System.Collections.Generic.List[string]
        "Projeto Nexus", "Documentos", "Fotos" | ForEach-Object { $pastas.Add($_) }
        if (-not $parcial) { $pastas.Add("Arquivo antigo") }
        $d.OneDrive = [pscustomobject]@{ Usado = (Soma $arqs); Arquivos = $arqs; Pastas = $pastas; Truncado = $false }
    }
}

function Ler-Lado([string]$lado, [string]$t, $pares, $camadas) {
    $querGraph = [bool](@($camadas | Where-Object { $_ -in "Conta", "Itens", "Amostra", "OneDrive" }).Count)
    $querExo   = [bool](@($camadas | Where-Object { $_ -in "Caixa", "Pastas" }).Count)
    $papel = $lado.ToLower()
    if ($Simular) {
        if ($querGraph) { Sim "abriria o login de admin do Microsoft Graph do $t e criaria um app só de leitura" }
        if ($querExo)   { Sim "abriria o login de admin do Exchange Online do $t" }
        foreach ($p in $pares) { Dados-Simulados $p $lado; Sim ("leria " + $p.$lado); Start-Sleep -Milliseconds 200 }
        if ($querGraph) { Sim "apagaria o app de leitura" }
        return
    }
    $info = $null
    if ($querGraph) { $info = Criar-AppLeitura $t $papel $camadas }
    if ($querExo) {
        Conectar-Exchange $t $papel
        Ler-Exchange $pares $lado $camadas
        Disconnect-ExchangeOnline -Confirm:$false | Out-Null
    }
    if ($info) {
        $falta = 60 - [int]((Get-Date) - $info.Criado).TotalSeconds
        if ($falta -gt 0) { Info "esperando $falta s para as permissões do app valerem..."; Start-Sleep -Seconds $falta }
        Connect-MgGraph -TenantId $t -ClientSecretCredential $info.Cred -NoWelcome
        Graph GET "v1.0/users?`$top=1&`$select=id" | Out-Null
        Ler-Graph $pares $lado $camadas
        Apagar-AppLeitura $info
    }
}

# ---------------------------------------------------------------- comparação
function Desc-Kit($x) {
    switch ($x.Tipo) {
        "E-mail"  { $t = $x.Pasta; if ($x.Anexos) { $t += " · {0} anexo(s)" -f $x.Anexos }; return $t }
        "Reunião" { return (Dt $x.Data) }
        default   { if ($x.Email) { return $x.Email } else { return "-" } }
    }
}
function Comparar-Lista($n, $cam, $item, $lo, $ld, [string]$explica) {
    $lo = @($lo | Where-Object { $_ }); $ld = @($ld | Where-Object { $_ })
    $txtD = if ($ld.Count) { $ld -join "; " } else { "nenhuma" }
    if (-not $lo.Count) { Reg $n $cam $item "nenhuma" $txtD "Info" "nada para migrar"; return }
    $faltam = @($lo | Where-Object { $ld -notcontains $_ })
    if (-not $faltam.Count) { Reg $n $cam $item ($lo -join "; ") $txtD "OK" "todas presentes no destino" -Dados }
    else { Reg $n $cam $item ($lo -join "; ") $txtD "Atenção" ("faltam: " + ($faltam -join "; ") + ". " + $explica) -Dados }
}

function Comparar($p) {
    $n = $p.Nome
    $o = $script:dados[$n]["Origem"]; $d = $script:dados[$n]["Destino"]
    $c = $script:camadasVal

    # ---- Conta
    if ("Conta" -in $c) {
        $cam = "Conta"; $oc = $o.Conta; $dc = $d.Conta
        if (-not $oc.Existe) { Reg $n $cam "Conta na origem" "não existe" "-" "Falha" "conta não encontrada na origem: confira o UPN" }
        elseif (-not $o.CaixaGraph) { Reg $n $cam "Caixa na origem" "não existe" "-" "Atenção" "sem caixa na origem não há e-mail para migrar" }
        if (-not $dc.Existe) {
            Reg $n $cam "Conta no destino" "-" "não existe" "Falha" "crie ou sincronize a conta no destino antes de migrar" -Prereq
        } else {
            Reg $n $cam "Conta no destino" "-" "existe" "OK" "encontrada" -Prereq
            if ($dc.Exchange) { Reg $n $cam "Exchange Online na licença" (SN $oc.Exchange) "Sim" "OK" "a caixa do destino pode existir" -Prereq }
            else { Reg $n $cam "Exchange Online na licença" (SN $oc.Exchange) "Não" "Falha" "sem Exchange Online não existe caixa no destino e a migração de e-mail falha" -Prereq }
            if ($dc.SharePoint) { Reg $n $cam "SharePoint na licença" (SN $oc.SharePoint) "Sim" "OK" "o OneDrive do destino pode existir" -Prereq }
            else { Reg $n $cam "SharePoint na licença" (SN $oc.SharePoint) "Não" "Falha" "sem SharePoint Online não existe OneDrive para receber os arquivos" -Prereq }
            if ($dc.Usage) { Reg $n $cam "Local de uso (usage location)" $oc.Usage $dc.Usage "OK" "definido" -Prereq }
            else { Reg $n $cam "Local de uso (usage location)" $oc.Usage "vazio" "Falha" "sem usage location a licença não pode ser atribuída" -Prereq }
            if ($d.CaixaGraph) { Reg $n $cam "Caixa criada no destino" (SN $o.CaixaGraph) "Sim" "OK" "pronta para receber e-mail" -Prereq }
            else { Reg $n $cam "Caixa criada no destino" (SN $o.CaixaGraph) "Não" "Falha" "a caixa ainda não existe; se a licença é recente, espere alguns minutos" -Prereq }
            if ($d.OneDriveExiste) { Reg $n $cam "OneDrive criado no destino" (SN $o.OneDriveExiste) "Sim" "OK" "pronto para receber arquivos" -Prereq }
            else { Reg $n $cam "OneDrive criado no destino" (SN $o.OneDriveExiste) "Não" "Atenção" "crie com a opção [2] do kit ou com Request-SPOPersonalSite" -Prereq }
            Reg $n $cam "Conta habilitada" (SN $oc.Habilitada) (SN $dc.Habilitada) "Info" $(if (-not $dc.Habilitada) { "no destino é comum ficar desabilitada até o corte" } else { "-" })
            Reg $n $cam "Licenças" $oc.Licencas $dc.Licencas "Info" "-"
            Reg $n $cam "Sincronizada do AD local" (SN $oc.Sincronizada) (SN $dc.Sincronizada) "Info" "-"
            $imm = if ($oc.ImmutableId -and $oc.ImmutableId -eq $dc.ImmutableId) { "iguais: o Match do ODM pode usar o immutableId" }
                   else { "diferentes ou vazios: use outro atributo no Match ou o Map from File" }
            Reg $n $cam "ImmutableId" $(if ($oc.ImmutableId) { $oc.ImmutableId } else { "vazio" }) $(if ($dc.ImmutableId) { $dc.ImmutableId } else { "vazio" }) "Info" $imm
        }
    }

    # ---- Caixa
    if ("Caixa" -in $c) {
        $cam = "Caixa"; $ob = $o.Caixa; $db = $d.Caixa
        if (-not $ob.Existe -or -not $db.Existe) {
            Reg $n $cam "Caixa de correio" $(if ($ob.Existe) { "existe" } else { "não existe" }) $(if ($db.Existe) { "existe" } else { "não existe" }) "Falha" "sem caixa nos dois lados não dá para comparar" -Prereq:(-not $db.Existe)
        } else {
            $nt = if ($db.Tipo -eq $ob.Tipo) { "OK" } else { "Atenção" }
            Reg $n $cam "Tipo da caixa" $ob.Tipo $db.Tipo $nt $(if ($nt -eq "OK") { "mesmo tipo" } else { "tipos diferentes: confira a licença e o tipo no destino" })
            Reg $n $cam "Itens na caixa" $ob.Itens $db.Itens "Info" ((Pct $db.Itens $ob.Itens) + "; inclui itens de sistema, vale como referência")
            Reg $n $cam "Tamanho da caixa" (Tam $ob.Bytes) (Tam $db.Bytes) "Info" (Pct $db.Bytes $ob.Bytes)
            Reg $n $cam "Itens excluídos" $ob.Excluidos $db.Excluidos "Info" "-"
            if ($ob.Arquivo) {
                if ($db.Arquivo) {
                    Reg $n $cam "Arquivo morto" "ativo" "ativo" "OK" "habilitado nos dois lados"
                    if ($null -ne $ob.ArqItens) {
                        $na = if ($db.ArqItens -ge $ob.ArqItens) { "OK" } else { "Falha" }
                        Reg $n $cam "Itens do arquivo morto" ("{0} · {1}" -f $ob.ArqItens, (Tam $ob.ArqBytes)) ("{0} · {1}" -f $db.ArqItens, (Tam $db.ArqBytes)) $na (Pct $db.ArqItens $ob.ArqItens) -Dados -Sinal
                    }
                } else { Reg $n $cam "Arquivo morto" "ativo" "inativo" "Atenção" "habilite o arquivo morto no destino antes de migrar o arquivo" }
            } else { Reg $n $cam "Arquivo morto" "inativo" $(if ($db.Arquivo) { "ativo" } else { "inativo" }) "Info" "não usado na origem" }
            if ($ob.Hold -and -not $db.Hold) { Reg $n $cam "Retenção (litigation hold)" "Sim" "Não" "Atenção" "a retenção não migra junto: aplique no destino se o cliente exigir" }
            else { Reg $n $cam "Retenção (litigation hold)" (SN $ob.Hold) (SN $db.Hold) "Info" "-" }
            $enc = $ob.Encaminha
            if ($enc -and ((Prefixo $enc) -eq (Prefixo $p.Destino) -or $enc -eq $db.Smtp -or $enc -like "*@$TenantDestino")) {
                Reg $n $cam "Encaminhamento da origem" $enc "-" "OK" "a origem encaminha para o destino: a troca de caixa (Switch) foi feita"
            } elseif ($enc) { Reg $n $cam "Encaminhamento da origem" $enc "-" "Info" "a origem encaminha para outro endereço" }
            else { Reg $n $cam "Encaminhamento da origem" "nenhum" "-" "Info" "a troca de caixa (Switch) ainda não foi feita" }
            $encD = $db.Encaminha
            if ($encD -and ($encD -eq $ob.Smtp -or $encD -like "*@$Tenant" -or (Prefixo $encD) -eq (Prefixo $p.Origem))) {
                Reg $n $cam "Encaminhamento do destino" "-" $encD "Info" "o destino encaminha para a origem: esperado antes do corte (Mail Flow do ODM)"
            } elseif ($encD) { Reg $n $cam "Encaminhamento do destino" "-" $encD "Atenção" "o destino encaminha para um endereço que não é a origem: confira" }
            if ($ob.LegacyDN) {
                if ($db.X500 -contains $ob.LegacyDN) { Reg $n $cam "X500 da origem no destino" "LegacyExchangeDN" "presente" "OK" "respostas a e-mails e reuniões antigas chegam no destino" $ob.LegacyDN -Dados }
                else { Reg $n $cam "X500 da origem no destino" "LegacyExchangeDN" "ausente" "Atenção" "sem esse X500, responder e-mails e reuniões antigas pode voltar com NDR (IMCEAEX)" $ob.LegacyDN -Dados }
            }
            if ($db.X500Testado) {
                $quem = @($db.X500Resolve)
                if ($quem.Count -eq 0) { Reg $n $cam "Endereço antigo resolve no destino" "X500" "ninguém" "Falha" "o diretório do destino não encontra ninguém com o endereço antigo: e-mails para ele voltam com NDR (IMCEAEX)" }
                elseif ($quem.Count -gt 1) { Reg $n $cam "Endereço antigo resolve no destino" "X500" ("{0} destinatários" -f $quem.Count) "Falha" "conflito: mais de um destinatário tem o mesmo X500; remova o valor dos que não são esta caixa" ($quem -join "; ") }
                elseif ($quem[0] -like "$($db.Smtp) (*") { Reg $n $cam "Endereço antigo resolve no destino" "X500" $quem[0] "OK" "o Exchange do destino entrega o endereço antigo nesta caixa" }
                else { Reg $n $cam "Endereço antigo resolve no destino" "X500" $quem[0] "Falha" "o endereço antigo aponta para outro destinatário, e não para esta caixa" }
            }
            Comparar-Lista $n $cam "Acesso total (FullAccess)" $ob.Perm $db.Perm "Recrie no destino ou use a migração de permissões."
            Comparar-Lista $n $cam "Enviar como (SendAs)" $ob.SendAs $db.SendAs "Recrie no destino."
            Comparar-Lista $n $cam "Permissões do calendário" $ob.CalPerm $db.CalPerm "Confira a delegação de calendário."
            $idi = if ($ob.Idioma -ne $db.Idioma) { "idiomas diferentes: os nomes das pastas mudam, por isso a comparação de pastas usa o tipo da pasta" }
                   elseif ($db.Idioma -eq "não configurado") { "a caixa ainda não foi aberta no Outlook; as pastas ficam em inglês até o primeiro acesso" } else { "-" }
            Reg $n $cam "Idioma e fuso" ("{0} · {1}" -f $ob.Idioma, $ob.Fuso) ("{0} · {1}" -f $db.Idioma, $db.Fuso) "Info" $idi
        }
    }

    # ---- Pastas
    if ("Pastas" -in $c) {
        $cam = "Pastas"
        if ($null -eq $o.Pastas -or $null -eq $d.Pastas) {
            Reg $n $cam "Pastas" $(if ($null -eq $o.Pastas) { "sem caixa" } else { "lidas" }) $(if ($null -eq $d.Pastas) { "sem caixa" } else { "lidas" }) "Falha" "não foi possível ler as pastas dos dois lados" -Dados
        } else {
            $mapaD = @{}; foreach ($f in $d.Pastas) { $mapaD[$f.Chave] = $f }
            $chavesO = @{}; $somaO = 0; $somaD = 0
            foreach ($f in ($o.Pastas | Sort-Object Caminho)) {
                $chavesO[$f.Chave] = $true
                $criada = $f.Tipo -eq "User Created"
                if ($f.Itens -eq 0 -and -not $criada) { continue }
                $sinal = $f.Tipo -match $PASTA_SINAL
                $g = $mapaD[$f.Chave]
                $somaO += $f.Itens
                $txtO = "{0} itens · {1}" -f $f.Itens, (Tam $f.Bytes)
                if (-not $g) { Reg $n $cam $f.Caminho $txtO "não existe" "Falha" "pasta não existe no destino" -Dados -Sinal:$sinal; continue }
                $somaD += $g.Itens
                $txtD = "{0} itens · {1}" -f $g.Itens, (Tam $g.Bytes)
                if ($g.Itens -ge $f.Itens) {
                    $s = if ($g.Itens -gt $f.Itens) { "OK; o destino tem {0} a mais (itens que já existiam ou duplicados)" -f ($g.Itens - $f.Itens) } else { "mesma quantidade" }
                    Reg $n $cam $f.Caminho $txtO $txtD "OK" $s -Dados -Sinal:$sinal
                } else {
                    Reg $n $cam $f.Caminho $txtO $txtD "Falha" ("faltam {0} ({1})" -f ($f.Itens - $g.Itens), (Pct $g.Itens $f.Itens)) -Dados -Sinal:$sinal
                }
            }
            foreach ($g in @($d.Pastas | Where-Object { -not $chavesO.ContainsKey($_.Chave) -and $_.Itens -gt 0 })) {
                Reg $n $cam $g.Caminho "não existe" ("{0} itens · {1}" -f $g.Itens, (Tam $g.Bytes)) "Info" "só no destino"
            }
            Reg $n $cam "Total nas pastas comparadas" $somaO $somaD "Info" (Pct $somaD $somaO)
        }
    }

    # ---- Itens do kit
    if ("Itens" -in $c) {
        $cam = "Itens do kit"
        if ($null -eq $o.Kit) { Reg $n $cam "Kit" "sem caixa" "-" "Falha" "não foi possível ler a caixa da origem" }
        elseif (-not $o.Kit.Count) { Reg $n $cam "Kit" "não encontrado" "-" "Info" "rode a opção [1] do kit na origem para ter itens conhecidos" }
        else {
            $gd = @{}
            if ($d.Kit) { foreach ($x in $d.Kit) { $k = $x.Tipo + "|" + $x.Chave; if (-not $gd.ContainsKey($k)) { $gd[$k] = @() }; $gd[$k] += $x } }
            foreach ($grupo in ($o.Kit | Group-Object { $_.Tipo + "|" + $_.Chave } | Sort-Object Name)) {
                $a = $grupo.Group[0]; $qo = $grupo.Count
                $lista = @(if ($gd.ContainsKey($grupo.Name)) { $gd[$grupo.Name] })
                $rot = "{0}: {1}" -f $a.Tipo, $a.Chave
                if (-not $lista.Count) {
                    $s = if ($null -eq $d.Kit) { "sem caixa no destino" } else { "não chegou no destino" }
                    Reg $n $cam $rot (Desc-Kit $a) "não existe" "Falha" $s -Dados -Sinal; continue
                }
                $b = $lista[0]; $prob = @(); $grave = $false
                if ($a.Pasta -and $b.Pasta -ne $a.Pasta) { $prob += "está em '$($b.Pasta)', na origem estava em '$($a.Pasta)'" }
                if ($b.Rascunho -and -not $a.Rascunho) { $prob += "chegou como rascunho"; $grave = $true }
                if ($a.Anexos -ne $b.Anexos) { $prob += "anexos: $($a.Anexos) na origem, $($b.Anexos) no destino"; $grave = $true }
                elseif ($a.AnexoHash -ne $b.AnexoHash) { $prob += "conteúdo do anexo diferente (hash)"; $grave = $true }
                if ($a.Data -and -not (Perto $a.Data $b.Data)) { $prob += "data mudou para $(Dt $b.Data)"; if ($a.Tipo -eq "Reunião") { $grave = $true } }
                if ($a.Fim -and -not (Perto $a.Fim $b.Fim)) { $prob += "fim mudou para $(Dt $b.Fim)"; $grave = $true }
                if ($a.Email -ne $b.Email) { $prob += "e-mail do contato diferente" }
                if ($lista.Count -gt $qo) { $prob += "duplicado no destino ({0} cópias)" -f $lista.Count }
                elseif ($lista.Count -lt $qo) { $prob += "faltam {0} cópia(s)" -f ($qo - $lista.Count) }
                if (-not $prob.Count) {
                    $s = if ($a.AnexoHash) { "chegou igual; anexo conferido por hash" } else { "chegou igual" }
                    Reg $n $cam $rot (Desc-Kit $a) (Desc-Kit $b) "OK" $s $a.AnexoHash -Dados -Sinal
                } else {
                    Reg $n $cam $rot (Desc-Kit $a) (Desc-Kit $b) $(if ($grave) { "Falha" } else { "Atenção" }) ($prob -join "; ") $a.AnexoHash -Dados -Sinal
                }
            }
        }
    }

    # ---- Amostra
    if ("Amostra" -in $c -and $Amostra -gt 0) {
        $cam = "Amostra"
        if ($null -eq $o.Amostra) { Reg $n $cam "Amostra" "sem caixa" "-" "Falha" "não foi possível ler a caixa da origem" }
        elseif (-not @($o.Amostra).Count) { Reg $n $cam "Amostra" "vazia" "-" "Info" "a origem não tem e-mails" }
        else {
            $res = @{}; foreach ($x in @($d.Amostra)) { if ($x) { $res[$x.Id] = $x } }
            foreach ($s in $o.Amostra) {
                $rot = "{0} · {1}" -f (Curto $s.Assunto 55), (Dt $s.Data)
                $x = $res[$s.Id]
                if (-not $x -or -not $x.Achado) {
                    Reg $n $cam $rot "existe" "não achado" "Falha" "não achado nem pelo Message-ID nem por data e assunto" ("Message-ID: " + $s.Id) -Dados -Sinal; continue
                }
                $prob = @()
                if ($x.Anexo -ne $s.Anexo) { $prob += "anexo diferente" }
                if (-not (Perto $s.Data $x.Data)) { $prob += "data de recebimento mudou" }
                if ($x.Copias -gt 1) { $prob += "duplicado no destino ({0} cópias)" -f $x.Copias }
                if (-not $prob.Count) { Reg $n $cam $rot "existe" "achado" "OK" ("achado pelo " + $x.Como) ("Message-ID: " + $s.Id) -Dados -Sinal }
                else { Reg $n $cam $rot "existe" "achado" "Atenção" ($prob -join "; ") ("Message-ID: " + $s.Id) -Dados -Sinal }
            }
        }
    }

    # ---- OneDrive
    if ("OneDrive" -in $c) {
        $cam = "OneDrive"; $oo = $o.OneDrive; $dd = $d.OneDrive
        if (-not $oo) {
            Reg $n $cam "OneDrive" $(if ($o.OneDriveExiste) { "não lido" } else { "não existe" }) $(if ($d.OneDriveExiste) { "existe" } else { "-" }) "Info" "nada para migrar"
        } elseif (-not $dd) {
            Reg $n $cam "OneDrive" ("{0} arquivos" -f $oo.Arquivos.Count) "não existe" "Falha" "o OneDrive do destino não foi criado: use a opção [2] do kit ou Request-SPOPersonalSite" -Dados
        } else {
            $comArq = @{}
            foreach ($f in $oo.Arquivos) { $partes = $f.Caminho.Split("/"); for ($k = 1; $k -lt $partes.Count; $k++) { $comArq[($partes[0..($k - 1)] -join "/").ToLower()] = $true } }
            $mapaD = @{}; foreach ($f in $dd.Arquivos) { $mapaD[$f.Caminho.ToLower()] = $f }
            $vistos = @{}
            foreach ($f in ($oo.Arquivos | Sort-Object Caminho)) {
                $k = $f.Caminho.ToLower(); $vistos[$k] = $true
                $g = $mapaD[$k]
                if (-not $g) { Reg $n $cam $f.Caminho (Tam $f.Bytes) "não existe" "Falha" "arquivo não chegou" -Dados -Sinal; continue }
                $niv = "OK"
                if ($f.Hash -and $g.Hash -and $f.Hash -eq $g.Hash) { $s = "conteúdo idêntico (hash)" }
                elseif ($f.Caminho -match $EXT_OFFICE) { $niv = "Atenção"; $s = "conteúdo diferente; comum em arquivos do Office, porque o SharePoint grava metadados dentro do arquivo. Abra e confira" }
                elseif (-not $f.Hash -or -not $g.Hash) {
                    if ($f.Bytes -eq $g.Bytes) { $s = "mesmo tamanho (sem hash para comparar)" } else { $niv = "Falha"; $s = "tamanho diferente" }
                } else { $niv = "Falha"; $s = "conteúdo diferente (hash)" }
                if ($f.Modificado -and -not (Perto $f.Modificado $g.Modificado)) { if ($niv -eq "OK") { $niv = "Atenção" }; $s += "; data de modificação não preservada" }
                if ($f.Compartilhado -and -not $g.Compartilhado) { if ($niv -eq "OK") { $niv = "Atenção" }; $s += "; o compartilhamento não migrou" }
                Reg $n $cam $f.Caminho (Tam $f.Bytes) (Tam $g.Bytes) $niv $s ("hash origem {0} · destino {1}" -f $f.Hash, $g.Hash) -Dados -Sinal
            }
            $pd = @{}; foreach ($x in $dd.Pastas) { $pd[$x.ToLower()] = $true }
            foreach ($x in $oo.Pastas) {
                if (-not $pd.ContainsKey($x.ToLower()) -and -not $comArq.ContainsKey($x.ToLower())) { Reg $n $cam ("[pasta vazia] " + $x) "existe" "não existe" "Falha" "pasta vazia não chegou" -Dados }
            }
            $extras = @($dd.Arquivos | Where-Object { -not $vistos.ContainsKey($_.Caminho.ToLower()) })
            if ($extras.Count) {
                $ex = (@($extras | Select-Object -First 5 | ForEach-Object { $_.Caminho }) -join "; ") + $(if ($extras.Count -gt 5) { "; ..." } else { "" })
                Reg $n $cam "Arquivos só no destino" "-" $extras.Count "Info" $ex
            }
            if ($oo.Truncado -or $dd.Truncado) { Reg $n $cam "Inventário incompleto" "-" "-" "Atenção" "parou em $MaxArquivos arquivos; rode com -MaxArquivos maior" }
            Reg $n $cam "Inventário" ("{0} arquivos · {1} pastas · {2}" -f $oo.Arquivos.Count, $oo.Pastas.Count, (Tam (Soma $oo.Arquivos))) ("{0} arquivos · {1} pastas · {2}" -f $dd.Arquivos.Count, $dd.Pastas.Count, (Tam (Soma $dd.Arquivos))) "Info" ("espaço usado: {0} na origem, {1} no destino" -f (Tam $oo.Usado), (Tam $dd.Usado))
        }
    }
}

function Fase([string]$n) {
    $linhas = @($script:linhasVal | Where-Object { $_.Conta -eq $n })
    $ld     = @($linhas | Where-Object { $_.Dados })
    $sinais = @($linhas | Where-Object { $_.Sinal })
    $base   = @(if ($sinais.Count) { $sinais } else { $ld })
    if (-not $base.Count) { $fase = "Só pré-requisitos" }
    elseif (-not @($base | Where-Object { $_.Nivel -eq "OK" }).Count) {
        $fase = "Antes da migração"
        foreach ($l in $ld) { if ($l.Nivel -in "Falha", "Atenção") { $l.Nivel = "Pendente" } }
    }
    elseif (@($ld | Where-Object { $_.Nivel -eq "Falha" }).Count) { $fase = "Migração parcial" }
    elseif (@($ld | Where-Object { $_.Nivel -eq "Atenção" }).Count) { $fase = "Migrado com avisos" }
    else { $fase = "Migrado" }
    $pre = @($linhas | Where-Object { $_.Prereq })
    $pronto = "-"; $motivo = ""
    if ($pre.Count) {
        $f = @($pre | Where-Object { $_.Nivel -eq "Falha" })
        if ($f.Count) { $pronto = "Não"; $motivo = ($f | ForEach-Object { $_.Item }) -join ", " } else { $pronto = "Sim" }
    }
    return @{ Fase = $fase; Pronto = $pronto; Motivo = $motivo }
}

# ---------------------------------------------------------------- saída na tela
function Mostrar-Conta($p, $r) {
    $n = $p.Nome
    $linhas = @($script:linhasVal | Where-Object { $_.Conta -eq $n })
    Write-Host ""
    Write-Host ("   > {0}" -f $n) -ForegroundColor White -NoNewline
    Write-Host ("   {0}  ->  {1}" -f $p.Origem, $p.Destino) -ForegroundColor DarkGray
    Write-Host "     Fase: " -ForegroundColor DarkGray -NoNewline
    Write-Host $r.Fase -ForegroundColor (Cor-Fase $r.Fase) -NoNewline
    if ($r.Pronto -ne "-") {
        Write-Host "     Pronto para migrar: " -ForegroundColor DarkGray -NoNewline
        Write-Host $r.Pronto -ForegroundColor $(if ($r.Pronto -eq "Sim") { "Green" } else { "Red" })
    } else { Write-Host "" }
    foreach ($g in ($linhas | Group-Object Camada)) {
        $h = Contagem $g.Group
        Write-Host ("     {0,-14}" -f $g.Name) -ForegroundColor Gray -NoNewline
        Write-Host (Placar $h) -ForegroundColor (Cor-Placar $h)
        $prob = @($g.Group | Where-Object { $_.Nivel -in "Falha", "Atenção" } | Sort-Object @{ Expression = { [array]::IndexOf($NIVEIS, $_.Nivel) } }, Ordem)
        foreach ($l in ($prob | Select-Object -First 8)) {
            $cor = if ($l.Nivel -eq "Falha") { "Red" } else { "Yellow" }
            $tag = if ($l.Nivel -eq "Falha") { "XX" } else { "!!" }
            Write-Host ("        [{0}] {1}: {2}" -f $tag, (Curto $l.Item 42), $l.Situacao) -ForegroundColor $cor
        }
        if ($prob.Count -gt 8) { Write-Host ("        ... e mais {0} no relatório" -f ($prob.Count - 8)) -ForegroundColor DarkGray }
        $pend = @($g.Group | Where-Object { $_.Nivel -eq "Pendente" }).Count
        if ($pend) { Write-Host ("        {0} pendente(s): o que ainda vai chegar com a migração" -f $pend) -ForegroundColor DarkCyan }
    }
}
function Mostrar-Placar($pares, $res) {
    $cams = @($script:camadasVal)
    Write-Host ""
    Write-Host ("   {0,-16}{1,-21}{2,-8}" -f "Conta", "Fase", "Pronto") -ForegroundColor DarkGray -NoNewline
    foreach ($c in $cams) { Write-Host ("{0,-10}" -f $c) -ForegroundColor DarkGray -NoNewline }
    Write-Host ""
    foreach ($p in $pares) {
        $r = $res[$p.Nome]
        Write-Host ("   {0,-16}" -f (Curto $p.Nome 15)) -ForegroundColor White -NoNewline
        Write-Host ("{0,-21}" -f $r.Fase) -ForegroundColor (Cor-Fase $r.Fase) -NoNewline
        Write-Host ("{0,-8}" -f $r.Pronto) -ForegroundColor $(if ($r.Pronto -eq "Sim") { "Green" } elseif ($r.Pronto -eq "Não") { "Red" } else { "DarkGray" }) -NoNewline
        foreach ($c in $cams) {
            $h = Contagem @($script:linhasVal | Where-Object { $_.Conta -eq $p.Nome -and $_.Camada -eq $ROTULO_CAMADA[$c] })
            $t = $h["OK"] + $h["Atenção"] + $h["Falha"] + $h["Pendente"]
            $txt = if ($t) { "{0}/{1}" -f $h["OK"], $t } else { "info" }
            Write-Host ("{0,-10}" -f $txt) -ForegroundColor (Cor-Placar $h) -NoNewline
        }
        Write-Host ""
    }
}

# ---------------------------------------------------------------- relatório HTML
function Gerar-Html($pares, $res, [string]$arquivo, [string]$arqCsv, [timespan]$duracao) {
    $sb = New-Object System.Text.StringBuilder
    $tot = Contagem $script:linhasVal
    $prontas = @($res.Values | Where-Object { $_.Pronto -eq "Sim" }).Count
    $migradas = @($res.Values | Where-Object { $_.Fase -like "Migrado*" }).Count
    $quando = Get-Date -Format "dd/MM/yyyy HH:mm"
    $selo = if ($Simular) { '<span class="sim">SIMULAÇÃO: dados de exemplo</span>' } else { "" }
    [void]$sb.Append(@"
<!DOCTYPE html>
<html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Validação da migração · $(Esc $Tenant)</title>
<style>
:root{--bg:#f4f6f9;--card:#fff;--txt:#1d2733;--muted:#66717f;--line:#e2e7ed;
--ok:#18794e;--okbg:#e3f5ea;--at:#946200;--atbg:#fff3d1;--fa:#c42b2b;--fabg:#fde6e6;--pe:#0a6a96;--pebg:#e1f1fa;--in:#56606b;--inbg:#eceff3}
*{box-sizing:border-box}
body{margin:0;font-family:"Segoe UI",system-ui,-apple-system,sans-serif;background:var(--bg);color:var(--txt);font-size:14px;line-height:1.45}
header{background:#0e2233;color:#fff;padding:28px 40px 24px}
header h1{margin:0 0 6px;font-size:22px;font-weight:600}
header .sub{color:#b6c5d4;font-size:13px}
header .rota{margin-top:10px;font-size:15px}
header .rota b{font-weight:600}
.sim{display:inline-block;background:#8e24aa;color:#fff;padding:2px 10px;border-radius:12px;font-size:12px;margin-left:10px;vertical-align:middle}
main{max-width:1240px;margin:0 auto;padding:26px 40px 60px}
.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:12px;margin-bottom:8px}
.card{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:14px 16px}
.card .v{font-size:26px;font-weight:600;line-height:1.2}
.card .r{color:var(--muted);font-size:11px;text-transform:uppercase;letter-spacing:.05em;margin-top:2px}
.card.ok .v{color:var(--ok)} .card.at .v{color:var(--at)} .card.fa .v{color:var(--fa)} .card.pe .v{color:var(--pe)}
h2{font-size:16px;margin:30px 0 10px}
h3{font-size:14px;margin:20px 0 8px;display:flex;gap:10px;align-items:center}
h3 .pl{font-weight:400;color:var(--muted);font-size:13px}
table{width:100%;border-collapse:separate;border-spacing:0;background:var(--card);border:1px solid var(--line);border-radius:10px;overflow:hidden}
th{background:#f0f3f7;text-align:left;font-weight:600;font-size:11px;color:var(--muted);text-transform:uppercase;letter-spacing:.04em;padding:8px 10px;border-bottom:1px solid var(--line)}
td{padding:7px 10px;border-bottom:1px solid var(--line);vertical-align:top}
tr:last-child td{border-bottom:none}
td.it{font-weight:500;word-break:break-word}
td.det{color:var(--muted);font-size:12px;word-break:break-all}
.b{display:inline-block;padding:1px 9px;border-radius:10px;font-size:12px;font-weight:600;white-space:nowrap}
.b.ok{color:var(--ok);background:var(--okbg)} .b.at{color:var(--at);background:var(--atbg)} .b.fa{color:var(--fa);background:var(--fabg)}
.b.pe{color:var(--pe);background:var(--pebg)} .b.in{color:var(--in);background:var(--inbg)}
details.conta{background:var(--card);border:1px solid var(--line);border-radius:12px;margin:14px 0;padding:0 18px 16px}
details.conta>summary{cursor:pointer;list-style:none;padding:16px 0 6px;display:flex;flex-wrap:wrap;gap:10px;align-items:center}
details.conta>summary::-webkit-details-marker{display:none}
details.conta>summary .nome{font-size:16px;font-weight:600}
details.conta>summary .par{color:var(--muted);font-size:12px;width:100%}
.motivo{color:var(--fa);font-size:12px;margin:4px 0 0}
.nota{color:var(--muted);font-size:12px;margin:6px 0 0}
.leg{display:grid;grid-template-columns:110px 1fr;gap:6px 14px;background:var(--card);border:1px solid var(--line);border-radius:10px;padding:14px 16px}
.dicas li{margin:4px 0}
footer{color:var(--muted);font-size:12px;margin-top:34px;border-top:1px solid var(--line);padding-top:14px}
@media print{details.conta{break-inside:avoid} header{-webkit-print-color-adjust:exact;print-color-adjust:exact}}
</style></head><body>
<header>
<h1>Relatório de validação da migração $selo</h1>
<div class="sub">Quest On Demand Migration · gerado em $quando · duração $([int]$duracao.TotalMinutes) min $($duracao.Seconds) s</div>
<div class="rota"><b>$(Esc $Tenant)</b> &rarr; <b>$(Esc $TenantDestino)</b></div>
</header>
<main>
<div class="cards">
<div class="card"><div class="v">$($pares.Count)</div><div class="r">contas</div></div>
<div class="card ok"><div class="v">$prontas</div><div class="r">prontas para migrar</div></div>
<div class="card ok"><div class="v">$migradas</div><div class="r">migradas</div></div>
<div class="card ok"><div class="v">$($tot["OK"])</div><div class="r">conferências OK</div></div>
<div class="card at"><div class="v">$($tot["Atenção"])</div><div class="r">atenção</div></div>
<div class="card fa"><div class="v">$($tot["Falha"])</div><div class="r">falhas</div></div>
<div class="card pe"><div class="v">$($tot["Pendente"])</div><div class="r">pendentes</div></div>
</div>
<h2>Resumo por conta</h2>
<table><tr><th>Conta</th><th>Fase</th><th>Pronto para migrar</th>
"@)
    foreach ($c in $script:camadasVal) { [void]$sb.Append("<th>$(Esc $ROTULO_CAMADA[$c])</th>") }
    [void]$sb.Append("</tr>")
    foreach ($p in $pares) {
        $r = $res[$p.Nome]
        $cf = switch -Wildcard ($r.Fase) { "Migrado*" { "ok" } "Migração parcial" { "fa" } "Antes*" { "pe" } default { "in" } }
        $cp = switch ($r.Pronto) { "Sim" { "ok" } "Não" { "fa" } default { "in" } }
        [void]$sb.Append("<tr><td class=`"it`">$(Esc $p.Nome)</td><td><span class=`"b $cf`">$(Esc $r.Fase)</span></td><td><span class=`"b $cp`">$(Esc $r.Pronto)</span></td>")
        foreach ($c in $script:camadasVal) {
            $h = Contagem @($script:linhasVal | Where-Object { $_.Conta -eq $p.Nome -and $_.Camada -eq $ROTULO_CAMADA[$c] })
            $t = $h["OK"] + $h["Atenção"] + $h["Falha"] + $h["Pendente"]
            $cl = if ($h["Falha"]) { "fa" } elseif ($h["Atenção"]) { "at" } elseif ($h["Pendente"]) { "pe" } elseif ($h["OK"]) { "ok" } else { "in" }
            $tx = if ($t) { "{0}/{1}" -f $h["OK"], $t } else { "info" }
            [void]$sb.Append("<td><span class=`"b $cl`">$tx</span></td>")
        }
        [void]$sb.Append("</tr>")
    }
    [void]$sb.Append("</table>")

    [void]$sb.Append("<h2>Detalhes por conta</h2>")
    foreach ($p in $pares) {
        $r = $res[$p.Nome]
        $cf = switch -Wildcard ($r.Fase) { "Migrado*" { "ok" } "Migração parcial" { "fa" } "Antes*" { "pe" } default { "in" } }
        $abre = if ($pares.Count -le 5) { " open" } else { "" }
        [void]$sb.Append("<details class=`"conta`"$abre><summary><span class=`"nome`">$(Esc $p.Nome)</span><span class=`"b $cf`">$(Esc $r.Fase)</span>")
        if ($r.Pronto -ne "-") { [void]$sb.Append($(if ($r.Pronto -eq "Sim") { "<span class=`"b ok`">pronto para migrar</span>" } else { "<span class=`"b fa`">não está pronto para migrar</span>" })) }
        [void]$sb.Append("<span class=`"par`">$(Esc $p.Origem) &rarr; $(Esc $p.Destino)</span></summary>")
        if ($r.Motivo) { [void]$sb.Append("<p class=`"motivo`">Falta resolver: $(Esc $r.Motivo)</p>") }
        foreach ($g in (@($script:linhasVal | Where-Object { $_.Conta -eq $p.Nome }) | Group-Object Camada)) {
            $h = Contagem $g.Group
            [void]$sb.Append("<h3>$(Esc $g.Name) <span class=`"pl`">$(Esc (Placar $h))</span></h3>")
            [void]$sb.Append("<table><tr><th style=`"width:96px`">Situação</th><th>Item</th><th>Origem</th><th>Destino</th><th>Observação</th></tr>")
            $ordenadas = @($g.Group | Sort-Object @{ Expression = { [array]::IndexOf($NIVEIS, $_.Nivel) } }, Ordem)
            foreach ($l in ($ordenadas | Select-Object -First 300)) {
                $det = if ($l.Detalhe) { "<div class=`"det`">$(Esc $l.Detalhe)</div>" } else { "" }
                [void]$sb.Append("<tr><td><span class=`"b $(Classe $l.Nivel)`">$(Esc $l.Nivel)</span></td><td class=`"it`">$(Esc $l.Item)</td><td>$(Esc $l.Origem)</td><td>$(Esc $l.Destino)</td><td>$(Esc $l.Situacao)$det</td></tr>")
            }
            [void]$sb.Append("</table>")
            if ($ordenadas.Count -gt 300) { [void]$sb.Append("<p class=`"nota`">Mostrando 300 de $($ordenadas.Count) linhas. A lista completa está no CSV.</p>") }
        }
        [void]$sb.Append("</details>")
    }

    [void]$sb.Append("<h2>Como ler este relatório</h2><div class=`"leg`">")
    [void]$sb.Append("<span><span class=`"b ok`">OK</span></span><span>conferido e igual nos dois lados.</span>")
    [void]$sb.Append("<span><span class=`"b at`">Atenção</span></span><span>chegou, mas com diferença que vale olhar (data, pasta, permissão, arquivo do Office).</span>")
    [void]$sb.Append("<span><span class=`"b fa`">Falha</span></span><span>não chegou, chegou diferente ou falta um pré-requisito.</span>")
    [void]$sb.Append("<span><span class=`"b pe`">Pendente</span></span><span>a conta ainda não foi migrada; é o que precisa chegar.</span>")
    [void]$sb.Append("<span><span class=`"b in`">Info</span></span><span>informação para contexto, não entra na contagem.</span></div>")
    [void]$sb.Append("<ul class=`"dicas`">")
    [void]$sb.Append("<li><b>Itens na caixa</b> inclui itens de sistema que cada tenant cria por conta própria; a prova da migração está nas pastas, nos itens do kit e na amostra.</li>")
    [void]$sb.Append("<li><b>Pastas</b> são comparadas pelo tipo (Inbox, Calendar...) e não pelo nome, porque o nome muda com o idioma da caixa.</li>")
    [void]$sb.Append("<li><b>Amostra</b> procura no destino os e-mails mais recentes da origem pelo Message-ID, o identificador que o e-mail carrega desde o envio. Se não achar, tenta por data e assunto.</li>")
    [void]$sb.Append("<li><b>OneDrive</b> compara o hash (quickXorHash) de cada arquivo. Arquivos do Office podem ter hash diferente porque o SharePoint grava metadados dentro do arquivo; nesses casos abra e confira.</li>")
    [void]$sb.Append("<li><b>X500</b>: o destino precisa do LegacyExchangeDN da origem como endereço X500 para que respostas a e-mails e reuniões antigas não voltem com NDR. O kit também procura o endereço antigo no diretório do destino, a mesma busca que o Exchange faz na entrega: tem que achar só esta caixa.</li>")
    [void]$sb.Append("</ul><h2>Camadas conferidas</h2><ul class=`"dicas`">")
    foreach ($c in $script:camadasVal) { [void]$sb.Append("<li><b>$(Esc $ROTULO_CAMADA[$c])</b>: $(Esc $DESC_CAMADAS[$c])</li>") }
    [void]$sb.Append("</ul>")
    [void]$sb.Append("<footer>Gerado pelo ODM Lab Toolkit (kit de validação) · somente leitura, nada foi alterado nas contas · detalhes completos em $(Esc (Split-Path $arqCsv -Leaf))</footer>")
    [void]$sb.Append("</main></body></html>")
    [IO.File]::WriteAllText($arquivo, $sb.ToString(), (New-Object System.Text.UTF8Encoding($true)))
}

# ---------------------------------------------------------------- fluxo
function Invoke-Validacao {
    $T = 5
    $inicioVal = Get-Date
    $script:linhasVal = New-Object System.Collections.Generic.List[object]
    $script:ordemVal = 0
    $script:appsVal = @()

    # ---- 1. contas e camadas
    Etapa 1 "Contas e camadas" $T
    if (-not $TenantDestino) { $TenantDestino = Pergunta "Tenant de DESTINO (ex.: fabrikam.onmicrosoft.com):" }
    $vistos = @{}; $pares = @()
    foreach ($x in @(Escolher-Pares)) { if ($x -and $x.Origem -and -not $vistos.ContainsKey($x.Origem.ToLower())) { $vistos[$x.Origem.ToLower()] = $true; $pares += $x } }
    if (-not $pares.Count) { Encerrar "Nenhuma conta escolhida." }
    foreach ($g in @($pares | Group-Object Nome | Where-Object { $_.Count -gt 1 })) { foreach ($x in $g.Group) { $x.Nome = $x.Origem.ToLower() } }
    foreach ($p in $pares) { Ok ("{0}  ->  {1}" -f $p.Origem, $p.Destino) }
    $script:camadasVal = @(Escolher-Camadas)
    if (-not $script:camadasVal.Count) { Encerrar "Nenhuma camada escolhida." }
    $logins = 0
    if (@($script:camadasVal | Where-Object { $_ -in "Conta", "Itens", "Amostra", "OneDrive" }).Count) { $logins += 2 }
    if (@($script:camadasVal | Where-Object { $_ -in "Caixa", "Pastas" }).Count) { $logins += 2 }
    Write-Host ""
    Campo "Camadas" (($script:camadasVal | ForEach-Object { $ROTULO_CAMADA[$_] }) -join ", ")
    Campo "Logins"  ("{0}, sempre com o admin de cada tenant" -f $logins)
    if ("Amostra" -in $script:camadasVal) { Campo "Amostra" ("{0} e-mails mais recentes por conta" -f $Amostra) }
    Info "a validação só lê. Nada é alterado nas caixas nem nos OneDrives."
    if (-not $Simular -and (Pergunta "Começar? (S/N):") -notmatch "^[sS]") { Encerrar "Cancelado." }

    $script:dados = @{}
    foreach ($p in $pares) { $script:dados[$p.Nome] = @{ Origem = @{}; Destino = @{} } }

    # ---- 2 e 3. leitura
    Etapa 2 "Ler a origem" $T
    Ler-Lado "Origem" $Tenant $pares $script:camadasVal
    Etapa 3 "Ler o destino" $T
    Ler-Lado "Destino" $TenantDestino $pares $script:camadasVal

    # ---- 4. comparação
    Etapa 4 "Comparar" $T
    $res = @{}
    foreach ($p in $pares) {
        Comparar $p
        $res[$p.Nome] = Fase $p.Nome
        Mostrar-Conta $p $res[$p.Nome]
    }

    # ---- 5. resultado
    Etapa 5 "Resultado" $T
    Mostrar-Placar $pares $res
    $tot = Contagem $script:linhasVal
    $fases = @($res.Values | ForEach-Object { $_.Fase })
    Write-Host ""
    Write-Host ("   {0} OK · {1} atenção · {2} falha(s) · {3} pendente(s) · {4} informativas" -f $tot["OK"], $tot["Atenção"], $tot["Falha"], $tot["Pendente"], $tot["Info"]) -ForegroundColor (Cor-Placar $tot)
    Write-Host ""
    if ($fases -contains "Antes da migração") { Info "Antes da migração: todas as contas precisam estar 'Pronto: Sim'. Os pendentes são o que tem que chegar." }
    if (@($res.Values | Where-Object { $_.Pronto -eq "Não" }).Count) { Aviso "Há contas sem pré-requisito. Resolva antes de migrar (veja 'Falta resolver' no relatório)." }
    if ($fases -contains "Migração parcial") { Info "Migração parcial: se a migração ainda roda ou falta o incremental, valide de novo no fim." }
    if (@($fases | Where-Object { $_ -like "Migrado*" }).Count) { Info "Migrado: guarde o relatório HTML como evidência da migração." }

    $c = Get-Date -Format "yyyyMMdd-HHmmss"
    $nomeBase = if ($Simular) { "validacao-SIMULACAO-$c" } else { "validacao-{0}-{1}" -f $Tenant.Split(".")[0], $c }
    $arqCsv  = Join-Path $pastaBase "$nomeBase.csv"
    $arqHtml = Join-Path $pastaBase "$nomeBase.html"
    $script:linhasVal | Select-Object Conta, Camada, Item, Origem, Destino, Nivel, Situacao, Detalhe |
        Export-Csv $arqCsv -NoTypeInformation -Encoding UTF8 -UseCulture
    Gerar-Html $pares $res $arqHtml $arqCsv ((Get-Date) - $inicioVal)

    Write-Host ""
    Linha "═" "DarkCyan"
    if ($Simular) { Write-Host "   SIMULAÇÃO CONCLUÍDA: relatório de exemplo, nada foi lido nem alterado" -ForegroundColor Magenta }
    else          { Write-Host "   VALIDAÇÃO CONCLUÍDA" -ForegroundColor Green }
    Campo "Relatório"  $arqHtml
    Campo "Detalhes"   $arqCsv
    Campo "Log"        $arqLog
    Campo "Duração"    ("{0:mm\:ss}" -f ((Get-Date) - $inicioVal))
    Linha "═" "DarkCyan"
    try { Start-Process $arqHtml } catch { }
}

# =============================================================== início
$pastaBase = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$carimbo   = Get-Date -Format "yyyyMMdd-HHmmss"
$simParam = [bool]$Simular
$primeira = $true
$sair     = $false

do {
$app = $null
$script:appsVal = @()
if (-not $primeira) { $Modo = $null; $Simular = $simParam }
$primeira = $false

try {
    Banner

    if (-not $Modo) {
        Write-Host ""
        Write-Host $(if ($Simular) { "   O que você quer simular?" } else { "   O que você quer fazer?" }) -ForegroundColor White
        Write-Host ""
        Write-Host "     [1]  Kit completo   " -ForegroundColor Cyan -NoNewline; Write-Host "e-mails, pasta, anexo, reunião, contato e OneDrive" -ForegroundColor Gray
        Write-Host "     [2]  Só OneDrive    " -ForegroundColor Cyan -NoNewline; Write-Host "quando os e-mails já foram criados antes" -ForegroundColor Gray
        if (-not $Simular) { Write-Host "     [3]  Simular        " -ForegroundColor Magenta -NoNewline; Write-Host "mostra tudo o que seria feito, sem login e sem mudar nada" -ForegroundColor Gray }
        Write-Host "     [4]  Validar        " -ForegroundColor Cyan -NoNewline; Write-Host "confere a migração em 6 camadas e gera relatório HTML" -ForegroundColor Gray
        Write-Host "     [0]  Voltar ao toolkit" -ForegroundColor Cyan
        $opKit = Pergunta "Opção:"
        while ($opKit -notin @("1", "2", "3", "4", "0")) {
            Aviso "opção inválida. Escolha 1, 2, 3, 4 ou 0."
            $opKit = Pergunta "Opção:"
        }
        switch ($opKit) {
            "1"     { $Modo = "Completo" }
            "2"     { $Modo = "SoOneDrive" }
            "3"     { $Modo = "Completo"; $Simular = $true; Banner }
            "4"     { $Modo = "Validar" }
            default { $sair = $true; Encerrar "Voltando ao toolkit." }
        }
    }
    if ($Simular -and ($Tenant -like "*__*" -or -not $Tenant)) { $Tenant = "contoso.onmicrosoft.com" }
    if ($Simular -and $TenantDestino -like "*__*") { $TenantDestino = "fabrikam.onmicrosoft.com" }
    if ($Tenant -like "*__*" -or -not $Tenant) {
        $Tenant = Pergunta "Tenant de ORIGEM (ex.: contoso.onmicrosoft.com):"
    }
    if ($TenantDestino -like "*__*") {
        $TenantDestino = Pergunta "Tenant de DESTINO (Enter para pular o OneDrive do destino):"
    }

    $modulos = if ($Modo -eq "Validar") { "Microsoft.Graph.Authentication", "ExchangeOnlineManagement" } else { "Microsoft.Graph.Authentication", "Microsoft.Online.SharePoint.PowerShell" }
    foreach ($m in $modulos) {
        if ($Simular) { break }
        if ($m -like "*SharePoint*" -and $SemProvisionar) { continue }
        if (-not (Get-Module -ListAvailable $m)) {
            Info "instalando o módulo $m (só na primeira vez)..."
            Install-Module $m -Scope CurrentUser -Force -AllowClobber
        }
    }
    if (-not $Simular) { Import-Module Microsoft.Graph.Authentication }
    if (-not $Simular -and $Modo -eq "Validar") { Import-Module ExchangeOnlineManagement }

    if ($Modo -eq "Validar") { Invoke-Validacao } else {

    # ----------------------------------------------------------- 1
    Etapa 1 "Conectar e confirmar o tenant"
    if ($Simular) {
        Sim "abriria o login de admin do $Tenant"
        $nomeOrg = "Contoso (simulação)"; $dominioInicial = $Tenant; $conta = "admin@$Tenant"
    } else {
        Info "abrindo o login. Use a conta de ADMIN do tenant de origem (clique em 'Usar outra conta' se precisar)."
        Tentar-Login "Microsoft Graph" { Connect-MgGraph -TenantId $Tenant -NoWelcome -ErrorAction Stop -Scopes `
            "Application.ReadWrite.All", "AppRoleAssignment.ReadWrite.All", "User.Read.All", "Organization.Read.All" }
        $org = (Graph GET "v1.0/organization?`$select=displayName,verifiedDomains").value[0]
        $nomeOrg = $org.displayName
        $dominioInicial = ($org.verifiedDomains | Where-Object { $_.isInitial }).name
        $conta = (Get-MgContext).Account
    }
    Write-Host ""
    Campo "Organização"  $nomeOrg
    Campo "Tenant"       $dominioInicial
    Campo "Conta"        $conta
    Campo "Modo"         $(if ($Modo -eq "Completo") { "Kit completo" } else { "Só OneDrive" })
    if ($TenantDestino) { Campo "Destino" $TenantDestino }
    if ((Pergunta "É esse o tenant certo? (S/N):") -notmatch "^[sS]") { Encerrar "Cancelado antes de qualquer mudança." }

    # ----------------------------------------------------------- 2
    Etapa 2 "Escolher as contas de teste"
    if ($CsvUsuarios) {
        $nomes = (Import-Csv $CsvUsuarios) | ForEach-Object { if ($_.UPN) { $_.UPN } else { $_.Usuario } }
    } elseif ($Usuarios) {
        $nomes = $Usuarios
    } else {
        if ($Simular) {
            $lista = 1..6 | ForEach-Object { [pscustomobject]@{
                Nome = "Usuário Exemplo $_"; UPN = "exemplo$_@$Tenant"; Licenciado = $(if ($_ -le 4) { "Sim" } else { "Não" }) } }
        } else {
            Info "carregando os usuários do tenant..."
            $lista = Todos "v1.0/users?`$select=displayName,userPrincipalName,assignedLicenses&`$top=999" |
                ForEach-Object { [pscustomobject]@{
                    Nome       = $_.displayName
                    UPN        = $_.userPrincipalName
                    Licenciado = $(if ($_.assignedLicenses.Count -gt 0) { "Sim" } else { "Não" })
                } } | Sort-Object Nome
        }
        Info "uma janela com a lista vai abrir. Selecione as contas (Ctrl + clique) e clique em OK."
        $nomes = ($lista | Out-GridView -Title "Kit de validação: escolha as contas de teste e clique em OK" -OutputMode Multiple).UPN
    }
    $upns = @($nomes | Where-Object { $_ } | ForEach-Object { if ($_ -like "*@*") { $_ } else { "$_@$Tenant" } })
    if (-not $upns) { Encerrar "Nenhuma conta escolhida. Nada foi feito." }
    $upns | ForEach-Object { Ok $_ }
    if ((Pergunta ("Criar o kit nessas {0} conta(s)? (S/N):" -f $upns.Count)) -notmatch "^[sS]") {
        Encerrar "Cancelado antes de qualquer mudança."
    }

    # ----------------------------------------------------------- 3
    Etapa 3 "Preparar o acesso (app temporário)"
    $perms = "Mail.ReadWrite", "Calendars.ReadWrite", "Contacts.ReadWrite", "Files.ReadWrite.All", "Application.ReadWrite.OwnedBy"
    if ($Simular) {
        Sim "criaria o app 'Kit-Validacao-ODM (temporario)' com segredo válido por 2 horas"
        Sim ("daria a ele: " + ($perms -join ", "))
    } else {
    Limpar-AppsEsquecidos
    $graphSp = Graph GET "v1.0/servicePrincipals(appId='00000003-0000-0000-c000-000000000000')"
    $roles   = $graphSp.appRoles | Where-Object { $_.value -in $perms -and $_.allowedMemberTypes -contains "Application" }
    $app = Graph POST "v1.0/applications" @{
        displayName            = "Kit-Validacao-ODM (temporario, apagar se encontrar)"
        requiredResourceAccess = @(@{ resourceAppId = $graphSp.appId; resourceAccess = @($roles | ForEach-Object { @{ id = $_.id; type = "Role" } }) })
    }
    $sp = Graph POST "v1.0/servicePrincipals" @{ appId = $app.appId }
    foreach ($r in $roles) {
        Graph POST "v1.0/servicePrincipals/$($sp.id)/appRoleAssignments" @{ principalId = $sp.id; resourceId = $graphSp.id; appRoleId = $r.id } | Out-Null
    }
    # o próprio app vira dono do registro, para conseguir se apagar no final
    Graph POST "v1.0/applications/$($app.id)/owners/`$ref" @{ "@odata.id" = "https://graph.microsoft.com/v1.0/directoryObjects/$($sp.id)" } | Out-Null
    $segredo = Graph POST "v1.0/applications/$($app.id)/addPassword" @{
        passwordCredential = @{ displayName = "kit"; endDateTime = (Get-Date).ToUniversalTime().AddHours(2).ToString("o") }
    }
    $criadoEm = Get-Date
    Disconnect-MgGraph | Out-Null
    Ok "app criado, com segredo válido por 2 horas"
    Info ("permissões: " + ($perms -join ", "))
    }

    # ----------------------------------------------------------- 4
    Etapa 4 "Pedir os OneDrives (origem e destino)"
    if ($SemProvisionar) {
        Info "pulado (-SemProvisionar)"
    } elseif ($Simular) {
        foreach ($t in @($Tenant, $TenantDestino) | Where-Object { $_ }) { Sim "pediria os OneDrives das contas escolhidas no $t (login de admin do SharePoint)" }
    } else {
        Import-Module Microsoft.Online.SharePoint.PowerShell -DisableNameChecking
        $prefixos = $upns | ForEach-Object { $_.Split("@")[0] }
        foreach ($t in @($Tenant, $TenantDestino) | Where-Object { $_ }) {
            Info "login de ADMIN do SharePoint de $t"
            Connect-SPOService -Url ("https://{0}-admin.sharepoint.com" -f $t.Split(".")[0])
            Request-SPOPersonalSite -UserEmails ($prefixos | ForEach-Object { "$_@$t" }) -NoWait
            Disconnect-SPOService
            Ok "pedido feito no $t"
        }
    }

    # ----------------------------------------------------------- 5
    Etapa 5 "Criar o conteúdo"
    if (-not $Simular) {
        $falta = 60 - [int]((Get-Date) - $criadoEm).TotalSeconds
        if ($falta -gt 0) { Info "esperando $falta s para as permissões do app valerem..."; Start-Sleep -Seconds $falta }
        $cred = New-Object System.Management.Automation.PSCredential($app.appId, (ConvertTo-SecureString $segredo.secretText -AsPlainText -Force))
        Connect-MgGraph -TenantId $Tenant -ClientSecretCredential $cred -NoWelcome
    }

    $fuso     = "E. South America Standard Time"
    $anexoB64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("Anexo de teste do kit de validacao. Se este texto chegou inteiro, o anexo migrou."))
    $manifesto = @()
    $n = 0

    foreach ($upn in $upns) {
        $n++
        Write-Progress -Activity "Criando o kit" -Status "$upn ($n de $($upns.Count))" -PercentComplete ((($n - 1) / $upns.Count) * 100)
        Write-Host ""
        Write-Host "   > $upn" -ForegroundColor White
        $item = [ordered]@{ Usuario = $upn; Emails = 0; Anexo = $false; Pasta = $false; Reuniao = $false; Contato = $false; OneDrive = 0; Observacao = "" }

        if ($Simular) {
            if ($Modo -eq "Completo") {
                Sim ("criaria {0} e-mails na Caixa de Entrada, um com anexo" -f ($QtdEmails + 1)); Start-Sleep -Milliseconds 250
                Sim "criaria a pasta Projeto Nexus com 1 e-mail";                                   Start-Sleep -Milliseconds 250
                Sim ("criaria uma reunião em {0:dd/MM} às 10:00" -f (Get-Date).Date.AddDays(7));      Start-Sleep -Milliseconds 250
                Sim "criaria um contato pessoal";                                                     Start-Sleep -Milliseconds 250
                $item.Emails = $QtdEmails + 2; $item.Anexo = $true; $item.Pasta = $true; $item.Reuniao = $true; $item.Contato = $true
            }
            Sim "gravaria 2 arquivos no OneDrive (raiz e pasta Projeto Nexus)"; Start-Sleep -Milliseconds 250
            $item.OneDrive = 2
            $manifesto += [pscustomobject]$item
            continue
        }

        if ($Modo -eq "Completo") {
            try { Graph GET "v1.0/users/$upn/mailFolders/inbox?`$select=id" | Out-Null }
            catch {
                $item.Observacao = "sem caixa de e-mail (sem licença ou licença recente)"
                Aviso $item.Observacao
                $manifesto += [pscustomobject]$item
                continue
            }

            function Novo-Email($pasta, $assunto, $texto, [switch]$ComAnexo) {
                $m = @{
                    subject      = $assunto
                    body         = @{ contentType = "Text"; content = $texto }
                    from         = @{ emailAddress = @{ address = "kit.validacao@$Tenant"; name = "Kit de validacao" } }
                    toRecipients = @(@{ emailAddress = @{ address = $upn } })
                    # PR_MESSAGE_FLAGS = 1: item recebido e lido (sem isso o Outlook trata como rascunho)
                    singleValueExtendedProperties = @(@{ id = "Integer 0x0E07"; value = "1" })
                }
                if ($ComAnexo) { $m.attachments = @(@{ "@odata.type" = "#microsoft.graph.fileAttachment"; name = "anexo-teste.txt"; contentBytes = $anexoB64 }) }
                Graph POST "v1.0/users/$upn/mailFolders/$pasta/messages" $m | Out-Null
            }

            1..$QtdEmails | ForEach-Object { Novo-Email "inbox" ("Teste migracao {0:D2}" -f $_) "E-mail $_ de $QtdEmails do kit de validacao."; $item.Emails++ }
            Novo-Email "inbox" "Teste migracao - com anexo" "Este e-mail tem um anexo de texto." -ComAnexo
            $item.Emails++; $item.Anexo = $true
            Ok ("{0} e-mails na Caixa de Entrada, um com anexo" -f $item.Emails)

            $pasta = @((Graph GET "v1.0/users/$upn/mailFolders?`$top=100").value | Where-Object { $_.displayName -eq "Projeto Nexus" })[0]
            if (-not $pasta) { $pasta = Graph POST "v1.0/users/$upn/mailFolders" @{ displayName = "Projeto Nexus" } }
            Novo-Email $pasta.id "Teste migracao - dentro da pasta" "Este e-mail fica na pasta Projeto Nexus."
            $item.Emails++; $item.Pasta = $true
            Ok "pasta Projeto Nexus com 1 e-mail"

            $inicio = (Get-Date).Date.AddDays(7).AddHours(10)
            Graph POST "v1.0/users/$upn/events" @{
                subject = "Reuniao de validacao da migracao"
                body    = @{ contentType = "Text"; content = "Evento do kit de validacao." }
                start   = @{ dateTime = $inicio.ToString("yyyy-MM-ddTHH:mm:ss"); timeZone = $fuso }
                end     = @{ dateTime = $inicio.AddHours(1).ToString("yyyy-MM-ddTHH:mm:ss"); timeZone = $fuso }
            } | Out-Null
            $item.Reuniao = $true
            Ok ("reunião em {0:dd/MM} às 10:00" -f $inicio)

            Graph POST "v1.0/users/$upn/contacts" @{
                givenName = "Contato"; surname = "Validacao"; companyName = "Fornecedor Teste"
                emailAddresses = @(@{ address = "contato.validacao@exemplo.com"; name = "Contato Validacao" })
            } | Out-Null
            $item.Contato = $true
            Ok "contato pessoal"
        }

        # OneDrive
        $limite = (Get-Date).AddMinutes($EsperaOneDriveMin); $pronto = $false
        while (-not $pronto -and (Get-Date) -lt $limite) {
            try { Graph GET "v1.0/users/$upn/drive?`$select=id" -Tentativas 1 | Out-Null; $pronto = $true }
            catch { Info "OneDrive ainda sendo criado, nova tentativa em 1 min..."; Start-Sleep -Seconds 60 }
        }
        if ($pronto) {
            try {
                Graph PUT "v1.0/users/$upn/drive/root:/Kit-Validacao.txt:/content" "Arquivo na raiz do OneDrive." "text/plain" | Out-Null
                $item.OneDrive++
                Graph PUT "v1.0/users/$upn/drive/root:/Projeto%20Nexus/Planilha.csv:/content" "Item;Quantidade`nTeste;1" "text/plain" | Out-Null
                $item.OneDrive++
                Ok "2 arquivos no OneDrive (raiz e pasta Projeto Nexus)"
            } catch { $item.Observacao = "erro no OneDrive: $($_.Exception.Message)"; Falha $item.Observacao }
        } else {
            $item.Observacao = "OneDrive não ficou pronto em $EsperaOneDriveMin min. Rode de novo com -Modo SoOneDrive -SemProvisionar."
            Aviso $item.Observacao
        }
        $manifesto += [pscustomobject]$item
    }
    Write-Progress -Activity "Criando o kit" -Completed

    # ----------------------------------------------------------- 6
    Etapa 6 "Resumo e limpeza"
    $sufixo  = if ($Modo -eq "SoOneDrive") { "-onedrive" } else { "" }
    $arqCsv  = Join-Path $pastaBase ("kit-validacao-{0}{1}-{2}.csv" -f $Tenant.Split(".")[0], $sufixo, $carimbo)
    if ($Simular) { $arqCsv = "(não gerado na simulação)" } else { $manifesto | Export-Csv $arqCsv -NoTypeInformation -Encoding UTF8 }

    Write-Host ""
    Write-Host ("   {0,-46} {1,7} {2,8} {3,8} {4,8}" -f "Conta", "E-mails", "Reunião", "Contato", "OneDrive") -ForegroundColor DarkGray
    foreach ($i in $manifesto) {
        $cor = if ($i.Observacao) { "Yellow" } else { "Green" }
        $sn  = { param($v) if ($v) { "sim" } else { "-" } }
        Write-Host ("   {0,-46} {1,7} {2,8} {3,8} {4,8}" -f $i.Usuario, $i.Emails, (& $sn $i.Reuniao), (& $sn $i.Contato), $i.OneDrive) -ForegroundColor $cor
        if ($i.Observacao) { Write-Host "      $($i.Observacao)" -ForegroundColor Yellow }
    }

    if ($Simular) { Write-Host ""; Sim "apagaria o app temporário" } else {
    try {
        Graph DELETE "v1.0/applications/$($app.id)" -Tentativas 2 | Out-Null
        $app = $null
        Write-Host ""
        Ok "app temporário apagado"
    } catch { Aviso "o app não conseguiu se apagar sozinho; vou pedir login de admin" }
    Disconnect-MgGraph | Out-Null

    if ($app) {
        Connect-MgGraph -TenantId $Tenant -Scopes "Application.ReadWrite.All" -NoWelcome
        Graph DELETE "v1.0/applications/$($app.id)" | Out-Null
        Disconnect-MgGraph | Out-Null
        $app = $null
        Ok "app temporário apagado"
    }
    }

    Write-Host ""
    Linha "═" "DarkCyan"
    if ($Simular) { Write-Host "   SIMULAÇÃO CONCLUÍDA: nada foi alterado" -ForegroundColor Magenta }
    else          { Write-Host "   PRONTO" -ForegroundColor Green }
    Campo "Manifesto" $arqCsv
    Campo "Log"       $arqLog
    Linha "═" "DarkCyan"
    }
}
catch {
    if ($_.Exception.Message -ne "ENCERRADO") {
        Write-Host ""
        Falha "erro: $($_.Exception.Message)"
        Info "detalhes completos no log: $arqLog"
    }
    if ($app) {
        Aviso "o app temporário '$($app.displayName)' pode ter ficado no tenant."
        Aviso "Apague em Entra ID > App registrations > All applications."
    }
    foreach ($a in @($script:appsVal | Where-Object { $_ })) {
        Aviso "o app de leitura '$($a.Nome)' pode ter ficado no tenant $($a.Tenant)."
        Info "a próxima execução encontra e oferece apagar; ou apague em Entra ID > App registrations > All applications."
    }
}
finally {
    if (-not $Simular) {
        try { Disconnect-MgGraph -ErrorAction SilentlyContinue | Out-Null } catch { }
        if ($Modo -eq "Validar") { try { Disconnect-ExchangeOnline -Confirm:$false -ErrorAction SilentlyContinue | Out-Null } catch { } }
    }
}

if ($sair) { break }
Write-Host ""
Write-Host "   [M] " -ForegroundColor Cyan -NoNewline; Write-Host "Voltar ao menu     " -ForegroundColor Gray -NoNewline
Write-Host "[Enter] " -ForegroundColor Cyan -NoNewline; Write-Host "Voltar ao toolkit" -ForegroundColor Gray
$resposta = Pergunta "Opção:"
} while ($resposta -match "^[mM]")
}


# ================================================================== menu
$acoes = [ordered]@{
    "1"  = @{ Secao = "DIAGNÓSTICO";        Rotulo = "Diagnóstico do tenant";       Desc = "licenças, usuários, admins, sync do AD e apps da Quest";   Acao = { Invoke-Diagnostico } }
    "2"  = @{ Secao = "POWER PLATFORM";     Rotulo = "Preparar";                    Desc = "service principal, conta de serviço, licença e roles";     Acao = { Invoke-PPPreparar } }
    "3"  = @{ Secao = "POWER PLATFORM";     Rotulo = "Consentimentos opcionais";    Desc = "remediação (origem) e usuários no Dataverse (destino)";    Acao = { Invoke-PPConsents } }
    "4"  = @{ Secao = "POWER PLATFORM";     Rotulo = "Verificar";                   Desc = "tudo o que o ODM precisa, com resumo final (só leitura)";  Acao = { Invoke-PPVerificar } }
    "5"  = @{ Secao = "POWER PLATFORM";     Rotulo = "Ambientes";                   Desc = "tipo, Dataverse e alertas para a migração";                Acao = { Invoke-PPAmbientes } }
    "6"  = @{ Secao = "POWER PLATFORM";     Rotulo = "Diagnóstico BAP";             Desc = "metadados de um ambiente na BAP, com JSON (só leitura)";   Acao = { Invoke-PPDiagnosticoBAP } }
    "7"  = @{ Secao = "POPULAR O LAB";      Rotulo = "Usuários de teste";           Desc = "criar e remover em lote (cloud-only)";                     Acao = { Invoke-Usuarios } }
    "8"  = @{ Secao = "POPULAR O LAB";      Rotulo = "Grupos e Teams do piloto";    Desc = "Team (canais padrão e privado), grupo M365 e SG";        Acao = { Invoke-GruposTeams } }
    "12" = @{ Secao = "POPULAR O LAB";      Rotulo = "Objetos do Exchange";         Desc = "lista, grupo com e-mail, contato, compartilhada e sala";   Acao = { Invoke-ObjetosExchange } }
    "9"  = @{ Secao = "SENHAS";             Rotulo = "Nuvem";                       Desc = "todas as contas de nuvem, com alerta nas críticas";        Acao = { Invoke-SenhasNuvem } }
    "10" = @{ Secao = "SENHAS";             Rotulo = "AD local";                    Desc = "rodar no controlador de domínio";                          Acao = { Invoke-SenhasAD } }
    "11" = @{ Secao = "VALIDAR A MIGRAÇÃO"; Rotulo = "Kit de validação";            Desc = "conteúdo conhecido, OneDrive e relatório HTML";            Acao = { Invoke-KitValidacao -Tenant $script:Origem -TenantDestino $script:Destino -Simular:$script:Simular } }
    "13" = @{ Secao = "LAB (VMWARE)";       Rotulo = "VMs do lab";                  Desc = "ligar, reiniciar e desligar na ordem certa";               Acao = { Invoke-VMs } }
    "14" = @{ Secao = "AD PELO HOST";       Rotulo = "Grupos de teste no AD";       Desc = "cria e lista grupos LAB-* no DC, de dentro da VM";        Acao = { Invoke-GruposAD } }
    "15" = @{ Secao = "AD PELO HOST";       Rotulo = "Sincronizar Entra Connect";   Desc = "ciclo Delta nos SRV-ADC e resultado dos conectores";      Acao = { Invoke-SincronizarADC } }
}

function Mostrar-Menu {
    Clear-Host
    try { $Host.UI.RawUI.WindowTitle = "ODM Lab Toolkit" } catch { }
    Write-Host ""
    Linha "=" "DarkCyan"
    Write-Host "   ODM LAB TOOLKIT  ·  Quest On Demand Migration M365" -ForegroundColor White
    Write-Host "   Preparar, popular, diagnosticar e validar o laboratório tenant-to-tenant" -ForegroundColor Gray
    Linha "=" "DarkCyan"
    Campo "Origem" $script:Origem
    Campo "Destino" $script:Destino
    Campo "Power Platform" ("{0}  (conta delegada do ODM, só para Power Platform)" -f $script:ContaServico)
    if ($script:Simular) { Campo "Modo" "SIMULAÇÃO (lê o tenant, não altera nada)" "Magenta" }
    else { Campo "Modo" "normal (altera o tenant, sempre com confirmação)" "Green" }
    $secao = ""
    foreach ($k in $acoes.Keys) {
        $a = $acoes[$k]
        if ($a.Secao -ne $secao) {
            $secao = $a.Secao
            Write-Host ""
            Write-Host "   $secao" -ForegroundColor DarkCyan
        }
        Write-Host ("     {0,-5} {1,-27}" -f "[$k]", $a.Rotulo) -ForegroundColor Cyan -NoNewline
        Write-Host $a.Desc -ForegroundColor Gray
    }
    Write-Host ""
    Write-Host "     [S]  " -ForegroundColor Magenta -NoNewline; Write-Host "Ligar ou desligar a simulação    " -ForegroundColor Gray -NoNewline
    Write-Host "[T]  " -ForegroundColor Cyan -NoNewline; Write-Host "Trocar tenants    " -ForegroundColor Gray -NoNewline
    Write-Host "[0]  " -ForegroundColor Cyan -NoNewline; Write-Host "Sair" -ForegroundColor Gray
}

# ================================================================== execução
$pastaLog = Join-Path $script:Raiz "logs"
New-Item -ItemType Directory -Path $pastaLog -Force | Out-Null
$arqLog = Join-Path $pastaLog ("toolkit-{0}.log" -f (Get-Date -Format "yyyyMMdd-HHmmss"))
Start-Transcript -Path $arqLog | Out-Null

# tenants: pergunta na primeira execução se não vierem por parâmetro
if ($script:Origem -like "*__*") {
    $script:Origem = if ($script:Simular) { "contoso.onmicrosoft.com" } else { Pergunta "Tenant de ORIGEM (ex.: contoso.onmicrosoft.com):" }
}
if ($script:Destino -like "*__*") {
    $script:Destino = if ($script:Simular) { "fabrikam.onmicrosoft.com" } else { Pergunta "Tenant de DESTINO (ex.: fabrikam.onmicrosoft.com):" }
}

$sair = $false
while (-not $sair) {
    Mostrar-Menu
    $op = Pergunta "Opção:"
    switch -Regex ($op) {
        '^[sS]$' { $script:Simular = -not $script:Simular; continue }
        '^[tT]$' {
            $o = Pergunta "Tenant de ORIGEM (Enter = $($script:Origem)):"
            if ($o) { $script:Origem = $o }
            $d = Pergunta "Tenant de DESTINO (Enter = $($script:Destino)):"
            if ($d) { $script:Destino = $d }
            continue
        }
        '^0$' { $sair = $true; continue }
        '^$' { continue }
        default {
            if (-not $acoes.Contains($op)) { continue }
            $repetir = $true
            while ($repetir) {
                try {
                    & $acoes[$op].Acao
                } catch [System.OperationCanceledException] {
                    Write-Host ""
                    Aviso $_.Exception.Message
                } catch {
                    Write-Host ""
                    Falha "erro: $($_.Exception.Message)"
                    Info "detalhes no log: $arqLog"
                } finally {
                    Desconectar
                }
                Write-Host ""
                Write-Host "   [R] " -ForegroundColor Cyan -NoNewline; Write-Host ("Repetir: {0}     " -f $acoes[$op].Rotulo) -ForegroundColor Gray -NoNewline
                Write-Host "[Enter] " -ForegroundColor Cyan -NoNewline; Write-Host "Voltar ao menu" -ForegroundColor Gray
                $repetir = ((Pergunta "Opção:") -match '^[rR]$')
            }
        }
    }
}

try { Stop-Transcript | Out-Null } catch { }
Write-Host ""
Info "log desta execução: $arqLog"
