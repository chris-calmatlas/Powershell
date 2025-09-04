# Budynski wants to run a cleanup on inactive computers monthly.
function Remove-InactiveComputers{
    param(
        [parameter(Mandatory=$true)][string]$OU,
        [string]$Path = "d:\temp\inactiveComputers.csv",
        [int]$DaysInactive = 90,
        [switch]$Delete
    )

    # Get all inactive computers
    $time = (Get-Date).AddDays(-$DaysInactive)
    $allComputers = get-adcomputer -filter * -Properties lastlogondate

    # Get inactive
    $inactiveComputers = $allComputers|Where-Object{$_.lastlogondate -lt $time}

    #Filter by OU
    $targetedInactiveComputers = $inactiveComputers|Where-Object{$_.DistinguishedName.endsWith($OU)}

    # Export to csv filtered by OU
    $targetedInactiveComputers | Export-Csv -NoTypeInformation -Path $Path
    write-Host "There are $($targetedInactiveComputers.count) targeted and $($inactiveComputers.count) inactive in the rest of directory"

    if($Delete){
        #Sanity Check
        $confirmation = Read-Host "Do you really want to remove $($targetedInactiveComputers.count). y for yes"

        if($confirmation -eq "y"){
            #Do delete stuff
            Write-Host "In dev - remove with whatif"
            foreach($computer in $targetedInactiveComputers){
                Remove-ADComputer -Identity $computer.DistinguishedName -Confirm:$false -WhatIf
            }
        } else {
            Write-Host "Aborted, no changes made"
        }
    }
}

# Usage:
Remove-InactiveComputers
# Remove-InactiveComputers -Delete
# Remove-InactiveComputers -OU "OU=Workstations,DC=calmatlas,DC=com" -Path "d:\temp\inactiveComputers.csv"