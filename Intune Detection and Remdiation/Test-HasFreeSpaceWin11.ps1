# A remediation script only runs if the detection script uses exit code exit 1
$sysDrive = (Get-WmiObject Win32_OperatingSystem).SystemDrive
$driveInfo = Get-WmiObject Win32_LogicalDisk -Filter "DeviceID=`'$sysDrive`'"
$freeSpace = [math]::Round($driveInfo.FreeSpace / 1Gb, 0)

if($freeSpace -lt 50){exit 1}