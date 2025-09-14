function Get-EntraGroups {
    param(
        # A string that replaces the @example.com part of an email
        # To be used as a mail nickname
        [String]$Filter,
        [String]$Select,
        [String]$Name
    )
    # Requires Import-Module Microsoft.Graph.Authentication
    # Returns a custom object with the following properties
    # graph - A array of PSCustomObject of groups
    # timestamp - A string representation of when the report was run
    # disconnect - The output from disconnect-mggraph

    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")
    Write-Host "Connecting to $Name"
    # API docs found here https://learn.microsoft.com/en-us/graph/api/group-list?view=graph-rest-1.0&tabs=http
    try{
        Connect-MgGraph
    } catch {
        Write-Host $_.Exception.Message
        return
    }

    # Build the query and send it
    Write-Host "Getting groups"
    if($Select){
        $select = '$select=' + $Selects
    }
    if($Filter){
        $filter = '$filter=' + $Filter
    }
    $uri = "https://graph.microsoft.com/v1.0/groups?$select&$filter&`$count=true"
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
    $graphGroups = @()
    foreach($group in $fullResponse){
        $group = [pscustomobject]$group
        # Customize output here

        $graphGroups += $group
    }

    #Normalize all objects in an array of objects
    $props = $graphGroups.ForEach{ $_.PSObject.Properties.Name } | Select-Object -Unique
    $normalizedGraphGroups = $graphGroups | Select-Object $props

    return [PSCustomObject]@{
        graph = $normalizedGraphGroups
        timestamp = $timestamp
        disconnect = if(-not $NoDisconnect){$(Disconnect-MgGraph)}
    }
}

$groupsParams = @{
   Filter = "startswith(displayName, 'azure_')"
   Select = "id,displayName"
   Name = "Cloud"
}
$groups = Get-EntraGroups @groupsParams