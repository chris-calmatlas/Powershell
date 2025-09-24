# A remediation script only runs if the detection script uses exit code exit 1
$hotfixes = (Get-HotFix).HotFixID

# Motorola MTN-0174-25 
# 10/14/2025
# Windows updates causes flex to to fail. Flex acplication closes without error
# Windows 11 only, Windows 10 not affected.
if("KB5066835" -in $hotfixes){exit 1}
if("KB5065789" -in $hotfixes){exit 1}