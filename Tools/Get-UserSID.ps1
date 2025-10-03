Function Get-UserSID{
    param(
        [Parameter(Mandatory=$true)][String]$User,
        [Parameter(Mandatory=$true)][String]$ADDomain
    )
    
    $account = New-Object System.Security.Principal.NTAccount($ADDomain, $User) 
    $SID = $account.Translate([System.Security.Principal.SecurityIdentifier]) 
    return $SID.Value
}

Get-UserSID -User "Chris" -ADDomain "CALMATLAS"