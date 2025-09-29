<# 
    # gpresult examples:

    # Your u-account likely does not have access to computer policy
    # Run the commands below as your a-account, while logged in with a user account

    # Local computer only
    gpresult /scope computer /h $outputFilePathIncluding.html

    # Remote computer only
    gpresult /scope computer /s $remoteComputerName /h $outputFilePathIncluding.html

    # If you would like user settings as well you must specify which user and that user must be logged in
    # Specify the u-account that is currently logged in to get active policies

    # Local user and computer settings
    gpresult /user $loggedInUser /h $outputFilePathIncluding.html

    # Remote user and computer settings
    gpresult /user $loggedInUser /s $remoteComputerName /h $outputFilePathIncluding.html
 #>

# Here's a powershell wrapper that sets some defaults and uses some common powershell parameters
# You can copy and paste the following code into an admin ise window,
# change the parameters to suite your needs, highlight everything including the function
# then run it.
function get-gpresult{
    param(
        [Parameter(Position = 0)][String]$ComputerName = $(hostname),
        [String]$Path = "C:\temp",
        [String]$FileName = "$ComputerName-$(Get-Date -Format "MMddyyyy-HHmm").html",
        [String]$LoggedInUser,
        [Switch]$UserOnly
    )

    # Remove trailing slash
    $regex = '\\$'
    $Path = $Path -replace $regex, ""
    $outputFile = "$Path\$FileName"

    # Build argument list based on paramters.
    $arguments = "/h", "$outputFile", "/s", "$ComputerName"
    if ($LoggedInUser) {
        $arguments += "/user", "$LoggedInUser"
        if($UserOnly) {
            $arguments += "/scope", "user"
        }     
    } else {
        $arguments += "/scope", "computer"
    }

    Start-Process -FilePath "gpresult.exe" -ArgumentList $arguments -Wait -Verb "RunAs"
}

$params = @{
    # All parameters are optional
    # Uncomment the parameter to set it

    # Defaults to local machine
    ComputerName = "workstation01"

    # Default "c:\temp"
    #Path = "D:\Temp"

    # If excluded, get computer policy only
    #LoggedInUser = "u146413"

    # Default $hostname-$timestamp.html
    #FileName = "gpresult.html"

    # Default is $false, to always get the computer policy
    # Set to $true to get just the logged in user policy
    #UserOnly = $true
}

if($params) {
    get-gpresult @params
} else {
    get-gpresult
}
