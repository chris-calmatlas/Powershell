# A remediation script only runs if the detection script uses exit code exit 1
if(-NOT (Get-WmiObject Win32_OperatingSystem).Caption -Match "Windows 11"){exit 1}