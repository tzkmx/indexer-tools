<#
.SYNOPSIS
    Enriches markdown front matter with document content metadata using Gemini.
.DESCRIPTION
    Takes markdown files created by Convert-PdfTo-Text.ps1 and enriches their front matter 
    with document-specific metadata extracted by Gemini.
.PARAMETER InputDirectory
    Directory containing markdown files to enrich.
.PARAMETER GeminiModel
    Gemini model to use (defaults to gemini-pro).
.EXAMPLE
    .\Enrich-FrontMatter.ps1 -InputDirectory ./output -GeminiModel gemini-pro
.NOTES
    Ensure you have Gemini CLI installed and available in your PATH.
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory=$true)]
    [string]$InputDirectory,
    
    [Parameter(Mandatory=$false)]
    [string]$GeminiModel = "gemini-pro"
)

function Invoke-GeminiEnrichment {
    <#
    .SYNOPSIS
        Sends document content to Gemini CLI to enrich front matter.
    .DESCRIPTION
        Constructs a prompt and interacts with Gemini CLI via stdin, returning the YAML response.
    .PARAMETER FilePath
        The markdown file path (for logging).
    .PARAMETER Content
        The markdown file content.
    .OUTPUTS
        [string] The enriched YAML front matter from Gemini.
    #>
    param (
        [string]$FilePath,
        [string]$Content
    )

    # Build the prompt as a single string to avoid unwanted newlines
    $prompt = "Analiza este documento de escritura pública y extrae los metadatos clave.`n" +
        "Responde SOLO con el YAML del front matter actualizado, sin explicaciones adicionales.`n" +
        "`nMetadatos a extraer:`n" +
        "- document_type: tipo de documento (escritura, testimonio, etc.)`n" +
        "- inscription_date: fecha de inscripción (formato YYYY-MM-DD)`n" +
        "- notary_number: número de notaría`n" +
        "- deed_number: número de escritura/testimonio`n" +
        "- parties_involved: partes que intervienen (comprador, vendedor, etc.)`n" +
        "- property_address: dirección del inmueble`n" +
        "- registry_folio: folio real o electrónico`n" +
        "- movements_count: número aproximado de movimientos registrales`n" +
        "- act_type: tipo de acto (compraventa, hipoteca, cancelación, etc.)`n" +
        "`nDocumento a analizar:`n$Content`n" +
        "`nResponde únicamente con:`n```yaml`n---`n" +
        "# Metadatos del archivo (mantener existentes)`n" +
        "source_file: [mantener_valor_existente]`n" +
        "source_creation_time: [mantener_valor_existente]`n" +
        "source_last_write_time: [mantener_valor_existente]`n" +
        "source_size_bytes: [mantener_valor_existente]`n" +
        "`n# Metadatos del contenido (nuevos)`n" +
        "document_type: \"valor_extraído\"`n" +
        "inscription_date: \"YYYY-MM-DD\"`n" +
        "notary_number: \"número\"`n" +
        "deed_number: \"número\"`n" +
        "parties_involved: [\"parte1\", \"parte2\"]`n" +
        "property_address: \"dirección\"`n" +
        "registry_folio: \"folio\"`n" +
        "movements_count: número`n" +
        "act_type: \"tipo_acto\"`n" +
        "enriched_date: \"$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')\"`n" +
        "---`n```"

    try {
        # Use Start-Process to interact with gemini CLI via stdin
        $processInfo = New-Object System.Diagnostics.ProcessStartInfo
        $processInfo.FileName = "gemini"
        $processInfo.Arguments = "generate -m $GeminiModel --temperature 0.1"
        $processInfo.RedirectStandardInput = $true
        $processInfo.RedirectStandardOutput = $true
        $processInfo.RedirectStandardError = $true
        $processInfo.UseShellExecute = $false

        $process = New-Object System.Diagnostics.Process
        $process.StartInfo = $processInfo
        $process.Start() | Out-Null

        # Write prompt to stdin
        $process.StandardInput.Write($prompt)
        $process.StandardInput.Close()

        # Read output and error
        $geminiResponse = $process.StandardOutput.ReadToEnd()
        $errorOutput = $process.StandardError.ReadToEnd()
        $process.WaitForExit()

        if ($process.ExitCode -ne 0) {
            Write-Error "Gemini CLI exited with code $($process.ExitCode): $errorOutput"
            return $null
        }

        return $geminiResponse.Trim()
    }
    catch {
        Write-Error "Error calling Gemini for file $FilePath`: $_"
        return $null
    }
}

