function Get-AllUsersMFARegistrationDetails {
    # Requires Import-Module Microsoft.Graph.Authentication
    # Returns a custom object with the following properties
    # users - An array of custom objects representing user registration details.
    # timestamp - A string representation of when the report was run 

    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")

    # API docs found here https://learn.microsoft.com/en-us/graph/api/resources/userregistrationdetails?view=graph-rest-1.0
    Write-Host "Getting MFA Registration Details"
    $scopes = "UserAuthenticationMethod.Read.All, AuditLog.Read.All"
    Write-Host (Connect-MgGraph -Scopes $scopes)
    
    $uri = 'https://graph.microsoft.com/v1.0/reports/authenticationMethods/userRegistrationDetails?$top=1000'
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

    #expand methods registered object
    Write-Host "Building mfa user report"
    $userReport = @()
    foreach($user in $fullResponse){
        $user = [pscustomobject]$user
        #Expand methodsRegistered object
        $methodCount = 1
        foreach($method in $user.methodsRegistered){
            Add-Member -InputObject $user -NotePropertyName "Method $methodCount" -NotePropertyValue $method
            $methodCount++
        }
        #Add to report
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

# $mfaReport = Get-AllUsersMFARegistrationDetails
# $mfaReport.users|Export-Csv -Path "C:\temp\mfaMethodsRegistered_$($mfaReport.timestamp).csv" -NoTypeInformation