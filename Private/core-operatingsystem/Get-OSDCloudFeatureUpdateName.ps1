function Get-OSDCloudFeatureUpdateName {
    <#
    .SYNOPSIS
    Returns every OSName that Get-FeatureUpdate and Save-FeatureUpdate accept.

    .DESCRIPTION
    Each catalog release in its x64, amd64 and arm64 forms, such as 'Windows 11 26H2 amd64'.

    .OUTPUTS
    System.String
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param ()
    $x64 = @(Get-OSDCloudReleaseList -All)
    @(
        $x64 | ForEach-Object { $_ -replace ' x64$', ' amd64' }
        Get-OSDCloudReleaseList -All -Architecture arm64
        $x64
    )
}
