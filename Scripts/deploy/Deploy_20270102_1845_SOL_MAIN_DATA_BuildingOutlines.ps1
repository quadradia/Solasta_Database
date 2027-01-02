<#
.SYNOPSIS
    Creates the SOL_MAIN_DATA database (building outlines) and SOL_MAIN's view of it, first on local Dev and then on Prod.

.DESCRIPTION
    First runs Databases\SOL_MAIN_DATA\Create_SOL_MAIN_DATA.sql against master: it creates the SOL_MAIN_DATA
    database (recovery SIMPLE) with the GEO schema and an empty GEO.BuildingOutlines table, and gives the API's
    login (solasta-api, where it exists) read access to GEO. It only creates what is missing, so it is safe to
    run again.

    Then runs only migration 20270102_1845_CreateMAC_vwBuildingOutlines in SOL_MAIN, through Deploy_Migrations.ps1 with -MigrationFilter set to its exact file name and
    -StopOnError, so older migrations that are still pending and known to fail (e.g. 20260506_1200) are never touched.

    It adds the view MAC.vwBuildingOutlines. No existing table or row changes. The outlines are loaded afterwards
    with Scripts\BuildingOutlines (build.py, then Load-BuildingOutlines.ps1).

    Before running, the script checks its prerequisites in dbo.SchemaVersion and stops if one is missing.
    After running, it checks that the migration is recorded and the table and view exist.
    Prod asks you to type the server and database name before anything runs.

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

.PARAMETER AdminCredential
    An administrator login (sysadmin, such as sa) for Create_SOL_MAIN_DATA.sql only: the deploy login is db_owner of
    SOL_MAIN only and cannot create a database. Needed while SOL_MAIN_DATA does not exist; once it does, the script
    is skipped unless an administrator login is given. On Dev (Windows auth) none is needed.

.PARAMETER AdminCredentialName
    Load the administrator login saved with Save-DeployCredential.ps1 under this name, instead of -AdminCredential.

.PARAMETER ConfirmTarget
    For Prod, the 'server/database' text you would otherwise type at the prompt. It must match exactly; use it only
    when you have already decided to run against that database (for example when you ask Claude to run it).

.PARAMETER WhatIf
    Show the checks and what would run, without changing anything.

.EXAMPLE
    # 1. Local Dev
    .\Deploy_20270102_1845_SOL_MAIN_DATA_BuildingOutlines.ps1 -Environment Dev

.EXAMPLE
    # 2. Prod: preview, then run
    .\Deploy_20270102_1845_SOL_MAIN_DATA_BuildingOutlines.ps1 -Environment Prod -ServerInstance "SOLITMDB001" -CredentialName Prod -AdminCredential (Get-Credential) -WhatIf
    .\Deploy_20270102_1845_SOL_MAIN_DATA_BuildingOutlines.ps1 -Environment Prod -ServerInstance "SOLITMDB001" -CredentialName Prod -AdminCredential (Get-Credential)

.NOTES
    Needs Invoke-Sqlcmd (SqlServer or SQLPS module), as Deploy_Migrations.ps1 does.
    Run this before deploying the API version that maps MAC.vwBuildingOutlines.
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
    [System.Management.Automation.PSCredential]$AdminCredential,

    [Parameter(Mandatory = $false)]
    [ValidatePattern('^[A-Za-z0-9_.-]+$')]
    [string]$AdminCredentialName,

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

if ($AdminCredentialName) {
    if ($AdminCredential) { throw 'Use -AdminCredential or -AdminCredentialName, not both.' }
    $adminPath = Join-Path $env:APPDATA "Solasta\DeployCredentials\$AdminCredentialName.xml"
    if (-not (Test-Path $adminPath)) { throw "No saved login '$AdminCredentialName'. Run .\Save-DeployCredential.ps1 -Name $AdminCredentialName first." }
    $AdminCredential = Import-Clixml -Path $adminPath
}

$DeployScript = Join-Path $PSScriptRoot 'Deploy_Migrations.ps1'
$CreateDataScript = Join-Path $PSScriptRoot '..\..\Databases\SOL_MAIN_DATA\Create_SOL_MAIN_DATA.sql'

