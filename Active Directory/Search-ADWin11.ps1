# Use with readiness reports to populate staged date
function Search-ADWin11{
    param(
        [string]$OldOU,
        [string]$NewOU,
        [string]$CSVFolder = "C:\Temp\ReadinessReports",
        [string]$OutputCSVPath
    )
    $timestamp = (Get-Date -Format "MMddyyyy-HHmm")
    $allADComputers = Get-ADComputer -filter "*" -Properties description, operatingSystem, whenChanged, lastLogon -SearchBase $OldOU
    $allADComputers += Get-ADComputer -filter "*" -Properties description, operatingSystem, whenChanged, lastLogon -SearchBase $NewOU

    #Get the files from the folder
    $csvFiles = Get-ChildItem -Path $CSVFolder

    #Use only the ready files
    $readyFiles = $csvFiles|?{$_.Name.StartsWith("Win11Ready_")}
    foreach($readyFile in $readyFiles){
        # Extract the date from the timestamp in the filename
        $stagingDateStamp = (($readyFile -split "_")[1] -split "-")[0]
        $stagingDateStamp = $stagingDateStamp.Insert(4,"-")
        $stagingDateStamp = $stagingDateStamp.Insert(2,"-")

        # Add the date stamp to each compuer in this csv
        $thisReadyCSVComputers = Import-Csv -Path $readyFile.VersionInfo.FileName
        foreach($computer in $thisReadyCSVComputers){
            Add-Member -InputObject $computer -NotePropertyName "dateStaged" -NotePropertyValue $stagingDateStamp
        }

        # Merge this csv with the others
        $allReadyCSVComputers += $thisReadyCSVComputers
    }

    # Build a hashtable for lookups using the device name as the key
    $readyTable = @{}
    foreach($computer in $allReadyCSVComputers){
        $readyTable[$computer.deviceName] = $computer
    }


    foreach($computer in $allADComputers){
        # Add boolean inNewOU column by dn
        $inNewOU = $computer.distinguishedName.endsWith($NewOU)
        Add-Member -InputObject $computer -NotePropertyName "inNewOU" -NotePropertyValue $inNewOU -Force

        # Get the old DN in case we need to fix something later
        $oldDN = $readyTable[$computer.Name].OnPremDN
        Add-Member -InputObject $computer -NotePropertyName "oldDN" -NotePropertyValue $oldDN -force

        # Get Date Staged from the ready table.
        $dateStaged = $readyTable[$computer.Name].dateStaged
        if($dateStaged){
            Add-Member -InputObject $computer -NotePropertyName "dateStaged" -NotePropertyValue $dateStaged -force
        } else {
            Add-Member -InputObject $computer -NotePropertyName "dateStaged" -NotePropertyValue "" -force
        }

        # Normalize dates from any sources possible
        $dateFrom = @{}

        # Use description text for last logon
        # Description text is populated by a script so will fail more frequently
        # This may give more false negatives, but reduce false positive than lastLogon
        $computer.Description -match '\b\d{1,2}/\d{1,2}/\d{4}\b' |out-null 
        $dateFrom["Description"] = $matches[0] -replace "/", "-"

        if($computer.lastLogon){
            $dateFrom["lastLogon"] = Get-Date -Date $computer.lastLogon -Format "MM-dd-yy"
        }

        if($computer.lastLogonTimestamp){
            $dateFrom["lastLogonTimestamp"] = Get-Date -Date $computer.lastLogonTimeStamp -Format "MM-dd-yy"
        }

        # Use the most recent date
        $lastLogonDate = ""
        $dateFrom.Values.ForEach{
            if($lastLogonDate){
                if((Get-Date -Date $_) -gt (Get-Date -Date $lastLogonDate)){

                }
            } else {
                $lastLogonDate = $_
            }
        }
        Add-Member -InputObject $computer -NotePropertyName "lastLogonDate" -NotePropertyValue $lastLogonDate -Force

        # Add a column to indicate a problem, default true
        Add-Member -InputObject $computer -NotePropertyName "majorConcern" -NotePropertyValue $true -Force
        Add-Member -InputObject $computer -NotePropertyName "notes" -NotePropertyValue "Unknown Problem" -Force

        # No major concern if not in OU
        if(-not $computer.inNewOU){
            $computer.majorConcern = $false
            $computer.notes = "Not in new OU"
            Continue
        }

        # No major concern if Windows 11
        if($computer.operatingSystem -like "Windows 11*"){
            $computer.majorConcern = $false
            $computer.notes = "Already Windows 11"
            Continue
        }

        if($computer.dateStaged){
            # No major concern if staged in the last 10 days
            $daysAgo = 10
            if($(get-date -Date $computer.dateStaged) -gt $(get-date).AddDays((-1 * $daysAgo))){
                $computer.majorConcern = $false
                $computer.notes = "Staged less than $daysAgo days ago"
                Continue
            }

            if($computer.lastLogonDate){
                # No major concern if there hasn't been a login since staging
                # Use all three logons
                if($(get-date -Date $computer.lastLogonDate) -le $(get-date -Date $computer.dateStaged)){
                    $computer.majorConcern = $false
                    $computer.notes = "No logon since staged date"
                    Continue
                }
            }
        } else {
            # In the absence of a staged date no major concern if lastlogon is greater than 30 days
            if($(get-date -Date $computer.lastLogonDate) -lt (get-date).addDays(-30)){
                $computer.majorConcern = $false
                $computer.notes = "No logon in the last 30 days"
            } else {
                $computer.majorConcern = $true
                $computer.notes = "No date staged"
            }
            Continue
        }

    }

    $sortedAdComputers = $allAdComputers|Select-Object name, majorConcern, notes, inNewOU, operatingSystem, dateStaged, lastLogonDate, distinguishedName, oldDN

    #Normalize all objects in an array of objects
    $props = $sortedAdComputers.ForEach{ $_.PSObject.Properties.Name } | Select-Object -Unique
    $normalizedAdComputers = $sortedAdComputers | Select-Object $props
    if(-not $OutputCSVPath){
        $OutputCSVPath = "C:\temp\Win11Report_$($timestamp).csv"
    }
    $normalizedAdComputers | Export-Csv -Path $OutputCSVPath -NoTypeInformation
}

$params = @{
    OldOU = "OU=Win10,DC=calmatlas,DC=com"
    NewOU = "OU=Win11,DC=calmatlas,DC=com"
    # Optional, default to C:\Temp\ReadinessReports
    # CSVFolder = "C:\Temp\ReadinessReports"
    # Optional, default to C:\temp\Win11Report_MMddyyyy-HHmm.csv
    # OutputCSVPath = "C:\temp\Win11Report_$((Get-Date -Format "MMddyyyy-HHmm")).csv"
}

Search-ADWin11-ADWin11 @params