function Step-OSDCloudClearDeploymentDisk {
    [CmdletBinding()]
    param (
        # We should always confirm to Clear-Disk as this is destructive
        [System.Boolean]
        $Confirm = $true
    )
    #=================================================
    Write-Host -ForegroundColor DarkGray "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)]"
    #=================================================
    if ($env:SystemDrive -ne 'X:') {
        Write-Host -ForegroundColor DarkGray "[$(Get-Date -format s)] Skip. Not running in WinPE (X:)"
        return
    }
    #=================================================
    # Only ever clear the selected deployment disk. Without a DiskNumber, Clear-DeviceLocalDisk clears every non-boot, non-USB disk.
    $DiskNumber = $global:RecastOSDCloud.DeploymentDiskObject.DiskNumber
    if ($null -eq $DiskNumber) {
        throw "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] No deployment disk was selected. Refusing to clear any disk."
    }

    Clear-DeviceLocalDisk -DiskNumber $DiskNumber -Force -NoResults -Confirm:$Confirm -ErrorAction Stop
    #=================================================
    Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] End"
    #=================================================
}
