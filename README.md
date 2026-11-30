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

## Simulation environment

Simulation runs inside a Docker image with Verilator and cocotb, so the
only requirement on the host is Docker (Docker Desktop on Windows).

| Tool      | Version |
|-----------|---------|
| Ubuntu    | 24.04   |
| Verilator | 5.044   |
| cocotb    | 2.1.0   |

```sh
make docker_build    # first build compiles Verilator, it takes several minutes
make docker_shell    # shell with the repository mounted at /work
```

On Windows, use `.\run.ps1 docker_build` and `.\run.ps1 docker_shell`.

## Running the tests

```sh
make sim                  # every folder under tb/
make sim TESTS=display    # a single folder
```

On Windows: `.\run.ps1 sim` or `.\run.ps1 sim display`.

| Folder                | What it checks                                            |
|-----------------------|-----------------------------------------------------------|
| `tb/display/`         | Display decoders from the vJTAG demo (bin2bcd, bcd2seven) |
| `tb/jtag_uart_stub/`  | Simulation model of the JTAG UART IP (DATA and CONTROL)   |
| `tb/jtag_uart_ctrl/`  | Avalon master that moves bytes to and from the JTAG UART  |
| `tb/cmd_interpreter/` | Text commands `W`/`R`, responses `OK`, data and `ERR`     |
| `tb/system/`          | Whole design (`board_top`): the vJTAG demo tests          |
| `tb/echo/`            | Bring-up modes: echo and uppercase echo (built twice)     |

The system tests use `CLK_HZ = 1000`, so one second of the 1 Hz logic is
1000 clock cycles:

| Test                           | Check                                          |
|--------------------------------|------------------------------------------------|
| `test_read_switches`           | `R 00000008` with `SW = 0x154` returns `0154`  |
| `test_scratchpad`              | `W 00000004 CAFE`, then `R 00000004` -> `CAFE` |
| `test_unmapped_address`        | `R 0000000C` returns `DEAD`                    |
| `test_configure_loads_counter` | Write `04D2`, press `KEY[1]`: HEX shows `1234` |
| `test_keys_up_down`            | `KEY[2]` adds 1, `KEY[3]` subtracts 1          |
| `test_auto_count`              | With `SW[0] = 1` the counter adds 1 per second |

The decoders in `rtl/bin2bcd/` and `rtl/bcd2seven/` are copied unchanged
from the vJTAG demo.

In simulation, the JTAG UART IP is replaced by
`rtl/jtag_uart/jtag_uart_sim_stub.sv`, an Avalon-MM slave with the same
registers. `tb/common/jtag_uart_host.py` drives its host side and plays the
role of `juart-terminal`.

## Design

```text
PC (juart-terminal) -- USB-Blaster -- JTAG UART IP -- jtag_uart_avalon_ctrl
    -- cmd_interpreter -- register_bank -- KEY / SW / HEX / LEDR
```

| Module                  | Folder                 | Role                                         |
|-------------------------|------------------------|----------------------------------------------|
| `board_top`             | `rtl/board/`           | Top level for the DE10-Standard              |
| `jtag_uart_port`        | `rtl/jtag_uart/`       | JTAG UART IP in Quartus, stub in simulation  |
| `jtag_uart_avalon_ctrl` | `rtl/jtag_uart/`       | Avalon master: IP registers <-> byte streams |
| `cmd_interpreter`       | `rtl/cmd_interpreter/` | Text commands -> register accesses           |
| `register_bank`         | `rtl/register_bank/`   | Register map, counter and 1 Hz pulse         |

## Platform Designer system

The JTAG UART IP lives in a small Platform Designer system, `jtag_uart_sys`,
created by a script instead of being edited by hand:

```sh
make qsys            # Windows: .\run.ps1 qsys
```

1. `qsys-script` runs `quartus/qsys/jtag_uart_sys.tcl` and writes
   `build/qsys/jtag_uart_sys.qsys` (it can be opened in Platform Designer).
2. `qsys-generate` writes the synthesis files to
   `build/qsys/jtag_uart_sys/synthesis/`, including `jtag_uart_sys.qip`.

The system has a clock source (50 MHz) and the JTAG UART IP with 64-character
FIFOs. The IP slave interface is exported as `uart`, so the Avalon master is
`jtag_uart_avalon_ctrl`. The tools are found on `PATH`, in
`$QUARTUS_ROOTDIR/sopc_builder/bin`, or next to `quartus_sh`.

## Bring-up modes

To check the JTAG UART path on the board one layer at a time, `board_top`
can replace the command interpreter with a loopback, chosen with a macro:

| Macro           | Behavior                                           |
|-----------------|----------------------------------------------------|
| `BRINGUP_ECHO`  | Every character comes back unchanged               |
| `BRINGUP_UPPER` | Every character comes back, lowercase in uppercase |
| (none)          | Command interpreter (normal operation)             |

The uppercase mode shows that the characters really go through the FPGA
logic and are not echoed by the terminal.

## Command protocol

Each command is one text line and gets exactly one response line.

| Command               | Example           | Response          |
|-----------------------|-------------------|-------------------|
| Write                 | `W 00000004 CAFE` | `OK`              |
| Read                  | `R 00000008`      | `0154` (4 digits) |
| Anything else         | `X 12`            | `ERR`             |

- `W` or `R`, upper or lower case, then one space between fields.
- Address: 1 to 8 hex digits (32 bits). Data: 1 to 4 hex digits (16 bits).
  No `0x` prefix.
- A line ends with `\r` or `\n`. Empty lines are ignored, so `\r\n`
  gives a single response.

## Register map

Same as the vJTAG demo (`rtl/register_bank/register_bank.sv`).

| Address      | Register     | Access       | Description              |
|--------------|--------------|--------------|--------------------------|
| `0x00000000` | `counter`    | Read         | 16-bit counter           |
| `0x00000004` | `scratchpad` | Read / write | Test register            |
| `0x00000008` | `SW`         | Read         | Switches `SW[9:0]`       |
| Other        | -            | Read         | Returns `0xDEAD`         |

Writes to any address update the last written value, which `KEY[1]`
loads into the counter. Writes to addresses other than `0x4` change no
register and still respond `OK`.

| Board input/output  | Function                                                |
|---------------------|---------------------------------------------------------|
| `KEY[0]`            | Reset                                                   |
| `KEY[1]`            | Configure: load the last written value into the counter |
| `KEY[2]` / `KEY[3]` | Increment / decrement the counter                       |
| `SW[0]`             | Increment the counter once per second                   |
| `HEX3`-`HEX0`       | Counter value in decimal                                |
| `LEDR[0]`           | 1 Hz pulse                                              |
| `LEDR[1]`           | Character received from the PC                          |
| `LEDR[2]`           | Character sent to the PC                                |
| `LEDR[9:8]`         | Bring-up mode: `00` commands, `01` echo, `10` uppercase |

The LEDs stay on for 100 ms after each event so they can be seen.
