function Get-IntuneDevices {
    param(
        [String]$Filter,
        [String]$Select,
        [Switch]$NoDisconnect
    )
    # Requires Import-Module Microsoft.Graph.Authentication
    # Returns a custom object with the following properties
    # results - A array of PSCustomObject of devices that matches the graph api response
    # timestamp - A string representation of when the report was run
    # disconnect - The output from disconnect-mggraph

    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")
    # API docs found here https://learn.microsoft.com/en-us/graph/api/intune-devices-manageddevice-get?view=graph-rest-beta
    try{
        $Scopes = "DeviceManagementConfiguration.Read.All"
        Connect-MgGraph -Scopes $scopes
    } catch {
        Write-Host $_.Exception.Message
        return
    }

    # Build the query and send it
    Write-Host "Getting Intune Devices"
    if($Select){
        $select = '$select=' + $Select
    }
    if($Filter){
        $filter = '$filter=' + $Filter
    }

    # Build the query and send it
    $uri = "https://graph.microsoft.com/beta/deviceManagement/managedDevices?$select&$filter"
    #$headers = @{"ConsistencyLevel" = "eventual"}
    try{
        $response = Invoke-MgGraphRequest -Uri $uri -Method GET -Headers $headers
    } catch {
        Write-Host $_.Exception.Message
        return [pscustomobject]@{
            error = "$($MyInvocation.MyCommand) : $($_.Exception.Message)"
        }
    }

    #Loop to handle paginated reponse
    $fullResponse = @()
    do {
        $fullResponse += $response.value
        #Check for another page
        if($response.'@odata.nextLink') { 
            Write-Host "Getting next Page"
            $response = Invoke-MgGraphRequest -Uri $response.'@odata.nextLink' 
        } else {
            $response = $null
        }
    } while ($response)
   
    Write-Host "Processing"
    $graphDevices = @()
    foreach($device in $fullResponse){
        $device = [pscustomobject]$device
        $graphDevices += $device
    }

    #Normalize all objects in an array of objects
    $props = $graphDevices.ForEach{ $_.PSObject.Properties.Name } | Select-Object -Unique
    $normalizedGraphDevices = $graphDevices | Select-Object $props

    return [PSCustomObject]@{
        results = $normalizedGraphDevices
        timestamp = $timestamp
        disconnect = if(-not $NoDisconnect){$(Disconnect-MgGraph)}
    }
}

$deviceParams = @{
    Filter = "operatingSystem eq 'Windows'"
    Select = "deviceName,userPrincipalName,manufacturer,model,freeStorageSpaceInBytes,lastSyncDateTime,deviceEnrollmentType,id"
 }
$intuneDevices = Get-IntuneDevices @deviceParams
$intuneDevices.results | Export-Csv -Path c:\temp\IntuneDevices-$($intuneDevices.timestamp).csv
