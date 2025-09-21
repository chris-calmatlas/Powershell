. .\GraphAPI\Get-DetectionScriptResults.ps1
. .\GraphAPI\Get-IntuneDevices.ps1
. .\GraphAPI\Get-AzureRegisteredDevices.ps1
. .\Tools\Format-NormalizeObject.ps1

function Invoke-Win11StagingPreCheck{
    param(
        [Parameter(Mandatory=$true)][Array]$ComputerList,
        [Parameter(Mandatory=$true)][Array]$IntuneDevices,
        [Parameter(Mandatory=$true)][Array]$AzureDevices,
        [Array]$FailedRemoveUmbrella
    )
    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")
    $report = @()
    foreach($computerName in $computerList){
        $onPremDN = (Get-ADComputer -Filter "Name -eq `'$computerName`'" -Properties DistinguishedName).DistinguishedName
        $intuneMatch = $IntuneDevices|Where-Object{$_.deviceName -eq $computerName}
        if($intuneMatch){
            # Get the latest check in if there are duplicates. 
            if($intuneMatch.count -gt 1){
                $intuneDevice = ($intuneMatch|Sort-Object -Descending -Property "lastSyncDateTime")[0]
            } else {
                $intuneDevice = $intuneMatch
            }
            # Assume success
            Add-Member -InputObject $intuneDevice -NotePropertyName "Ready" -NotePropertyValue $true
            Add-Member -InputObject $intuneDevice -NotePropertyName "InIntune" -NotePropertyValue $true

            # On prem info
            Add-Member -InputObject $intuneDevice -NotePropertyName "OnPremDN" -NotePropertyValue $onPremDN

            # Include Azure object ID for bulk group adds 
            $azureObjectId = ($AzureDevices|Where-Object{$_.deviceId -eq $intuneDevice.azureADDeviceId}).id
            Add-Member -InputObject $intuneDevice -NotePropertyName "AzureObjectId" -NotePropertyValue $azureObjectId

            # Convert freespace to GB
            $freeStorageSpaceInGB = [math]::Round($intuneDevice.FreeStorageSpaceInBytes / 1Gb, 0)
            Add-Member -InputObject $intuneDevice -NotePropertyName "FreeStorageSpaceInGB" -NotePropertyValue $freeStorageSpaceInGB
            $intuneDevice.PSObject.Properties.Remove("FreeStorageSpaceInBytes")

            # Check free space
            Add-Member -InputObject $intuneDevice -NotePropertyName "HasFreeSpace" -NotePropertyValue $($freeStorageSpaceInGB -ge 50)
            if(-Not $intuneDevice.HasFreeSpace){$intuneDevice.Ready = $false}

            # Check for umbrella
            if($FailedRemoveUmbrella){
                Add-Member -InputObject $intuneDevice -NotePropertyName "UmbrellaRemoved" -NotePropertyValue $(-Not ($FailedRemoveUmbrella|Where-Object{$_.id.endswith($intuneDevice.id)}))
                if(-not $intuneDevice.UmbrellaRemoved){$intuneDevice.Ready = $false}
            }

            # lastSyncDateTime is less than 90 days
            $dateThreshold = (Get-Date).addDays(-90)
            Add-Member -InputObject $intuneDevice -NotePropertyName "RecentCheckIn" -NotePropertyValue $((Get-Date -Date $intuneDevice.lastSyncDateTime) -ge $dateThreshold)
            if(-not $intuneDevice.RecentCheckIn){$intuneDevice.Ready = $false}
            
            $report += $intuneDevice
        } else {
            $report += [PSCustomObject]@{
                deviceName = $computer
                InIntune = $false
                Ready = $false
                OnPremDN = $onPremDN
            } 
        }
    }
    return [PSCustomObject]@{
        report = Format-NormalizeObject -InputObject $report|Select-Object DeviceName, Ready, InIntune, * -ErrorAction SilentlyContinue
        timestamp = $timestamp
        disconnect = if(-not $NoDisconnect){$(Disconnect-MgGraph)}
    }
}

#Get info
# Intune managed devices
$intuneDeviceParams = @{
    Filter = "operatingSystem eq 'Windows'"
    Select = "deviceName,manufacturer,model,freeStorageSpaceInBytes,lastSyncDateTime,deviceEnrollmentType,id,azureADDeviceId"
    NoDisconnect = $true
}
$intuneDevices = Get-IntuneDevices @intuneDeviceParams

# Azure registered devices
$azureDeviceParams = @{
    Filter = "isManaged eq true and operatingSystem eq 'Windows'"
    Select = "displayName,accountEnabled,deviceId,id"
    NoDisconnect = $true
}
$azureDevices = Get-AzureRegisteredDevices @azureDeviceParams

$RemoveUmbrellaResults = Get-DeviceHealthScriptDeviceStates -DeviceHealthScriptId "device-script-id-here" -NoDisconnect

#Build a report
$reportParams = @{
    #ComputerList = @("workstation01", "workstation02")
    ComputerList = get-content -Path "c:\Temp\computers.txt"
    IntuneDevices = $intuneDevices.results
    AzureDevices = $azureDevices.results
    FailedRemoveUmbrella = $RemoveUmbrellaResults.withIssues
}

$preCheck = Invoke-Win11StagingPreCheck @reportParams

$preCheck.report|Export-Csv -Path "c:\temp\Win11ReadinessReport_$($preCheck.timestamp).csv" -NoTypeInformation
$preCheck.report|Where-Object{$_.Ready}|Export-Csv -Path "c:\temp\Win11Ready_$($preCheck.timestamp).csv" -NoTypeInformation
$preCheck.report|Where-Object{-Not $_.Ready}|Export-Csv -Path "c:\temp\Win11NotReady_$($preCheck.timestamp).csv" -NoTypeInformation