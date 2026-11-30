# Creates and generates the Platform Designer system (jtag_uart_sys).
# Windows version of qsys_generate.sh.
#
#   1. qsys-script runs quartus\qsys\jtag_uart_sys.tcl and writes
#      build\qsys\jtag_uart_sys.qsys
#   2. qsys-generate writes the synthesis files to
#      build\qsys\jtag_uart_sys\synthesis\ (jtag_uart_sys.qip for Quartus)
#
# The Quartus tools are taken from PATH, from $env:QUARTUS_ROOTDIR, or from
# the folder of quartus_sh.

$ErrorActionPreference = "Stop"

$RepoRoot  = Split-Path -Parent $PSScriptRoot
$TclScript = Join-Path $RepoRoot "quartus\qsys\jtag_uart_sys.tcl"
$OutDir    = Join-Path $RepoRoot "build\qsys"
$System    = "jtag_uart_sys"
$Family    = "Cyclone V"
$Part      = "5CSXFC6D6F31C6"

function Find-Tool([string]$Name) {
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $root = $env:QUARTUS_ROOTDIR
    if (-not $root) {
        $quartusSh = Get-Command quartus_sh -ErrorAction SilentlyContinue
        if ($quartusSh) {
            # quartus_sh is in <quartus>\bin64
            $root = Split-Path -Parent (Split-Path -Parent $quartusSh.Source)
        }
    }
    if ($root) {
        $binDir = Join-Path $root "sopc_builder\bin"
        $cmd = Get-Command (Join-Path $binDir $Name) -ErrorAction SilentlyContinue
        if ($cmd) { return $cmd.Source }
    }

    Write-Host "error: $Name not found."
    Write-Host "Add <quartus>\sopc_builder\bin to PATH or set QUARTUS_ROOTDIR=<quartus>."
    exit 1
}

$QsysScript   = Find-Tool "qsys-script"
$QsysGenerate = Find-Tool "qsys-generate"

Write-Host "qsys-script:   $QsysScript"
Write-Host "qsys-generate: $QsysGenerate"

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Push-Location $OutDir
try {
    Write-Host "== Creating $System.qsys"
    & $QsysScript "--script=$TclScript"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    Write-Host "== Generating $System"
    & $QsysGenerate "$System.qsys" "--synthesis=VERILOG" `
        "--output-directory=$(Join-Path $OutDir $System)" `
        "--family=$Family" "--part=$Part"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
finally {
    Pop-Location
}

$TopFile = Join-Path $OutDir "$System\synthesis\$System.v"
Write-Host "== Ports of $System ($TopFile)"
Select-String -Path $TopFile -Pattern '^\s*(input|output)' | ForEach-Object { $_.Line }
Write-Host "== Quartus file: $(Join-Path $OutDir "$System\synthesis\$System.qip")"
