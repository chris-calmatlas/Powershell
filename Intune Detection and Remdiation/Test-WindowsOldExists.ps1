# A remediation script only runs if the detection script uses exit code exit 1
$folder = Get-Item c:\windows.old -ErrorAction SilentlyContinue
if($folder.creationTime -lt (get-date).addDays(-14)){exit 1}