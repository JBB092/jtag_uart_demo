# JTAG UART demo - entry point for Windows.
# Provides the same targets as the Makefile.
# Usage: .\run.ps1 <target> [tests] [-Mode cmd|echo|upper]

param(
    [Parameter(Position = 0)]
    [string]$Target = "help",

    # cocotb test folders under tb/ for the sim target (all by default)
    [Parameter(Position = 1)]
    [string]$Tests = "",

    # Board: bitstream mode and JTAG chain position. On the DE10-Standard,
    # jtagconfig lists the HPS first and the FPGA second.
    [ValidateSet("cmd", "echo", "upper")]
    [string]$Mode = "cmd",
    [int]$Cable = 1,
    [int]$DeviceIndex = 2
)

$ErrorActionPreference = "Stop"
Set-Location -Path $PSScriptRoot

$CleanDirs  = @("build", "sim_build")
$CleanFiles = @("results.xml", "*.vcd", "*.fst")

# Simulation image (Verilator + cocotb)
$Image = "jtag_uart_demo_sim"

$QsysQip = Join-Path $PSScriptRoot "build\qsys\jtag_uart_sys\synthesis\jtag_uart_sys.qip"
$Sof     = Join-Path $PSScriptRoot "build\quartus\board_top_$Mode.sof"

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
    Write-Host "  .\run.ps1 build          Compile with Quartus (-Mode cmd|echo|upper, default cmd)"
    Write-Host "  .\run.ps1 program        Program the FPGA with build\quartus\board_top_<Mode>.sof"
    Write-Host "  .\run.ps1 jtag           List the JTAG chain (jtagconfig)"
    Write-Host "  .\run.ps1 terminal       Open juart-terminal on the FPGA JTAG UART"
    Write-Host "  .\run.ps1 venv           Create .venv with requirements.txt"
    Write-Host "  .\run.ps1 client         Python client (write/read with MATCH/MISMATCH)"
    Write-Host "  .\run.ps1 hw_test        Run the hardware tests (scripts\hw_tests.txt)"
}

function Get-Python {
    $venvPython = Join-Path $PSScriptRoot ".venv\Scripts\python.exe"
    if (Test-Path $venvPython) { return $venvPython }
    return "python"
}

function Invoke-Venv {
    python -m venv .venv
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    & (Join-Path $PSScriptRoot ".venv\Scripts\pip.exe") install -r requirements.txt
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

function Invoke-Client {
    $juart = Find-JuartTerminal
    & (Get-Python) scripts/jtag_uart_fpga.py -c $Cable -d $DeviceIndex --juart $juart
    exit $LASTEXITCODE
}

function Invoke-HwTest {
    $juart = Find-JuartTerminal
    & (Get-Python) scripts/jtag_uart_fpga.py -c $Cable -d $DeviceIndex --juart $juart `
        --script scripts/hw_tests.txt
    exit $LASTEXITCODE
}

function Invoke-Qsys {
    & (Join-Path $PSScriptRoot "scripts\qsys_generate.ps1")
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

function Invoke-Build {
    if (-not (Test-Path $QsysQip)) { Invoke-Qsys }
    quartus_sh -t quartus/build.tcl $Mode
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

function Invoke-Program {
    if (-not (Test-Path $Sof)) {
        Write-Host "error: $Sof not found. Run: .\run.ps1 build -Mode $Mode"
        exit 1
    }
    quartus_pgm -m jtag -c $Cable -o "p;$Sof@$DeviceIndex"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

function Find-JuartTerminal {
    $cmd = Get-Command juart-terminal -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $quartusSh = Get-Command quartus_sh -ErrorAction SilentlyContinue
    if ($quartusSh) {
        $cmd = Get-Command (Join-Path (Split-Path -Parent $quartusSh.Source) "juart-terminal") `
            -ErrorAction SilentlyContinue
        if ($cmd) { return $cmd.Source }
    }
    Write-Host "error: juart-terminal not found. Add it to PATH."
    exit 1
}

function Invoke-Terminal {
    $juart = Find-JuartTerminal
    & $juart -c $Cable -d $DeviceIndex -i 0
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
    "qsys"         { Invoke-Qsys }
    "build"        { Invoke-Build }
    "program"      { Invoke-Program }
    "jtag"         { jtagconfig }
    "terminal"     { Invoke-Terminal }
    "venv"         { Invoke-Venv }
    "client"       { Invoke-Client }
    "hw_test"      { Invoke-HwTest }
    default {
        Write-Host "Unknown target: $Target"
        Show-Help
        exit 1
    }
}
