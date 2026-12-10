Describe 'Update-WindowsReleases' {
    BeforeAll {
        $script:Script = Join-Path $PSScriptRoot 'Update-WindowsReleases.ps1'
        $script:W10 = 'Version 22H2 (OS build 19045) Version 21H2 (OS build 19044) Version 21H1 (OS build 19043)'
        $script:W11 = 'Version 26H2 (OS build 26300) Version 25H2 (OS build 26200) Version 24H2 (OS build 26100)'
        function script:New-Repo {
            $root = Join-Path $TestDrive ([guid]::NewGuid())
            $null = New-Item (Join-Path $root 'core\operatingsystems') -ItemType Directory
            $osd = "{`r`n`t`"OSDCloud`": {`r`n        `"Values`": {`r`n            `"Name`": [`r`n                `"Windows 11 26H2 x64`",`r`n                `"Windows 10 22H2 x64`"`r`n            ],`r`n            `"NameARM64`": [`r`n                `"Windows 11 26H2 arm64`"`r`n            ],`r`n            `"ReleaseID`": [`r`n                `"26H2`",`r`n                `"22H2`"`r`n            ]`r`n        },`r`n        `"ValuesARM64`": {`r`n            `"Name`": [`r`n                `"Windows 11 26H2 arm64`"`r`n            ],`r`n            `"ReleaseID`": [`r`n                `"26H2`"`r`n            ]`r`n        }`r`n    }`r`n}`r`n"
            [IO.File]::WriteAllText((Join-Path $root 'OSD.json'), $osd)
            Set-Content (Join-Path $root 'core\operatingsystems\26300.9974.261109-1159.xml') '<Architecture>x64</Architecture><Architecture>ARM64</Architecture>'
            $root
        }
    }

    It 'writes the build map from both pages' {
        $repo = New-Repo
        & $script:Script -RepoRoot $repo -Html @{ 'Windows 10' = $script:W10; 'Windows 11' = $script:W11 } 6>$null
        $map = Get-Content (Join-Path $repo 'core\operatingsystems\releases.json') -Raw | ConvertFrom-Json -AsHashtable
        $map['26300'].ReleaseID | Should -Be '26H2'
        $map['19045'].Version | Should -Be 'Windows 10'
        $map.Count | Should -Be 6
    }

    It 'keeps entries Microsoft no longer lists' {
        $repo = New-Repo
        Set-Content (Join-Path $repo 'core\operatingsystems\releases.json') '{ "22000": { "Version": "Windows 11", "ReleaseID": "21H2" } }'
        & $script:Script -RepoRoot $repo -Html @{ 'Windows 10' = $script:W10; 'Windows 11' = $script:W11 } 6>$null
        (Get-Content (Join-Path $repo 'core\operatingsystems\releases.json') -Raw | ConvertFrom-Json -AsHashtable)['22000'].ReleaseID | Should -Be '21H2'
    }

    It 'adds a new release with a catalog to the top of every OSD.json list, and only once' {
        $repo = New-Repo
        Set-Content (Join-Path $repo 'core\operatingsystems\28100.1000.270915-1200.xml') '<Architecture>x64</Architecture><Architecture>ARM64</Architecture>'
        $w11 = $script:W11 + ' Version 27H2 (OS build 28100)'
        & $script:Script -RepoRoot $repo -Html @{ 'Windows 10' = $script:W10; 'Windows 11' = $w11 } 6>$null
        & $script:Script -RepoRoot $repo -Html @{ 'Windows 10' = $script:W10; 'Windows 11' = $w11 } 6>$null
        $osd = Get-Content (Join-Path $repo 'OSD.json') -Raw | ConvertFrom-Json
        $osd.OSDCloud.Values.Name | Should -Be @('Windows 11 27H2 x64', 'Windows 11 26H2 x64', 'Windows 10 22H2 x64')
        $osd.OSDCloud.Values.NameARM64 | Should -Be @('Windows 11 27H2 arm64', 'Windows 11 26H2 arm64')
        $osd.OSDCloud.Values.ReleaseID | Should -Be @('27H2', '26H2', '22H2')
        $osd.OSDCloud.ValuesARM64.Name[0] | Should -Be 'Windows 11 27H2 arm64'
        (Get-Content (Join-Path $repo 'OSD.json') -Raw) | Should -Match "`r`n                `"Windows 11 27H2 x64`",`r`n"
    }

    It 'does not add older releases that are missing from the lists' {
        $repo = New-Repo
        Set-Content (Join-Path $repo 'core\operatingsystems\26100.4349.250607-1500.xml') '<Architecture>x64</Architecture>'
        & $script:Script -RepoRoot $repo -Html @{ 'Windows 10' = $script:W10; 'Windows 11' = $script:W11 } 6>$null
        (Get-Content (Join-Path $repo 'OSD.json') -Raw | ConvertFrom-Json).OSDCloud.Values.Name | Should -Not -Contain 'Windows 11 24H2 x64'
    }

    It 'fails and changes nothing when a page has too few releases' {
        $repo = New-Repo
        { & $script:Script -RepoRoot $repo -Html @{ 'Windows 10' = 'nothing'; 'Windows 11' = $script:W11 } 6>$null } | Should -Throw
        Test-Path (Join-Path $repo 'core\operatingsystems\releases.json') | Should -BeFalse
    }
}
