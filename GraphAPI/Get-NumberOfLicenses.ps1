function Get-NumberOfLicenses {
    param(
        [Parameter(Mandatory=$true)][string]$SKU,
        [Parameter(Mandatory=$true)][string]$TenantId,
        [string]$Email,
        [Int]$Threshold,
        [string]$ClientId,
        [string]$CertificateThumbprint,
        [string]$SmtpServer,
        [string]$From
    )

    #API docs found here https://learn.microsoft.com/en-us/graph/api/subscribedsku-list?view=graph-rest-1.0&tabs=http
    $scopes = "Organization.Read.All"
    #Try to auth with a cert or prompt the user
    try {
        $certificate = Get-ChildItem Cert:\LocalMachine\My\$CertificateThumbprint
        $auth = @{
            ClientId = $ClientId
            TenantId = $TenantId
            Certificate = $certificate
        }
        $graphConnection = Connect-MgGraph @auth
    } catch {
        $graphConnection = Connect-MgGraph -Scopes $scopes
    }
    
    if($graphConnection){
        #Get tenant info
        $orgUri = "https://graph.microsoft.com/v1.0/organization/$TenantId"
        $tenantInfo = Invoke-GraphRequest -Uri $orgUri -Method GET

        #Get license info
        $id = $TenantId + "_" + $SKU
        $uri = 'https://graph.microsoft.com/v1.0/subscribedSkus/' + $id
        $response = Invoke-GraphRequest -Uri $uri -Method GET

        Disconnect-MgGraph
    }

    if(-not ($tenantInfo -and $response)){
        if($Email){
            $mailParams = @{
                SmtpServer = $SmtpServer
                From = $From
                To = $Email
                Subject = "License Script Failure"
                Body = "There was a problem running license info script for tenant $TenantId - Script hosted on " + $(hostname)
            }
            Send-MailMessage @mailParams
        }
        return
    }

    $report = [pscustomobject]@{
        Available = $response.PrepaidUnits.enabled
        Consumed = $response.ConsumedUnits
        Remaining = $response.PrepaidUnits.enabled - $response.ConsumedUnits
    }

    if($Email){
        $mailParams = @{
            SmtpServer = $SmtpServer
            From = $From
            To = $Email
            Subject = $tenantInfo.displayName + " License Quantity"
            Body = $response.skuPartNumber + " " + $($report | Format-List | Out-String)
        }
        if($null -eq $Threshold){
            Send-MailMessage @mailParams
        } elseif($report.Remaining -le $Threshold) {
            Send-MailMessage @mailParams
        }
    }
    return $report
}

# Install-Module Microsoft.Graph -Scope AllUsers
$params = @{
    TenantId = "tenant ID"
    SKU = "license sku"
    Email = "Email Address"
    Threshold = 30
    ClientId = "app (client) ID"
    CertificateThumbprint = ""
    SmtpServer = "Email server address"
    From = "From Email Address"
}
Get-NumberOfLicenses @params