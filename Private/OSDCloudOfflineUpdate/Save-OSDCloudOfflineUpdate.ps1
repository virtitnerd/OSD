function Save-OSDCloudOfflineUpdate {
    <#
    .SYNOPSIS
    Downloads the latest cumulative update and .NET cumulative update for a Windows image.

    .DESCRIPTION
    Works out the Windows release and architecture from the image (a custom image on disk) or
    from its file name (for example 26200.9457...x64FRE...esd is Windows 11 25H2 x64), then
    downloads the latest cumulative update and the latest .NET Framework cumulative update
    for x64 or arm64 from the Microsoft Update Catalog.
    Run it in a background job so it overlaps the Windows image download.

    .PARAMETER ImageFileName
    File name of the Windows image. The leading build number and the architecture are read from it.

    .PARAMETER ImagePath
    Full path of a Windows image that is already on disk, such as a custom install.wim. The build and
    architecture are read from the image itself, so its file name does not matter.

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
        [string]$ImageFileName,

        [string]$ImagePath,

        [string]$DestinationDirectory = 'C:\OSDCloud\Updates',

        [ValidateSet('LCU', 'DotNet')]
        [string[]]$Group = @('LCU', 'DotNet')
    )

    $Build = $null
    $Arch = 'x64'
    if ($ImagePath) {
        if (-not $ImageFileName) { $ImageFileName = Split-Path -Path $ImagePath -Leaf }
        # A custom image can have any name, so ask the image (Architecture 12 is ARM64)
        # The last index is always an edition; index 1 of a Microsoft ESD is Windows Setup Media, which has no Windows build
        try {
            $LastIndex = (Get-WindowsImage -ImagePath $ImagePath -ErrorAction Stop | Measure-Object -Property ImageIndex -Maximum).Maximum
            $Image = Get-WindowsImage -ImagePath $ImagePath -Index $LastIndex -ErrorAction Stop
            if ([string]$Image.Version -match '^\d+\.\d+\.(?<Build>\d{5})') { $Build = $Matches.Build }
            if ([int]$Image.Architecture -eq 12) { $Arch = 'arm64' }
        }
        catch {
            Write-Warning "[$(Get-Date -format s)] Offline updates: cannot read $ImagePath. $_"
        }
    }
    if (-not $Build) {
        if ($ImageFileName -notmatch '^(?<Build>\d{5})\.') {
            Write-Warning "[$(Get-Date -format s)] Offline updates: cannot read a build number from $ImageFileName"
            return
        }
        $Build = $Matches.Build
        if ($ImageFileName -match 'A64FRE|arm64') { $Arch = 'arm64' }
    }

    $Info = ConvertTo-OSDCoreOperatingSystemInfo -OSBuild $Build -FileName $ImageFileName -KnownOnly
    if (-not $Info) {
        Write-Warning "[$(Get-Date -format s)] Offline updates: no known release for build $Build, skipping"
        return
    }
    $OS = $Info.OSName
    $Release = $Info.OSVersion

    foreach ($Item in @(@('LCU', 'LCU'), @('DotNetCU', 'DotNet'))) {
        if ($Item[1] -notin $Group) { continue }
        $Folder = Join-Path $DestinationDirectory $Item[1]
        $null = New-Item -Path $Folder -ItemType Directory -Force
        Write-Host -ForegroundColor DarkGray "[$(Get-Date -format s)] Offline updates: downloading $($Item[0]) for $OS $Release $Arch to $Folder"
        try {
            Save-MsUpCatUpdate -OS $OS -Arch $Arch -Build $Release -Category $Item[0] -DestinationDirectory $Folder -Latest -ErrorAction Stop
        }
        catch {
            Write-Warning "[$(Get-Date -format s)] Offline updates: $($Item[0]) download failed. $_"
        }
    }
}
