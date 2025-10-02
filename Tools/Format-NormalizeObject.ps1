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