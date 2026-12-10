BeforeAll {
    . $PSScriptRoot\Get-OSDCloudReleaseList.ps1
    function Get-OSDCloudOperatingSystems { param($OSArch) }
    function script:New-Os($Version, $ReleaseID, $Build) { [pscustomobject]@{ Version = $Version; ReleaseID = $ReleaseID; Build = $Build } }
}

Describe 'Get-OSDCloudReleaseList' {
    BeforeEach {
        $Global:OSDModuleResource = [pscustomobject]@{ OSDCloud = [pscustomobject]@{ Values = [pscustomobject]@{
                    Name      = @('Windows 11 26H2 x64', 'Windows 11 25H2 x64', 'Windows 10 22H2 x64')
                    NameARM64 = @('Windows 11 26H2 arm64')
                } } }
        Mock Get-OSDCloudOperatingSystems {
            New-Os 'Windows 11' '21H2' '22000.318'
            New-Os 'Windows 11' '26H2' '26300.9974'
            New-Os 'Windows 11' '26H2' '26300.9457'
            New-Os 'Windows 11' '25H2' '26200.9457'
            New-Os 'Windows 10' '22H2' '19045.3803'
        }
    }
    AfterAll { Remove-Variable -Name OSDModuleResource -Scope Global -ErrorAction Ignore }

    It 'returns the listed releases the catalog has, newest first' {
        Get-OSDCloudReleaseList | Should -Be @('Windows 11 26H2 x64', 'Windows 11 25H2 x64', 'Windows 10 22H2 x64')
    }
    It 'adds a catalog release newer than the newest listed one' {
        Mock Get-OSDCloudOperatingSystems { New-Os 'Windows 11' '27H2' '28100.1000'; New-Os 'Windows 11' '26H2' '26300.9974'; New-Os 'Windows 11' '21H2' '22000.318' }
        Get-OSDCloudReleaseList | Should -Be @('Windows 11 27H2 x64', 'Windows 11 26H2 x64')
    }
    It 'adds an unnamed build listed under its build number' {
        Mock Get-OSDCloudOperatingSystems { New-Os 'Windows 11' '28200' '28200.1'; New-Os 'Windows 11' '26H2' '26300.9974' }
        Get-OSDCloudReleaseList | Should -Be @('Windows 11 28200 x64', 'Windows 11 26H2 x64')
    }
    It 'drops listed releases that have no catalog' {
        Mock Get-OSDCloudOperatingSystems { New-Os 'Windows 11' '26H2' '26300.9974' }
        Get-OSDCloudReleaseList | Should -Be @('Windows 11 26H2 x64')
    }
    It 'returns everything with All' {
        Get-OSDCloudReleaseList -All | Should -Contain 'Windows 11 21H2 x64'
    }
    It 'returns release IDs and arm64 names' {
        Get-OSDCloudReleaseList -Property ReleaseID | Should -Be @('26H2', '25H2', '22H2')
        Get-OSDCloudReleaseList -Architecture arm64 | Should -Be @('Windows 11 26H2 arm64')
        Should -Invoke Get-OSDCloudOperatingSystems -ParameterFilter { $OSArch -eq 'arm64' }
    }
    It 'returns the OSD.json default when the catalog has it, else the newest' {
        $Global:OSDModuleResource.OSDCloud | Add-Member -NotePropertyName Default -NotePropertyValue ([pscustomobject]@{ Name = 'Windows 11 25H2 x64' })
        Get-OSDCloudReleaseList -Default | Should -Be 'Windows 11 25H2 x64'
        Get-OSDCloudReleaseList -Default -Property ReleaseID | Should -Be '25H2'
        $Global:OSDModuleResource.OSDCloud.Default.Name = 'Windows 11 99H9 x64'
        Get-OSDCloudReleaseList -Default | Should -Be 'Windows 11 26H2 x64'
    }
    It 'keeps the default on the preferred release when a newer one arrives' {
        $Global:OSDModuleResource.OSDCloud | Add-Member -NotePropertyName Default -NotePropertyValue ([pscustomobject]@{ Name = 'Windows 11 26H2 x64' })
        Mock Get-OSDCloudOperatingSystems { New-Os 'Windows 11' '27H2' '28100.1000'; New-Os 'Windows 11' '26H2' '26300.9974' }
        Get-OSDCloudReleaseList -Default | Should -Be 'Windows 11 26H2 x64'
    }
    It 'uses the whole catalog when OSD.json has no list' {
        $Global:OSDModuleResource = $null
        Get-OSDCloudReleaseList | Should -HaveCount 4
    }
}
