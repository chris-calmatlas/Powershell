# Use the output from 
function Add-ComputerToGroupByDN{
    param(
        [Parameter(mandatory=$true)][string]$DN,
        [Parameter(mandatory=$true)][string]$Group,
        [string]$CSVPath
    )

    # Check that group exists
    if(-not $(Get-AdGroup -Identity $Group)){
        return
    }

    # Find computers still in the OU
    $compsInOU = Get-ADComputer -SearchBase $DN -filter "*"

    # Find computers from the CSV
    if($CSVPath){
        $csv = Import-Csv -Path $CSVPath
        $compsInCSV = $csv|Where-Object{$_.OnPremDN.endsWith($DN)}
    }

    if(-not ($compsInOU -or $compsInCSV)){
        throw "No computers found in $DN or csv"
    }

    # Add the computers to the group
    if($compsInOU){
        if($compsInOU.count){
            $ouCompsCount = $compsInOU.count
        } else {
            $ouCompsCount = 1
        }

        $confirm_OU = Read-Host "Add $ouCompsCount computers to $Group`? (y/n)"
        if($confirm_OU -eq "y"){
            foreach($item in $compsInOu){
                Add-ADGroupMember -Identity $Group -Members $item.distinguishedName
            }
        } else {
            Write-Host "Cancelled"
        }
    }

    if($compsInCSV){
        if($compsInCSV.count){
            $csvCompsCount = $compsInCSV.count
        } else {
            $csvCompsCount = 1
        }

        $confirm_CSV = Read-Host "Add $csvCompsCount computers to $Group`? (y/n)"
        if($confirm_CSV -eq "y"){
            foreach($item in $compsInCSV){
                $computer = get-adcomputer -Identity $item.deviceName
                Add-ADGroupMember -Identity $Group -Members $computer.distinguishedName
            }
        } else {
            Write-Host "Cancelled"
        }
    }

    return @{
        compsInOU = $compsInOU
        compsInCSV = $compsInCSV
        groupMembers = Get-AdGroupMember -Identity $Group|Select-Object Name
    }
}

# $params1 = @{
#     Group = "someGroup"
#     DN = "OU=SomeOU,DC=calmatlas,DC=com"
#     CSVPath = "D:\Temp\Win11Ready_07152025-1049.csv"
# }

# $ops1 = Add-ComputerToGroupByDN @params1