function Update-MarkdownFrontMatter {
    <#
    .SYNOPSIS
        Updates the front matter of a markdown file with new YAML.
    .DESCRIPTION
        Extracts existing front matter and replaces placeholders with original metadata.
    .PARAMETER FilePath
        Path to the markdown file.
    .PARAMETER NewFrontMatter
        New YAML front matter from Gemini.
    .OUTPUTS
        [bool] Success status.
    #>
    param (
        [string]$FilePath,
        [string]$NewFrontMatter
    )
    
    $content = Get-Content -Path $FilePath -Raw

    # Use regex to extract front matter and document content
    if ($content -match '^---\r?\n(.*?)\r?\n---\r?\n(.*)$') {
        $existingFrontMatter = $matches[1]
        $documentContent = $matches[2]

        # Safely extract values from existing front matter
        $sourceFile = ($existingFrontMatter | Select-String "source_file: (.+)").Matches[0].Groups[1].Value
        $sourceCreation = ($existingFrontMatter | Select-String "source_creation_time: (.+)").Matches[0].Groups[1].Value
        $sourceWrite = ($existingFrontMatter | Select-String "source_last_write_time: (.+)").Matches[0].Groups[1].Value
        $sourceSize = ($existingFrontMatter | Select-String "source_size_bytes: (.+)").Matches[0].Groups[1].Value

        # Replace all [mantener_valor_existente] occurrences in order
        $enrichedFrontMatter = $NewFrontMatter
        $enrichedFrontMatter = $enrichedFrontMatter -replace '\[mantener_valor_existente\]', [Regex]::Escape($sourceFile), 1
        $enrichedFrontMatter = $enrichedFrontMatter -replace '\[mantener_valor_existente\]', [Regex]::Escape($sourceCreation), 1
        $enrichedFrontMatter = $enrichedFrontMatter -replace '\[mantener_valor_existente\]', [Regex]::Escape($sourceWrite), 1
        $enrichedFrontMatter = $enrichedFrontMatter -replace '\[mantener_valor_existente\]', [Regex]::Escape($sourceSize), 1

        # Rebuild file
        $newContent = $enrichedFrontMatter + "`n`n" + $documentContent
        Set-Content -Path $FilePath -Value $newContent

        return $true
    }
    else {
        Write-Warning "Could not parse front matter in file: $FilePath"
        return $false
    }
}

# Process markdown files
$markdownFiles = Get-ChildItem -Path $InputDirectory -Filter "*.md" -Recurse | Where-Object { $_.Name -ne '_AllDocuments.md' }

$logPath = Join-Path -Path $InputDirectory -ChildPath 'enrichment.log'
$logContent = @()

Write-Output "Found $($markdownFiles.Count) markdown files to enrich."

foreach ($mdFile in $markdownFiles) {
    Write-Output "Enriching $($mdFile.Name)..."

    try {
        $content = Get-Content -Path $mdFile.FullName -Raw
        $enrichedFrontMatter = Invoke-GeminiEnrichment -FilePath $mdFile.FullName -Content $content

        if ($enrichedFrontMatter) {
            $success = Update-MarkdownFrontMatter -FilePath $mdFile.FullName -NewFrontMatter $enrichedFrontMatter
            if ($success) {
                $logContent += "[SUCCESS] Enriched $($mdFile.FullName)"
                Write-Output "✓ Successfully enriched $($mdFile.Name)"
            } else {
                $logContent += "[WARNING] Could not update front matter for $($mdFile.FullName)"
            }
        } else {
            $logContent += "[ERROR] Gemini failed to process $($mdFile.FullName)"
        }

        # Brief pause to avoid API saturation
        Start-Sleep -Seconds 2
    }
    catch {
        Write-Error "Error processing $($mdFile.FullName): $_"
        $logContent += "[ERROR] Exception processing $($mdFile.FullName): $_"
    }
}

# Write log
Set-Content -Path $logPath -Value ($logContent | Out-String)
Write-Output "Enrichment completed. Log written to $logPath"
