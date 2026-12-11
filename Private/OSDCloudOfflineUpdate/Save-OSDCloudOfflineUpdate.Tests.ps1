BeforeAll {
    . $PSScriptRoot\Save-OSDCloudOfflineUpdate.ps1
    . $PSScriptRoot\..\core-operatingsystem\ConvertTo-OSDCoreOperatingSystemInfo.ps1
    . $PSScriptRoot\..\core-operatingsystem\Get-OSDCoreReleaseMap.ps1
    function Save-MsUpCatUpdate { param($OS, $Arch, $Build, $Category, $DestinationDirectory, [switch]$Latest) }
    function Get-WindowsImage { param($ImagePath, $Index) }
}

Describe 'Save-OSDCloudOfflineUpdate' {
    BeforeEach {
        Mock Get-OSDCoreReleaseMap { @{ '28000' = [pscustomobject]@{ Version = 'Windows 11'; ReleaseID = '26H1' } } }
        Mock Save-MsUpCatUpdate { }
        Mock Write-Host { }
    }

    It 'reads build and architecture from a custom image, whatever its name' {
        Mock Get-WindowsImage { [pscustomobject]@{ Version = '10.0.28000.3501'; Architecture = 12 } }
        Save-OSDCloudOfflineUpdate -ImagePath 'D:\OSDCloud\OS\install.wim' -DestinationDirectory $TestDrive
        Should -Invoke Save-MsUpCatUpdate -Times 2 -ParameterFilter { $OS -eq 'Windows 11' -and $Build -eq '26H1' -and $Arch -eq 'arm64' }
    }

    It 'treats a custom x64 image as x64' {
        Mock Get-WindowsImage { [pscustomobject]@{ Version = '10.0.26300.9974'; Architecture = 9 } }
        Save-OSDCloudOfflineUpdate -ImagePath 'D:\OSDCloud\OS\custom.esd' -DestinationDirectory $TestDrive
        Should -Invoke Save-MsUpCatUpdate -Times 2 -ParameterFilter { $Build -eq '26H2' -and $Arch -eq 'x64' }
    }

    It 'falls back to the file name when the image cannot be read' {
        Mock Get-WindowsImage { throw 'no access' }
        Save-OSDCloudOfflineUpdate -ImagePath 'C:\OSDCloud\OS\26200.9457.260913-0221.25h2_ge_release_svc_refresh_CLIENTBUSINESS_VOL_A64FRE_en-us.esd' -DestinationDirectory $TestDrive -WarningAction SilentlyContinue
        Should -Invoke Save-MsUpCatUpdate -Times 2 -ParameterFilter { $Build -eq '25H2' -and $Arch -eq 'arm64' }
    }

    It 'uses the catalog file name when there is no image on disk' {
        Save-OSDCloudOfflineUpdate -ImageFileName '26300.9974.261109-1159.26h2_ge_release_svc_refresh_CLIENTBUSINESS_VOL_x64FRE_en-us.esd' -DestinationDirectory $TestDrive -Group LCU
        Should -Invoke Save-MsUpCatUpdate -Times 1 -ParameterFilter { $Build -eq '26H2' -and $Arch -eq 'x64' -and $Category -eq 'LCU' }
    }

    It 'reads the last image of a Microsoft ESD, not Windows Setup Media at index 1' {
        Mock Get-WindowsImage { [pscustomobject]@{ ImageIndex = 1 }; [pscustomobject]@{ ImageIndex = 2 }; [pscustomobject]@{ ImageIndex = 6 } } -ParameterFilter { -not $Index }
        Mock Get-WindowsImage { [pscustomobject]@{ Version = '10.0.26300.9974'; Architecture = 9 } } -ParameterFilter { $Index -eq 6 }
        Mock Get-WindowsImage { [pscustomobject]@{ Version = ''; Architecture = 9 } } -ParameterFilter { $Index -eq 1 }
        Save-OSDCloudOfflineUpdate -ImagePath 'C:\OSDCloud\OS\custom-image.esd' -DestinationDirectory $TestDrive
        Should -Invoke Save-MsUpCatUpdate -Times 2 -ParameterFilter { $Build -eq '26H2' }
    }

    It 'skips an image whose release is unknown' {
        Mock Get-WindowsImage { [pscustomobject]@{ Version = '10.0.29999.1'; Architecture = 9 } }
        Save-OSDCloudOfflineUpdate -ImagePath 'D:\OSDCloud\OS\install.wim' -DestinationDirectory $TestDrive -WarningAction SilentlyContinue
        Should -Invoke Save-MsUpCatUpdate -Times 0
    }
}
