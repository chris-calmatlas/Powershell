
function Get-ServerStatus{
        <#
        .SYNOPSIS
        Checks if a server is up and other things

        .DESCRIPTION
        A server status script with options to check for other things
        Runs a tcp connect initially instead of a ping then verifies winrm by getting OS
        Can check for stopped services and windows updates as of 11/20/2025
        Author Chris-calmatas
        email chris@calmatlas.com
        website technicallyrambling.calmatlas.com

        .Parameter ComputerName
        optional string
        Providing a computer name ignores searchbase and listpath and runs the checks against just the one computer
        An IP should work here too

        .Parameter Path
        optional string
        Defaut C:\temp
        Path to a directory where output files will be stored. e.g. "C:\temp"
        The path must already exist. There is no error checking.

        .Parameter ListPath
        optional list
        Path to a list of computers to check. e.g. "C:\temp\serverList.csv"
        The file should be a csv with a "Name" header.
        The output from get-adcomputer works.
        e.g. Get-AdComputer -filter *|Export-csv -Path "C:\temp\computers.csv" -NoTypeInformation

        .Parameter SearchBase
        optional string
        Same format as ad commands. e.g. "OU=Member Servers,DC=contoso,DC=com"
        Seearchbase has least priority. This will be ignored if a list or computer name is involved.

        .Parameter Credential
        optional switch
        Run the script as an admin with rights to the servers if possible but, 
        Calling credential will prompt for creds.
        There is no error checking here.
        If you typo your password and run this against more many servers your account will be disabled by AD

        .Parameter ServiceExclusions
        optional list of services to ignore

        .Parameter DaysSinceLastUpdate
        optional int
        An issue if updates occured older than this number odays
        Default 20 days

        .Parameter Split
        optional int
        Splits the outputs into this many files

        .Parameter NoCSV
        optional switch
        Show the output to the screen instead of making CSVs

        .Parameter OfflineIsIssue
        optional switch
        Default false. Servers that don't respond get logged as connection error, but not counted as issues.
        If true, Servers are included int he issues file

        .Parameter CheckUpdates
        optional switch
        In addition to checking for connectivity, check if updates have occurred
        This is set automatically if DaysSinceLastUpdate is explicitly set

        .Parameter CheckServices
        optional switch
        In addition to checking for connectivity, check if automatic services are running

        .Parameter DoNotUpdateList
        optional array
        A list of computer names to remove before running any checks
        This can be ip addresses, fqdn, or friendly names, but must match whatever the serverlist is using.
        Examples:
        If you use searchbase to include, then use name for exclude
        If you use a list of IP addresses, then use ip addreses to exclude
        There is no mix and match.
        The server status script does not do dns lookups explicitly

        .Parameter DoNotUpdatePath
        optional string
        The path to a csv that includes a Name header. 
        Servers in this list will be removed before processing.

        .OUTPUTS
        $results.ConnError = @{}
        $results.All_Issues = @{}
        $results.ExcludedServers = @{}

        Additionally CSVs are created
    #>
    param(
        [Parameter(Position = 0)][String]$ComputerName,
        [String]$Path = "C:\temp",
        [String]$ListPath,
        [String]$SearchBase,
        [PSCredential]$Credential,
        [Array]$ServiceExclusions,
        [Int]$DaysSinceLastUpdate = 20,
        [Int]$Split,
        [Switch]$NoCSV,
        [Switch]$OfflineIsIssue,
        [Switch]$CheckUpdates,
        [Switch]$CheckAll,
        [Switch]$CheckServices,
        [Array]$DoNotUpdateList,
        [String]$DoNotUpdatePath
    )

    # Get a list of computers from the given listpath and prepare to output CSVs
    $timestamp = (Get-Date -Format "MMddyyyy-HHmmss")

    ###
    # Build the list of servers or return
    if($ComputerName){
        $serverTable = @{ $ComputerName = [pscustomobject]@{Name=$ComputerName}}
    } elseif ($ListPath -and (Get-Item -Path $ListPath)){
        # Check that the file exist
       Write-Host "Using $ListPath"
    } elseif ($SearchBase) {
        # Build a list with get-adcomputer if a searchbase is specified
        # Export the generated list to csv
        $ListPath = "$Path\ServerList-$timestamp.csv"
        $adComputerParams = @{
            Filter = "*"
            SearchBase = "$SearchBase"
        }
        try {
            Get-ADComputer @adComputerParams| Export-Csv -Path "$ListPath" -NoTypeInformation
            Write-host "Created $ListPath"
        } catch {
            Write-Host "Problem getting a csv"
            return $_.Exception.Message
        }
    } else {
        # No computers listed
        Write-Host "Specify a valid server list path or ad searchbase"
        return
    }

    # Build the server table if it hasn't been built yet. 
    if(-not $serverTable){
        # Get the server names from the list
        $serverCSV = Import-Csv -Path "$ListPath" | Select-Object "Name"

        if(-not $serverCSV){
            Write-Host "No server names found in $ListPath. Is there a `"Name`" column"
            return
        }
    
        # Cast to array to get the foreach method
        $serverCSV = [Array]$serverCSV
        
        # Convert list to hashtable - hashtables are faster
        $serverTable = @{}

        $serverCSV.foreach{$serverTable[$_.Name] = $_ }
        Write-Host "$([Int]$serverTable.count) servers in the list"
        if([Int]$serverTable.Count -eq 0){return}

        # Setup output folder for the CSVs
        if(-not $NoCSV){
            $outputFolder = "$Path\ServerStatus_$($timestamp)"
            try {
                New-Item -ItemType Directory "$outputFolder" -ErrorAction Stop|Out-Null
                Write-host "Created $outputFolder"
            } catch {
                Write-Host "Couldn't create $outputFolder"
                Write-Host $_.Exception.Message
                return
            }
        }
    }

    # A hash table of objects to be converted to CSV
    $results = @{}
    $results.ConnError = @{}
    $results.All_Issues = @{}
    $results.ExcludedServers = @{}

    # Remove the excluded servers and give them their own list.
    if($DoNotUpdateList -or $DoNotUpdatePath){    
        if($DoNotUpdateList){
            $DoNotUpdateList.ForEach{
                $results.ExcludedServers[$_] += $serverTable[$_]
                $serverTable.Remove($_)
            }
        }
        if($DoNotUpdatePath){
            $doNotUpdateNames = (Import-Csv -Path $DoNotUpdatePath).name
            $DoNotUpdateNames.ForEach{
                $results.ExcludedServers[$_] += $serverTable[$_]
                $serverTable.Remove($_)
            }
        }
        Write-Host "Excluding $($results.ExcludedServers.count)"
    }
    $results.Removed = @{}
    
    If($serverTable.Count -eq 0 -or -not $serverTable){
        Write-Host "No servers to check"
        return $results.ExcludedServers
    }
    ###
    # Check availability
    Write-Host "Checking connectivity"
    $serverTable.Keys.foreach{
        $server = $serverTable.$_
        $isOnline = test-connection -count 1 -quiet -ComputerName $server.name
        $isManageable = Test-TCPPort -ComputerName $server.name -Port 5985 -Milliseconds 20
        #Try WinRM check again with a longer wait time if it failed the first time
        if(-not $isManageable){
            $isManageable = Test-TCPPort -ComputerName $server.name -Port 5985 -Milliseconds 100
        }
        Add-Member -InputObject $server -NotePropertyName "Ping" -NotePropertyValue $isOnline
        Add-Member -InputObject $server -NotePropertyName "WinRM" -NotePropertyValue $isManageable
        if(-not $isManageable){
             $results.ConnError[$_] = $serverTable.$_
        }
    }
    # Write the results to serverTable
    $manageableServerNames = ($serverTable.Values | Where-Object{$_.WinRM}).Name
    Write-Host "$($manageableServerNames.count) with WinRM open"

    ###
    # Setup common invoke-command parameters adding an online flag to the table.
    $invokeCommandParams = @{
        ThrottleLimit = 500
        ErrorAction = "SilentlyContinue"
        ErrorVariable = "remoteErr"
    }
    if($Credential){$invokeCommandParams.Credential = $Credential}
    # Get boot time and OS
    $getServerInfo = {
        $cimInstance = Get-CimInstance -ClassName Win32_OperatingSystem
        return [pscustomobject]@{
            BootTime = $cimInstance.LastBootUpTime
            OS = $cimInstance.Caption
        }
    }

    if($manageableServerNames.count -eq 0 -or -not $manageableServerNames){
        Write-Host "Cannot connect to any servers"
        return $results
    }
    Write-Host "Getting Server Info"
    $invokeCommandParams.ComputerName = $manageableServerNames
    $invokeCommandParams.ScriptBlock = $getServerInfo
    [Array]$serverInfo = Invoke-Command @invokeCommandParams
    # Add to serverTable
    $serverInfo.foreach{
        $bootTime = $_.BootTime
        $os = $_.OS
        $psComputerName = $_.PSComputerName
        $connectedServer = $serverTable.$psComputerName
        Add-Member -InputObject $connectedServer -NotePropertyName "Boot Time" -NotePropertyValue $bootTime
        Add-Member -InputObject $connectedServer -NotePropertyName "OS" -NotePropertyValue $os
    }
    $connectedServerNames = ($serverTable.Values | Where-Object{$_."Boot Time"}).Name
    $failedConnServerNames = ($serverTable.Values | Where-Object{-not $_."Boot Time"}).Name
    Write-Host "Could not connect to $($failedConnServerNames.Count)"
    $failedConnServerNames.foreach{
        $failedServer = $serverTable.$_
        $results.ConnError[$_] = $failedServer
        if($OfflineIsIssue){
            $results.All_Issues[$_] = $failedServer
        }
    }

    if($connectedServerNames.Count -ne 0){
        ###
        # Additional Checks
        # Check for last update
        if($CheckUpdates -or $CheckAll -or $DaysSinceLastUpdate -ne 20){
            Write-Host "Getting last update"
            $getLastUpdate = {
                return [pscustomobject]@{
                    Date = ((((wmic qfe list) -replace ' +', ',' |convertfrom-csv).installedon).foreach{try{get-date $_}catch{}}|Sort-Object -Descending)[0]
                    RebootRequired = [bool](Get-Item "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired" -ErrorAction Ignore)
                }
            }
            $invokeCommandParams.ScriptBlock = $getLastUpdate
            $invokeCommandParams.ComputerName = $connectedServerNames
            [Array]$lastUpdates = Invoke-Command @invokeCommandParams
            $lastUpdates.foreach{
                $lastUpdateDate = $_.Date
                $rebootRequired = $_.rebootRequired
                $psComputerName = $_.PSComputerName
                $connectedServer = $serverTable.$psComputerName
                Add-Member -InputObject $connectedServer -NotePropertyName "Update Installed on" -NotePropertyValue $lastUpdateDate
                Add-Member -InputObject $connectedServer -NotePropertyName "Update Reboot Required" -NotePropertyValue $rebootRequired
            }
            $rebootRequiredServernames = ($serverTable.Values | Where-Object{([bool]$_."Update Reboot Required")}).Name
            $rebootRequiredServerNames.foreach{
                $failedServer = $serverTable.$_
                $results.All_Issues[$_] = $failedServer
            }
            $cutoffDate = (Get-Date).AddDays($DaysSinceLastUpdate * -1)
            $updateRequiredServerNames = ($serverTable.Values | Where-Object{
                [bool]$_."Update Installed on" `
                -and $_."Update Installed on"-lt $cutoffDate}
            ).Name
            $updateRequiredServerNames.foreach{
                $failedServer = $serverTable.$_
                $results.All_Issues[$_] = $failedServer
            }
        }

        # Check that any service set to automatically start is running.
        if($CheckServices -or $ServiceExclusions -or $CheckAll){
            Write-Host "Getting stopped services"
            # Add uptime before running the service check
            $connectedServerNames.foreach{
                $connectedServer = $serverTable.$_
                $uptime = (Get-Date) - $connectedServer."Boot Time"
                Add-Member -InputObject $connectedServer -NotePropertyName "Uptime" -NotePropertyValue $uptime
            }
            # Get stopped services
            $getStoppedServices = {
                return [pscustomobject]@{
                    Services = Get-Service | Where-Object{$_.Status -eq "Stopped" -and $_.StartType -like "auto*"}
                }
            }
            $invokeCommandParams.ComputerName = $connectedServerNames
            $invokeCommandParams.ScriptBlock = $getStoppedServices
            [Array]$stoppedServices = Invoke-Command @invokeCommandParams
            $stoppedServices.foreach{
                $stopped = $_.Services
                $psComputerName = $_.PSComputerName
                $connectedServer = $serverTable.$psComputerName
                write-host $stopped
                Add-Member -InputObject $connectedServer -NotePropertyName "All Stopped Services" -NotePropertyValue ($stopped -Join ", ")

                # Remove services that are on the exclusion list
                $important = $_.Services
                foreach($serviceExclusion in $serviceExclusions){
                    $important = $important | Where-Object{-not $_.Name.startswith($serviceExclusion)}
                }
                if($important){
                    Add-Member -InputObject $connectedServer -NotePropertyName "Important Stopped Services" -NotePropertyValue ($important -Join "`n")
                }
            }
            $failedServiceServerNames = ($serverTable.Values |Where-Object{[bool]$_."Important Stopped Services"}).Name
            $failedServiceServerNames.foreach{
                $failedServer = $serverTable.$_
                $results.All_Issues[$_] = $failedServer
            }
            Write-Host "$($failedServiceServerNames.count) with failed services"
        }
    }

    # Split the CSVs into parts
    [int]$totalIssues = $results.All_Issues.Values.count
    Write-Host "$totalIssues issues found"
    if($Split -gt 1){
        Write-Host "Dividing issues"
        $issuesPerFile = [Math]::Ceiling(($totalIssues / $Split))
        $fileNum = 1
        $thisFileCount = 0
        $results."Issues_$fileNum" = @{}
        $results.All_Issues.Values.foreach{
            $results."Issues_$fileNum"[$_.Name] = $_
            $thisFileCount++
            if($thisFileCount -eq $issuesPerFile){
                $thisFileCount = 0
                $fileNum++
                $results."Issues_$fileNum" = @{}
            }
        }
    }

    $results.All = $serverTable
    if(-not $NoCSV -or -not $ComputerName){
        # Export the CSVs
        $results.Keys|ForEach-Object {  
            if($results.$_.Values.count){
                $params = @{
                    Path = "$outputFolder\$($_)_$timestamp.csv"
                    NoTypeInformation = $true
                }
                (Format-NormalizeObject -InputObject $results.$_.Values) | Export-Csv @params
            }
        }
        Write-Host "CSVs saved to $outputFolder"
    } else {
        return $results
    }
}

