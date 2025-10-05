
function Test-PendingReboot{
    <#
        .SYNOPSIS
        Checks local host for pending reboot flags

        .DESCRIPTION
        Checks local host for pending reboot flags
        HKLM:\Software\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending
        HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired
        HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager
        \\.\root\ccm\clientsdk:CCM_ClientUtilities

        .INPUTS
        No inputs

        .OUTPUTS
        Boolean

        .LINK
        https://stackoverflow.com/a/47869761
    #>
    if (Get-ChildItem "HKLM:\Software\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending" -ErrorAction Ignore) { return $true }
    if (Get-Item "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired" -ErrorAction Ignore) { return $true }
    if (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager" -Name PendingFileRenameOperations -ErrorAction Ignore) { return $true }
    try { 
        $util = [wmiclass]"\\.\root\ccm\clientsdk:CCM_ClientUtilities"
        $status = $util.DetermineIfRebootPending()
        if (($null -ne $status) -and $status.RebootPending) {
            return $true
        }
    }
    catch { }

    return $false
}

Test-PendingReboot