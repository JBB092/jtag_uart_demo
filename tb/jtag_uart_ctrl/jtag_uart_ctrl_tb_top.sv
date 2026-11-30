// Test harness for the JTAG UART controller: controller + simulation stub.
// The tests drive the byte streams (interpreter side) and the stub host
// ports (PC side).

module jtag_uart_ctrl_tb_top (
    input  logic       clk,
    input  logic       rst_n,

    // Interpreter side
    output logic       rx_valid,
    output logic [7:0] rx_data,
    input  logic       rx_ready,
    input  logic       tx_valid,
    input  logic [7:0] tx_data,
    output logic       tx_ready,

    // PC side (stub host ports)
    input  logic       host_rx_valid,
    input  logic [7:0] host_rx_data,
    output logic       host_rx_ready,
    output logic       host_tx_valid,
    output logic [7:0] host_tx_data,
    input  logic       host_tx_ready
);

    logic        av_chipselect;
    logic        av_address;
    logic        av_read_n;
    logic        av_write_n;
    logic [31:0] av_writedata;
    logic [31:0] av_readdata;
    logic        av_waitrequest;
    logic        av_irq;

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

endmodule
