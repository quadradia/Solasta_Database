<#
.SYNOPSIS
    Rebuilds every table into the constitutional column order (issue #108), first on local Dev and then on Prod.

.DESCRIPTION
    Runs only these migrations, in order, through Deploy_Migrations.ps1 with -MigrationFilter set to each exact file
    name and -StopOnError:
      20261216_0100_CreateGEN_spTableRebuildColumnOrder   creates GEN.spTableRebuildColumnOrder
      20261216_0112_FixACE_trgAutoGen_MasterFileAccounts_CUD  fixes a trigger that still read DealerId
      20261216_0110 .. 0225_RebuildColumnOrder_<SCHEMA>   one per schema (ACC, ACE, AFL, AUD, CME, DOC, FNE, GEN,
                                                          INE, MAC, MAS, MCH, MSG, QAL, RSU, SEC)

    Each schema migration rebuilds the tables whose columns are not in the order of DATABASE_CONSTITUTION.md
    Article V Section 4 (PK, Proxy, PartKey, FKs, data with RowVersion last, IsActive, IsDeleted, ModifiedDate,
    ModifiedById, CreatedDate, CreatedById, DEX_ROW_TS, DEX_ROW). It adds missing audit columns, makes int/bigint
    CreatedById/ModifiedById uniqueidentifier (old values become the system user) and makes an int DEX_ROW bigint.
    Rows, identity values, constraints, indexes, FKs, triggers, permissions and extended properties are kept.
    A schema that fails rolls back on its own; the schemas before it stay done.

    The rebuilt tables are locked while their schema runs, so run it when nobody is using the API.
    TAKE A BACKUP FIRST: the old column order is not kept anywhere else.

    Before running, the script checks its prerequisites in dbo.SchemaVersion and stops if one is missing.
    After running, it checks that every migration is recorded and that no table is out of order.
    Prod asks you to type the server and database name before anything runs.
    Run the AutoGenerator (--profile solasta) against Dev afterwards.

.PARAMETER Environment
    Dev (local, Windows auth against DESKTOP-GAHBRKG by default) or Prod.

.PARAMETER ServerInstance
    SQL Server instance. Defaults to DESKTOP-GAHBRKG for Dev. Required for Prod.

.PARAMETER Database
    Target database. Default SOL_MAIN.

.PARAMETER Credential
    SQL login to use instead of Windows auth. Pass (Get-Credential) to be prompted; never put a password on the
    command line or in this file.

.PARAMETER CredentialName
    Load the SQL login saved with Save-DeployCredential.ps1 under this name (DPAPI, your Windows account only),
    instead of -Credential.

.PARAMETER ConfirmTarget
    For Prod, the 'server/database' text you would otherwise type at the prompt. It must match exactly; use it only
    when you have already decided to run against that database (for example when you ask Claude to run it).

.PARAMETER WhatIf
    Show the checks and what would run, without changing anything.

.EXAMPLE
    # 1. Local Dev
    .\Deploy_20261216_ColumnOrder.ps1 -Environment Dev

.EXAMPLE
    # 2. Prod: preview, then run (after a backup, with the API stopped)
    .\Deploy_20261216_ColumnOrder.ps1 -Environment Prod -ServerInstance "SOLITMDB001" -Credential (Get-Credential) -WhatIf
    .\Deploy_20261216_ColumnOrder.ps1 -Environment Prod -ServerInstance "SOLITMDB001" -Credential (Get-Credential)

.NOTES
    Needs Invoke-Sqlcmd (SqlServer or SQLPS module), as Deploy_Migrations.ps1 does.
    The API keeps working with the new order (EF maps columns by name). Deploy the API built from the regenerated
    models afterwards so it knows the added audit columns.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Dev', 'Prod')]
    [string]$Environment,

    [Parameter(Mandatory = $false)]
    [string]$ServerInstance,

    [Parameter(Mandatory = $false)]
    [string]$Database = 'SOL_MAIN',

    [Parameter(Mandatory = $false)]
    [System.Management.Automation.PSCredential]$Credential,

    [Parameter(Mandatory = $false)]
    [ValidatePattern('^[A-Za-z0-9_-]+$')]
    [string]$CredentialName,

    [Parameter(Mandatory = $false)]
    [string]$ConfirmTarget,

    [Parameter(Mandatory = $false)]
    [switch]$WhatIf
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $ServerInstance) {
    if ($Environment -eq 'Prod') { throw 'Prod needs -ServerInstance.' }
    $ServerInstance = 'DESKTOP-GAHBRKG'
}

