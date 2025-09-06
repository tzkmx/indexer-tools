[CmdletBinding()]
param (
    [Parameter(Mandatory=$true, Position=0)]
    [string]$Directory,

    [Parameter(Mandatory=$true, Position=1)]
    [string]$TextToSearch
)

# Check if the PSWritePDF module is available
if (-not (Get-Module -ListAvailable -Name PSWritePDF)) {
    Write-Warning "The 'PSWritePDF' module is not installed. Please install it by running: 'Install-Module -Name PSWritePDF -Scope CurrentUser'"
    return
}

$pdfFiles = Get-ChildItem -Path $Directory -Filter *.pdf -Recurse

$foundFiles = @()

foreach ($pdfFile in $pdfFiles) {
    try {
        $pdfText = Convert-PDFToText -FilePath $pdfFile.FullName
        if ($pdfText | Select-String -Pattern $TextToSearch -Quiet) {
            $foundFiles += $pdfFile.FullName
        }
    }
    catch {
        Write-Error "Error processing file $($pdfFile.FullName): $_"
    }
}

if ($foundFiles) {
    Write-Output "Text found in the following files:"
    $foundFiles
}
else {
    Write-Output "Text not found in any PDF files."
}