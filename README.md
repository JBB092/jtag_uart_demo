# JTAG UART demo

Demonstration for the Taller de Diseño Digital course: reading and writing
FPGA registers from a PC through the Intel **JTAG UART** IP, as an
alternative to the Virtual JTAG (vJTAG) demo. It uses the same USB-Blaster
cable that programs the board, and keeps the register map, board behavior,
Python client and tests of the vJTAG demo. Only the communication block
changes.

Target board: Terasic DE10-Standard (Cyclone V SoC 5CSXFC6D6F31C6N).

```text
Python client -- juart-terminal -- USB-Blaster -- JTAG UART IP
    -- jtag_uart_avalon_ctrl -- cmd_interpreter -- register_bank -- KEY / SW / HEX / LEDR
```

The full design, decisions and verification plan are in
[docs/design.md](docs/design.md); results on the board and tool versions are
in [docs/board_results.md](docs/board_results.md).

## Requirements

| For           | Needs                                                                                                               |
|---------------|---------------------------------------------------------------------------------------------------------------------|
| Simulation    | Docker (Docker Desktop on Windows)                                                                                  |
| Board         | Quartus Prime Lite 25.1 (`quartus_sh`, `quartus_pgm`, `jtagconfig`, `juart-terminal` on `PATH`) and a DE10-Standard |
| Python client | Python 3                                                                                                            |

Every target works on Linux with `make <target>` and on Windows with
`.\run.ps1 <target>`. If PowerShell blocks the script, run it with
`powershell -ExecutionPolicy Bypass -File .\run.ps1 <target>`.

## Quick start

Simulation (35 cocotb tests):

```sh
make docker_build        # once; compiles Verilator, takes several minutes
make sim                 # every test folder
make sim TESTS=system    # one folder
```

Board:

```sh
make build               # Platform Designer system + Quartus (MODE=cmd)
make program
make venv                # once
make client              # interactive console
make hw_test             # scripted hardware tests
```

Bring-up modes, to check the JTAG UART path before the command logic:

```sh
make build MODE=echo && make program MODE=echo && make terminal
make build MODE=upper && make program MODE=upper && make terminal
```

On Windows the mode is a named option: `.\run.ps1 build -Mode echo`.

## Command protocol

Each command is one text line and gets exactly one response line.

| Command | Example           | Response          |
|---------|-------------------|-------------------|
| Write   | `W 00000004 CAFE` | `OK`              |
| Read    | `R 00000008`      | `0154` (4 digits) |
| Other   | `X 12`            | `ERR`             |

`W` or `R` in upper or lower case, one space between fields, address with
1 to 8 hex digits, data with 1 to 4 hex digits, no `0x`. A line ends with
`\r` or `\n`; empty lines are ignored. In `juart-terminal` the typed text
is not shown, because the FPGA sends back only the response.

Python client:

```text
JTAG-UART> write 0x4 0xCAFE
|INFO| Executing WRITE: Address=0x4, Value=51966 (0xcafe)
|INFO| Write acknowledged (OK).
JTAG-UART> read 0x4 0xCAFE
|INFO| Executing READ: Address=0x4, Expecting=0xcafe
|INFO| Python received 16-bit hex response: 'CAFE'
|INFO| Value actually read from FPGA: 51966 (0xcafe)
|INFO| MATCH: Read value matches expected value.
```

## Register map and board

| Address      | Register     | Access       | Description        |
|--------------|--------------|--------------|--------------------|
| `0x00000000` | `counter`    | Read         | 16-bit counter     |
| `0x00000004` | `scratchpad` | Read / write | Test register      |
| `0x00000008` | `SW`         | Read         | Switches `SW[9:0]` |
| Other        | -            | Read         | Returns `0xDEAD`   |

Writes to any address update the last value written; writes to addresses
other than `0x4` change no register and still answer `OK`.

| Board input/output  | Function                                                     |
|---------------------|--------------------------------------------------------------|
| `KEY[0]`            | Reset                                                        |
| `KEY[1]`            | Configure: load the last value written into the counter      |
| `KEY[2]` / `KEY[3]` | Increment / decrement the counter                            |
| `SW[0]`             | Increment the counter once per second                        |
| `HEX3`-`HEX0`       | Counter in decimal (last four digits)                        |
| `LEDR[0]`           | 1 Hz pulse                                                   |
| `LEDR[1]`           | Character received from the PC                               |
| `LEDR[2]`           | Character sent to the PC                                     |
| `LEDR[9:8]`         | Bring-up mode: `00` commands, `01` echo, `10` uppercase echo |

## Targets

| `make`         | `.\run.ps1`    | Description                                      |
|----------------|----------------|--------------------------------------------------|
| `help`         | `help`         | List the targets                                 |
| `clean`        | `clean`        | Remove `build/` and test results (keeps `.venv`) |
| `docker_build` | `docker_build` | Build the simulation image                       |
| `docker_shell` | `docker_shell` | Shell in the image, repository at `/work`        |
| `sim`          | `sim`          | Run the cocotb tests (`TESTS=<folder>`)          |
| `qsys`         | `qsys`         | Generate the Platform Designer system            |
| `build`        | `build`        | Compile with Quartus (`MODE=cmd\|echo\|upper`)   |
| `program`      | `program`      | Program the FPGA (`CABLE=1`, `DEVICE_INDEX=2`)   |
| `jtag`         | `jtag`         | List the JTAG chain                              |
| `terminal`     | `terminal`     | Open `juart-terminal` on the FPGA                |
| `venv`         | `venv`         | Create `.venv` with `requirements.txt`           |
| `client`       | `client`       | Python client console                            |
| `hw_test`      | `hw_test`      | Python client with `scripts/hw_tests.txt`        |

## Repository layout

| Folder                          | Contents                                                       |
|---------------------------------|----------------------------------------------------------------|
| [`rtl/`](rtl/README.md)         | SystemVerilog design                                           |
| [`tb/`](tb/README.md)           | cocotb tests                                                   |
| [`quartus/`](quartus/README.md) | Platform Designer system, Quartus build script, pins, SDC      |
| [`scripts/`](scripts/README.md) | Python client, hardware tests, generation scripts              |
| `docker/`                       | Simulation image (Ubuntu 24.04, Verilator 5.044, cocotb 2.1.0) |
| [`docs/`](docs/design.md)       | Design document and [board results](docs/board_results.md)     |

Generated files go to `build/` and are not part of the repository.