# Generally faster than Test-NetConnection. Defaults to rdp port.
function Test-TCPPort{
    param(
        [Parameter(Mandatory=$true)][string]$ComputerName,
        [string]$Port = "3389",
        [Int]$Milliseconds = 100
    )
    $requestCallback = $state = $null
    $client = New-Object System.Net.Sockets.TcpClient
    try{
        $beginConnect = $client.BeginConnect($ComputerName,$Port,$requestCallback,$state)
    } catch {
        return $false
    }
    Start-Sleep -Millisecond $Milliseconds
    if ($client.Connected) { return $true } else { return $false }
    $client.Close()
}

function Format-NormalizeObject{
    param(
        [Parameter(Mandatory=$true)][Array]$InputObject
    )
    #Normalize all objects in an array of objects
    $props = $InputObject.ForEach{ $_.PSObject.Properties.Name } | Select-Object -Unique
    $outputObject = $InputObject | Select-Object $props
    return $outputObject
}

# #First Example - Specify a name and don't get a csv, prompt for creds
# $firstParams = @{

#     # Optional. Specify a computer name to scan. Providing a computer name ignores both the listpath and searchbase
#     ComputerName = "spmecm"
# }

# $results = Get-ServerStatus @firstParams

# Second example - Use searchbase and a list to check connectivity by ou and prompnt for creds
$secondParams = @{
    #Ask for an A Account
    #Credential = Get-Credential
    # Exclude a list from an ou
    DoNotUpdatePath = "C:\temp\excludeList.csv"
    # Include an ou
    SearchBase = "OU=Production Servers,OU=Member Servers,DC=calmatlas,DC=com"
    CheckAll = $true
        ServiceExclusions = @(
        "CDPSvc",
        "MapsBroker",
        "MSExchangeNotificationsBroker",
        "RemoteRegistry",
        "sppsvc",
        "WbioSrvc",
        "edgeupdate",
        "gupdate",
        "wuauserv",
        "CyOptics",
        "GoogleUpdater"
    )
}

Get-ServerStatus @secondParams

# # Third example - Use csv files and run as an admin but ignore common failed services
# $thirdParams = @{
#     # Include list from file
#     ListPath = "C:\temp\manualList.csv"
#     # Services to ignore
#     ServiceExclusions = @(
#         "CDPSvc",
#         "MapsBroker",
#         "MSExchangeNotificationsBroker",
#         "RemoteRegistry",
#         "sppsvc",
#         "WbioSrvc",
#         "edgeupdate",
#         "gupdate",
#         "wuauserv",
#         "CyOptics"
#         "GoogleUpdater"
#     )
#     # Check all
#     CheckAll = $true
#     # Exclude list from file
#     DoNotUpdatePath = "C:\temp\excludeList.csv"
# }

# Get-ServerStatus @thirdParams