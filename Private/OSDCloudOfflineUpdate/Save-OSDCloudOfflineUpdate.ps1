function Save-OSDCloudOfflineUpdate {
    <#
    .SYNOPSIS
    Downloads the latest cumulative update and .NET cumulative update for a Windows image.

    .DESCRIPTION
    Works out the Windows release from the image file name (for example 26200.9457...esd is
    Windows 11 25H2) and downloads the latest cumulative update, its checkpoint prerequisite
    and the latest .NET Framework cumulative update from the Microsoft Update Catalog.
    Run it in a background job so it overlaps the Windows image download.

    .PARAMETER ImageFileName
    File name of the Windows image. The leading build number and the architecture are read from it.

    .PARAMETER Group
    Which updates to download, LCU and/or DotNet. Both by default.

    .PARAMETER DestinationDirectory
    Folder that receives the updates. LCU and DotNet subfolders are created.

    .EXAMPLE
    Save-OSDCloudOfflineUpdate -ImageFileName '26200.9457.260913-0221.25h2_ge_release_svc_refresh_CLIENTBUSINESS_VOL_x64FRE_en-us.esd'

    .NOTES
    Opt-in through $Global:MyOSDCloud.OfflineUpdates. PowerShell 5.1 compatible for WinPE.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$ImageFileName,

        [string]$DestinationDirectory = 'C:\OSDCloud\Updates',

        [ValidateSet('LCU', 'DotNet')]
        [string[]]$Group = @('LCU', 'DotNet')
    )

    if ($ImageFileName -notmatch '^(?<Build>\d{5})\.') {
        Write-Warning "[$(Get-Date -format s)] Offline updates: cannot read a build number from $ImageFileName"
        return
    }
    $Build = $Matches.Build
    if ($ImageFileName -match 'A64|arm64') {
        Write-Warning "[$(Get-Date -format s)] Offline updates: ARM64 images are not supported, skipping"
        return
    }

    $Map = @{
        '19045' = @('Windows 10', '22H2')
        '22000' = @('Windows 11', '21H2')
        '22621' = @('Windows 11', '22H2')
        '22631' = @('Windows 11', '23H2')
        '26100' = @('Windows 11', '24H2')
        '26200' = @('Windows 11', '25H2')
        '26300' = @('Windows 11', '26H2')
    }
    if (-not $Map.ContainsKey($Build)) {
        Write-Warning "[$(Get-Date -format s)] Offline updates: no known release for build $Build, skipping"
        return
    }
    $OS = $Map[$Build][0]
    $Release = $Map[$Build][1]

    foreach ($Item in @(@('LCU', 'LCU'), @('DotNetCU', 'DotNet'))) {
        if ($Item[1] -notin $Group) { continue }
        $Folder = Join-Path $DestinationDirectory $Item[1]
        $null = New-Item -Path $Folder -ItemType Directory -Force
        Write-Host -ForegroundColor DarkGray "[$(Get-Date -format s)] Offline updates: downloading $($Item[0]) for $OS $Release to $Folder"
        try {
            Save-MsUpCatUpdate -OS $OS -Arch x64 -Build $Release -Category $Item[0] -DestinationDirectory $Folder -Latest -ErrorAction Stop
        }
        catch {
            Write-Warning "[$(Get-Date -format s)] Offline updates: $($Item[0]) download failed. $_"
        }
    }
}
