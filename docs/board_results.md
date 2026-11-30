# Board results and tool versions

Results of the demo on a DE10-Standard, recorded on 2026-11-30 after the
last design change. Everything below was run on Ubuntu; Windows is still
to be tested (see the last section).

## Tool versions

| Tool               | Version                                         | Where                |
|--------------------|-------------------------------------------------|----------------------|
| Ubuntu             | 26.04.1 LTS (kernel 7.0.0-44-generic)           | Host                 |
| Quartus Prime Lite | 25.1std.0 Build 1129 10/21/2025 SC Lite Edition | Host                 |
| Docker             | 29.1.3                                          | Host                 |
| Python             | 3.14.4                                          | Host (Python client) |
| Ubuntu             | 24.04                                           | Simulation image     |
| Verilator          | 5.044 (2026-01-01)                              | Simulation image     |
| cocotb             | 2.1.0                                           | Simulation image     |
| Python             | 3.12                                            | Simulation image     |

## Simulation

`make sim`: 35 tests, all passing.

| Folder                | Tests | Result   |
|-----------------------|-------|----------|
| `tb/display/`         | 4     | 4 passed |
| `tb/jtag_uart_stub/`  | 5     | 5 passed |
| `tb/jtag_uart_ctrl/`  | 6     | 6 passed |
| `tb/cmd_interpreter/` | 8     | 8 passed |
| `tb/system/`          | 6     | 6 passed |
| `tb/echo/` (echo)     | 3     | 3 passed |
| `tb/echo/` (upper)    | 3     | 3 passed |

The only Verilator warnings are the three width warnings of
`bin2bcd_decoder_double_dabble.sv`, a block copied unchanged from the
vJTAG demo.

## JTAG chain (Ubuntu)

```text
$ jtagconfig
1) DE-SoC [1-3]
  4BA00477   SOCVHPS
  02D020DD   5CSEBA6(.|ES)/5CSEMA6/..
```

- The HPS is device 1 and the FPGA device 2, so `DEVICE_INDEX=2` (the
  default of `make program`, `make terminal` and the client) is right for
  this board.
- `jtagconfig` names the FPGA by its JTAG ID (`02D020DD`), which is shared
  by several Cyclone V A6 devices; it does not have to show `5CSXFC6`.
- The cable shows as `DE-SoC [1-3]`; the number in brackets depends on the
  USB port. Cable 1 (`CABLE=1`) is the first cable in the list, whatever
  its port.

## Quartus results (`MODE=cmd`)

Fitter summary:

| Resource          | Used                      |
|-------------------|---------------------------|
| Device            | 5CSXFC6D6F31C6            |
| Logic (ALMs)      | 377 / 41,910 (< 1 %)      |
| Registers         | 477                       |
| Pins              | 53 / 499 (11 %)           |
| Block memory bits | 1,024 / 5,662,720 (< 1 %) |
| RAM blocks        | 2 / 553 (< 1 %)           |
| DSP blocks, PLLs  | 0                         |

The two RAM blocks are the 64-character FIFOs of the JTAG UART IP
(2 x 64 x 8 = 1,024 bits).

Timing (Slow 1100 mV 85 C model), all constraints met (TNS = 0):

| Check               | `CLOCK_50` slack (ns) | `altera_reserved_tck` slack (ns) |
|---------------------|-----------------------|----------------------------------|
| Setup               | 12.939                | 12.437                           |
| Hold                | 0.352                 | 0.551                            |
| Recovery            | 17.141                | 15.045                           |
| Removal             | 0.543                 | 0.946                            |
| Minimum pulse width | 8.913                 | 15.824                           |

## Board bring-up

| Step | Bitstream    | Check                                                                            | Result               |
|------|--------------|----------------------------------------------------------------------------------|----------------------|
| 1    | `MODE=echo`  | Text typed in `juart-terminal` comes back; `LEDR[9:8] = 01`                      | Passed               |
| 2    | `MODE=upper` | `hello` comes back as `HELLO`; `LEDR[9:8] = 10`                                  | Passed               |
| 3    | `MODE=cmd`   | Manual commands in `juart-terminal`: `OK`, `CAFE`, `DEAD`, configure with `1234` | Passed               |
| 4    | `MODE=cmd`   | Python client: `write`, `read` with MATCH and MISMATCH, `verbose`, `history`     | Passed               |
| 5    | `MODE=cmd`   | `make hw_test`                                                                   | 21 checks, 21 passed |

Notes from the board:

- In `cmd` mode `juart-terminal` does not show the typed text, because the
  FPGA sends back only the response line (no echo, as designed). The
  responses arrive as expected.
- `make venv` prints `Ignoring pyreadline3: markers 'sys_platform ==
  "win32"' don't match your environment` on Linux. This is expected: the
  package is only for Windows.
- No double counts from key bounce were seen with `KEY[2]` and `KEY[3]`
  during the tests, although the keys have no debouncing.
- `KEY[0]` also resets the JTAG UART IP; `juart-terminal` and the client
  stayed connected after the reset (first step of `hw_tests.txt`).

## Windows: not tested yet

The Windows path (`run.ps1`) has not been run. Steps to check it:

1. Docker Desktop: `.\run.ps1 docker_build` and `.\run.ps1 sim` (35 tests).
2. USB-Blaster II driver installed (from the Quartus `drivers` folder),
   then `.\run.ps1 jtag`: the FPGA should again be device 2.
3. `.\run.ps1 qsys`, `.\run.ps1 build -Mode echo`, `.\run.ps1 program -Mode echo`,
   `.\run.ps1 terminal`.
4. `.\run.ps1 venv`, `.\run.ps1 client` and `.\run.ps1 hw_test`. On Windows
   the client reads `juart-terminal` through a plain pipe (there is no
   pseudo-terminal); if responses arrive late or only on exit, this is
   the first thing to look at.

Results will be added to this file once they are available.
