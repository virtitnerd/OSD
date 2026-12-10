function ConvertTo-OSDCoreOperatingSystemInfo {
    <#
    .SYNOPSIS
    Converts a Windows build number to operating system release information.

    .DESCRIPTION
    Maps a five-digit Windows build number to the operating system name,
    release version, and combined operating system label used by OSDCloud catalog
    records. The release comes from releases.json (Get-OSDCoreReleaseMap), then from
    the release in the ESD file name, then from a built-in list. A build with no known
    release uses the build number as its release, unless KnownOnly is set.

    .PARAMETER OSBuild
    Five-digit Windows build number to convert.

    .PARAMETER FileName
    ESD file name, such as 26300.9974.261109-1159.26h2_ge_release_svc_refresh_..._en-us.esd.

    .PARAMETER KnownOnly
    Returns nothing for a build with no known release.

    .EXAMPLE
    ConvertTo-OSDCoreOperatingSystemInfo -OSBuild '26300'

    Returns Windows 11 26H2 operating system release information.

    .INPUTS
    None
    You cannot pipe input to this function.

    .OUTPUTS
    PSCustomObject
    Operating system release information for a known build number.

    .LINK
    https://www.osdeploy.com/

    .NOTES
    Author: OSDeploy
    2026-09-25 - Initial version
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [ValidatePattern('^\d{5}$')]
        [string]$OSBuild,

        [string]$FileName,

        [switch]$KnownOnly
    )

    $Error.Clear()
    $OSName = if ([int]$OSBuild -ge 22000) { 'Windows 11' } else { 'Windows 10' }
    $OSVersion = $null

    # releases.json is kept current by a scheduled workflow from Microsoft's release-health pages
    $releaseMap = Get-OSDCoreReleaseMap
    if ($releaseMap.ContainsKey($OSBuild)) {
        $OSName = $releaseMap[$OSBuild].Version
        $OSVersion = $releaseMap[$OSBuild].ReleaseID
    }
    elseif ($FileName -match '^\d{5}\.\d+\.\d{6}-\d{4}\.(?<Release>\d{2}[hH]\d)_') {
        $OSVersion = $Matches['Release'].ToUpperInvariant()
    }
    else {
        $OSVersion = switch ($OSBuild) {
            '19045' { '22H2' }
            '22000' { '21H2' }
            '22621' { '22H2' }
            '22631' { '23H2' }
            '26100' { '24H2' }
            '26200' { '25H2' }
            '26300' { '26H2' }
            '28000' { '26H1' }
        }
    }
    if (-not $OSVersion) {
        if ($KnownOnly) { return }
        # An unnamed build is still listed, under its build number
        $OSVersion = $OSBuild
    }

    return [pscustomobject]@{
        OperatingSystem = "$OSName $OSVersion"
        OSName          = $OSName
        OSVersion       = $OSVersion
    }
}
