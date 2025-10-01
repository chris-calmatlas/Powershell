function Compare-EntraUsers{
    param(
        [Array]$Source,
        [Array]$Dest,
        [String]$SharedProp,
        [hashtable]$Transform,
        [Switch]$PropsMustBeEqual,
        [Array]$Ignore
    )
    #Convert to hashtables
    $sourceUsers = @{}
    $destUsers = @{}
    $Source.foreach{$sourceUsers[$_.$SharedProp] = $_}
    $Dest.foreach{$destUsers[$_.$SharedProp] = $_}

    # Lists to populate based on state
    $newUsers = @{}
    $changedUsers = @{}
    $missingUsers = @()

    # Transform property names.
    # Add the destination property name to the sourcetable and rename the source property name
    $Transform.keys.foreach{
        $sourceProp = $_
        $destProp = $Transform[$sourceProp]

        $sourceUsers.values.foreach{
            $sourceUser = $_
            $origValue = $sourceUser.$sourceProp
            Add-Member -InputObject $sourceUser -NotePropertyName $destProp -NotePropertyValue $origValue
            Add-Member -InputObject $sourceUser -NotePropertyName "($sourceProp)" -NotePropertyValue $origValue
            $sourceUser.psobject.properties.remove($sourceProp)
        }

        # Add to the new column to the ignore list
        $Ignore += "($sourceProp)"
    }

    # Check if user already exists, add or edit as needed
    $sourceUsers.values.foreach{
        $sourceUser = $_
        $destUser = $destUsers[$sourceUser.$SharedProp]
        if($destUser){
            # Check if we need to update the data
            foreach($sourceProp in $sourceUser.psobject.properties){
                $sourceKey = $sourceProp.Name
                $sourceValue = $sourceProp.Value

                # Skip Ignored properties
                if($sourceKey -in $Ignore){
                    continue
                }
                
                # Let's consider "starts with" good enough for comparing values
                # Since guest account display names are sometimes appended with more info.
                # Override this behavior with a flag
                if($PropsMustBeEqual){
                    if(($destUser.$sourceKey).toLower() -ne $sourceValue.toLower()){
                        $changedUsers[$sourceUser.$SharedProp] = @{
                            Source = $sourceUser
                            Dest = $destUser
                        }
                        break
                    }
                } else {
                    # Blank dest prop must match blank source
                    if($destUser.$sourceKey){
                        if(-not ($destUser.$sourceKey).startsWith($sourceValue, "CurrentCultureIgnoreCase")){
                            $changedUsers[$sourceUser.$SharedProp] = @{
                                Source = $sourceUser
                                Dest = $destUser
                            }
                            break
                        }
                    } else {
                        if($destUser.$sourceKey -ne $sourceValue){
                            $changedUsers[$sourceUser.$SharedProp] = @{
                                Source = $sourceUser
                                Dest = $destUser
                            }
                            break
                        }
                    }
                    
                }
            }
        } else {
            $newUsers[$sourceUser.$SharedProp] = $sourceUser
        }
    }

    # Users in the destination that aren't in the source were probably removed. 
    $destUsers.values.foreach{
        $destUser = $_
        $foundUser = $sourceUsers[$destUser.$SharedProp]
        if(-not $foundUser){
            $missingUsers += $destUser
        }
    }

    #Normalize all objects in an array of objects
    $props = $sourceUsers.values.ForEach{ $_.PSObject.Properties.Name } | Select-Object -Unique
    $comparedSource = $sourceUsers.values | Select-Object $props

    #Normalize all objects in an array of objects
    $props = $destUsers.values.ForEach{ $_.PSObject.Properties.Name } | Select-Object -Unique
    $comparedDest = $sourceUsers.values | Select-Object $props

    return [PSCustomObject]@{
        new = $newUsers.values
        changed = $changedUsers
        missing = $missingUsers
        source = $comparedSource
        dest = $comparedDest
    }
}