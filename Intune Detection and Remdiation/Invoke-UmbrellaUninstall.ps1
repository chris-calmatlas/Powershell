Get-Service Umbrella_RC -ErrorAction SilentlyContinue|Stop-Service -Force 
Get-Service acumbrellaagent -ErrorAction SilentlyContinue|Stop-Service -Force 

Get-Package -Name "*Umbrella Roaming Security Module*" -ErrorAction SilentlyContinue|Uninstall-Package -Force
Get-Package -Name "*Umbrella Roaming Client (x86)*" -ErrorAction SilentlyContinue|Uninstall-Package -Force