# The migrations to run, in order, each with the migrations it depends on.
$Plan = @(
    [pscustomobject]@{
        Name     = '20270102_1845_CreateMAC_vwBuildingOutlines'
        Requires = @()
    }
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
Write-Host "=== Building outlines (SOL_MAIN_DATA): $Environment ($ServerInstance / $Database) ===" -ForegroundColor Cyan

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

$dataExists = [bool]((Invoke-Query "SELECT CASE WHEN DB_ID(N'SOL_MAIN_DATA') IS NULL THEN 0 ELSE 1 END AS DataExists;").DataExists)
# Windows auth on Dev is normally an administrator; a SQL deploy login needs -AdminCredential for a new database.
$runCreate = (-not $dataExists) -or [bool]$AdminCredential -or (-not $Credential)
if ((-not $dataExists) -and $Credential -and (-not $AdminCredential)) {
    Write-Host ''
    Write-Host 'Stopping: SOL_MAIN_DATA does not exist yet, and the deploy login cannot create a database.' -ForegroundColor Red
    Write-Host 'Give an administrator login for that step: -AdminCredential (Get-Credential) or -AdminCredentialName <name>.' -ForegroundColor Red
    exit 1
}
if ($dataExists) { Write-Host '  [exists]  database SOL_MAIN_DATA' -ForegroundColor DarkGray }
else { Write-Host '  [pending] database SOL_MAIN_DATA' -ForegroundColor Yellow }

if ($pending.Count -eq 0 -and -not $runCreate) {
    Write-Host 'Nothing to do: the migration is already applied.' -ForegroundColor Green
    exit 0
}

if ($WhatIf) {
    Write-Host ''
    $createText = if ($runCreate) { "$CreateDataScript against master, then " } else { '' }
    Write-Host "WhatIf: would run $createText$($pending.Count) migration(s) above, in that order. Nothing changed." -ForegroundColor Cyan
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

if ($runCreate) {
    Write-Host ''
    Write-Host '--> Databases\SOL_MAIN_DATA\Create_SOL_MAIN_DATA.sql (on master)' -ForegroundColor Cyan
    $masterParams = @{ ServerInstance = $ServerInstance; Database = 'master'; QueryTimeout = 600 }
    $createLogin = if ($AdminCredential) { $AdminCredential } else { $Credential }
    if ($createLogin) {
        $masterParams['Username'] = $createLogin.UserName
        $masterParams['Password'] = $createLogin.GetNetworkCredential().Password
    }
    Invoke-Sqlcmd @masterParams -InputFile (Resolve-Path $CreateDataScript).Path -Verbose -ErrorAction Stop 4>&1 |
        ForEach-Object { Write-Host "    $_" }
} else {
    Write-Host ''
    Write-Host '--> SOL_MAIN_DATA already exists; Create_SOL_MAIN_DATA.sql skipped (give -AdminCredential to run it again).' -ForegroundColor DarkGray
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

$check = Invoke-Query @"
SELECT CASE WHEN OBJECT_ID(N'SOL_MAIN_DATA.GEO.BuildingOutlines', N'U') IS NULL THEN 0 ELSE 1 END AS TableExists,
       CASE WHEN OBJECT_ID(N'MAC.vwBuildingOutlines', N'V') IS NULL THEN 0 ELSE 1 END AS ViewExists;
"@
if ($check.TableExists -eq 1) {
    Write-Host "  [ok]   SOL_MAIN_DATA.GEO.BuildingOutlines exists" -ForegroundColor Green
} else {
    Write-Host "  [FAIL] SOL_MAIN_DATA.GEO.BuildingOutlines is missing" -ForegroundColor Red
    $ok = $false
}
if ($check.ViewExists -eq 1) {
    Write-Host "  [ok]   MAC.vwBuildingOutlines exists" -ForegroundColor Green
} else {
    Write-Host "  [FAIL] MAC.vwBuildingOutlines is missing" -ForegroundColor Red
    $ok = $false
}

Write-Host ''
if ($ok) {
    Write-Host "Done: $Environment is up to date." -ForegroundColor Green
    exit 0
}
Write-Host "Finished with problems on $Environment. Check the messages above before going on." -ForegroundColor Red
exit 1
