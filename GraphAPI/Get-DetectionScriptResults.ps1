function Get-DeviceHealthScriptDeviceStates {
    param(
        [Parameter(Position=0, Mandatory=$true)][String]$DeviceHealthScriptId,
        [Switch]$NoDisconnect
    )
    # Requires Import-Module Microsoft.Graph.Authentication
    # Returns a custom object with the following properties
    # results - An array of PSCustomObject of script results that matches the graph api response by scriptId
    # withIssues - Results where the detection script was not successful or returned a value of 1.
    # timestamp - A string representation of when the report was run
    # disconnect - The output from disconnect-mggraph

    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")
    # API docs found here https://learn.microsoft.com/en-us/graph/api/intune-devices-devicehealthscriptdevicestate-list?view=graph-rest-beta&viewFallbackFrom=graph-rest-1.0
    try{
        $Scopes = "DeviceManagementConfiguration.Read.All"
        Connect-MgGraph -Scopes $scopes
    } catch {
        Write-Host $_.Exception.Message
        return
    }

    # Build the query and send it
    Write-Host "Getting Healthscript results for $DeviceHealthScriptId"
    $uri = "https://graph.microsoft.com/beta/deviceManagement/deviceHealthScripts/$DeviceHealthScriptId/deviceRunStates"
    $headers = @{"ConsistencyLevel" = "eventual"}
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
        withIssues = $normalizedGraphDevices |Where-Object {$_.detectionState -ne "success" -or $_.preRemediationDetectionScriptOutput -eq 1}
        timestamp = $timestamp
        disconnect = if(-not $NoDisconnect){$(Disconnect-MgGraph)}
    }
}

# $deviceHealthScriptDeviceStates = Get-DeviceHealthScriptDeviceStates -DeviceHealthScriptId "your-script-id-here"