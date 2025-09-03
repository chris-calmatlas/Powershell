<#
.SYNOPSIS
    Get-ServerDNS - Gathers DNS settings from computers.
.DESCRIPTION
    This script gathers DNS settings from the specified computer(s)
.NOTES
    File Name: Get-ServerDNS.ps1
    Author: Karl Mitschke
    Requires: Powershell V2
    Created:  05/12/2010
    Modified: 12/23/2011
.LINK
    "http://unlockpowershell.wordpress.com/2010/05/12/powershell-wmi-gather-dns-settings-for-all-servers-2/"
    "http://gallery.technet.microsoft.com/Gather-DNS-settings-from-fec23eaa"

.EXAMPLE
C:\PS>.\Get-ServerDNS.ps1
Description
-----------
Gathers DNS settings from the local computer.
.EXAMPLE
C:\PS>.\Get-ServerDNS.ps1 -Computer Exch2010
Description
-----------
Gathers DNS settings from the computer Exch2010.
.EXAMPLE
C:\PS> Get-ExchangeServer | Get-ServerDNS.ps1
Description
-----------
Gathers DNS settings on all Exchange servers.
.EXAMPLE
C:\PS> $cred = Get-Credential -Credential mitschke\karlm
C:\PS>.\Get-ServerDNS.ps1 -ComputerName (Get-Content -Path ..\Servers.txt) -Credential $cred
Description
-----------
Gathers DNS settings on all servers in the file Servers.txt.
.PARAMETER ComputerName
    The Computer(s) to Gather DNS settings from. If not specified, defaults to the local computer.
.PARAMETER Credential
    The Credential to use. If not specified, runs under the current security context.
#>

[CmdletBinding(SupportsShouldProcess=$false, ConfirmImpact='Medium')]
param (
[parameter(
Mandatory=$false,
ValueFromPipeline=$true)
]
[String[]]$ComputerName=$Env:ComputerName,
[Parameter(
Position = 1,
Mandatory = $false
)]
$Credential
)
BEGIN{
   #region PSBoundParameters modification
    if ($Credential -ne $null -and $Credential.GetType().Name -eq "String"){
        $PSBoundParameters.Remove("Credential") | Out-Null
        $PSBoundParameters.Add("Credential", (Get-Credential -Credential $Credential))
    }
    #endregion
    $AllServers = @()
    $ServerObj  = @()
    $Member = @{
        MemberType = "NoteProperty"
        Force = $true
    }
}
PROCESS{
    $PSBoundParameters.Remove("ComputerName") | Out-Null
    foreach ($StrComputer in $ComputerName){
        $NetItems = $null
        Write-Progress -Status "Working on $StrComputer" -Activity "Gathering Data"
        $ServerObj = New-Object psObject
        $ServerObj | Add-Member @Member -Name "Hostname" -Value $StrComputer
        $NetItems = @(Get-WmiObject -Class Win32_NetworkAdapterConfiguration -Filter "IPEnabled = 'True'" -ComputerName $StrComputer @PSBoundParameters)
        $intRowNet = 0


        [STRING]$DNS = @()

        foreach ($objItem in $NetItems){
            if ($objItem.{DNSServerSearchOrder}.Count -gt 1){
                $TempDNSAddresses = [STRING]$objItem.DNSServerSearchOrder
                $TempDNSAddresses = $TempDNSAddresses.Replace(" ", " ; ")
                $DNS += $TempDNSAddresses +"; "
            }
            else{
                $DNS += $objItem.{DNSServerSearchOrder} +"; "
            }
            
            $intRowNet = $intRowNet + 1
        }

        $ServerObj | Add-Member @Member -Name "DNS" -Value $DNS

        $AllServers += $ServerObj
    }
}
END{
    Write-Output -InputObject $AllServers
}