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
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory=$true)]
    [string]$InputDirectory,
    
    [Parameter(Mandatory=$false)]
    [string]$GeminiModel = "gemini-pro"
)

function Invoke-GeminiEnrichment {
    param (
        [string]$FilePath,
        [string]$Content
    )
    
    $prompt = @"
Analiza este documento de escritura pública y extrae los metadatos clave. 
Responde SOLO con el YAML del front matter actualizado, sin explicaciones adicionales.

Metadatos a extraer:
- document_type: tipo de documento (escritura, testimonio, etc.)
- inscription_date: fecha de inscripción (formato YYYY-MM-DD)
- notary_number: número de notaría
- deed_number: número de escritura/testimonio  
- parties_involved: partes que intervienen (comprador, vendedor, etc.)
- property_address: dirección del inmueble
- registry_folio: folio real o electrónico
- movements_count: número aproximado de movimientos registrales
- act_type: tipo de acto (compraventa, hipoteca, cancelación, etc.)

Documento a analizar:
$Content

Responde únicamente con:
```yaml
---
# Metadatos del archivo (mantener existentes)
source_file: [mantener_valor_existente]
source_creation_time: [mantener_valor_existente] 
source_last_write_time: [mantener_valor_existente]
source_size_bytes: [mantener_valor_existente]

# Metadatos del contenido (nuevos)
document_type: "valor_extraído"
inscription_date: "YYYY-MM-DD"
notary_number: "número"
deed_number: "número" 
parties_involved: ["parte1", "parte2"]
property_address: "dirección"
registry_folio: "folio"
movements_count: número
act_type: "tipo_acto"
enriched_date: "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
---
```
"@

    try {
        # Llamada a Gemini CLI
        $geminiResponse = & gemini generate -m $GeminiModel --temperature 0.1 $prompt
        return $geminiResponse
    }
    catch {
        Write-Error "Error calling Gemini for file $FilePath`: $_"
        return $null
    }
}

function Update-MarkdownFrontMatter {
    param (
        [string]$FilePath,
        [string]$NewFrontMatter
    )
    
    $content = Get-Content -Path $FilePath -Raw
    
    # Extraer front matter existente y contenido
    if ($content -match '^---\r?\n(.*?)\r?\n---\r?\n(.*)$') {
        $existingFrontMatter = $matches[1]
        $documentContent = $matches[2]
        
        # Extraer valores existentes
        $sourceFile = ($existingFrontMatter | Select-String "source_file: (.+)").Matches[0].Groups[1].Value
        $sourceCreation = ($existingFrontMatter | Select-String "source_creation_time: (.+)").Matches[0].Groups[1].Value
        $sourceWrite = ($existingFrontMatter | Select-String "source_last_write_time: (.+)").Matches[0].Groups[1].Value
        $sourceSize = ($existingFrontMatter | Select-String "source_size_bytes: (.+)").Matches[0].Groups[1].Value
        
        # Reemplazar placeholders en nueva respuesta de Gemini
        $enrichedFrontMatter = $NewFrontMatter -replace '\[mantener_valor_existente\]', $sourceFile
        $enrichedFrontMatter = $enrichedFrontMatter -replace '\[mantener_valor_existente\]', $sourceCreation  
        $enrichedFrontMatter = $enrichedFrontMatter -replace '\[mantener_valor_existente\]', $sourceWrite
        $enrichedFrontMatter = $enrichedFrontMatter -replace '\[mantener_valor_existente\]', $sourceSize
        
        # Reconstruir archivo
        $newContent = $enrichedFrontMatter + "`n`n" + $documentContent
        Set-Content -Path $FilePath -Value $newContent
        
        return $true
    }
    else {
        Write-Warning "Could not parse front matter in file: $FilePath"
        return $false
    }
}

# Procesar archivos markdown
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
        
        # Pausa breve para no saturar API
        Start-Sleep -Seconds 2
    }
    catch {
        Write-Error "Error processing $($mdFile.FullName): $_"
        $logContent += "[ERROR] Exception processing $($mdFile.FullName): $_"
    }
}

# Escribir log
Set-Content -Path $logPath -Value ($logContent | Out-String)
Write-Output "Enrichment completed. Log written to $logPath"