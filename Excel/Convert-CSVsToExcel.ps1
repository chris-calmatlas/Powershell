# Convert a folder full of csv's to an excel
function Convert-CSVsToExcel{
    param (
        [Parameter(Mandatory=$true)][String]$Path
    )

    $csvList = Get-ChildItem -Path "$Path" -Filter "*.csv" -ErrorAction SilentlyContinue
    if($csvList){
        Write-Host "Merging:`n$($csvList -join "`n")"
    } else {
        Write-Host "No CSV's at $Path"
        return
    }
    
    $fileName = "$($csvList[0].Directory.Name).xlsx"
    $outPath = "$Path\$fileName"

    #Create a new excel object and add a workbook
    $excel = New-Object -ComObject Excel.Application 
    #$excel.visible = $True
    $newBook = $excel.Workbooks.Add()

    #Open each CSV in excel and move it to the workbook
    foreach ($csv in $csvList){
        $csvBook = $excel.Workbooks.Open($csv.VersionInfo.FileName)
        $csvBook.Worksheets(1).move($newBook.Worksheets(1))
    }
    #Delete the blank sheet1 that was created on object creation
    $newBook.Worksheets($newBook.Worksheets.Count).delete()

    $newBook.SaveAs($outPath)
    $newBook.close()
    $excel.quit()
}

#Convert-CSVsToExcel -Path "C:\temp\FolderWithCSVs"