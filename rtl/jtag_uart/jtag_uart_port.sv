// JTAG UART as seen by the rest of the design: an Avalon-MM slave with the
// IP signal names and polarities.
//
//   Simulation (Verilator): jtag_uart_sim_stub. Its host side is brought
//                           out so the tests can play the PC.
//   Quartus:                jtag_uart_sys, the Platform Designer system
//                           with the JTAG UART IP. Its avalon_jtag_slave
//                           interface is exported as "uart".

module jtag_uart_port (
    input  logic        clk,
    input  logic        rst_n,

    // Avalon-MM slave (IP polarities)
    input  logic        av_chipselect,
    input  logic        av_address,
    input  logic        av_read_n,
    input  logic        av_write_n,
    input  logic [31:0] av_writedata,
    output logic [31:0] av_readdata,
    output logic        av_waitrequest
`ifdef VERILATOR
    ,
    // Simulation only: PC side of the stub
    input  logic        host_rx_valid,
    input  logic [7:0]  host_rx_data,
    output logic        host_rx_ready,
    output logic        host_tx_valid,
    output logic [7:0]  host_tx_data,
    input  logic        host_tx_ready
`endif
);

`ifdef VERILATOR

    logic av_irq;  // not used: the controller polls the registers

    jtag_uart_sim_stub u_stub (
        .clk           (clk),
        .rst_n         (rst_n),
        .av_chipselect (av_chipselect),
        .av_address    (av_address),
        .av_read_n     (av_read_n),
        .av_write_n    (av_write_n),
        .av_writedata  (av_writedata),
        .av_readdata   (av_readdata),
        .av_waitrequest(av_waitrequest),
        .av_irq        (av_irq),
        .host_rx_valid (host_rx_valid),
        .host_rx_data  (host_rx_data),
        .host_rx_ready (host_rx_ready),
        .host_tx_valid (host_tx_valid),
        .host_tx_data  (host_tx_data),
        .host_tx_ready (host_tx_ready)
    );

`else

    jtag_uart_sys u_sys (
        .clk_clk         (clk),
        .reset_reset_n   (rst_n),
        .uart_chipselect (av_chipselect),
        .uart_address    (av_address),
        .uart_read_n     (av_read_n),
        .uart_write_n    (av_write_n),
        .uart_writedata  (av_writedata),
        .uart_readdata   (av_readdata),
        .uart_waitrequest(av_waitrequest)
    );

`endif

endmodule