if ($CredentialName) {
    if ($Credential) { throw 'Use -Credential or -CredentialName, not both.' }
    $savedPath = Join-Path $env:APPDATA "Solasta\DeployCredentials\$CredentialName.xml"
    if (-not (Test-Path $savedPath)) { throw "No saved login '$CredentialName'. Run .\Save-DeployCredential.ps1 -Name $CredentialName first." }
    $Credential = Import-Clixml -Path $savedPath
}

$DeployScript = Join-Path $PSScriptRoot 'Deploy_Migrations.ps1'

# The migrations to run, in order, each with the migrations it depends on.
$Plan = @(
    [pscustomobject]@{ Name = '20261216_0100_CreateGEN_spTableRebuildColumnOrder'; Requires = @() },
    [pscustomobject]@{ Name = '20261216_0110_RebuildColumnOrder_ACC'; Requires = @('20261216_0100_CreateGEN_spTableRebuildColumnOrder') },
    [pscustomobject]@{ Name = '20261216_0112_FixACE_trgAutoGen_MasterFileAccounts_CUD'; Requires = @() },
    [pscustomobject]@{ Name = '20261216_0115_RebuildColumnOrder_ACE'; Requires = @('20261216_0110_RebuildColumnOrder_ACC', '20261216_0112_FixACE_trgAutoGen_MasterFileAccounts_CUD') },
    [pscustomobject]@{ Name = '20261216_0120_RebuildColumnOrder_AFL'; Requires = @('20261216_0115_RebuildColumnOrder_ACE') },
    [pscustomobject]@{ Name = '20261216_0125_RebuildColumnOrder_AUD'; Requires = @('20261216_0120_RebuildColumnOrder_AFL') },
    [pscustomobject]@{ Name = '20261216_0130_RebuildColumnOrder_CME'; Requires = @('20261216_0125_RebuildColumnOrder_AUD') },
    [pscustomobject]@{ Name = '20261216_0135_RebuildColumnOrder_DOC'; Requires = @('20261216_0130_RebuildColumnOrder_CME') },
    [pscustomobject]@{ Name = '20261216_0140_RebuildColumnOrder_FNE'; Requires = @('20261216_0135_RebuildColumnOrder_DOC') },
    [pscustomobject]@{ Name = '20261216_0145_RebuildColumnOrder_GEN'; Requires = @('20261216_0140_RebuildColumnOrder_FNE') },
    [pscustomobject]@{ Name = '20261216_0150_RebuildColumnOrder_INE'; Requires = @('20261216_0145_RebuildColumnOrder_GEN') },
    [pscustomobject]@{ Name = '20261216_0155_RebuildColumnOrder_MAC'; Requires = @('20261216_0150_RebuildColumnOrder_INE') },
    [pscustomobject]@{ Name = '20261216_0200_RebuildColumnOrder_MAS'; Requires = @('20261216_0155_RebuildColumnOrder_MAC') },
    [pscustomobject]@{ Name = '20261216_0205_RebuildColumnOrder_MCH'; Requires = @('20261216_0200_RebuildColumnOrder_MAS') },
    [pscustomobject]@{ Name = '20261216_0210_RebuildColumnOrder_MSG'; Requires = @('20261216_0205_RebuildColumnOrder_MCH') },
    [pscustomobject]@{ Name = '20261216_0215_RebuildColumnOrder_QAL'; Requires = @('20261216_0210_RebuildColumnOrder_MSG') },
    [pscustomobject]@{ Name = '20261216_0220_RebuildColumnOrder_RSU'; Requires = @('20261216_0215_RebuildColumnOrder_QAL') },
    [pscustomobject]@{ Name = '20261216_0225_RebuildColumnOrder_SEC'; Requires = @('20261216_0220_RebuildColumnOrder_RSU') }
)

function Get-SqlParams {
    $p = @{ ServerInstance = $ServerInstance; Database = $Database; QueryTimeout = 120 }
    if ($Credential) {
        $p['Username'] = $Credential.UserName
        $p['Password'] = $Credential.GetNetworkCredential().Password
    }
    return $p
}

function Invoke-Query([string]$Query) {
    $sqlParams = Get-SqlParams
    return Invoke-Sqlcmd @sqlParams -Query $Query
}

