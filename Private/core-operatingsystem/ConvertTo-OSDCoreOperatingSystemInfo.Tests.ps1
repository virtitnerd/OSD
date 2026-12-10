BeforeAll {
    . $PSScriptRoot\ConvertTo-OSDCoreOperatingSystemInfo.ps1
    . $PSScriptRoot\Get-OSDCoreReleaseMap.ps1
}

Describe 'ConvertTo-OSDCoreOperatingSystemInfo' {
    Context 'with a release map' {
        BeforeAll {
            Mock Get-OSDCoreReleaseMap { @{ '28100' = [pscustomobject]@{ Version = 'Windows 11'; ReleaseID = '27H2' } } }
        }
        It 'uses the map first' {
            (ConvertTo-OSDCoreOperatingSystemInfo -OSBuild '28100').OperatingSystem | Should -Be 'Windows 11 27H2'
        }
        It 'prefers the map over the file name' {
            (ConvertTo-OSDCoreOperatingSystemInfo -OSBuild '28100' -FileName '28100.1.270915-1200.99h9_x_CLIENTBUSINESS_VOL_x64FRE_en-us.esd').OSVersion | Should -Be '27H2'
        }
    }

    Context 'without a release map' {
        BeforeAll {
            Mock Get-OSDCoreReleaseMap { @{} }
        }
        It 'reads the release from the ESD file name' {
            $result = ConvertTo-OSDCoreOperatingSystemInfo -OSBuild '28100' -FileName '28100.1000.270915-1200.27h2_ge_release_svc_refresh_CLIENTBUSINESS_VOL_x64FRE_en-us.esd'
            $result.OSName | Should -Be 'Windows 11'
            $result.OSVersion | Should -Be '27H2'
        }
        It 'falls back to the built-in list when the file name has no release' {
            (ConvertTo-OSDCoreOperatingSystemInfo -OSBuild '26100' -FileName '26100.4349.250607-1500.ge_release_svc_refresh_CLIENTCHINA_RET_x64FRE_zh-cn.esd').OSVersion | Should -Be '24H2'
            (ConvertTo-OSDCoreOperatingSystemInfo -OSBuild '19045').OperatingSystem | Should -Be 'Windows 10 22H2'
        }
        It 'keeps an unnamed build under its build number' {
            (ConvertTo-OSDCoreOperatingSystemInfo -OSBuild '28200' -FileName '28200.1.270915-1200.xx_release_CLIENTBUSINESS_VOL_x64FRE_en-us.esd').OperatingSystem | Should -Be 'Windows 11 28200'
        }
        It 'returns nothing for an unnamed build with KnownOnly' {
            ConvertTo-OSDCoreOperatingSystemInfo -OSBuild '28200' -KnownOnly | Should -BeNullOrEmpty
        }
    }
}

Describe 'Get-OSDCoreReleaseMap' {
    It 'merges files, later ones winning, and skips bad entries' {
        $a = Join-Path $TestDrive 'a.json'; $b = Join-Path $TestDrive 'b.json'
        Set-Content $a '{ "26300": { "Version": "Windows 11", "ReleaseID": "26H2" }, "bad": { "Version": "x", "ReleaseID": "y" } }'
        Set-Content $b '{ "26300": { "Version": "Windows 11", "ReleaseID": "26H2X" }, "28100": { "Version": "Windows 11", "ReleaseID": "27H2" } }'
        $map = Get-OSDCoreReleaseMap -Path $a, $b, (Join-Path $TestDrive 'missing.json')
        $map.Keys | Sort-Object | Should -Be @('26300', '28100')
        $map['26300'].ReleaseID | Should -Be '26H2X'
    }
    It 'warns and continues on an unreadable file' {
        $bad = Join-Path $TestDrive 'bad.json'
        Set-Content $bad '{ not json'
        $map = Get-OSDCoreReleaseMap -Path $bad -WarningAction SilentlyContinue
        $map.Count | Should -Be 0
    }
}
