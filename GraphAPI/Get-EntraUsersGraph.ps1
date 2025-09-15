function Get-EntraUsersGraph {
    param(
        # A string that replaces the @example.com part of an email
        # To be used as a mail nickname
        [String]$Filter,
        [String]$Select,
        [String]$Name
    )
    # Requires Import-Module Microsoft.Graph.Authentication
    # Returns a custom object with the following properties
    # exo - An array of PSCustomObject of contacts that matches the property values from the ExchangeOnline powershell modules like get-mailcontact
    # graph - A array of PSCustomObject of contacts that matches the graph api response using graph.microsoft.com/v1.0/contacts 
    # timestamp - A string representation of when the report was run
    # disconnect - The output from disconnect-mggraph

    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")
    Write-Host "Connecting to $Name"
    # API docs found here https://learn.microsoft.com/en-us/graph/api/resources/users?view=graph-rest-1.0
    try{
        Connect-MgGraph
    } catch {
        Write-Host $_.Exception.Message
        return
    }

    # Build the query and send it
    Write-Host "Getting users from $Name"
    if($Select){
        $select = '$select=' + $Select
    }
    if($Filter){
        $filter = '$filter=' + $Filter
    }
    $uri = "https://graph.microsoft.com/v1.0/users?$select&$filter&`$count=true"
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

        # Handle hastables. For example onPremisesExtensionAttributes
        $user.psobject.properties.foreach{
            $userProperty = $_
            if($userProperty.TypeNameOfValue -eq "System.Collections.Hashtable"){
                $nestedProps = $userProperty.Value
                $nestedProps.keys.foreach{
                    $nestedPropKey = $_
                    $nestedPropVal = $nestedProps.$_
                    if($nestedPropVal){
                        Add-Member -InputObject $user -MemberType NoteProperty -Name $nestedPropKey -Value $nestedPropVal
                    }
                }
                $user.psobject.properties.remove($userProperty.Name)
            }
        }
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

# Populate $sourceUsers
$sourceParams = @{
   Filter = "accountEnabled eq true and employeeId ne null"
   Select = "userPrincipalName,givenName,surname,displayName,mailNickname,mail,jobTitle,department,businessPhones,employeeId,userType,creationType"
}
$source = Get-EntraUsersGraph @sourceParams

$source.Graph|Export-Csv -path "d:\temp\emails.csv" -NoTypeInformation