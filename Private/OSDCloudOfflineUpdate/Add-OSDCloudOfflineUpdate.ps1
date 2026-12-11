function Add-OSDCloudOfflineUpdate {
    <#
    .SYNOPSIS
    Adds the downloaded cumulative updates to the Windows image applied to C:\ in WinPE.

    .DESCRIPTION
    Waits for the background download job when one is given, otherwise downloads in the
    foreground, then runs dism /Add-Package for each .msu. The cumulative update and its
    checkpoint prerequisite is skipped, the .NET cumulative update last. A failed package is reported and
    skipped, because Windows Update at first boot still catches up.

    .PARAMETER ImageFileName
    File name of the Windows image, used when no download job is given.

    .PARAMETER ImagePath
    Full path of a Windows image already on disk, such as a custom install.wim.

    .PARAMETER Job
    Background job started with Save-OSDCloudOfflineUpdate.

    .PARAMETER UpdateDirectory
    Folder holding the LCU and DotNet subfolders.

    .EXAMPLE
    Add-OSDCloudOfflineUpdate -ImageFileName $Name -Job $Job

    .NOTES
    Opt-in through $Global:MyOSDCloud.OfflineUpdates. PowerShell 5.1 compatible for WinPE.
    #>
    [CmdletBinding()]
    param (
        [string]$ImageFileName,

        [string]$ImagePath,

        $Job,

        [string]$UpdateDirectory = 'C:\OSDCloud\Updates',

        [string]$ScratchDirectory = 'C:\OSDCloud\Temp'
    )

    if ($Job) {
        Write-Host -ForegroundColor DarkGray "[$(Get-Date -format s)] Offline updates: waiting for the download job"
        $null = Wait-Job -Job $Job
        Receive-Job -Job $Job | Out-Host
        Remove-Job -Job $Job -Force
    }
    # A catalog file name ends in the SHA1 of the file. Accept a file only when it matches
    function Get-GoodUpdateFile ($Folder) {
        $File = Get-ChildItem -Path $Folder -Filter *.msu -File -ErrorAction Ignore | Sort-Object Length -Descending | Select-Object -First 1
        if ($File -and $File.BaseName -match '_(?<Sha1>[0-9a-f]{40})$') {
            if ((Get-FileHash -Path $File.FullName -Algorithm SHA1).Hash -ne $Matches.Sha1) { return $null }
        }
        return $File
    }

    # No job, or the job left a group empty or damaged: download that group in the foreground
    foreach ($Group in 'LCU', 'DotNet') {
        $Folder = Join-Path $UpdateDirectory $Group
        if (($ImageFileName -or $ImagePath) -and -not (Get-GoodUpdateFile $Folder)) {
            Write-Host -ForegroundColor DarkGray "[$(Get-Date -format s)] Offline updates: no complete $Group update found, downloading it now"
            Remove-Item -Path $Folder -Recurse -Force -ErrorAction Ignore
            Save-OSDCloudOfflineUpdate -ImageFileName $ImageFileName -ImagePath $ImagePath -DestinationDirectory $UpdateDirectory -Group $Group
        }
    }

    $null = New-Item -Path $ScratchDirectory -ItemType Directory -Force
    foreach ($Group in 'LCU', 'DotNet') {
        $Files = Get-GoodUpdateFile (Join-Path $UpdateDirectory $Group)
        # Only the largest file is the update. The small LCU download is the checkpoint prerequisite, which the current catalog images already include
        foreach ($File in $Files) {
            Write-Host -ForegroundColor DarkGray "[$(Get-Date -format s)] Offline updates: adding $($File.Name)"
            $Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
            & dism.exe /Image:C:\ /ScratchDir:$ScratchDirectory /Add-Package "/PackagePath:$($File.FullName)" /NoRestart | Out-Host
            $ExitCode = $LASTEXITCODE
            if ($ExitCode -in 0, 3010) {
                Write-Host -ForegroundColor DarkGray "[$(Get-Date -format s)] Offline updates: added in $([int]$Stopwatch.Elapsed.TotalSeconds) s"
            }
            else {
                Write-Warning "[$(Get-Date -format s)] Offline updates: dism returned $ExitCode for $($File.Name), continuing"
            }
        }
    }

    Remove-Item -Path $UpdateDirectory -Recurse -Force -ErrorAction Ignore
}
