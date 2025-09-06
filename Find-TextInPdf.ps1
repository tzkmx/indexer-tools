<#
.SYNOPSIS
    Searches for text within PDF files in a specified directory.
.DESCRIPTION
    Recursively finds PDF files in a directory and searches for a specified text pattern within them.
.PARAMETER Directory
    The directory to search for PDF files.
.PARAMETER TextToSearch
    The text pattern to search for within the PDF files.
.EXAMPLE
    PS C:\> .\Find-TextInPdf.ps1 -Directory "C:\path\to\documents" -TextToSearch "your-text-here"
    Searches for "your-text-here" in all PDF files located in "C:\path\to\documents" and its subdirectories.
#>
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