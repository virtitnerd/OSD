function Get-OSDCoreReleaseMap {
    <#
    .SYNOPSIS
    Returns the Windows build to release map from releases.json.

    .DESCRIPTION
    Reads releases.json from the module's core\operatingsystems folder, then from the external
    operating system catalog folders (ProgramData and OSDCloud\catalogs\operatingsystems on each drive),
    where later files add or replace entries. The map is cached for the session.
    Returns an empty map when no file is found.

    .PARAMETER Path
    Reads only these files instead of the default locations. Used by tests.

    .PARAMETER Force
    Reloads the files instead of using the cached map.

    .EXAMPLE
    (Get-OSDCoreReleaseMap)['26300'].ReleaseID

    Returns 26H2.

    .OUTPUTS
    System.Collections.Hashtable
    Keys are five-digit builds, values have Version and ReleaseID.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [string[]]$Path,

        [switch]$Force
    )
    if ($script:OSDCoreReleaseMap -and -not $Force -and -not $Path) {
        return $script:OSDCoreReleaseMap
    }

    if (-not $Path) {
        $Path = @()
        $moduleBase = $MyInvocation.MyCommand.Module.ModuleBase
        if ($moduleBase) { $Path += Join-Path $moduleBase 'core\operatingsystems\releases.json' }
        if (-not [string]::IsNullOrWhiteSpace($env:ProgramData)) {
            $Path += Join-Path $env:ProgramData 'OSDeployCore\OSDCloud\catalogs\operatingsystems\releases.json'
        }
        $Path += Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue |
            Where-Object { $_.Root -match '^[A-Z]:\\$' } |
            ForEach-Object { Join-Path $_.Root 'OSDCloud\catalogs\operatingsystems\releases.json' }
    }

    $map = @{}
    foreach ($file in ($Path | Select-Object -Unique)) {
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { continue }
        try {
            $json = Get-Content -LiteralPath $file -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            foreach ($entry in $json.PSObject.Properties) {
                if ($entry.Name -match '^\d{5}$' -and $entry.Value.Version -and $entry.Value.ReleaseID) {
                    $map[$entry.Name] = [pscustomobject]@{ Version = [string]$entry.Value.Version; ReleaseID = [string]$entry.Value.ReleaseID }
                }
            }
        }
        catch {
            Write-Warning "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Skipping unreadable release map '$file': $($_.Exception.Message)"
        }
    }

    if (-not $PSBoundParameters.ContainsKey('Path')) { $script:OSDCoreReleaseMap = $map }
    $map
}
