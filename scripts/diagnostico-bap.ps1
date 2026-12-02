<#
.SYNOPSIS
  Diagnóstico do erro "BAP returned unusable environment metadata" (Quest ODM Power Platform).
.DESCRIPTION
  Lê, SEM ALTERAR NADA, os metadados que a API administrativa do Power Platform (BAP)
  devolve para um ambiente, usando a mesma conta que o ODM usa (conta delegada).
  Mostra os campos principais, marca os vazios e salva o JSON completo para análise.
.EXAMPLE
  .\diagnostico-bap.ps1 -EnvironmentId <guid-do-ambiente> -Dominio contoso.onmicrosoft.com
  .\diagnostico-bap.ps1 -EnvironmentId <guid-do-ambiente> -Dominio contoso.onmicrosoft.com -Conta svc-odm-pp@contoso.onmicrosoft.com
#>
param(
    [Parameter(Mandatory)] [string]$EnvironmentId,   # ID do ambiente (admin center > Environments > ambiente > Environment ID)
    [Parameter(Mandatory)] [string]$Dominio,         # domínio inicial do tenant, ex.: contoso.onmicrosoft.com
    [string]$Conta                                   # conta delegada do ODM; padrão: svc-odm-pp@<Dominio>
)
if (-not $Conta) { $Conta = "svc-odm-pp@$Dominio" }

$ErrorActionPreference = "Stop"

Write-Host ""
Write-Host "=== Diagnóstico BAP: ambiente $EnvironmentId ===" -ForegroundColor Cyan
Write-Host "Entre com a conta: $Conta" -ForegroundColor Yellow
Write-Host ""

# TenantId (GUID) a partir do domínio
$cfg = Invoke-RestMethod "https://login.microsoftonline.com/$Dominio/v2.0/.well-known/openid-configuration"
$tenantId = ($cfg.issuer -split "/")[3]
Write-Host ("Tenant: {0} ({1})" -f $Dominio, $tenantId)

Import-Module Microsoft.PowerApps.Administration.PowerShell -WarningAction SilentlyContinue
Add-PowerAppsAccount -Endpoint prod -TenantID $tenantId -WarningAction SilentlyContinue

$envObj = Get-AdminPowerAppEnvironment -EnvironmentName $EnvironmentId -WarningAction SilentlyContinue
if (-not $envObj) { throw "Ambiente não encontrado. Confira o ID e se a conta é Power Platform Administrator neste tenant." }

$p  = $envObj.Internal.properties
$lm = $p.linkedEnvironmentMetadata

$campos = [ordered]@{
    "displayName"                   = $p.displayName
    "environmentSku"                = $p.environmentSku
    "provisioningState"             = $p.provisioningState
    "isDefault"                     = $p.isDefault
    "azureRegion"                   = $p.azureRegion
    "createdBy"                     = $p.createdBy.displayName
    "governance.protectionLevel"    = $p.governanceConfiguration.protectionLevel
    "states.management"             = $p.states.management.id
    "states.runtime"                = $p.states.runtime.id
    "dataverse.type"                = $lm.type
    "dataverse.resourceId"          = $lm.resourceId
    "dataverse.uniqueName"          = $lm.uniqueName
    "dataverse.domainName"          = $lm.domainName
    "dataverse.instanceUrl"         = $lm.instanceUrl
    "dataverse.instanceApiUrl"      = $lm.instanceApiUrl
    "dataverse.version"             = $lm.version
    "dataverse.instanceState"       = $lm.instanceState
    "dataverse.platformSku"         = $lm.platformSku
    "dataverse.backgroundOpsState"  = $lm.backgroundOperationsState
}

Write-Host ""
Write-Host "Campos principais (VAZIO = suspeito):" -ForegroundColor Cyan
$vazios = 0
foreach ($c in $campos.GetEnumerator()) {
    if ($null -eq $c.Value -or "$($c.Value)" -eq "") {
        Write-Host ("  {0,-32} VAZIO" -f $c.Key) -ForegroundColor Red
        $vazios++
    } else {
        Write-Host ("  {0,-32} {1}" -f $c.Key, $c.Value)
    }
}

$arquivo = Join-Path (Get-Location) ("diagnostico-bap-{0}.json" -f $EnvironmentId)
$envObj.Internal | ConvertTo-Json -Depth 12 | Out-File -FilePath $arquivo -Encoding utf8

Write-Host ""
if ($vazios -gt 0) {
    Write-Host "$vazios campo(s) vazio(s). Mande o JSON para análise." -ForegroundColor Yellow
} else {
    Write-Host "Nenhum campo principal vazio. Mande o JSON mesmo assim para análise completa." -ForegroundColor Green
}
Write-Host "JSON completo salvo em: $arquivo"
Write-Host ""
