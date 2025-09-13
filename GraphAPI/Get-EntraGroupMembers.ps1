function Get-EntraGroupMembers {
    param(
        # A string that replaces the @example.com part of an email
        # To be used as a mail nickname
        [String]$Filter,
        [String]$Select,
        [String]$Name,
        [Parameter(Mandatory=$true)][String]$GroupID
    )
    # Requires Import-Module Microsoft.Graph.Authentication
    # Returns a custom object with the following properties
    # graph - A array of PSCustomObject of group members that matches the graph api response
    # timestamp - A string representation of when the report was run
    # disconnect - The output from disconnect-mggraph

    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")
    Write-Host "Connecting to $Name"
    # API docs found here https://learn.microsoft.com/en-us/graph/api/group-list-members?view=graph-rest-1.0&tabs=http
    try{
        Connect-MgGraph
    } catch {
        Write-Host $_.Exception.Message
        return
    }

    # Build the query and send it
    Write-Host "Getting groups"
    if($Select){
        $select = '$select=' + $Select
    }
    if($Filter){
        $filter = '$filter=' + $Filter
    }
    $uri = "https://graph.microsoft.com/v1.0/groups/$GroupID/members?$select&$filter&`$count=true"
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
    $graphUsers = @()
    foreach($user in $fullResponse){
        $user = [pscustomobject]$user
        # Customize output here

        $graphUsers += $user
    }

    #Normalize all objects in an array of objects
    $props = $graphUsers.ForEach{ $_.PSObject.Properties.Name } | Select-Object -Unique
    $normalizedGraphUsers = $graphUsers | Select-Object $props

    return [PSCustomObject]@{
        graph = $normalizedGraphUsers
        timestamp = $timestamp
        disconnect = if(-not $NoDisconnect){$(Disconnect-MgGraph)}
    }
}

$groupParams = @{
    GroupID = "group-id-here"
    Name = "Cloud"
}
$users = Get-EntraGroupMembers @groupParams