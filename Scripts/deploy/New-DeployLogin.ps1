<#
.SYNOPSIS
    Creates (or rotates) a dedicated SQL login for running migrations, and saves it for the deploy scripts in place
    of the administrator login (sa).

.DESCRIPTION
    Connects with an administrator login (by default the one saved as -AdminCredentialName, which is the current
    'Prod' login, sa) and:
      1. creates the login (default solasta-deploy) with a new random 40-character password, or gives an existing
         one a new password. The password is never shown, logged or written anywhere in plain text;
      2. creates its user in the target database only (default SOL_MAIN) and adds it to db_owner there;
      3. connects as the new login and checks it is db_owner in that database and NOT sysadmin;
      4. saves it, DPAPI-encrypted, as %APPDATA%\Solasta\DeployCredentials\<CredentialName>.xml (what
         Save-DeployCredential.ps1 writes), after copying the old file to <CredentialName>.previous.xml.

    Why db_owner in one database: migrations create schemas AUTHORIZATION [dbo] (needs IMPERSONATE on dbo), tables,
    triggers, procedures and types, rename objects, disable triggers and change data, which together come to
    db_owner. The login gets no server role and no access to any other database, unlike sa.

    Run it yourself in PowerShell on the computer whose deploy credentials you use. Rerunning rotates the password.

.PARAMETER ServerInstance
    The SQL Server instance, for example SOLITMDB001.

.PARAMETER Database
    The only database the login can use. Default SOL_MAIN.

.PARAMETER LoginName
    Default solasta-deploy. Letters, digits, '-' and '_' only.

.PARAMETER AdminCredentialName
    The saved administrator login to connect with. Default Prod (the current sa login).

.PARAMETER AdminCredential
    Use this administrator login instead, for example (Get-Credential).

.PARAMETER CredentialName
    The name to save the new login under. Default Prod, so the deploy scripts' -CredentialName Prod uses it.

.PARAMETER ConfirmTarget
    The 'server/database' text you would otherwise type at the prompt.

.PARAMETER WhatIf
    Show what would happen without changing anything.

.EXAMPLE
    .\New-DeployLogin.ps1 -ServerInstance SOLITMDB001 -WhatIf
    .\New-DeployLogin.ps1 -ServerInstance SOLITMDB001

.NOTES
    Afterwards, deploy one migration with -CredentialName Prod. When that works, delete
    %APPDATA%\Solasta\DeployCredentials\Prod.previous.xml (the old sa login). Whether to disable sa or change its
    password is a separate decision: first make sure nothing else (another app, a job, SSMS habits) logs in as sa.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ServerInstance,

    [string]$Database = 'SOL_MAIN',

    [ValidatePattern('^[A-Za-z0-9_-]+$')]
    [string]$LoginName = 'solasta-deploy',

    [ValidatePattern('^[A-Za-z0-9_-]+$')]
    [string]$AdminCredentialName = 'Prod',

    [System.Management.Automation.PSCredential]$AdminCredential,

    [ValidatePattern('^[A-Za-z0-9_-]+$')]
    [string]$CredentialName = 'Prod',

    [string]$ConfirmTarget,

    [switch]$WhatIf
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ($Database -notmatch '^[A-Za-z0-9_]+$') { throw "Database name '$Database' has unexpected characters." }

foreach ($module in 'SqlServer', 'SQLPS') {
    if (Get-Command Invoke-Sqlcmd -ErrorAction SilentlyContinue) { break }
    Import-Module $module -DisableNameChecking -ErrorAction SilentlyContinue
}
if (-not (Get-Command Invoke-Sqlcmd -ErrorAction SilentlyContinue)) { throw 'Invoke-Sqlcmd is not available. Install-Module SqlServer -Scope CurrentUser' }

$folder = Join-Path $env:APPDATA 'Solasta\DeployCredentials'
$savedPath = Join-Path $folder "$CredentialName.xml"
$previousPath = Join-Path $folder "$CredentialName.previous.xml"

if (-not $AdminCredential) {
    $adminPath = Join-Path $folder "$AdminCredentialName.xml"
    if (-not (Test-Path $adminPath)) { throw "No saved login '$AdminCredentialName'. Pass -AdminCredential (Get-Credential) instead." }
    $AdminCredential = Import-Clixml -Path $adminPath
}
if ($AdminCredential.UserName -eq $LoginName) {
    throw "The saved '$AdminCredentialName' login is already $LoginName. To rotate its password, pass an administrator login with -AdminCredential (Get-Credential)."
}

