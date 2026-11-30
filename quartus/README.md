# quartus

Scripts that create the Platform Designer system and the Quartus project.
Nothing is generated in this folder: everything goes to `build/`.

| File                     | Contents                                                |
|--------------------------|---------------------------------------------------------|
| `qsys/jtag_uart_sys.tcl` | Platform Designer system: clock source and JTAG UART IP |
| `build.tcl`              | Creates the project in `build/quartus/` and compiles it |
| `board_top_pins.tcl`     | DE10-Standard pins, same as the vJTAG demo              |
| `board_top.sdc`          | Timing constraints                                      |

Tested with Quartus Prime Lite 25.1.

## Platform Designer system

```sh
make qsys                    # Windows: .\run.ps1 qsys
```

`scripts/qsys_generate.sh` runs `qsys-script` with `qsys/jtag_uart_sys.tcl`
(writes `build/qsys/jtag_uart_sys.qsys`) and then `qsys-generate` (writes
`build/qsys/jtag_uart_sys/synthesis/`, including `jtag_uart_sys.qip`).

| Instance      | Component                 | Settings                          |
|---------------|---------------------------|-----------------------------------|
| `clk_0`       | `clock_source`            | 50 MHz, asynchronous reset        |
| `jtag_uart_0` | `altera_avalon_jtag_uart` | 64-character read and write FIFOs |

Exported interfaces and ports of `jtag_uart_sys`:

| Interface | Ports                                                                                                                               |
|-----------|-------------------------------------------------------------------------------------------------------------------------------------|
| `clk`     | `clk_clk`                                                                                                                           |
| `reset`   | `reset_reset_n`                                                                                                                     |
| `uart`    | `uart_chipselect`, `uart_address`, `uart_read_n`, `uart_write_n`, `uart_writedata[31:0]`, `uart_readdata[31:0]`, `uart_waitrequest` |

`uart` is the `avalon_jtag_slave` interface of the IP, so the Avalon master
is our own `jtag_uart_avalon_ctrl`. The IP interrupt is not connected (the
controller polls the registers), so `qsys-generate` warns that
`jtag_uart_0.irq` is not connected; this is expected.

The `.qsys` file can be opened in Platform Designer to look at the system.
Changes made there are lost on the next `make qsys`: change the Tcl script
instead.

## Quartus project

```sh
make build MODE=cmd          # cmd (default), echo or upper
```

`build.tcl` is run with `quartus_sh -t quartus/build.tcl <mode>`. It
creates `build/quartus/board_top.qpf` from scratch with:

- device `5CSXFC6D6F31C6` (the vJTAG demo `.qsf` named another device,
  although its pins were those of the DE10-Standard),
- the sources of `rtl/` (not `jtag_uart_sim_stub.sv`, which is only for
  simulation),
- `build/qsys/jtag_uart_sys/synthesis/jtag_uart_sys.qip`,
- `board_top_pins.tcl` and `board_top.sdc`,
- `VERILOG_MACRO BRINGUP_ECHO=1` or `BRINGUP_UPPER=1` for the echo modes.

The bitstream is copied to `build/quartus/board_top_<mode>.sof`. The
project in `build/quartus/` can be opened in the Quartus GUI, but it is
created again on every build.

## Timing constraints

| Constraint                          | Reason                                           |
|-------------------------------------|--------------------------------------------------|
| `CLOCK_50`, 20 ns                   | Board clock                                      |
| `altera_reserved_tck`, asynchronous | JTAG clock of the USB-Blaster; the IP crosses it |
| False paths from `KEY`, `SW`        | They go through synchronizers                    |
| False paths to `LEDR`, `HEX*`       | Slow outputs                                     |

## Programming and terminal

```sh
make jtag                    # jtagconfig
make program MODE=cmd        # quartus_pgm, CABLE=1 DEVICE_INDEX=2
make terminal                # juart-terminal -c 1 -d 2 -i 0
```

On the DE10-Standard, `jtagconfig` lists the HPS first and the FPGA second,
so the FPGA is device 2. If it is listed first, use `DEVICE_INDEX=1`.

## Board bring-up

One layer at a time, from the IP to the whole system:

| Step | Bitstream    | In `juart-terminal` or the client | Expected                               |
|------|--------------|-----------------------------------|----------------------------------------|
| 1    | `MODE=echo`  | Type any text                     | Same text back, `LEDR[9:8] = 01`       |
| 2    | `MODE=upper` | Type `hello`                      | `HELLO`, `LEDR[9:8] = 10`              |
| 3    | `MODE=cmd`   | `W 00000004 CAFE`, `R 00000004`   | `OK`, `CAFE` (typed text is not shown) |
|      |              | `R 0000000C`                      | `DEAD`                                 |
|      |              | `W 00000000 04D2`, press `KEY[1]` | `HEX3`-`HEX0` show `1234`              |
| 4    | `MODE=cmd`   | `make client`: `read 0x4 0xCAFE`  | `MATCH`                                |
| 5    | `MODE=cmd`   | `make hw_test`                    | `21 checks, 21 passed, 0 failed`       |
