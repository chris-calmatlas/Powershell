function Get-UsersAsMailContact {
    param(
        [String]$CertificateThumbprint,
        [String]$TenantId,
        [String]$ClientId,
        # A string that replaces the @example.com part of an email
        # To be used as a mail nickname
        [String]$AliasReplacement="_ExternalContact",
        [String]$Filter,
        [String]$Select
    )
    # Requires Import-Module Microsoft.Graph.Authentication
    # Returns a custom object with the following properties
    # exo - An array of PSCustomObject of contacts that matches the property values from the ExchangeOnline powershell modules like get-mailcontact
    # graph - A array of PSCustomObject of contacts that matches the graph api response using graph.microsoft.com/v1.0/contacts 
    # timestamp - A string representation of when the report was run
    # disconnect - The output from disconnect-mggraph

    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")

    # API docs found here https://learn.microsoft.com/en-us/graph/api/resources/users?view=graph-rest-1.0
    try{
        Connect-MgGraph -CertificateThumbprint $CertificateThumbprint -TenantId $TenantId -ClientId $ClientId
    } catch {
        Write-Host $_.Exception.Message
        return
    }

    # Build the query and send it
    Write-Host "Getting users"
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
   
    Write-Host "Building contact list from entra users"
    $exoContacts = @()
    $graphContacts = @()
    foreach($user in $fullResponse){
        $graphContact = [pscustomobject]$user
        $graphContact.mailNickname = $user.mail -replace '@.*', $AliasReplacement
        $phones  = @(
            @{
                number = $user.businessPhones[0]
                type = "business"
            }
        )
        Add-Member -InputObject $graphContact -NotePropertyName "Phones" -NotePropertyValue $phones
        
        $graphContacts += ($graphContact|Select-Object -Property * -ExcludeProperty "businessPhones")

        $exoContact = [pscustomobject]@{
            FirstName = $user.givenName
            LastName = $user.surname
            DisplayName = $user.displayName
            Name = $user.mail -replace '@.*', $AliasReplacement
            ExternalEmailAddress = $user.mail
            Title = $user.jobTitle
            Department = $user.department
            Phone = $user.businessPhones[0]
        }
        $exoContacts += $exoContact
    }

    #Normalize all objects in an array of objects
    $props = $exoContacts.ForEach{ $_.PSObject.Properties.Name } | Select-Object -Unique
    $exoContacts = $exoContacts | Select-Object $props

    return [PSCustomObject]@{
        exo = $exoContacts
        graph = $graphContacts
        timestamp = $timestamp
        disconnect = if(-not $NoDisconnect){$(Disconnect-MgGraph)}
    }
}

# $aliasSuffix = "_calmatlas.com"

# # Populate $sourceUsers
# $sourceParams = @{
#     AliasReplacement = $aliasSuffix
#     #Filter = "endswith(mail, '@calmatlas.com') and accountEnabled eq true and employeeId ne null"
#     Select = "givenName,surname,displayName,mailNickname,mail,jobTitle,department,businessPhones"
#     CertificateThumbprint = ""
#     TenantId = ""
#     ClientId = ""
# }
# $source = Get-UsersAsMailContact @sourceParams