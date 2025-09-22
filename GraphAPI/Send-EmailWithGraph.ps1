function Send-EmailWithGraph{
    param(
        #Graph auth
        [string]$ClientId,
        [string]$CertificateThumbprint,
        [string]$TenantId,

        #mail
        [Parameter(Mandatory=$true)][string]$To,
        [Parameter(Mandatory=$true)][string]$From,
        [string]$Subject = "Azure Automation Email",
        [string]$Body = "Azure Automation Email",
        [string]$Cc,
        [string]$Bcc
    )

    #API docs found here https://learn.microsoft.com/en-us/graph/api/user-sendmail?view=graph-rest-1.0&tabs=http#permissions
    $scopes = "Mail.Send"
    $baseURL = "https://graph.microsoft.com/v1.0/"
    $request = "users/$from/sendmail"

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
        #Build the email
        $email = @{
            message = @{
                subject = $Subject
                body = @{
                    contentType = "Text"
                    content = $Body
                }
                toRecipients = @(
                    @{
                        emailAddress = @{
                            address = $To
                        }
                    }
                )
            }
        }
        
        $emailJson = ConvertTo-Json $email -Depth 100

        #Send the email
        $Uri = $baseURL + $request

        $sendMail = Invoke-GraphRequest -Uri $Uri -Method POST -Body $emailJson -ContentType "application/json"
        Disconnect-MgGraph
    }
}

$params = @{
    TenantId = ""
    ClientId = ""
    CertificateThumbprint = ""

    To = "email address"
    From = "email address"
}

# Install-Module Microsoft.Graph -Scope AllUsers
# Send-EmailWithGraph @params