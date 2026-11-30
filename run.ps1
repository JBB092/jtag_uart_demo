# JTAG UART demo - entry point for Windows.
# Provides the same targets as the Makefile.
# Usage: .\run.ps1 <target> [tests]

param(
    [Parameter(Position = 0)]
    [string]$Target = "help",

    # cocotb test folders under tb/ for the sim target (all by default)
    [Parameter(Position = 1)]
    [string]$Tests = ""
)

$ErrorActionPreference = "Stop"
Set-Location -Path $PSScriptRoot

$CleanDirs  = @("build", "sim_build")
$CleanFiles = @("results.xml", "*.vcd", "*.fst")

# Simulation image (Verilator + cocotb)
$Image = "jtag_uart_demo_sim"

function Test-Ignored([string]$Path) {
    return $Path -match "[\\/](\.venv|\.git)[\\/]"
}

function Show-Help {
    Write-Host "JTAG UART demo - available targets:"
    Write-Host "  .\run.ps1 help           Show this help"
    Write-Host "  .\run.ps1 clean          Remove generated files"
    Write-Host "  .\run.ps1 docker_build   Build the simulation image ($Image)"
    Write-Host "  .\run.ps1 docker_shell   Open a shell in the simulation image"
    Write-Host "  .\run.ps1 sim            Run the cocotb tests in the simulation image"
    Write-Host "                           (one folder: .\run.ps1 sim display)"
    Write-Host "  .\run.ps1 qsys           Generate the Platform Designer system (needs Quartus)"
}

function Assert-Docker {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        Write-Host "Docker was not found. Install Docker Desktop and try again."
        exit 1
    }
}

function Invoke-DockerBuild {
    Assert-Docker
    docker build -t $Image docker
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

function Invoke-DockerShell {
    Assert-Docker
    # The repository is mounted at /work.
    docker run --rm -it -v "${PSScriptRoot}:/work" -w /work $Image bash
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

function Invoke-Sim {
    Assert-Docker
    $MakeArgs = @("make", "-C", "tb")
    if ($Tests) { $MakeArgs += "TESTS=$Tests" }
    docker run --rm -v "${PSScriptRoot}:/work" -w /work $Image @MakeArgs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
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
    "help"         { Show-Help }
    "clean"        { Invoke-Clean }
    "docker_build" { Invoke-DockerBuild }
    "docker_shell" { Invoke-DockerShell }
    "sim"          { Invoke-Sim }
    "qsys"         { & (Join-Path $PSScriptRoot "scripts\qsys_generate.ps1"); exit $LASTEXITCODE }
    default {
        Write-Host "Unknown target: $Target"
        Show-Help
        exit 1
    }
}
