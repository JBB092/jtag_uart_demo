# Design: PC to FPGA register access through the JTAG UART

This document describes the design of the demo. It started as the plan
approved for the course (in Spanish) and was updated with the decisions
taken while building and testing it.

## 1. Goal

Reproduce the Virtual JTAG (vJTAG) demo with the Intel **JTAG UART** IP:
read and write registers inside the FPGA from a PC, through the same
USB-Blaster cable used to program the DE10-Standard (Cyclone V SoC). The
work follows a test-first approach: each block has its tests, which run
in simulation and, for the whole system, on the board.

## 2. vJTAG and JTAG UART

Both use the JTAG port of the FPGA, but they give the design a different
level of abstraction.

| Aspect            | Virtual JTAG (vJTAG)                                   | JTAG UART                                     |
|-------------------|--------------------------------------------------------|-----------------------------------------------|
| PC software       | Tcl scripts in `quartus_stp` and a TCP server          | `juart-terminal` (text console)               |
| Interface in FPGA | JTAG signals (`tck`, `tdi`, `tdo`, CDR/SDR/UDR states) | Avalon-MM registers at the system clock       |
| Data              | Bit shifting with its own framing                      | Bytes, with read and write FIFOs in the IP    |
| Clock domains     | Logic on `tck`; the design must synchronize            | The IP crosses between JTAG and system clocks |

The application side stays the same: register map, board behavior, Python
client and test cases. **Only the communication block is replaced.**

## 3. Architecture

```mermaid
flowchart LR
    subgraph PC["PC"]
        PY["Python client<br/>(write / read / MATCH)"]
        JT["juart-terminal<br/>(subprocess)"]
        PY <--> JT
    end

    JT <-->|"USB-Blaster<br/>(JTAG)"| IP

    subgraph FPGA["FPGA (CLOCK_50)"]
        IP["JTAG UART IP<br/>(Platform Designer)<br/>RX/TX FIFOs"]
        CTRL["jtag_uart_avalon_ctrl<br/>(Avalon master)"]
        PARSER["cmd_interpreter"]
        REGS["register_bank<br/>counter · scratchpad · SW"]
        IO["KEY · SW · HEX · LEDR"]
        IP <-->|"Avalon-MM<br/>DATA / CONTROL"| CTRL
        CTRL <-->|"byte streams<br/>valid / ready"| PARSER
        PARSER <-->|"address / data"| REGS
        REGS <--> IO
    end
```

- **Python client** (`scripts/jtag_uart_fpga.py`): console with
  `write <addr> <value>` and `read <addr> <expected>`; it compares the
  value read with the expected one (MATCH / MISMATCH).
- **juart-terminal**: Intel tool that exchanges characters with the JTAG
  UART. The client runs it as a subprocess and talks to it through its
  standard input and output.
- **JTAG UART IP**: Platform Designer component. It receives and sends
  characters over JTAG, keeps them in FIFOs and shows them through two
  registers (DATA and CONTROL).
- **jtag_uart_avalon_ctrl**: state machine acting as Avalon master. It
  takes characters out of the read FIFO and puts characters in the write
  FIFO, and gives them to the interpreter as valid/ready byte streams that
  do not depend on how the characters travel.
- **cmd_interpreter**: parses the text received, does the register access
  and builds the response.
- **register_bank**: counter, scratchpad and switches, with the same
  behavior as the vJTAG demo.

### JTAG UART registers

| Register | Address | Fields used                                        | Use                                                                                             |
|----------|---------|----------------------------------------------------|-------------------------------------------------------------------------------------------------|
| DATA     | 0       | `[7:0]` character, `[15]` RVALID, `[31:16]` RAVAIL | A read takes one character (valid if RVALID = 1). A write puts one character in the write FIFO. |
| CONTROL  | 1       | `[31:16]` WSPACE, `[10]` AC                        | Free space in the write FIFO; host activity flag                                                |

Two rules of the IP shape the controller:

- Reading DATA removes the character from the FIFO, so it must be stored
  before DATA is read again.
- A write with the write FIFO full is lost, so WSPACE is checked before
  every write.

### Controller state machine

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> READ_CONTROL: tx_valid
    IDLE --> READ_DATA: no tx_valid and rx buffer empty
    READ_DATA --> IDLE: done (RVALID = 1 loads the rx buffer)
    READ_CONTROL --> WRITE_DATA: done and WSPACE > 0
    READ_CONTROL --> READ_DATA: done, WSPACE = 0, rx buffer empty
    READ_CONTROL --> IDLE: done, WSPACE = 0, rx buffer full
    WRITE_DATA --> IDLE: done (tx_ready)
