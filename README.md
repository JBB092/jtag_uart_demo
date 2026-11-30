# JTAG UART demo

Demonstration for the Taller de Diseño Digital course: reading and writing
FPGA registers from a PC through the Intel JTAG UART IP, as an alternative
to the Virtual JTAG (vJTAG) demo.

Target board: Terasic DE10-Standard (Cyclone V SoC 5CSXFC6D6F31C6N).

> Work in progress. Full documentation will be added in later commits.

## Quick start

Linux:

```sh
make help
```

Windows (PowerShell):

```powershell
.\run.ps1 help
```

If PowerShell blocks the script, run it with:

```powershell
powershell -ExecutionPolicy Bypass -File .\run.ps1 help
```
