<#
.SYNOPSIS
    Loads the files build.py wrote into SOL_MAIN_DATA.GEO.BuildingOutlines.

.DESCRIPTION
    Signs in with your Windows login, or with a SQL login: -Credential (Get-Credential) or -CredentialName, a login
    saved with ..\deploy\Save-DeployCredential.ps1. Never put a password on the command line. Each file is bulk copied into a temporary table and then
    added to SOL_MAIN_DATA.GEO.BuildingOutlines, skipping rows already there, so the script can be run again after a failure.
    -RemoveOtherReleases then deletes the rows of every other Overture release (a refresh). Last, the table is
    rebuilt with page compression.

.EXAMPLE
    .\Load-BuildingOutlines.ps1 -Server DESKTOP-GAHBRKG -Folder out

.EXAMPLE
    .\Load-BuildingOutlines.ps1 -Server SOLITMDB001 -CredentialName Prod -Folder out
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Server,
    [string]$Database = 'SOL_MAIN_DATA',
    [string]$Folder = 'out',
    [System.Management.Automation.PSCredential]$Credential,
    [ValidatePattern('^[A-Za-z0-9_-]+$')][string]$CredentialName,
    [switch]$RemoveOtherReleases
)

$ErrorActionPreference = 'Stop'
$Folder = (Resolve-Path $Folder).Path
$release = (Get-Content (Join-Path $Folder 'release.txt') -TotalCount 1).Trim()
if ($release -notmatch '^[0-9A-Za-z.\-]{1,20}$') { throw "release.txt does not hold an Overture release: $release" }
$files = @(Get-ChildItem (Join-Path $Folder 'outlines-*.tsv') | Sort-Object Name)
if ($files.Count -eq 0) { throw "No outlines-*.tsv files in $Folder. Run build.py first." }

if ($CredentialName) {
    if ($Credential) { throw 'Use -Credential or -CredentialName, not both.' }
    $savedPath = Join-Path $env:APPDATA "Solasta\DeployCredentials\$CredentialName.xml"
    if (-not (Test-Path $savedPath)) { throw "No saved login '$CredentialName'. Run ..\deploy\Save-DeployCredential.ps1 -Name $CredentialName first." }
    $Credential = Import-Clixml -Path $savedPath
}

$builder = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
$builder['Data Source'] = $Server
$builder['Initial Catalog'] = $Database
$builder['Application Name'] = 'Load-BuildingOutlines'
$connection = New-Object System.Data.SqlClient.SqlConnection
if ($Credential) {
    $password = $Credential.Password.Copy()
    $password.MakeReadOnly()
    $connection.ConnectionString = $builder.ConnectionString
    $connection.Credential = New-Object System.Data.SqlClient.SqlCredential($Credential.UserName, $password)
} else {
    $builder['Integrated Security'] = $true
    $connection.ConnectionString = $builder.ConnectionString
}
$connection.Open()

function Invoke-Sql([string]$sql) {
    $command = $connection.CreateCommand()
    $command.CommandText = $sql
    $command.CommandTimeout = 0
    return $command.ExecuteScalar()
}

try {
    Invoke-Sql @'
CREATE TABLE #Load ([GridCell] bigint NOT NULL, [SourceId] varchar(64) NOT NULL, [Source] varchar(50) NOT NULL,
                    [Points] varchar(max) NOT NULL);
'@ | Out-Null

    $table = New-Object System.Data.DataTable
    [void]$table.Columns.Add('GridCell', [long])
    [void]$table.Columns.Add('SourceId', [string])
    [void]$table.Columns.Add('Source', [string])
    [void]$table.Columns.Add('Points', [string])

    $added = 0
    foreach ($file in $files) {
        $table.Clear()
        foreach ($line in [System.IO.File]::ReadLines($file.FullName)) {
            if ($line.Length -eq 0) { continue }
            $f = $line.Split("`t")
            [void]$table.Rows.Add([long]$f[0], $f[1], $f[2], $f[3])
        }

        $copy = New-Object System.Data.SqlClient.SqlBulkCopy $connection
        $copy.DestinationTableName = '#Load'
        $copy.BatchSize = 50000
        $copy.BulkCopyTimeout = 0
        $copy.WriteToServer($table)
        $copy.Close()

        $count = Invoke-Sql @"
INSERT INTO [GEO].[BuildingOutlines] ([GridCell], [SourceId], [Source], [Release], [Points])
SELECT l.[GridCell], l.[SourceId], l.[Source], '$release', l.[Points]
FROM #Load AS l
WHERE NOT EXISTS (SELECT 1 FROM [GEO].[BuildingOutlines] AS b
                  WHERE b.[GridCell] = l.[GridCell] AND b.[SourceId] = l.[SourceId] AND b.[Release] = '$release');
SELECT @@ROWCOUNT;
"@
        Invoke-Sql 'TRUNCATE TABLE #Load;' | Out-Null
        $added += $count
        Write-Host ("{0}: {1:N0} rows, {2:N0} new" -f $file.Name, $table.Rows.Count, $count)
    }
    Write-Host ("Added {0:N0} rows of release {1}." -f $added, $release)

    if ($RemoveOtherReleases) {
        $removed = 0
        do {
            $count = Invoke-Sql "DELETE TOP (50000) FROM [GEO].[BuildingOutlines] WHERE [Release] <> '$release'; SELECT @@ROWCOUNT;"
            $removed += $count
        } while ($count -gt 0)
        Write-Host ("Removed {0:N0} rows of older releases." -f $removed)
    }

    if ($added -gt 0) {
        # Rows added one batch at a time leave half-compressed pages; a rebuild packs them (about 0.5 GB for Utah).
        # The table is locked while it runs, under a minute for Utah.
        Write-Host 'Compressing the table...'
        Invoke-Sql 'ALTER INDEX [IX_BuildingOutlines_Cell] ON [GEO].[BuildingOutlines] REBUILD WITH (DATA_COMPRESSION = PAGE);' | Out-Null
    }

    $total = Invoke-Sql "SELECT COUNT_BIG(*) FROM [GEO].[BuildingOutlines] WHERE [Release] = '$release';"
    Write-Host ("SOL_MAIN_DATA.GEO.BuildingOutlines now holds {0:N0} rows of release {1}." -f $total, $release)
}
finally {
    $connection.Close()
}