function Get-Applied {
    return @(Invoke-Query 'SELECT [MigrationName] FROM [dbo].[SchemaVersion] WHERE [Success] = 1;' |
        ForEach-Object { $_.MigrationName })
}

Write-Host ''
Write-Host "=== Table column order: $Environment ($ServerInstance / $Database) ===" -ForegroundColor Cyan

# --- Pre-checks -----------------------------------------------------------------------------------------------
$applied = Get-Applied
$pending = @()
$missing = @()
$sequence = @($Plan | ForEach-Object { $_.Name })
foreach ($step in $Plan) {
    if ($applied -contains $step.Name) {
        Write-Host "  [done]    $($step.Name)" -ForegroundColor DarkGray
        continue
    }
    $pending += $step
    Write-Host "  [pending] $($step.Name)" -ForegroundColor Yellow
    foreach ($req in $step.Requires) {
        # A requirement that is itself in this plan is satisfied by running the plan in order.
        if (($applied -notcontains $req) -and ($sequence -notcontains $req)) { $missing += "$($step.Name) needs $req" }
    }
}

if ($missing.Count -gt 0) {
    Write-Host ''
    Write-Host 'Stopping: prerequisites are not applied:' -ForegroundColor Red
    $missing | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}

if ($pending.Count -eq 0) {
    Write-Host 'Nothing to do: the migrations are already applied.' -ForegroundColor Green
    exit 0
}

if ($WhatIf) {
    Write-Host ''
    Write-Host "WhatIf: would run $($pending.Count) migration(s) above, in that order. Nothing changed." -ForegroundColor Cyan
    exit 0
}

# --- Prod confirmation ----------------------------------------------------------------------------------------
if ($Environment -eq 'Prod') {
    Write-Host ''
    Write-Host 'This changes PRODUCTION. Run it in Dev first. Take a backup or snapshot of the database before you go on.' -ForegroundColor Red
    $expected = "$ServerInstance/$Database"
    if ($ConfirmTarget) {
        $typed = $ConfirmTarget
        Write-Host "Confirmed by -ConfirmTarget '$ConfirmTarget'." -ForegroundColor Yellow
    } else {
        $typed = Read-Host "Type '$expected' to continue"
    }
    if ($typed -ne $expected) {
        Write-Host 'Not confirmed. Nothing changed.' -ForegroundColor Yellow
        exit 1
    }
}

# --- Run ------------------------------------------------------------------------------------------------------
$deployArgs = @{ ServerInstance = $ServerInstance; Database = $Database; StopOnError = $true }
if ($Credential) {
    $deployArgs['Username'] = $Credential.UserName
    $deployArgs['Password'] = $Credential.GetNetworkCredential().Password
}

foreach ($step in $pending) {
    Write-Host ''
    Write-Host "--> $($step.Name)" -ForegroundColor Cyan
    & $DeployScript @deployArgs -MigrationFilter "$($step.Name).sql"
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Stopped: $($step.Name) failed. See the log in $PSScriptRoot. Later steps were not run." -ForegroundColor Red
        exit 1
    }
}

# --- Post-checks ----------------------------------------------------------------------------------------------
Write-Host ''
Write-Host 'Checking the result...' -ForegroundColor Cyan
$applied = Get-Applied
$ok = $true
foreach ($step in $Plan) {
    if ($applied -contains $step.Name) {
        Write-Host "  [ok]   recorded: $($step.Name)" -ForegroundColor Green
    } else {
        Write-Host "  [FAIL] not recorded: $($step.Name)" -ForegroundColor Red
        $ok = $false
    }
}

$audit = Join-Path $PSScriptRoot '..\Tests\ColumnOrderAudit.sql'
$auditParams = Get-SqlParams
$problems = @(Invoke-Sqlcmd @auditParams -InputFile $audit | Where-Object { $_.PSObject.Properties.Name -contains 'Issue' })
if ($problems.Count -eq 0) {
    Write-Host '  [ok]   every table follows the column order rule' -ForegroundColor Green
} else {
    $problems | ForEach-Object { Write-Host "  [FAIL] $($_.SchemaName).$($_.TableName): $($_.Issue) $($_.Detail)" -ForegroundColor Red }
    $ok = $false
}

Write-Host ''
if ($ok) {
    Write-Host "Done: $Environment is up to date." -ForegroundColor Green
    exit 0
}
Write-Host "Finished with problems on $Environment. Check the messages above before going on." -ForegroundColor Red
exit 1
