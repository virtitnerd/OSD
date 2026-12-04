<#
.SYNOPSIS
Downloads a file from the internet and returns a Get-Item Object
.DESCRIPTION
Downloads a file from the internet and returns a Get-Item Object
.LINK
https://github.com/OSDeploy/OSD/tree/master/docs
#>
function Save-WebFile {
<#
.SYNOPSIS
Saves WebFile content.

.DESCRIPTION
Writes WebFile output to disk or another target defined by parameters.

.EXAMPLE
Save-WebFile
Demonstrates a common way to run Save-WebFile.

.LINK
https://github.com/OSDeploy/OSD/tree/master/docs

.NOTES
Author: David Segura - Recast Software
2026-07-13 - Initial help block created
2026-07-13 - Refined generated help text
#>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo])]
    param
    (
        [Parameter(Position = 0, Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('FileUri')]
        [System.String]
        $SourceUrl,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('FileName')]
        [System.String]
        $DestinationName,

        [Alias('Path')]
        [System.String]
        $DestinationDirectory = (Join-Path $env:TEMP 'OSD'),

        #Overwrite the file if it exists already
        #The default action is to skip the download
        [System.Management.Automation.SwitchParameter]
        $Overwrite,

        [System.Management.Automation.SwitchParameter]
        $WebClient,

        # Parallel curl range requests for large files on servers that accept ranges, 1 turns it off
        [ValidateRange(1, 16)]
        [System.Int32]
        $Connections = 4
    )
    #=================================================
    #	Values
    #=================================================
    Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] SourceUrl: $SourceUrl"
    Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] DestinationName: $DestinationName"
    Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] DestinationDirectory: $DestinationDirectory"
    Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Overwrite: $Overwrite"
    Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] WebClient: $WebClient"
    Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Connections: $Connections"
    #=================================================
    #	DestinationDirectory
    #=================================================
    if (Test-Path "$DestinationDirectory") {
        Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Directory already exists at $DestinationDirectory"
    }
    else {
        New-Item -Path "$DestinationDirectory" -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }
    #=================================================
    #	Test File
    #=================================================
    $DestinationNewItem = New-Item -Path (Join-Path $DestinationDirectory "$(Get-Random).txt") -ItemType File

    if (Test-Path $DestinationNewItem.FullName) {
        $DestinationDirectory = $DestinationNewItem | Select-Object -ExpandProperty Directory
        Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Destination Directory is writable at $DestinationDirectory"
        Remove-Item -Path $DestinationNewItem.FullName -Force | Out-Null
    }
    else {
        Write-Warning "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Unable to write to Destination Directory"
        break
    }
    #=================================================
    #	DestinationName
    #=================================================
    if ($PSBoundParameters['DestinationName']) {
    }
    else {
        $DestinationNameUri = $SourceUrl -as [System.Uri] # Convert to Uri so we can ignore any query string
        $DestinationName = $DestinationNameUri.AbsolutePath.Split('/')[-1]
    }
    Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] DestinationName: $DestinationName"
    #=================================================
    #	WebFileFullName
    #=================================================
    $DestinationDirectoryItem = (Get-Item $DestinationDirectory -Force).FullName
    $DestinationFullName = Join-Path $DestinationDirectoryItem $DestinationName
    #=================================================
    #	OverWrite
    #=================================================
    if ((-not ($PSBoundParameters['Overwrite'])) -and (Test-Path $DestinationFullName)) {
        Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] DestinationFullName already exists"
        Get-Item $DestinationFullName -Force
    }
    else {
        #=================================================
        #	Download
        #=================================================
        $SourceUrl = [Uri]::EscapeUriString($SourceUrl.Replace('~', 'OSDTILDEPLACEHOLDER').Replace('%', '~')).Replace('~', '%').Replace('OSDTILDEPLACEHOLDER', '~') # Substitute and replace '%' to avoid escaping os Azure SAS tokens, keeping a literal '~'
        Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Testing file at $SourceUrl"
        #=================================================
        #	Test for WebClient Proxy
        #=================================================
        # The system proxy object has no Address member, so ask it whether it serves this URL
        $ProxyServesSource = $false
        try {
            $SourceUri = [System.Uri]$SourceUrl
            $SystemProxy = [System.Net.WebRequest]::DefaultWebProxy
            if ($SystemProxy -and -not $SystemProxy.IsBypassed($SourceUri)) {
                $ProxyUri = $SystemProxy.GetProxy($SourceUri)
                $ProxyServesSource = [bool]($ProxyUri -and $ProxyUri.Authority -ne $SourceUri.Authority)
            }
        }
        catch { }
        $UseWebClient = $false
        if ($WebClient -eq $true) {
            $UseWebClient = $true
        }
        elseif ($ProxyServesSource) {
            $UseWebClient = $true
        }
        elseif (-not (Get-Command -Name 'curl.exe' -ErrorAction SilentlyContinue)) {
            $UseWebClient = $true
        }

        if ($UseWebClient -eq $true) {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            $Client = New-Object System.Net.WebClient
            try {
                $Client.DownloadFile($SourceUrl, $DestinationFullName)
            }
            catch {
                Remove-Item -Path $DestinationFullName -Force -ErrorAction Ignore
                throw
            }
            finally {
                $Client.Dispose()
            }
        }
        else {
            Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] cURL Source: $SourceUrl"
            Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Destination: $DestinationFullName"

            Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Requesing HTTP HEAD to get Content-Length and Accept-Ranges header"
            # Some servers and signed URLs reject HEAD. Carry on without the size so curl can still download.
            $remoteLength = [Int64]0
            $remoteAcceptsRanges = $false
            try {
                $remote = Invoke-WebRequest -UseBasicParsing -Method Head -Uri $SourceUrl -ErrorAction Stop
                $remoteLength = [Int64]($remote.Headers.'Content-Length' | Select-Object -First 1)
                $remoteAcceptsRanges = ($remote.Headers.'Accept-Ranges' | Select-Object -First 1) -eq 'bytes'
            }
            catch {
                Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] HTTP HEAD failed: $($_.Exception.Message)"
            }

            # Large files download faster over several connections, any failure falls back to one stream below
            $MultiConnectionDone = $false
            if (($Connections -gt 1) -and $remoteAcceptsRanges -and ($remoteLength -ge 100MB) -and ($host.name -notmatch 'PowerShell ISE Host')) {
                $PartSize = [Int64][Math]::Ceiling($remoteLength / $Connections)
                $Parts = foreach ($Index in 0..($Connections - 1)) {
                    $First = $Index * $PartSize
                    $Last = [Math]::Min($First + $PartSize, $remoteLength) - 1
                    [PSCustomObject]@{
                        Index  = $Index
                        First  = $First
                        Last   = $Last
                        Length = $Last - $First + 1
                        Path   = if ($Index -eq 0) { $DestinationFullName } else { "$DestinationFullName.part$Index" }
                    }
                }
                Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Downloading $remoteLength bytes over $Connections connections"
                try {
                    $Procs = foreach ($Part in $Parts) {
                        Remove-Item -Path $Part.Path -Force -ErrorAction Ignore
                        $CurlArgs = '--silent --show-error --fail --insecure --location --retry 3 --range {0}-{1} --output "{2}" --url "{3}"' -f $Part.First, $Part.Last, $Part.Path, $SourceUrl
                        Start-Process -FilePath 'curl.exe' -ArgumentList $CurlArgs -PassThru -WindowStyle Hidden
                    }
                    while (@($Procs | Where-Object { -not $_.HasExited }).Count -gt 0) {
                        $Done = [Int64]0
                        foreach ($Part in $Parts) { if (Test-Path -Path $Part.Path) { $Done += (Get-Item -Path $Part.Path -Force).Length } }
                        Write-Progress -Activity "Downloading $DestinationName" -Status ('{0:N0} of {1:N0} MB over {2} connections' -f ($Done / 1MB), ($remoteLength / 1MB), $Connections) -PercentComplete ([Math]::Min(100, [int](100 * $Done / $remoteLength)))
                        Start-Sleep -Milliseconds 500
                    }
                    Write-Progress -Activity "Downloading $DestinationName" -Completed
                    $PartsComplete = $true
                    foreach ($Part in $Parts) {
                        if (-not (Test-Path -Path $Part.Path) -or ((Get-Item -Path $Part.Path -Force).Length -ne $Part.Length)) { $PartsComplete = $false }
                    }
                    if ($PartsComplete) {
                        # The first part is already the destination file, append the others in order
                        $Out = [System.IO.File]::Open($DestinationFullName, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Write)
                        try {
                            [void]$Out.Seek(0, [System.IO.SeekOrigin]::End)
                            foreach ($Part in ($Parts | Where-Object { $_.Index -gt 0 })) {
                                $In = [System.IO.File]::OpenRead($Part.Path)
                                try { $In.CopyTo($Out, 4MB) } finally { $In.Dispose() }
                                Remove-Item -Path $Part.Path -Force
                            }
                        }
                        finally { $Out.Dispose() }
                        $MultiConnectionDone = ((Get-Item -Path $DestinationFullName -Force).Length -eq $remoteLength)
                    }
                }
                catch {
                    Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Multi-connection download failed: $($_.Exception.Message)"
                }
                if (-not $MultiConnectionDone) {
                    Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Multi-connection download did not complete, using one connection"
                    foreach ($Part in $Parts) { Remove-Item -Path $Part.Path -Force -ErrorAction Ignore }
                }
            }

            # In a background job curl's stderr progress becomes error records, and a caller's -ErrorAction Stop cut the download short
            # The length checks below still catch a real failure
            $CallerErrorActionPreference = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'

            if (-not $MultiConnectionDone) {
                # Call curl directly so a dollar sign or backtick in the URL or file name is not expanded
                if ($host.name -match 'PowerShell ISE Host') {
                    #PowerShell ISE will display a NativeCommandError, so progress will not be displayed
                    $Quiet = & curl.exe --insecure --fail --location --output $DestinationFullName --url $SourceUrl 2>&1
                }
                else {
                    & curl.exe --insecure --fail --location --output $DestinationFullName --url $SourceUrl
                }
            }

            #=================================================
            #	Continue interrupted download
            #=================================================
            if (Test-Path $DestinationFullName) {
                $localExists = $true
            }

            $RetryDelaySeconds = 1
            $MaxRetryCount = 10
            $RetryCount = 0
            while (
                $localExists `
                    -and ((Get-Item $DestinationFullName).Length -lt $remoteLength) `
                    -and $remoteAcceptsRanges `
                    -and ($RetryCount -lt $MaxRetryCount)
            ) {
                Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Download is incomplete, remote server accepts ranges, will retry in $RetryDelaySeconds second(s)"
                Start-Sleep -Seconds $RetryDelaySeconds
                $RetryDelaySeconds *= 2 # retry with exponential backoff
                $RetryCount += 1
                if ($host.name -match 'PowerShell ISE Host') {
                    #PowerShell ISE will display a NativeCommandError, so progress will not be displayed
                    $Quiet = & curl.exe --insecure --fail --location --continue-at - --output $DestinationFullName --url $SourceUrl 2>&1
                }
                else {
                    & curl.exe --insecure --fail --location --continue-at - --output $DestinationFullName --url $SourceUrl
                }
            }

            $ErrorActionPreference = $CallerErrorActionPreference

            if ($localExists -and ((Get-Item $DestinationFullName).Length -lt $remoteLength)) {
                Write-Verbose "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Download is incomplete after $RetryCount retries."
                # A truncated file must not be returned as a success, or reused by the next call without -Overwrite
                Remove-Item -Path $DestinationFullName -Force -ErrorAction Ignore
            }
        }
        #=================================================
        #	Return
        #=================================================
        if (Test-Path $DestinationFullName) {
            Get-Item $DestinationFullName -Force
        }
        else {
            Write-Warning "[$(Get-Date -format s)] [$($MyInvocation.MyCommand.Name)] Could not download $DestinationFullName"
            $null
        }
        #=================================================
    }
}
