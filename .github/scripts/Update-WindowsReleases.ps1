#Requires -Version 7
<#
.SYNOPSIS
Keeps the Windows release name map and the OSD.json release lists current.

.DESCRIPTION
Reads the "Version XXHX (OS build NNNNN)" tables from Microsoft's Windows 10 and Windows 11
release-health pages and writes core\operatingsystems\releases.json (build -> Version and ReleaseID).
Existing entries are kept when Microsoft drops an old version from its pages.
Releases that have a catalog in core\operatingsystems but are missing from the OSD.json lists
are added at the top of those lists. Nothing is ever removed from OSD.json.

.PARAMETER DryRun
Shows what would change without writing any file.

.PARAMETER Html
Page content to parse instead of downloading, keyed by 'Windows 10' and 'Windows 11'. Used by tests.
#>
[CmdletBinding()]
param (
    [switch]$DryRun,

    [string]$RepoRoot = (Join-Path $PSScriptRoot '..\..'),

    [hashtable]$Html
)
$ErrorActionPreference = 'Stop'

$Pages = [ordered]@{
    'Windows 10' = 'https://learn.microsoft.com/en-us/windows/release-health/release-information'
    'Windows 11' = 'https://learn.microsoft.com/en-us/windows/release-health/windows11-release-information'
}
$RepoRoot = [System.IO.Path]::GetFullPath($RepoRoot)
$CatalogDirectory = Join-Path $RepoRoot 'core\operatingsystems'
$ReleasesPath = Join-Path $CatalogDirectory 'releases.json'
$OsdJsonPath = Join-Path $RepoRoot 'OSD.json'

function Get-ReleaseTable {
    param ([string]$Content, [string]$Version)
    $table = [ordered]@{}
    foreach ($match in [regex]::Matches($Content, 'Version\s+(?<Release>\d{2}H\d)\s*\(OS build\s+(?<Build>\d{5})\)')) {
        $table[$match.Groups['Build'].Value] = [ordered]@{ Version = $Version; ReleaseID = $match.Groups['Release'].Value.ToUpperInvariant() }
    }
    $table
}

