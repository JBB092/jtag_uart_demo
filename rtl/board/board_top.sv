// Top level for the DE10-Standard: register access from the PC through the
// JTAG UART, with the same board behavior as the vJTAG demo.
//
//   jtag_uart_port -> jtag_uart_avalon_ctrl -> cmd_interpreter -> register_bank
//                                              (or echo_loopback in bring-up)
//
//   KEY[0]       reset
//   KEY[1]       configure: load the last written value into the counter
//   KEY[2]/[3]   increment / decrement the counter
//   SW[0]        increment the counter once per second
//   HEX3-HEX0    counter in decimal
//   LEDR[0]      1 Hz pulse
//   LEDR[1]      character received from the PC
//   LEDR[2]      character sent to the PC
//   LEDR[9:8]    bring-up mode: 00 commands, 01 echo, 10 uppercase echo
//
// Bring-up modes (compile-time macros, used to check the JTAG UART path
// on the board step by step):
//   BRINGUP_ECHO   every character comes back unchanged
//   BRINGUP_UPPER  every character comes back, lowercase in uppercase
//   (none)         command interpreter (normal operation)
//
// In simulation (Verilator), the PC side of the JTAG UART stub is brought
// out as extra ports.

module board_top #(
    parameter int CLK_HZ          = 50_000_000,
    parameter int LED_HOLD_CYCLES = CLK_HZ / 10   // LEDs stay on 100 ms
) (
    input  logic       CLOCK_50,
    input  logic [3:0] KEY,
    input  logic [9:0] SW,
    output logic [9:0] LEDR,
    output logic [6:0] HEX0,
    output logic [6:0] HEX1,
    output logic [6:0] HEX2,
    output logic [6:0] HEX3
`ifdef VERILATOR
    ,
    // Simulation only: PC side of the JTAG UART stub
    input  logic       host_rx_valid,
    input  logic [7:0] host_rx_data,
    output logic       host_rx_ready,
    output logic       host_tx_valid,
    output logic [7:0] host_tx_data,
    input  logic       host_tx_ready
`endif
);

    localparam int DW         = 16;
    localparam int NUM_DIGITS = 4;

    logic clk;
    assign clk = CLOCK_50;

    // -----------------------------------------------------------------
    // Reset: asserted asynchronously by KEY[0], released synchronously
    // -----------------------------------------------------------------
    logic       key0_n;
    logic [2:0] rst_sync;
    logic       rst_n;

    assign key0_n = KEY[0];
    assign rst_n  = rst_sync[2];

    always_ff @(posedge clk or negedge key0_n) begin
        if (!key0_n) begin
            rst_sync <= 3'b000;
        end
        else begin
            rst_sync <= {rst_sync[1:0], 1'b1};
        end
    end

    // -----------------------------------------------------------------
    // Input synchronizers: KEY[3:1] (active low on the board) and SW
    // -----------------------------------------------------------------
    logic [12:0] in_meta;
    logic [12:0] in_sync;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_meta <= '0;
            in_sync <= '0;
        end
        else begin
            in_meta <= {~KEY[3:1], SW};
            in_sync <= in_meta;
        end
    end

    logic       configure;
    logic       up;
    logic       down;
    logic [9:0] sw_sync;

    assign {down, up, configure} = in_sync[12:10];
    assign sw_sync               = in_sync[9:0];

    // -----------------------------------------------------------------
    // JTAG UART (IP in Quartus, stub in simulation)
    // -----------------------------------------------------------------
    logic        av_chipselect;
    logic        av_address;
    logic        av_read_n;
    logic        av_write_n;
    logic [31:0] av_writedata;
    logic [31:0] av_readdata;
    logic        av_waitrequest;

    jtag_uart_port u_jtag_uart_port (
        .clk           (clk),
        .rst_n         (rst_n),
        .av_chipselect (av_chipselect),
        .av_address    (av_address),
        .av_read_n     (av_read_n),
        .av_write_n    (av_write_n),
        .av_writedata  (av_writedata),
        .av_readdata   (av_readdata),
        .av_waitrequest(av_waitrequest)
`ifdef VERILATOR
        ,
        .host_rx_valid (host_rx_valid),
        .host_rx_data  (host_rx_data),
        .host_rx_ready (host_rx_ready),
        .host_tx_valid (host_tx_valid),
        .host_tx_data  (host_tx_data),
        .host_tx_ready (host_tx_ready)
`endif
    );

    // -----------------------------------------------------------------
    // Controller and command interpreter
    // -----------------------------------------------------------------
    logic       rx_valid;
    logic [7:0] rx_data;
    logic       rx_ready;
    logic       tx_valid;
    logic [7:0] tx_data;
    logic       tx_ready;

    jtag_uart_avalon_ctrl u_ctrl (
        .clk           (clk),
        .rst_n         (rst_n),
        .av_chipselect (av_chipselect),
        .av_address    (av_address),
        .av_read_n     (av_read_n),
        .av_write_n    (av_write_n),
        .av_writedata  (av_writedata),
        .av_readdata   (av_readdata),
        .av_waitrequest(av_waitrequest),
        .rx_valid      (rx_valid),
        .rx_data       (rx_data),
        .rx_ready      (rx_ready),
        .tx_valid      (tx_valid),
        .tx_data       (tx_data),
        .tx_ready      (tx_ready)
    );

    logic [31:0] reg_addr;
    logic [15:0] reg_wdata;
    logic        reg_write;
    logic        reg_read;
    logic [15:0] reg_rdata;
    logic [1:0]  bringup_mode;   // shown on LEDR[9:8]

`ifdef BRINGUP_ECHO

    // Bring-up: exact echo, no command interpreter
    echo_loopback #(
        .UPPERCASE(1'b0)
    ) u_echo (
        .rx_valid(rx_valid),
        .rx_data (rx_data),
        .rx_ready(rx_ready),
        .tx_valid(tx_valid),
        .tx_data (tx_data),
        .tx_ready(tx_ready)
    );

    assign {reg_addr, reg_wdata, reg_write, reg_read} = '0;
    assign bringup_mode = 2'b01;

`elsif BRINGUP_UPPER

    // Bring-up: echo in uppercase, no command interpreter
    echo_loopback #(
        .UPPERCASE(1'b1)
    ) u_echo (
        .rx_valid(rx_valid),
        .rx_data (rx_data),
        .rx_ready(rx_ready),
        .tx_valid(tx_valid),
        .tx_data (tx_data),
        .tx_ready(tx_ready)
    );

    assign {reg_addr, reg_wdata, reg_write, reg_read} = '0;
    assign bringup_mode = 2'b10;

`else

    cmd_interpreter u_cmd_interpreter (
        .clk      (clk),
        .rst_n    (rst_n),
        .rx_valid (rx_valid),
        .rx_data  (rx_data),
        .rx_ready (rx_ready),
        .tx_valid (tx_valid),
        .tx_data  (tx_data),
        .tx_ready (tx_ready),
        .reg_addr (reg_addr),
        .reg_wdata(reg_wdata),
        .reg_write(reg_write),
        .reg_read (reg_read),
        .reg_rdata(reg_rdata)
    );

    assign bringup_mode = 2'b00;

`endif

    // -----------------------------------------------------------------
    // Registers and counter
    // -----------------------------------------------------------------
    logic [DW-1:0] counter;
    logic          pulse_1hz;

    register_bank #(
        .CLK_HZ(CLK_HZ)
    ) u_register_bank (
        .clk       (clk),
        .rst_n     (rst_n),
        .reg_addr  (reg_addr),
        .reg_wdata (reg_wdata),
        .reg_write (reg_write),
        .reg_rdata (reg_rdata),
        .configure (configure),
        .up        (up),
        .down      (down),
        .auto_count(sw_sync[0]),
        .sw        (sw_sync),
        .counter   (counter),
        .pulse_1hz (pulse_1hz)
    );

    // -----------------------------------------------------------------
    // Displays: counter in decimal on HEX3-HEX0 (as in the vJTAG demo)
    // -----------------------------------------------------------------
    logic [(NUM_DIGITS * 4)-1:0] bcd_out;

    bin2bcd_decoder_double_dabble #(
        .BIN_WIDTH (DW),
        .NUM_DIGITS(NUM_DIGITS)
    ) u_bin2bcd_decoder (
        .bin_in (counter),
        .bcd_out(bcd_out)
    );

    bcd2seven_seg_decoder u_bcd2seven_seg_0 (
        .bcd_in       (bcd_out[3:0]),
        .seven_seg_out(HEX0)
    );

    bcd2seven_seg_decoder u_bcd2seven_seg_1 (
        .bcd_in       (bcd_out[7:4]),
        .seven_seg_out(HEX1)
    );

    bcd2seven_seg_decoder u_bcd2seven_seg_2 (
        .bcd_in       (bcd_out[11:8]),
        .seven_seg_out(HEX2)
    );

    bcd2seven_seg_decoder u_bcd2seven_seg_3 (
        .bcd_in       (bcd_out[15:12]),
        .seven_seg_out(HEX3)
    );

    // -----------------------------------------------------------------
    // LEDs: short pulses stretched so they can be seen
    // -----------------------------------------------------------------
    logic led_1hz;
    logic led_rx;
    logic led_tx;

    pulse_stretch #(
        .HOLD_CYCLES(LED_HOLD_CYCLES)
    ) u_led_1hz (
        .clk  (clk),
        .rst_n(rst_n),
        .pulse(pulse_1hz),
        .out  (led_1hz)
    );

    pulse_stretch #(
        .HOLD_CYCLES(LED_HOLD_CYCLES)
    ) u_led_rx (
        .clk  (clk),
        .rst_n(rst_n),
        .pulse(rx_valid & rx_ready),
        .out  (led_rx)
    );

    pulse_stretch #(
        .HOLD_CYCLES(LED_HOLD_CYCLES)
    ) u_led_tx (
        .clk  (clk),
        .rst_n(rst_n),
        .pulse(tx_valid & tx_ready),
        .out  (led_tx)
    );

    assign LEDR = {bringup_mode, 5'd0, led_tx, led_rx, led_1hz};

endmodule
