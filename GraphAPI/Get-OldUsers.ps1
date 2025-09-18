function Get-OldUsers {
    # Requires Import-Module Microsoft.Graph.Authentication
    # Returns a custom object with the following properties
    # users - An array of custom objects representing Azure users
    # timestamp - A string representation of when the report was run 

    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")

    # API docs found here https://learn.microsoft.com/en-us/graph/api/user-list-licensedetails?view=graph-rest-1.0&tabs=http#permissions
    Write-Host "Getting old users"
    $scopes = @("User.Read.All", "AuditLog.Read.All")
    Write-Host (Connect-MgGraph -Scopes $scopes)

    $select = "userPrincipalName,displayName,id,jobTitle,department,accountEnabled,signInActivity"
    $uri = 'https://graph.microsoft.com/v1.0/users?$select=' + $select + '&$top=999'
    $response = Invoke-GraphRequest -Uri $uri -Method GET

    #Loop to handle paginated reponse
    $fullResponse = @()
    do {
        $fullResponse += $response.value
        #Check for another page
        if($response.'@odata.nextLink') { 
            Write-Host "Getting next Page"
            $response = Invoke-GraphRequest -Uri $response.'@odata.nextLink' 
        } else {
            $response = $null
        }
    } while ($response)

    #Only select old users
    $oldUsers = $fullResponse |Where-Object {$_.SignInActivity.LastSignInDateTime -lt (get-date).AddDays(-90) -and $_.accountenabled}
    
    Write-Host "Building old user report"
    $userReport = @()
    foreach($user in $oldUsers){
        $user = [pscustomobject]$user
        #Get signin times from signInActivity
        $lastSignInDateTime = $user.signInActivity.lastSignInDateTime
        $lastNonInteractiveSignInDateTime = $user.signInActivity.lastNonInteractiveSignInDateTime
        Add-Member -InputObject $user -NotePropertyName "lastSignInDateTime" -NotePropertyValue $lastSignInDateTime -Force
        Add-Member -InputObject $user -NotePropertyName "lastNonInteractiveSignInDateTime" -NotePropertyValue $lastNonInteractiveSignInDateTime -Force
        $userReport += $user
    }

    #Normalize all objects in an array of objects
    $props = $userReport.ForEach{ $_.PSObject.Properties.Name } | Select-Object -Unique
    $userReport = $userReport | Select-Object $props

    return [PSCustomObject]@{
        users = $userReport
        timestamp = $timestamp
    }
}

$userReport = Get-OldUsers
$userReport.users|Select-Object -ExcludeProperty signInActivity|Export-Csv -Path "C:\temp\oldUsers_$($userReport.timestamp).csv" -NoTypeInformation