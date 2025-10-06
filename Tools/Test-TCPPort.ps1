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