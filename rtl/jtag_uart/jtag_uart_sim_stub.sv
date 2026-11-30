// Simulation model of the Intel JTAG UART IP (altera_avalon_jtag_uart).
//
// Used only in simulation (Verilator), in place of the Platform Designer
// system. It is not part of the Quartus project.
//
// Avalon-MM slave side: same signal names and polarities as the IP
// (avalon_jtag_slave interface, read latency 0, waitrequest).
//
//   DATA    (address 0)  [7:0]   character
//                        [15]    RVALID: the character is valid
//                        [31:16] RAVAIL: characters left in the read FIFO
//                        A read removes one character from the read FIFO.
//                        A write puts [7:0] in the write FIFO (it is lost
//                        if the FIFO is full).
//   CONTROL (address 1)  [0] RE, [1] WE, [8] RI, [9] WI, [10] AC
//                        [31:16] WSPACE: free space in the write FIFO
//                        Writing 1 to bit 10 clears AC.
//
// Host side: plain valid/ready ports. In the tests they are driven by
// tb/common/jtag_uart_host.py, which plays the role of juart-terminal.

module jtag_uart_sim_stub #(
    parameter int RX_DEPTH    = 64,  // read FIFO: host -> FPGA (min. 2)
    parameter int TX_DEPTH    = 64,  // write FIFO: FPGA -> host (min. 2)
    parameter int WAIT_STATES = 1    // waitrequest cycles per access
) (
    input  logic        clk,
    input  logic        rst_n,

    // Avalon-MM slave (same as the IP)
    input  logic        av_chipselect,
    input  logic        av_address,      // 0 = DATA, 1 = CONTROL
    input  logic        av_read_n,
    input  logic        av_write_n,
    input  logic [31:0] av_writedata,
    output logic [31:0] av_readdata,
    output logic        av_waitrequest,
    output logic        av_irq,

    // Host side: characters sent by the PC (into the read FIFO)
    input  logic        host_rx_valid,
    input  logic [7:0]  host_rx_data,
    output logic        host_rx_ready,

    // Host side: characters received by the PC (from the write FIFO)
    output logic        host_tx_valid,
    output logic [7:0]  host_tx_data,
    input  logic        host_tx_ready
);

    localparam int RX_AW = $clog2(RX_DEPTH);      // pointer width
    localparam int TX_AW = $clog2(TX_DEPTH);
    localparam int RX_CW = $clog2(RX_DEPTH + 1);  // counter width
    localparam int TX_CW = $clog2(TX_DEPTH + 1);
    localparam int WCW   = (WAIT_STATES > 0) ? $clog2(WAIT_STATES + 1) : 1;

    localparam logic [RX_AW-1:0] RX_LAST  = RX_AW'(RX_DEPTH - 1);
    localparam logic [TX_AW-1:0] TX_LAST  = TX_AW'(TX_DEPTH - 1);
    localparam logic [RX_CW-1:0] RX_FULL  = RX_CW'(RX_DEPTH);
    localparam logic [TX_CW-1:0] TX_FULL  = TX_CW'(TX_DEPTH);
    localparam logic [WCW-1:0]   WAIT_END = WCW'(WAIT_STATES);

    // -----------------------------------------------------------------
    // Avalon access and wait states
    // -----------------------------------------------------------------
    logic           access;
    logic           accept;
    logic [WCW-1:0] wait_cnt;

    logic           data_read;
    logic           data_write;
    logic           control_write;

    assign access         = av_chipselect & (~av_read_n | ~av_write_n);
    assign accept         = access & (wait_cnt == WAIT_END);
    assign av_waitrequest = access & ~accept;

    assign data_read      = accept & ~av_address & ~av_read_n;
    assign data_write     = accept & ~av_address & ~av_write_n;
    assign control_write  = accept &  av_address & ~av_write_n;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wait_cnt <= '0;
        end
        else if (!access || accept) begin
            wait_cnt <= '0;
        end
        else begin
            wait_cnt <= wait_cnt + WCW'(1);
        end
    end

    // -----------------------------------------------------------------
    // Read FIFO (host -> FPGA)
    // -----------------------------------------------------------------
    logic [7:0]       rx_mem [RX_DEPTH];
    logic [RX_AW-1:0] rx_wr_ptr;
    logic [RX_AW-1:0] rx_rd_ptr;
    logic [RX_CW-1:0] rx_count;
    logic             rx_push;
    logic             rx_pop;
    logic             rx_not_empty;

    assign rx_not_empty  = (rx_count != '0);
    assign host_rx_ready = (rx_count != RX_FULL);
    assign rx_push       = host_rx_valid & host_rx_ready;
    assign rx_pop        = data_read & rx_not_empty;

    always_ff @(posedge clk) begin
        if (rx_push) begin
            rx_mem[rx_wr_ptr] <= host_rx_data;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_wr_ptr <= '0;
            rx_rd_ptr <= '0;
            rx_count  <= '0;
        end
        else begin
            if (rx_push) begin
                rx_wr_ptr <= (rx_wr_ptr == RX_LAST) ? '0 : rx_wr_ptr + RX_AW'(1);
            end
            if (rx_pop) begin
                rx_rd_ptr <= (rx_rd_ptr == RX_LAST) ? '0 : rx_rd_ptr + RX_AW'(1);
            end
            case ({rx_push, rx_pop})
                2'b10:   rx_count <= rx_count + RX_CW'(1);
                2'b01:   rx_count <= rx_count - RX_CW'(1);
                default: rx_count <= rx_count;
            endcase
        end
    end

    // -----------------------------------------------------------------
    // Write FIFO (FPGA -> host)
    // -----------------------------------------------------------------
    logic [7:0]       tx_mem [TX_DEPTH];
    logic [TX_AW-1:0] tx_wr_ptr;
    logic [TX_AW-1:0] tx_rd_ptr;
    logic [TX_CW-1:0] tx_count;
    logic             tx_push;
    logic             tx_pop;
    logic             tx_not_full;

    assign tx_not_full   = (tx_count != TX_FULL);
    assign host_tx_valid = (tx_count != '0);
    assign host_tx_data  = tx_mem[tx_rd_ptr];
    assign tx_push       = data_write & tx_not_full;
    assign tx_pop        = host_tx_valid & host_tx_ready;

    always_ff @(posedge clk) begin
        if (tx_push) begin
            tx_mem[tx_wr_ptr] <= av_writedata[7:0];
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_wr_ptr <= '0;
            tx_rd_ptr <= '0;
            tx_count  <= '0;
        end
        else begin
            if (tx_push) begin
                tx_wr_ptr <= (tx_wr_ptr == TX_LAST) ? '0 : tx_wr_ptr + TX_AW'(1);
            end
            if (tx_pop) begin
                tx_rd_ptr <= (tx_rd_ptr == TX_LAST) ? '0 : tx_rd_ptr + TX_AW'(1);
            end
            case ({tx_push, tx_pop})
                2'b10:   tx_count <= tx_count + TX_CW'(1);
                2'b01:   tx_count <= tx_count - TX_CW'(1);
                default: tx_count <= tx_count;
            endcase
        end
    end

    // -----------------------------------------------------------------
    // CONTROL register
    // -----------------------------------------------------------------
    logic re;   // read interrupt enable
    logic we;   // write interrupt enable
    logic ac;   // host activity since AC was last cleared
    logic ri;
    logic wi;

    assign ri     = re & rx_not_empty;
    assign wi     = we & tx_not_full;
    assign av_irq = ri | wi;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            re <= 1'b0;
            we <= 1'b0;
            ac <= 1'b0;
        end
        else begin
            if (control_write) begin
                re <= av_writedata[0];
                we <= av_writedata[1];
            end
            if (tx_pop) begin
                ac <= 1'b1;
            end
            else if (control_write && av_writedata[10]) begin
                ac <= 1'b0;
            end
        end
    end

    // -----------------------------------------------------------------
    // Read data (valid while waitrequest is low)
    // -----------------------------------------------------------------
    logic [15:0] ravail;
    logic [15:0] wspace;
    logic [7:0]  rx_char;

    assign ravail  = 16'(rx_count) - 16'(rx_not_empty);
    assign wspace  = 16'(TX_DEPTH) - 16'(tx_count);
    assign rx_char = rx_not_empty ? rx_mem[rx_rd_ptr] : 8'h00;

    always_comb begin
        if (av_address) begin
            av_readdata = {wspace, 5'b0, ac, wi, ri, 6'b0, we, re};
        end
        else begin
            av_readdata = {ravail, rx_not_empty, 7'b0, rx_char};
        end
    end

endmodule