```

Every access waits while `waitrequest` is high ("done" is
`waitrequest = 0`). The plan had a state that waited for the interpreter
to take each received byte. It was replaced by a one-byte buffer
(`rx_full`), so the controller can keep sending while a received byte
waits. Otherwise the interpreter waiting to send its response and the
controller waiting to deliver a byte could block each other. Characters
to send go first, so responses leave as soon as they are ready; when the
write FIFO is full, DATA is still read.

## 4. Command protocol

Text lines: each command is one line and gets exactly one response line.

| Operation       | Command (example) | Response | vJTAG equivalent                    |
|-----------------|-------------------|----------|-------------------------------------|
| Write           | `W 00000004 CAFE` | `OK`     | IR = 3 (address) + IR = 1 (data)    |
| Read            | `R 00000008`      | `0154`   | IR = 3 (address) + IR = 2 (capture) |
| Invalid command | `X 12`            | `ERR`    | -                                   |

**Format**

- Command: one letter, `W` or `R`, upper or lower case.
- Separator: one space between fields.
- Address: hex without `0x`, 1 to 8 digits (32 bits).
- Data: hex without `0x`, 1 to 4 digits (16 bits).
- End of line: `\r` or `\n`. Empty lines are ignored, so the `\n` of a
  `\r\n` pair does not produce a second response, and pressing Enter in
  `juart-terminal` does not produce `ERR`.
- Responses in upper case, ending with `\n`. Reads always return 4 digits
  (for example `00FF`).
- `ERR` for an unknown letter, a non-hex character, too many digits, a
  missing field, extra spaces or a read with data.

The hardware accepts addresses and data of any length up to the limit.
The Python client always sends the full width (8 and 4 digits), as the
vJTAG client always sent 32 and 16 bits. The FPGA does not echo the
characters it receives: only the response line is sent back.

```mermaid
sequenceDiagram
    participant P as Python client
    participant T as juart-terminal
    participant F as FPGA
    P->>T: "W 00000004 CAFE\n"
    T->>F: characters over JTAG
    F-->>T: "OK\n"
    T-->>P: "OK"
    P->>T: "R 00000004\n"
    T->>F: characters over JTAG
    F-->>T: "CAFE\n"
    T-->>P: "CAFE" -> compared with the expected value
```

## 5. Register map and board behavior

| Address      | Register     | Access       | Description        |
|--------------|--------------|--------------|--------------------|
| `0x00000000` | `counter`    | Read         | 16-bit counter     |
| `0x00000004` | `scratchpad` | Read / write | Test register      |
| `0x00000008` | `SW`         | Read         | Switches `SW[9:0]` |
| Other        | -            | Read         | Returns `0xDEAD`   |

Writes to addresses other than `0x4` change no register, but update the
last value written and are answered with `OK`.

| Element               | Function                                                                      |
|-----------------------|-------------------------------------------------------------------------------|
| `KEY[0]`              | Reset                                                                         |
| `KEY[1]`              | Configure: load the last value written into the counter, whatever its address |
| `KEY[2]` / `KEY[3]`   | Increment / decrement the counter                                             |
| `SW[0]`               | Increment the counter once per second                                         |
| `HEX3`-`HEX0`         | Counter in decimal (last four digits)                                         |
| `LEDR[0]`             | 1 Hz pulse                                                                    |
| `LEDR[1]` / `LEDR[2]` | Character received / sent                                                     |
| `LEDR[9:8]`           | Bring-up mode: `00` commands, `01` echo, `10` uppercase echo                  |

## 6. Design decisions

- **Widths**: 32-bit address and 16-bit data, as in the vJTAG demo.
- **No echo**: the FPGA sends only the response line.
- **Write acknowledge**: every valid write answers `OK`, so the client
  knows when each transaction is done.
- **Link to the PC**: the client runs `juart-terminal` as a subprocess.
- **Board behavior**: configure, the four displays and the rest of the
  vJTAG logic are kept (`register_bank`).
- **Layers**: the interpreter uses valid/ready byte streams, so it does
  not depend on the transport and can be tested alone.
- **Single clock domain**: all the logic runs on `CLOCK_50`; the IP
  crosses from the JTAG clock.
- **Inputs**: the reset is released in sync with the clock and `KEY[3:1]`
  and `SW` go through two-stage synchronizers (the vJTAG demo used them
  directly). The keys have no debouncing, as in the vJTAG demo.
- **Visible LEDs**: short pulses are stretched to 100 ms.
- **Generated files**: the Platform Designer system and the Quartus
  project are created by scripts (`quartus/qsys/jtag_uart_sys.tcl`,
  `quartus/build.tcl`) in `build/`, instead of keeping `.qsys` and `.qsf`
  files in the repository.

## 7. Verification

The same test cases run on two transports: a simulation model and the
board.

```mermaid
flowchart TB
    TESTS["Test cases<br/>write(addr, val) / read(addr)"]
    TESTS --> SIM["Simulation<br/>cocotb + Verilator"]
    TESTS --> HW["Hardware<br/>Python + juart-terminal"]
    SIM --> STUB["JTAG UART stub<br/>(Avalon slave with FIFOs)"]
    HW --> REAL["JTAG UART IP<br/>on the DE10-Standard"]
    STUB --> DUT["Controller + interpreter + registers<br/>(same RTL)"]
    REAL --> DUT
