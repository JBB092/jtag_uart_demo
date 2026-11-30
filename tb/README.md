# tb

cocotb tests, run with Verilator inside the Docker image.

```sh
make sim                     # every folder, from the repository root
make sim TESTS=system        # one folder
make docker_shell            # or work inside the image:
make -C tb/system            #   one folder
make -C tb/echo BRINGUP=UPPER
```

Each folder has a `Makefile` for the cocotb Makefile flow (cocotb 2.x
names: `COCOTB_TOPLEVEL`, `COCOTB_TEST_MODULES`). Compiled models go to
`build/sim/<folder>/`; `make clean` removes them.

## Test folders

| Folder             | DUT                     | Tests | What it checks                                                     |
|--------------------|-------------------------|-------|--------------------------------------------------------------------|
| `display/`         | `display_tb_top`        | 4     | bin2bcd (0 to 9999 and above), bcd2seven (codes 0-15), HEX chain   |
| `jtag_uart_stub/`  | `jtag_uart_sim_stub`    | 5     | DATA/CONTROL registers, waitrequest, full write FIFO               |
| `jtag_uart_ctrl/`  | `jtag_uart_ctrl_tb_top` | 6     | RVALID = 0, held byte, WSPACE = 0, no deadlock                     |
| `cmd_interpreter/` | `cmd_interpreter`       | 8     | `W`/`R`, case, line endings, 16 `ERR` cases, commands back to back |
| `system/`          | `board_top`             | 6     | vJTAG demo tests and the 1 Hz counter                              |
| `echo/`            | `board_top` (twice)     | 3 + 3 | Bring-up modes `BRINGUP_ECHO` and `BRINGUP_UPPER`                  |

`system/` and `echo/` build `board_top` with `-GCLK_HZ=1000`, so one second
of the 1 Hz logic is 1000 clock cycles. They and `display/` use
`-Wno-fatal` because the decoders from the vJTAG demo give width warnings
that are kept as they are; the other folders stop on any warning.

## Shared Python code (`common/`)

| File                | Contents                                                                                                                             |
|---------------------|--------------------------------------------------------------------------------------------------------------------------------------|
| `jtag_uart_host.py` | `JtagUartHost`: drives the host ports of the stub, the role of `juart-terminal` (`send`, `read_line`, `transact`, `pause`, `resume`) |
| `byte_stream.py`    | `ByteStreamSource` and `ByteStreamSink` for the valid/ready byte streams                                                             |

Both drive and sample their ports on the falling edge of the clock, so the
values they read are stable and the design registers on the rising edge.

## How the PC is modeled

In simulation `jtag_uart_port` uses `jtag_uart_sim_stub` (selected with
`` `ifdef VERILATOR ``). The stub has the same Avalon registers as the IP
and brings out its host side as `host_rx_*` and `host_tx_*` ports, which
`board_top` adds to its port list only in simulation. A test talks to the
design the same way the PC does on the board:

```python
board = Board(dut)                      # tb/system/test_system.py
assert await board.command("W 00000004 CAFE") == "OK"
assert await board.command("R 00000004") == "CAFE"
```

## Adding a test folder

1. Create `tb/<name>/` with a `Makefile` (copy one and change the sources,
   `COCOTB_TOPLEVEL`, `COCOTB_TEST_MODULES` and `SIM_BUILD`).
2. Add `<name>` to `TESTS` in `tb/Makefile`.
3. Add a row to the table above.
