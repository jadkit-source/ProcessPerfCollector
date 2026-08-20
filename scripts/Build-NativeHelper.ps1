[CmdletBinding()]
param(
    [string]$Source = (Join-Path $PSScriptRoot '..\src\ProcessMetricsNative.cs'),
    [string]$Output = (Join-Path $PSScriptRoot '..\bin\ProcessMetricsNative.dll')
)

$ErrorActionPreference = 'Stop'
$Source = [IO.Path]::GetFullPath($Source)
$Output = [IO.Path]::GetFullPath($Output)
$OutDir = Split-Path $Output -Parent

if (-not (Test-Path $Source)) {
    throw "Source file not found: $Source"
}

if (-not (Test-Path $OutDir)) {
    New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
}

if (Test-Path $Output) {
    Remove-Item $Output -Force
}

$code = Get-Content -Path $Source -Raw
Add-Type -TypeDefinition $code -Language CSharp -OutputAssembly $Output -OutputType Library

Write-Host "Built: $Output"
