
function Get-ServerStatus{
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
        [Switch]$AttemptServiceRestart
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
        if($CheckServices -or $ServiceExclusions -or $CheckAll -or $AttemptServiceRestart){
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

    # Don't build CSVs for a single machine
    if($ComputerName){
        return $serverTable.Values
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
    if(-not $NoCSV){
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
        return $results.All.Values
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
    <#
        .SYNOPSIS
        Normalizes and array of different objects to reduce data loss

        .DESCRIPTION
        An array of objects will not display correct if the objects don't all share 
        the same properties. 

        This becomes a problem if you iterate through a collection of objects and only
        add properties to some of them, but still want to display all of them.

        This script was created for the specific use case of importing a CSV, adding 
        fields to some of the rows, and then exporting the modified CSV.

        Example:
        >$object1 = [pscustomobject]@{Header1 = "object1"}
        >$object2 = [pscustomobject]@{Header1 = "object2"; Header2 = "object2"}
        >$array = @($object1, $object2)

        >return $array
        Header1
        -------
        object1
        object2

        >$normalized = Format-NormalizeObject -InputObject $array
        >return $normalized
        Header1 Header2
        ------- -------
        object1
        object2 object2

        .INPUTS
        An array of objects. The input must support the ForEach function and 
        contain .PSObject.Properties.Name

        .OUTPUTS
        An array of objects in which every object has the same properties.

        The output of $outputObject.gettype() is: 
        
        IsPublic IsSerial Name                                     BaseType
        -------- -------- ----                                     --------
        True     True     Object[]                                 System.Array
    #>
    param(
        [Parameter(Mandatory=$true)][Array]$InputObject
    )
    #Normalize all objects in an array of objects
    $props = $InputObject.ForEach{ $_.PSObject.Properties.Name } | Select-Object -Unique
    $outputObject = $InputObject | Select-Object $props
    return $outputObject
}

$params = @{
    # Optional path for output. default is c:\temp\
    # Path = "E:\OSUpdateResults"

    # Optional path to server list. Specifying a list ignores a given searchbase
    # ListPath = "C:\temp\ServerList.csv"

    # Optional. Specify a computer name to scan. Providing a computer name ignores both the listpath and searchbase
    # ComputerName = "spaclxray"

    # Optional.
    # SearchBase = "OU=Member Servers,DC=calmatlas,DC=com"

    # Optional. Credentials to connect to servers
    Credential = get-credential
    
    # Optional, these services will not show up on the Issues Report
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
        "GoogleUpdater"
    )

    # Optional. Default is 20 days. Setting this implies $CheckUpdates
    # Servers updated within this timeframe are considered good.
    DaysSinceLastUpdate = 5

    # Optional. Splits the Issues Report into this number of files
    # Split = 3

    # Return the list of results but don't make csv files
    # NoCSV = $true
    
    # Add the server to the list of issues the script cannot connect to it
    # OfflineIsIssue = $true

    CheckUpdates = $true
    CheckServices = $true
    #AttemptServiceRestart = $true
    #CheckAll = $true

    Path = "D:\temp"
    
}
Get-ServerStatus @params -SearchBase "OU=Member Servers,DC=calmatlas,DC=com"