function Get-OSDCloudReleaseList {
    <#
    .SYNOPSIS
    Returns the operating system names OSDCloud offers, newest first.

    .DESCRIPTION
    Starts from the OSD.json list (OSDCloud.Values.Name or NameARM64), keeps the entries the
    operating system catalog actually has, and adds any catalog release that is newer than the
    newest listed one. A new release therefore appears as soon as its catalog arrives, while
    older releases left out of OSD.json on purpose stay out of menus.

    .PARAMETER Architecture
    amd64 (or x64) returns names ending in x64, arm64 returns names ending in arm64.

    .PARAMETER Property
    Name returns 'Windows 11 26H2 x64' style names, ReleaseID returns '26H2' style values.

    .PARAMETER All
    Returns every release in the catalog, not only the listed and newer ones. Used to validate input.

    .PARAMETER Default
    Returns one value: the OSD.json default (OSDCloud.Default or DefaultARM64) when the catalog has it,
    otherwise the newest release. A new release is listed at once but only becomes the default by choice.

    .EXAMPLE
    Get-OSDCloudReleaseList

    .OUTPUTS
    System.String
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [ValidateSet('amd64', 'x64', 'arm64')]
        [string]$Architecture = 'amd64',

        [ValidateSet('Name', 'ReleaseID')]
        [string]$Property = 'Name',

        [switch]$All,

        [switch]$Default
    )
    $suffix = if ($Architecture -eq 'arm64') { 'arm64' } else { 'x64' }

    $catalog = @(Get-OSDCloudOperatingSystems -OSArch $suffix -ErrorAction SilentlyContinue |
        Where-Object { $_.Version -and $_.ReleaseID -and $_.Build } |
        Group-Object -Property Version, ReleaseID |
        ForEach-Object {
            $first = $_.Group[0]
            [pscustomobject]@{
                Name      = "$($first.Version) $($first.ReleaseID) $suffix"
                ReleaseID = $first.ReleaseID
                Build     = ($_.Group | ForEach-Object { [version]$_.Build } | Sort-Object -Descending | Select-Object -First 1)
            }
        } |
        Sort-Object -Property Build -Descending)

    $listed = if ($All) { @() } elseif ($Architecture -eq 'arm64') {
        @($Global:OSDModuleResource.OSDCloud.Values.NameARM64)
    }
    else {
        @($Global:OSDModuleResource.OSDCloud.Values.Name)
    }
    $listed = @($listed | Where-Object { $_ })

    $result = if ($listed.Count -eq 0) {
        $catalog
    }
    else {
        $known = @($catalog | Where-Object { $_.Name -in $listed })
        $newestListed = ($known | Select-Object -First 1).Build
        @($catalog | Where-Object { ($_.Name -in $listed) -or ($newestListed -and $_.Build -gt $newestListed) })
    }

    if ($Default) {
        $preferred = if ($Architecture -eq 'arm64') { $Global:OSDModuleResource.OSDCloud.DefaultARM64.Name } else { $Global:OSDModuleResource.OSDCloud.Default.Name }
        $pick = @($result | Where-Object { $_.Name -eq $preferred }) + @($result) | Select-Object -First 1
        return $(if ($pick) { $pick.$Property })
    }
    @($result | ForEach-Object { $_.$Property } | Select-Object -Unique)
}
