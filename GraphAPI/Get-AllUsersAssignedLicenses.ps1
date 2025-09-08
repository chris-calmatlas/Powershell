function Get-AllUsersAssignedLicenses {
    # Requires Import-Module Microsoft.Graph.Authentication
    # Returns a custom object with the following properties
    # users - An array of custom objects representing Azure users including assigned licenses
    # timestamp - A string representation of when the report was run 

    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")

    # API docs found here https://learn.microsoft.com/en-us/graph/api/user-list-licensedetails?view=graph-rest-1.0&tabs=http#permissions
    Write-Host "Getting Users License Requirements"
    $scopes = @("User.Read.All")
    Write-Host (Connect-MgGraph -Scopes $scopes)

    $select = "userPrincipalName,displayName,id,jobTitle,department,assignedLicenses,accountEnabled,signInActivity"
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

    #Only select users with licenses assigned
    $licensedUsers = $fullResponse |Where-Object{$_.assignedLicenses}

    
    Write-Host "Building licensed user report"
    $userReport = @()
    foreach($user in $licensedUsers){
        $user = [pscustomobject]$user
        #expand assigned licenses as property names
        foreach($assignedLicense in $user.assignedLicenses){
            $skuId = $assignedLicense.skuId
            if($skuId){
                Add-Member -InputObject $user -NotePropertyName $skuId -NotePropertyValue $true -Force
            }
        }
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

# $licenseReport = Get-AllUsersAssignedLicenses
# $licenseReport.users|Export-Csv -Path "C:\temp\licenseAssignment_$($licenseReport.timestamp).csv" -NoTypeInformation