```

**Simulation (cocotb + Verilator, in Docker)**

The JTAG UART IP is replaced with `` `ifdef VERILATOR `` by
`jtag_uart_sim_stub`, which models the DATA and CONTROL registers and
brings out its PC side to the tests. The tests are organized by level:

| Level          | Folder                | Tests | Checks                                          |
|----------------|-----------------------|-------|-------------------------------------------------|
| Display        | `tb/display/`         | 4     | Decoders from the vJTAG demo                    |
| IP model       | `tb/jtag_uart_stub/`  | 5     | DATA, CONTROL, waitrequest, full write FIFO     |
| Controller     | `tb/jtag_uart_ctrl/`  | 6     | RVALID = 0, held byte, WSPACE = 0, no deadlock  |
| Interpreter    | `tb/cmd_interpreter/` | 8     | Valid commands, case, line endings, `ERR` cases |
| Whole system   | `tb/system/`          | 6     | The five vJTAG demo tests and the 1 Hz counter  |
| Bring-up modes | `tb/echo/`            | 3 + 3 | Echo and uppercase echo                         |

The five tests taken from the vJTAG demo: switch read (`SW = 0x154`),
scratchpad write and read (`0xCAFE`), unmapped address (`0xDEAD`),
counter loaded with configure and checked on the displays (`1234`), and
increment and decrement with `KEY[2]` and `KEY[3]`.

**Hardware (step-by-step bring-up)**

```mermaid
flowchart LR
    E1["1. Character echo"] --> E2["2. Uppercase echo"]
    E2 --> E3["3. Manual commands<br/>in juart-terminal"]
    E3 --> E4["4. Python client<br/>MATCH / MISMATCH"]
    E4 --> E5["5. Scripted run<br/>make hw_test"]
```

Each step checks one layer before adding the next: first the IP and the
controller (echo modes, selected with `BRINGUP_ECHO` and `BRINGUP_UPPER`),
then the command logic, and last the whole system with the automated
client. `scripts/hw_tests.txt` repeats the simulation checks on the board
and asks the user for the steps that need the keys, switches or displays.

## 8. Open points and risks

| Item                       | Description                                                                              | Status                                                                            |
|----------------------------|------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------|
| `juart-terminal`           | Quartus 24.1 removed the Nios II tools (`nios2-terminal`); `juart-terminal` replaces it. | Present in Quartus Lite 25.1; still to check on the lab machines.                 |
| Position in the JTAG chain | The DE10-Standard shows the HPS and the FPGA in the chain.                               | The FPGA is device 2; `DEVICE_INDEX` / `-d` change it.                            |
| Latency                    | The host polls the IP, and other tools can delay traffic on the cable.                   | Avoid using the programmer or Signal Tap during the demo.                         |
| Exclusive access           | One JTAG UART must be used by one application at a time.                                 | Keep a single `juart-terminal` or client open.                                    |
| Subprocess output          | `juart-terminal` prints connection messages and may buffer its output.                   | The client reads through a pseudo-terminal (Linux) and keeps only response lines. |
| Key bounce                 | Keys have no debouncing (same as the vJTAG demo).                                        | A press may count twice once in a while.                                          |