function Add-ListItem {
    # Inserts names at the top of the first "Key": [ ... ] array found after the block start, keeping the file's layout
    param ([string]$Text, [string]$Block, [string]$Key, [string[]]$Items)
    $blockMatch = [regex]::Match($Text, '"' + [regex]::Escape($Block) + '"\s*:\s*\{')
    if (-not $blockMatch.Success) { throw "OSD.json has no '$Block' block." }
    $array = [regex]::new('"' + [regex]::Escape($Key) + '"\s*:\s*\[(?<Body>[^\]]*)\]').Match($Text, $blockMatch.Index)
    if (-not $array.Success) { throw "OSD.json block '$Block' has no '$Key' list." }
    $body = $array.Groups['Body']
    $existing = @([regex]::Matches($body.Value, '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value })
    $new = @($Items | Where-Object { $_ -notin $existing })
    if (-not $new) { return $Text }
    $first = [regex]::Match($body.Value, '(?<Lead>\r?\n[ \t]*)"')
    if (-not $first.Success) { throw "OSD.json list '$Block.$Key' is empty; not changing it." }
    $lead = $first.Groups['Lead'].Value
    $insert = ($new | ForEach-Object { "$lead`"$_`"," }) -join ''
    $Text.Substring(0, $body.Index) + $insert + $body.Value + $Text.Substring($body.Index + $body.Length)
}

#=================================================
# Release names from Microsoft
$fresh = [ordered]@{}
foreach ($version in $Pages.Keys) {
    $content = if ($Html) { $Html[$version] } else { (Invoke-WebRequest -Uri $Pages[$version] -UseBasicParsing -TimeoutSec 60).Content }
    $table = Get-ReleaseTable -Content $content -Version $version
    if ($table.Count -lt 3) { throw "Found only $($table.Count) releases on the $version page; the page layout may have changed." }
    foreach ($build in $table.Keys) { $fresh[$build] = $table[$build] }
}

$releases = [ordered]@{}
if (Test-Path -LiteralPath $ReleasesPath) {
    $current = Get-Content -LiteralPath $ReleasesPath -Raw | ConvertFrom-Json -AsHashtable
    foreach ($build in $current.Keys) { $releases[$build] = [ordered]@{ Version = $current[$build].Version; ReleaseID = $current[$build].ReleaseID } }
}
foreach ($build in $fresh.Keys) { $releases[$build] = $fresh[$build] }
$sorted = [ordered]@{}
foreach ($build in ($releases.Keys | Sort-Object { [int]$_ })) { $sorted[$build] = $releases[$build] }
$releasesText = ($sorted | ConvertTo-Json -Depth 3) -replace "`r?`n", "`r`n"
$releasesText += "`r`n"
$releasesChanged = -not (Test-Path -LiteralPath $ReleasesPath) -or ((Get-Content -LiteralPath $ReleasesPath -Raw) -ne $releasesText)

#=================================================
# OSD.json lists: add releases that have a catalog but are not listed yet
$catalogBuilds = @{}
foreach ($file in Get-ChildItem -LiteralPath $CatalogDirectory -Filter '*.xml' -File) {
    if ($file.Name -notmatch '^(?<Build>\d{5})\.') { continue }
    $build = $Matches['Build']
    $catalogBuilds[$build] = [regex]::IsMatch((Get-Content -LiteralPath $file.FullName -Raw), '<Architecture>ARM64</Architecture>', 'IgnoreCase')
}
$listed = @($catalogBuilds.Keys | Where-Object { $sorted.Contains($_) } | Sort-Object { [int]$_ } -Descending)
$x64Names = @($listed | ForEach-Object { "$($sorted[$_].Version) $($sorted[$_].ReleaseID) x64" })
$arm64Builds = @($listed | Where-Object { $catalogBuilds[$_] -and $sorted[$_].Version -eq 'Windows 11' })
$arm64Names = @($arm64Builds | ForEach-Object { "$($sorted[$_].Version) $($sorted[$_].ReleaseID) arm64" })
$releaseIds = @($listed | ForEach-Object { $sorted[$_].ReleaseID } | Select-Object -Unique)
$arm64ReleaseIds = @($arm64Builds | ForEach-Object { $sorted[$_].ReleaseID } | Select-Object -Unique)

$osdText = Get-Content -LiteralPath $OsdJsonPath -Raw
$newOsdText = $osdText
# Only releases newer than everything already listed are added, so old ones that were removed on purpose stay removed
function Select-Newer {
    param ([string]$Text, [string]$Block, [string]$Key, [string[]]$Candidates)
    $blockMatch = [regex]::Match($Text, '"' + [regex]::Escape($Block) + '"\s*:\s*\{')
    $array = [regex]::new('"' + [regex]::Escape($Key) + '"\s*:\s*\[(?<Body>[^\]]*)\]').Match($Text, $blockMatch.Index)
    $existing = @([regex]::Matches($array.Groups['Body'].Value, '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value })
    $newer = foreach ($item in $Candidates) { if ($item -in $existing) { break }; $item }
    @($newer)
}
foreach ($edit in @(
        @{ Block = 'Values'; Key = 'Name'; Items = $x64Names }
        @{ Block = 'Values'; Key = 'NameARM64'; Items = $arm64Names }
        @{ Block = 'Values'; Key = 'ReleaseID'; Items = $releaseIds }
        @{ Block = 'ValuesARM64'; Key = 'Name'; Items = $arm64Names }
        @{ Block = 'ValuesARM64'; Key = 'ReleaseID'; Items = $arm64ReleaseIds }
    )) {
    $items = Select-Newer -Text $newOsdText -Block $edit.Block -Key $edit.Key -Candidates $edit.Items
    if ($items) { $newOsdText = Add-ListItem -Text $newOsdText -Block $edit.Block -Key $edit.Key -Items $items }
}
$null = $newOsdText | ConvertFrom-Json
$osdChanged = $newOsdText -cne $osdText

#=================================================
$added = @($fresh.Keys | Where-Object { -not $current -or -not $current.Contains($_) })
Write-Host "Releases from Microsoft: $(($fresh.Keys | ForEach-Object { "$_=$($fresh[$_].ReleaseID)" }) -join ', ')"
Write-Host "releases.json changed: $releasesChanged$(if ($added) { " (new: $($added -join ', '))" })"
Write-Host "OSD.json changed: $osdChanged"
if ($DryRun) {
    if ($osdChanged) {
        $before = $osdText -split "`r?`n"; $after = $newOsdText -split "`r?`n"
        Compare-Object $before $after | ForEach-Object { "{0} {1}" -f $(if ($_.SideIndicator -eq '=>') { '+' } else { '-' }), $_.InputObject.Trim() } | Write-Host
    }
}
else {
    if ($releasesChanged) { [System.IO.File]::WriteAllText($ReleasesPath, $releasesText) }
    if ($osdChanged) { [System.IO.File]::WriteAllText($OsdJsonPath, $newOsdText) }
}
if ($env:GITHUB_OUTPUT) {
    Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value "changed=$(($releasesChanged -or $osdChanged).ToString().ToLowerInvariant())"
}
