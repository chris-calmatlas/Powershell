# A remediation script only runs if the detection script uses exit code exit 1
if(Get-Service -Name Umbrella_RC -ErrorAction SilentlyContinue){exit 1}
if(Get-Service -Name acumbrellaagent -ErrorAction SilentlyContinue){exit 1}