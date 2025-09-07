function Get-AllSubscribedSKUs{
    # Requires Import-Module Microsoft.Graph.Authentication
    # Returns a custom object with the following properties
    # PartNos - An array of custom objects representing subscribed skus by their part number
    # timestamp - A string representation of when the report was run 

    # API docs found here https://learn.microsoft.com/en-us/graph/api/subscribedsku-list?view=graph-rest-1.0&tabs=http
    Write-Host "Getting Subscribed SKUs"
    $scopes = "User.Read.All", "Organization.Read.All"
    Write-Host (Connect-MgGraph -Scopes $scopes)
    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")
    $response = Invoke-GraphRequest -Uri 'https://graph.microsoft.com/v1.0/subscribedSkus' -Method GET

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

    $partNos = @{}
    foreach($sku in $fullResponse){
        $partNo = $sku.skuPartNumber
        $skuId = $sku.skuId
        if($partNo -and $skuId){
            Add-Member -InputObject $partNos -NotePropertyName $partNo -NotePropertyValue $skuId -Force
        }
    }

    return [PSCustomObject]@{
        partNos = $partNos
        timestamp = $timestamp
    }

}

$skus = Get-AllSubscribedSKUs
