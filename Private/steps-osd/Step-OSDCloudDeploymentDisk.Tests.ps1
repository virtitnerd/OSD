BeforeAll {
    . "$PSScriptRoot\Step-OSDCloudClearDeploymentDisk.ps1"
    . "$PSScriptRoot\Step-OSDCloudPartitionDeploymentDisk.ps1"
    function Clear-DeviceLocalDisk { [CmdletBinding(SupportsShouldProcess)] param($DiskNumber, [switch]$Force, [switch]$NoResults) }
    function New-OSDCloudDisk { [CmdletBinding()] param($PartitionStyle, $DiskNumber, $SizeRecovery, [switch]$NoRecoveryPartition, [switch]$Force) }
    $script:SavedSystemDrive = $env:SystemDrive
    $env:SystemDrive = 'X:'
}
AfterAll { $env:SystemDrive = $script:SavedSystemDrive }

Describe 'Step-OSDCloudClearDeploymentDisk' {
    BeforeEach { Mock Write-Host {}; Mock Clear-DeviceLocalDisk {} }

    It 'clears only the selected deployment disk' {
        $global:RecastOSDCloud = @{ DeploymentDiskObject = [pscustomobject]@{ DiskNumber = 2 } }
        Step-OSDCloudClearDeploymentDisk -Confirm $false
        Should -Invoke Clear-DeviceLocalDisk -Times 1 -ParameterFilter { $DiskNumber -eq 2 }
    }
    It 'treats disk 0 as a real disk' {
        $global:RecastOSDCloud = @{ DeploymentDiskObject = [pscustomobject]@{ DiskNumber = 0 } }
        Step-OSDCloudClearDeploymentDisk -Confirm $false
        Should -Invoke Clear-DeviceLocalDisk -Times 1 -ParameterFilter { $DiskNumber -eq 0 }
    }
    It 'refuses to clear anything when no disk was selected' {
        $global:RecastOSDCloud = @{ DeploymentDiskObject = $null }
        { Step-OSDCloudClearDeploymentDisk -Confirm $false } | Should -Throw
        Should -Invoke Clear-DeviceLocalDisk -Times 0
    }
}

Describe 'Step-OSDCloudPartitionDeploymentDisk' {
    BeforeEach { Mock Write-Host {}; Mock New-OSDCloudDisk {} }

    It 'passes disk 0 on a physical machine' {
        $global:OSDCoreDevice = [pscustomobject]@{ IsVM = $false }
        $global:RecastOSDCloud = @{ DeploymentDiskObject = [pscustomobject]@{ DiskNumber = 0 } }
        Step-OSDCloudPartitionDeploymentDisk
        Should -Invoke New-OSDCloudDisk -Times 1 -ParameterFilter { $DiskNumber -eq 0 -and $SizeRecovery }
    }
    It 'passes the selected disk on a VM too' {
        $global:OSDCoreDevice = [pscustomobject]@{ IsVM = $true }
        $global:RecastOSDCloud = @{ DeploymentDiskObject = [pscustomobject]@{ DiskNumber = 1 } }
        Step-OSDCloudPartitionDeploymentDisk
        Should -Invoke New-OSDCloudDisk -Times 1 -ParameterFilter { $DiskNumber -eq 1 -and $NoRecoveryPartition }
    }
    It 'does not pass a disk number when none was selected' {
        $global:OSDCoreDevice = [pscustomobject]@{ IsVM = $false }
        $global:RecastOSDCloud = @{ DeploymentDiskObject = $null }
        Step-OSDCloudPartitionDeploymentDisk
        Should -Invoke New-OSDCloudDisk -Times 1 -ParameterFilter { $null -eq $DiskNumber }
    }
}