function Invoke-As([pscredential]$Cred, [string]$Db, [string]$Query) {
    Invoke-Sqlcmd -ServerInstance $ServerInstance -Database $Db -Username $Cred.UserName `
        -Password $Cred.GetNetworkCredential().Password -Query $Query -QueryTimeout 60 -OutputSqlErrors $true
}

$target = "$ServerInstance/$Database"
Write-Host "Target:      $target"
Write-Host "Admin login: $($AdminCredential.UserName)"
Write-Host "New login:   $LoginName (db_owner in $Database only)"
Write-Host "Saved as:    $savedPath"

$check = Invoke-As $AdminCredential 'master' @"
SELECT IS_SRVROLEMEMBER('sysadmin') AS IsSysadmin,
       (SELECT COUNT(*) FROM sys.server_principals WHERE [name] = N'$LoginName') AS LoginExists,
       DB_ID(N'$Database') AS DbId
"@
if ($check.IsSysadmin -ne 1) { throw "$($AdminCredential.UserName) is not sysadmin on $ServerInstance, so it cannot create logins." }
if ($check.DbId -is [DBNull]) { throw "Database $Database does not exist on $ServerInstance." }
Write-Host ($(if ($check.LoginExists -eq 1) { "Login $LoginName exists: it gets a new password." } else { "Login $LoginName will be created." }))

if ($WhatIf) { Write-Host 'WhatIf: nothing changed.' -ForegroundColor Yellow; return }

if (-not $ConfirmTarget) { $ConfirmTarget = Read-Host "Type '$target' to continue" }
if ($ConfirmTarget -ne $target) { throw 'Target not confirmed. Nothing changed.' }

# 40 random characters; no quotes, brackets or semicolons, so the password is safe inside the T-SQL literal and a
# connection string. It meets CHECK_POLICY: upper, lower, digit and symbol are all forced in.
$alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#%^*-_+=.~'
$bytes = New-Object byte[] 40
[System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$chars = $bytes | ForEach-Object { $alphabet[$_ % $alphabet.Length] }
$plain = 'Aa7!' + (-join $chars[4..39])

try {
    $sqlLogin = @"
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE [name] = N'$LoginName')
    CREATE LOGIN [$LoginName] WITH PASSWORD = N'$plain', DEFAULT_DATABASE = [$Database], CHECK_POLICY = ON, CHECK_EXPIRATION = OFF;
ELSE
    ALTER LOGIN [$LoginName] WITH PASSWORD = N'$plain';
ALTER LOGIN [$LoginName] ENABLE;
"@
    Invoke-As $AdminCredential 'master' $sqlLogin | Out-Null
    Write-Host "Login $LoginName ready." -ForegroundColor Green

    Invoke-As $AdminCredential $Database @"
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE [name] = N'$LoginName')
    CREATE USER [$LoginName] FOR LOGIN [$LoginName] WITH DEFAULT_SCHEMA = [dbo];
ELSE
    ALTER USER [$LoginName] WITH LOGIN = [$LoginName];
ALTER ROLE [db_owner] ADD MEMBER [$LoginName];
"@ | Out-Null
    Write-Host "User $LoginName in $Database is db_owner." -ForegroundColor Green

    $secure = ConvertTo-SecureString $plain -AsPlainText -Force
    $newCredential = New-Object System.Management.Automation.PSCredential($LoginName, $secure)
}
finally {
    $plain = $null; $sqlLogin = $null
}

$verify = Invoke-As $newCredential $Database @"
SELECT SUSER_SNAME() AS LoginName, DB_NAME() AS Db, IS_ROLEMEMBER('db_owner') AS IsDbOwner,
       IS_SRVROLEMEMBER('sysadmin') AS IsSysadmin,
       (SELECT COUNT(*) FROM dbo.SchemaVersion) AS MigrationsRecorded
"@
if ($verify.IsDbOwner -ne 1 -or $verify.IsSysadmin -ne 0) { throw "Check failed: db_owner=$($verify.IsDbOwner), sysadmin=$($verify.IsSysadmin). Nothing was saved." }
Write-Host "Checked: $($verify.LoginName) is db_owner in $($verify.Db), not sysadmin, and can read dbo.SchemaVersion ($($verify.MigrationsRecorded) rows)." -ForegroundColor Green

New-Item -ItemType Directory -Path $folder -Force | Out-Null
if (Test-Path $savedPath) {
    Copy-Item $savedPath $previousPath -Force
    Write-Host "Old '$CredentialName' login kept in $previousPath. Delete it once a deploy works with the new one." -ForegroundColor Yellow
}
$newCredential | Export-Clixml -Path $savedPath
Write-Host "Saved $LoginName as '$CredentialName' ($savedPath). The deploy scripts use it with -CredentialName $CredentialName." -ForegroundColor Green
