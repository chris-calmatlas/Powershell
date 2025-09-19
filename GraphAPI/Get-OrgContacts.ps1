function Get-OrgContacts{
    param(
        [String]$CertificateThumbprint,
        [String]$TenantId,
        [String]$ClientId,
        [String]$Filter,
        [String]$Select
    )
    # Requires Import-Module Microsoft.Graph.Authentication
    # Returns a custom object with the following properties
    # exo - An array of PSCustomObjects of contacts that matches the property values from the ExchangeOnline powershell modules like get-mailcontact
    # graph - An array of PSCustomObjects contacts that matches the graph api response using graph.microsoft.com/v1.0/contacts 
    # timestamp - A string representation of when the report was run
    # disconnect - The output from disconnect-mggraph

    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")

    # API docs found here https://learn.microsoft.com/en-us/graph/api/orgcontact-list?view=graph-rest-1.0&tabs=http
    try{
        Connect-MgGraph -CertificateThumbprint $CertificateThumbprint -TenantId $TenantId -ClientId $ClientId
    } catch {
        Write-Host $_.Exception.Message
        return [pscustomobject]@{
            error = "$($MyInvocation.MyCommand) : $($_.Exception.Message)"
        }
    }

    # Build the query and send it
    Write-Host "Getting contacts"
    if($Select){
        $select = '$select=' + $Select
    }
    if($Filter){
        $filter = '$filter=' + $Filter
    }
    $uri = "https://graph.microsoft.com/v1.0/contacts?$select&$filter&`$count=true"
    $headers = @{"ConsistencyLevel" = "eventual"}
    try{
        $response = Invoke-MgGraphRequest -Uri $uri -Method GET -Headers $headers
    } catch {
        Write-Host $_.Exception.Message
        return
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
   

    Write-Host "Building contact list"

    $exoContacts = @()
    $graphContacts = @()
    foreach($contact in $fullResponse){
        $graphContacts += [pscustomobject]$contact
        $exoContact = [pscustomobject]@{
            FirstName = $contact.givenName
            LastName = $contact.surname
            DisplayName = $contact.displayName
            Name = $contact.mailNickname
            ExternalEmailAddress = $contact.mail
            Title = $contact.jobTitle
            Department = $contact.department
            Phone = ($contact.Phones|Where-Object {$_.type -eq "business"})["number"]
        }
        $exoContacts += $exoContact
    }

    return [PSCustomObject]@{
        exo = $exoContacts
        graph = $graphContacts
        timestamp = $timestamp
        disconnect = if(-not $NoDisconnect){$(Disconnect-MgGraph)}
    }
}

# # Populate $destSyncedContacts and $destUnsyncedContacts
# $destParams = @{
#     Filter = "endswith(mail, '@calmatlas.com')"
#     Select = "givenName,surname,displayName,mailNickname,mail,jobTitle,department,phones"
#     CertificateThumbprint = ""
#     TenantId = ""
#     ClientId = ""
# }

# $dest = Get-OrgContacts @destParams