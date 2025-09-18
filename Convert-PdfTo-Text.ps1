<#
.SYNOPSIS
    Converts PDF files to text or markdown format.
.DESCRIPTION
    Recursively finds PDF files in a specified directory and converts them to individual text/markdown files or merges them into a single file.
.PARAMETER Path
    The path to the directory containing the PDF files.
.PARAMETER OutputDirectory
    The directory where the converted files will be saved. Defaults to an 'output' subdirectory in the source path.
.PARAMETER OutputToStdout
    Rather than dumping to files, all output will be to the console.
.PARAMETER MergeFiles
    If specified, merges the content of all PDF files into a single file.
.PARAMETER MergedFileName
    The name of the merged file. Defaults to '_AllDocuments.md'.
.PARAMETER Format
    The output format for individual files ('md' or 'txt'). Defaults to 'md'.
.EXAMPLE
    PS C:\> .\Convert-PdfTo-Text.ps1 -Path "C:\path\to\documents"
    Converts all PDFs in "C:\path\to\documents" to individual markdown files in "C:\path\to\documents\output".
.EXAMPLE
    PS C:\> .\Convert-PdfTo-Text.ps1 -Path "C:\path\to\documents" -MergeFiles
    Merges all PDFs in "C:\path\to\documents" into a single file named "_AllDocuments.md" in the output directory.
.EXAMPLE
    PS C:\> .\Convert-PdfTo-Text.ps1 -Path "C:\path\to\documents" -OutputDirectory "C:\my\output" -Format txt
    Converts all PDFs to individual .txt files in the "C:\my\output" directory.
.EXAMPLE
    PS C:\> .\Convert-PdfTo-Text.ps1 -Path "Y:\2013-12-10 ESC 01245 Asamblea.pdf" -OutputToStdout
#>
[CmdletBinding()]

param (
    [Parameter(Mandatory=$true, Position=0)]
    [string]$Path,

    [Parameter(Mandatory=$false, Position=1)]
    [string]$OutputDirectory,

    [Parameter(Mandatory=$false)]
    [switch]$OutputToStdout,

    [Parameter(Mandatory=$false)]
    [switch]$MergeFiles,

    [Parameter(Mandatory=$false)]
    [string]$MergedFileName = '_AllDocuments.md',

    [ValidateSet('md', 'txt')]
    [string]$Format = 'md'
)

# Check if the PSWritePDF module is available
if (-not (Get-Module -ListAvailable -Name PSWritePDF)) {
    Write-Warning "The 'PSWritePDF' module is not installed. Please install it by running: 'Install-Module -Name PSWritePDF -Scope CurrentUser'"
    return
}

# Set output directory
if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path -Path $Path -ChildPath 'output'
}

if (-not (Test-Path -Path $OutputDirectory)) {
    if (-not $OutputToStdout) {
        New-Item -Path $OutputDirectory -ItemType Directory | Out-Null
    }
}

$logFilePath = Join-Path -Path $OutputDirectory -ChildPath 'conversion.log'
$logContent = @()

# Get PDF files
$pdfFiles = Get-ChildItem -Path $Path -Filter *.pdf -Recurse

Write-Output "Found $($pdfFiles.Count) PDF files to process."

if ($MergeFiles) {
    $mergedContent = @()
    $mergedFilePath = Join-Path -Path $OutputDirectory -ChildPath $MergedFileName

    foreach ($pdfFile in $pdfFiles) {
        Write-Output "Processing $($pdfFile.FullName)..."
        try {
            $pdfText = Convert-PDFToText -FilePath $pdfFile.FullName
            $fileInfo = Get-Item -Path $pdfFile.FullName

            $mergedContent += "---"
            $mergedContent += 'source_file: "' + $pdfFile.FullName + '"'
            $mergedContent += 'source_creation_time: "' + $fileInfo.CreationTimeUtc + '"'
            $mergedContent += 'source_last_write_time: "' + $fileInfo.LastWriteTimeUtc + '"'
            $mergedContent += "source_size_bytes: $($fileInfo.Length)"
            $mergedContent += "---"
            $mergedContent += ""
            $mergedContent += $pdfText
            $mergedContent += ""
            $mergedContent += "--- END OF FILE: $($pdfFile.Name) ---"
            $mergedContent += ""

            if (-not $OutputToStdout) {
                $logContent += "[SUCCESS] Processed $($pdfFile.FullName)"
            }
        }
        catch {
            Write-Error "Error processing file $($pdfFile.FullName): $_ "
            $logContent += "[ERROR] Failed to process $($pdfFile.FullName): $_ "
        }
    }

    Set-Content -Path $mergedFilePath -Value ($mergedContent | Out-String)
    $logContent += "All content merged into $mergedFilePath"
    if (-not $OutputToStdout) {
        Write-Output "Successfully merged content from $($pdfFiles.Count) files into $mergedFilePath."
    }

} else {
    foreach ($pdfFile in $pdfFiles) {
        Write-Output "Processing $($pdfFile.FullName)..."
        $outputFileName = "$([System.IO.Path]::GetFileNameWithoutExtension($pdfFile.Name)).$Format"
        $outputFilePath = Join-Path -Path $OutputDirectory -ChildPath $outputFileName

        try {
            $pdfText = Convert-PDFToText -FilePath $pdfFile.FullName
            $fileInfo = Get-Item -Path $pdfFile.FullName
            $fileContent = @()

            if ($Format -eq 'md') {
                $fileContent += "---"
                $fileContent += 'source_file: "' + $pdfFile.FullName + '"'
                $fileContent += 'source_creation_time: "' + $fileInfo.CreationTime + '"'
                $fileContent += 'source_last_write_time: "' + $fileInfo.LastWriteTime + '"'
                $fileContent += "source_size_bytes: $($fileInfo.Length)"
                $fileContent += "---"
                $fileContent += ""
            }

            $fileContent += $pdfText

            if ($OutputToStdout) {
                    # Volcar a stdout para piping o redirección
                    $fileContent | Out-String | Write-Output
            }
            else {
                # Comportamiento original: escribir a archivo
                Set-Content -Path $outputFilePath -Value ($fileContent | Out-String) -Encoding UTF8
            }

            if (-not $OutputToStdout) {
                $logContent += "[SUCCESS] Converted $($pdfFile.FullName) to $outputFilePath"
            }
        }
        catch {
            Write-Error "Error processing file $($pdfFile.FullName): $_ "
            $logContent += "[ERROR] Failed to process $($pdfFile.FullName): $_ "
        }
    }
    if (-not $OutputToStdout) {
        Write-Output "Successfully processed $($pdfFiles.Count) files. See output in $OutputDirectory."
    }
}

# Write log file
if (-not $OutputToStdout) {
    Set-Content -Path $logFilePath -Value ($logContent | Out-String)
    Write-Output "Conversion log written to $logFilePath"
}
