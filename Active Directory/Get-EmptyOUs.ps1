function Get-EmptyOUs{

    $allOUs = Get-ADOrganizationalUnit -Filter * -Properties *
    $emptyOUs = $allOUs | Where-Object {-not ( Get-ADObject -Filter * -SearchBase $_.Distinguishedname -SearchScope OneLevel -ResultSetSize 1 )}
    return $emptyOUs

}

$emptyOUs = Get-EmptyOUs

$emptyOUs | Export-Csv -NoTypeInformation -Path "C:\temp\EmptyOUs.csv"

