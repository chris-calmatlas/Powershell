<#
    .SYNOPSIS
    Send or receive udp packets.

    .DESCRIPTION
    Send or receive udp packets.

    .PARAMETER Port
    Required. The port on which to send or receive.

    .PARAMETER Server
    Switch. If $true, listen for udp. Default $false.

    .PARAMETER Message
    Optional. Default is "$hostname - $(Get-Date)".
    
    .PARAMETER ComputerName
    Optional. Default is $(hostname).
    ComputerName does nothing if the Server is $true.

    .PARAMETER Forever
    Optional. Default is $false: send 3 packets 5 seconds apart then exit.
    If $true: send every 5 seconds until ctrl + c
    Forever does nothing if Server is $true.
    
#>
function Invoke-UdpTest{
    param(
        [switch]$Server,
        [switch]$Forever,
        [string]$Message,
        [string]$ComputerName = $(hostname),
        [Parameter(Mandatory=$true)][string]$Port
    )

    Write-Host "q to quit gracefully (doesn't work with ise)"
    if($Server){
        # Do server stuff
        # Create UDP client
        $udpClient = New-Object System.Net.Sockets.UdpClient($Port)
        [ref]$anyIP = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Any, 0)
        Write-Host "Listening on $Port..."
        While($true){
            if ([Console]::KeyAvailable) {
                $key = [Console]::ReadKey($true)
                if ($key.Key -eq 'q') {
                    Write-Host "Quitting..."
                    $udpClient.Close()
                    return
                }
            }

            try {
                if ($udpClient.Available -gt 0) {
                    # udp client.recieve is a blocker and cannot be killed with ctrl+c
                    $receivedBytes = $udpClient.Receive($anyIP)
                    $receivedMessage = [System.Text.Encoding]::UTF8.GetString($receivedBytes)
                    Write-Host "Received: $receivedMessage"
                }
            } catch {
                Write-Error "Previous udp client may have still open. Try again"
                try{
                    $udpClient.Close()
                } catch {
                    # Do nothing
                }
                return
            }
        }

    } else {
        # Create UDP client
        $udpClient = New-Object System.Net.Sockets.UdpClient
        $sendCount = 0
        While($true){
            #Listen for quit
            if ([Console]::KeyAvailable) {
                $key = [Console]::ReadKey($true)
                if ($key.Key -eq 'q') {
                    Write-Host "Quitting..."
                    $udpClient.Close()
                    return
                }
            }

            # Send the message
            if($Message){
                $bytes = [System.Text.Encoding]::UTF8.GetBytes($Message)    
                write-host "Sent: $Message"
            } else {
                $defaultMessage = "$(hostname) - $(Get-Date)"
                write-host "Sent: $defaultMessage"
                $bytes = [System.Text.Encoding]::UTF8.GetBytes("$(hostname) - $(Get-Date)")
            }
            $udpClient.Send($bytes, $bytes.Length, $ComputerName, $Port) |Out-Null
            $sendCount++
            if(-not $Forever){
                if($sendCount -ge 3){
                    try{
                        $udpClient.Close()
                    } catch {
                        # Do nothing
                    }
                    break
                }
            }
            Start-Sleep 5
        }
    }
}

# Tests
# Invoke-UdpTest # Prompt for port
# Invoke-UdpTest -Port 12222 # Send default message on 12222 to localhost 3 times
# Invoke-UdpTest -Port 12222 -ComputerName "workstation01" # Send default message on 12222 to workstation01 3 times
Invoke-UdpTest -Port 12222 -ComputerName "workstation01" -Forever # Send default message on 12222 to workstation01 until ctrl + c

# Invoke-UdpTest -Port 12222 -Server # Listens on 12222
# Invoke-UdpTest -Port 12222 -Server -ComputerName "workstation01" # Listens on 12222 $ComputerName does nothing
# Invoke-UdpTest -Port 12222 -Server -Forever # Listens on 12222 $Forever does nothing