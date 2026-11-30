# rtl

SystemVerilog sources of the design. Every module uses `CLOCK_50` as its
only clock; the JTAG UART IP handles the crossing from the JTAG clock.

```text
board_top
├── jtag_uart_port            JTAG UART: IP in Quartus, stub in simulation
│   ├── jtag_uart_sys         (Quartus) Platform Designer system, generated
│   └── jtag_uart_sim_stub    (Verilator) model of the IP registers
├── jtag_uart_avalon_ctrl     Avalon master: IP registers <-> byte streams
├── cmd_interpreter           text commands -> register accesses
│   (echo_loopback            replaces it in the bring-up modes)
├── register_bank             register map, counter, 1 Hz pulse
├── bin2bcd_decoder_double_dabble + 4 x bcd2seven_seg_decoder   HEX3-HEX0
└── 3 x pulse_stretch         LEDR[2:0]
```

## Folders

| Folder             | Contents                                                           |
|--------------------|--------------------------------------------------------------------|
| `board/`           | `board_top` (DE10-Standard top level) and `pulse_stretch`          |
| `jtag_uart/`       | `jtag_uart_port`, `jtag_uart_avalon_ctrl`, `jtag_uart_sim_stub`    |
| `cmd_interpreter/` | `cmd_interpreter`                                                  |
| `register_bank/`   | `register_bank`                                                    |
| `bringup/`         | `echo_loopback`                                                    |
| `bin2bcd/`         | Binary to BCD decoder, copied unchanged from the vJTAG demo        |
| `bcd2seven/`       | BCD to seven-segment decoder, copied unchanged from the vJTAG demo |

## Interfaces between blocks

**Avalon-MM (controller <-> JTAG UART).** Same signal names and polarities
as the IP: `av_chipselect`, `av_address` (0 = DATA, 1 = CONTROL),
`av_read_n`, `av_write_n`, `av_writedata[31:0]`, `av_readdata[31:0]` and
`av_waitrequest`. Read latency 0: the data is valid in the cycle where
`av_waitrequest` is low.

| Register | Address | Fields                                             |
|----------|---------|----------------------------------------------------|
| DATA     | 0       | `[7:0]` character, `[15]` RVALID, `[31:16]` RAVAIL |
| CONTROL  | 1       | `[10]` AC, `[31:16]` WSPACE                        |

The controller reads DATA only when the previous character was taken, and
reads CONTROL (WSPACE) before every DATA write, because the IP drops a
character written to a full FIFO.

**Byte streams (controller <-> interpreter).** `rx_valid`, `rx_data[7:0]`,
`rx_ready` for characters from the PC and `tx_valid`, `tx_data[7:0]`,
`tx_ready` for characters to the PC. A byte moves on a rising edge where
both `valid` and `ready` are high, and `data` must not change while `valid`
waits for `ready`.

**Register access (interpreter <-> register bank).** `reg_addr[31:0]`,
`reg_wdata[15:0]`, a one-cycle `reg_write` or `reg_read`, and
`reg_rdata[15:0]`, which the register bank drives from `reg_addr` without
a clock and the interpreter captures in the same cycle.

## Parameters and macros

| Name                                  | Where                         | Use                                                             |
|---------------------------------------|-------------------------------|-----------------------------------------------------------------|
| `CLK_HZ`                              | `board_top`, `register_bank`  | Clock frequency for the 1 Hz pulse (50 MHz; 1000 in simulation) |
| `LED_HOLD_CYCLES`                     | `board_top`                   | How long LEDR[2:0] stay on (100 ms)                             |
| `RX_DEPTH`, `TX_DEPTH`, `WAIT_STATES` | `jtag_uart_sim_stub`          | FIFO depths (64) and waitrequest cycles (1)                     |
| `VERILATOR`                           | `jtag_uart_port`, `board_top` | Defined by Verilator: use the stub and add the `host_*` ports   |
| `BRINGUP_ECHO`, `BRINGUP_UPPER`       | `board_top`                   | Replace the interpreter with `echo_loopback`                    |

## Differences with the vJTAG demo

- The communication block (`vjtag` + `vjtag_interface`) is replaced by
  `jtag_uart_port` + `jtag_uart_avalon_ctrl` + `cmd_interpreter`.
- The board logic of `vjtag_demo_top` moved to `register_bank`, with the
  same register map and counter priority.
- `KEY[0]` reset is released in sync with the clock, and `KEY[3:1]` and
  `SW` go through two-stage synchronizers.
- `last_data` (the value loaded by `KEY[1]`) is reset to 0.
- LEDR[0] is stretched to 100 ms so the 1 Hz pulse can be seen.
