// Avalon-MM master for the JTAG UART IP.
//
// Moves characters between the IP registers and two byte streams with a
// valid/ready handshake, so the command interpreter does not depend on
// how the characters travel.
//
//   rx_*: characters received from the PC (read from DATA)
//   tx_*: characters to send to the PC (written to DATA)
//
// Rules of the IP that the controller follows:
//   - Reading DATA removes the character from the read FIFO, so a new
//     DATA read only starts once the previous character was taken
//     (rx_valid and rx_ready).
//   - A write with the write FIFO full is lost, so CONTROL (WSPACE) is
//     read before every DATA write.
//
// Every access waits while av_waitrequest is high (read latency 0).

module jtag_uart_avalon_ctrl (
    input  logic        clk,
    input  logic        rst_n,

    // Avalon-MM master (same signal names and polarities as the IP)
    output logic        av_chipselect,
    output logic        av_address,      // 0 = DATA, 1 = CONTROL
    output logic        av_read_n,
    output logic        av_write_n,
    output logic [31:0] av_writedata,
    input  logic [31:0] av_readdata,
    input  logic        av_waitrequest,

    // Characters received from the PC
    output logic        rx_valid,
    output logic [7:0]  rx_data,
    input  logic        rx_ready,

    // Characters to send to the PC
    input  logic        tx_valid,
    input  logic [7:0]  tx_data,
    output logic        tx_ready
);

    localparam logic DATA_REG    = 1'b0;
    localparam logic CONTROL_REG = 1'b1;

    typedef enum logic [1:0] {
        IDLE,          // choose the next access
        READ_DATA,     // read one character (if RVALID = 1)
        READ_CONTROL,  // check WSPACE before writing
        WRITE_DATA     // write one character
    } state_t;

    state_t state;
    state_t state_next;

    logic        done;       // current access completes this cycle
    logic        rvalid;
    logic [15:0] wspace;

    logic        rx_full;    // a received character waits in rx_buf
    logic [7:0]  rx_buf;
    logic        rx_load;
    logic        rx_take;

    assign done    = ~av_waitrequest;
    assign rvalid  = av_readdata[15];
    assign wspace  = av_readdata[31:16];

    assign rx_valid = rx_full;
    assign rx_data  = rx_buf;
    assign rx_load  = (state == READ_DATA) & done & rvalid;
    assign rx_take  = rx_valid & rx_ready;

    // -----------------------------------------------------------------
    // Avalon signals and handshakes
    // -----------------------------------------------------------------
    always_comb begin
        av_chipselect = (state != IDLE);
        av_address    = (state == READ_CONTROL) ? CONTROL_REG : DATA_REG;
        av_read_n     = ~((state == READ_DATA) | (state == READ_CONTROL));
        av_write_n    = ~(state == WRITE_DATA);
        av_writedata  = {24'd0, tx_data};
        tx_ready      = (state == WRITE_DATA) & done;
    end

    // -----------------------------------------------------------------
    // State machine
    // -----------------------------------------------------------------
    // Characters to send go first, so responses leave as soon as they are
    // ready. If the write FIFO is full, the controller keeps reading DATA,
    // so the received side never waits on the send side.
    always_comb begin
        state_next = state;
        case (state)
            IDLE: begin
                if (tx_valid) begin
                    state_next = READ_CONTROL;
                end
                else if (!rx_full) begin
                    state_next = READ_DATA;
                end
            end

            READ_DATA: begin
                if (done) begin
                    state_next = IDLE;
                end
            end

            READ_CONTROL: begin
                if (done) begin
                    if (wspace != '0) begin
                        state_next = WRITE_DATA;
                    end
                    else if (!rx_full) begin
                        state_next = READ_DATA;
                    end
                    else begin
                        state_next = IDLE;
                    end
                end
            end

            WRITE_DATA: begin
                if (done) begin
                    state_next = IDLE;
                end
            end

            default: begin
                state_next = IDLE;
            end
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
        end
        else begin
            state <= state_next;
        end
    end

    // -----------------------------------------------------------------
    // Received character buffer
    // -----------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_full <= 1'b0;
            rx_buf  <= 8'h00;
        end
        else if (rx_load) begin
            rx_full <= 1'b1;
            rx_buf  <= av_readdata[7:0];
        end
        else if (rx_take) begin
            rx_full <= 1'b0;
        end
    end

endmodule
