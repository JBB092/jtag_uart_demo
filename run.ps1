# JTAG UART demo - entry point for Windows.
# Provides the same targets as the Makefile.
# Usage: .\run.ps1 <target>

param(
    [Parameter(Position = 0)]
    [string]$Target = "help"
)

$ErrorActionPreference = "Stop"
Set-Location -Path $PSScriptRoot

$CleanDirs  = @("build", "sim_build")
$CleanFiles = @("results.xml", "*.vcd", "*.fst")

function Test-Ignored([string]$Path) {
    return $Path -match "[\\/](\.venv|\.git)[\\/]"
}

function Show-Help {
    Write-Host "JTAG UART demo - available targets:"
    Write-Host "  .\run.ps1 help    Show this help"
    Write-Host "  .\run.ps1 clean   Remove generated files"
}

function Invoke-Clean {
    foreach ($dir in $CleanDirs) {
        if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
    }
    Get-ChildItem -Recurse -Force -Directory -Filter "__pycache__" |
        Where-Object { -not (Test-Ignored $_.FullName) } |
        Remove-Item -Recurse -Force
    Get-ChildItem -Recurse -Force -File -Include $CleanFiles |
        Where-Object { -not (Test-Ignored $_.FullName) } |
        Remove-Item -Force
    Write-Host "Clean done."
}

switch ($Target.ToLower()) {
    "help"  { Show-Help }
    "clean" { Invoke-Clean }
    default {
        Write-Host "Unknown target: $Target"
        Show-Help
        exit 1
    }
}
