// Text command interpreter.
//
// Receives characters on rx_* and answers on tx_* (valid/ready byte
// streams). Each command is one line and gets exactly one response line.
//
//   W <addr> <data>   write  -> "OK\n"
//   R <addr>          read   -> 4 hex digits and "\n" (for example "00FF\n")
//   anything else            -> "ERR\n"
//
//   - Command letter W or R, upper or lower case.
//   - One space between fields.
//   - addr: 1 to 8 hex digits (32 bits); data: 1 to 4 hex digits (16 bits).
//     Hex digits are accepted in upper or lower case, without "0x".
//   - A line ends with '\r' or '\n'. Empty lines are ignored, so the
//     '\n' of a "\r\n" pair does not produce a second response.
//
// Register access (one cycle, during which reg_addr is stable):
//   reg_write: write reg_wdata to reg_addr.
//   reg_read : reg_rdata is the value at reg_addr; it is captured in the
//              same cycle.

module cmd_interpreter (
    input  logic        clk,
    input  logic        rst_n,

    // Characters from the PC
    input  logic        rx_valid,
    input  logic [7:0]  rx_data,
    output logic        rx_ready,

    // Characters to the PC
    output logic        tx_valid,
    output logic [7:0]  tx_data,
    input  logic        tx_ready,

    // Register access
    output logic [31:0] reg_addr,
    output logic [15:0] reg_wdata,
    output logic        reg_write,
    output logic        reg_read,
    input  logic [15:0] reg_rdata
);

    localparam logic [7:0] CH_NL    = 8'h0A;  // '\n'
    localparam logic [7:0] CH_CR    = 8'h0D;  // '\r'
    localparam logic [7:0] CH_SPACE = 8'h20;
    localparam logic [7:0] CH_0     = "0";
    localparam logic [7:0] CH_9     = "9";
    localparam logic [7:0] CH_A_UP  = "A";
    localparam logic [7:0] CH_F_UP  = "F";
    localparam logic [7:0] CH_A_LOW = "a";
    localparam logic [7:0] CH_F_LOW = "f";
    localparam logic [7:0] CH_W_UP  = "W";
    localparam logic [7:0] CH_W_LOW = "w";
    localparam logic [7:0] CH_R_UP  = "R";
    localparam logic [7:0] CH_R_LOW = "r";
    localparam logic [7:0] CH_O     = "O";
    localparam logic [7:0] CH_K     = "K";
    localparam logic [7:0] CH_E     = "E";

    localparam logic [3:0] ADDR_DIGITS = 4'd8;
    localparam logic [3:0] DATA_DIGITS = 4'd4;

    typedef enum logic [2:0] {
        S_CMD,    // waiting for the command letter
        S_SPACE,  // space after the letter
        S_ADDR,   // address digits
        S_DATA,   // data digits (write only)
        S_SKIP,   // invalid line: discard until the end of the line
        S_EXEC,   // register access
        S_RESP    // sending the response
    } state_t;

    typedef enum logic [1:0] {
        RESP_OK,
        RESP_ERR,
        RESP_DATA
    } resp_t;

    state_t      state;
    resp_t       resp_kind;
    logic [2:0]  resp_idx;
    logic [2:0]  resp_last;
    logic [7:0]  resp_char;

    logic        op_write;    // 1 = W, 0 = R
    logic [3:0]  digit_cnt;
    logic [15:0] rdata;

    logic        rx_take;
    logic        is_eol;
    logic        is_space;
    logic        is_hex;
    logic [3:0]  hex_value;

    // -----------------------------------------------------------------
    // Character classification
    // -----------------------------------------------------------------
    assign rx_take  = rx_valid & rx_ready;
    assign is_eol   = (rx_data == CH_NL) | (rx_data == CH_CR);
    assign is_space = (rx_data == CH_SPACE);

    always_comb begin
        is_hex    = 1'b1;
        hex_value = 4'd0;
        if ((rx_data >= CH_0) && (rx_data <= CH_9)) begin
            hex_value = 4'(rx_data - CH_0);
        end
        else if ((rx_data >= CH_A_UP) && (rx_data <= CH_F_UP)) begin
            hex_value = 4'(rx_data - CH_A_UP + 8'd10);
        end
        else if ((rx_data >= CH_A_LOW) && (rx_data <= CH_F_LOW)) begin
            hex_value = 4'(rx_data - CH_A_LOW + 8'd10);
        end
        else begin
            is_hex = 1'b0;
        end
    end

    // -----------------------------------------------------------------
    // Handshakes
    // -----------------------------------------------------------------
    assign rx_ready = (state == S_CMD) | (state == S_SPACE) | (state == S_ADDR) |
                      (state == S_DATA) | (state == S_SKIP);
    assign tx_valid = (state == S_RESP);
    assign tx_data  = resp_char;

    // -----------------------------------------------------------------
    // Parser
    // -----------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= S_CMD;
            op_write  <= 1'b0;
            digit_cnt <= 4'd0;
            reg_addr  <= 32'd0;
            reg_wdata <= 16'd0;
            reg_write <= 1'b0;
            reg_read  <= 1'b0;
            rdata     <= 16'd0;
            resp_kind <= RESP_OK;
            resp_idx  <= 3'd0;
        end
        else begin
            reg_write <= 1'b0;
            reg_read  <= 1'b0;

            case (state)
                S_CMD: begin
                    if (rx_take) begin
                        if (is_eol) begin
                            state <= S_CMD;  // empty line: ignored
                        end
                        else if ((rx_data == CH_W_UP) || (rx_data == CH_W_LOW)) begin
                            op_write <= 1'b1;
                            state    <= S_SPACE;
                        end
                        else if ((rx_data == CH_R_UP) || (rx_data == CH_R_LOW)) begin
                            op_write <= 1'b0;
                            state    <= S_SPACE;
                        end
                        else begin
                            state <= S_SKIP;
                        end
                    end
                end

                S_SPACE: begin
                    if (rx_take) begin
                        if (is_space) begin
                            reg_addr  <= 32'd0;
                            digit_cnt <= 4'd0;
                            state     <= S_ADDR;
                        end
                        else if (is_eol) begin
                            resp_kind <= RESP_ERR;
                            resp_idx  <= 3'd0;
                            state     <= S_RESP;
                        end
                        else begin
                            state <= S_SKIP;
                        end
                    end
                end

                S_ADDR: begin
                    if (rx_take) begin
                        if (is_hex && (digit_cnt != ADDR_DIGITS)) begin
                            reg_addr  <= {reg_addr[27:0], hex_value};
                            digit_cnt <= digit_cnt + 4'd1;
                        end
                        else if (is_space && op_write && (digit_cnt != 4'd0)) begin
                            reg_wdata <= 16'd0;
                            digit_cnt <= 4'd0;
                            state     <= S_DATA;
                        end
                        else if (is_eol && !op_write && (digit_cnt != 4'd0)) begin
                            reg_read <= 1'b1;
                            state    <= S_EXEC;
                        end
                        else if (is_eol) begin
                            resp_kind <= RESP_ERR;
                            resp_idx  <= 3'd0;
                            state     <= S_RESP;
                        end
                        else begin
                            state <= S_SKIP;
                        end
                    end
                end

                S_DATA: begin
                    if (rx_take) begin
                        if (is_hex && (digit_cnt != DATA_DIGITS)) begin
                            reg_wdata <= {reg_wdata[11:0], hex_value};
                            digit_cnt <= digit_cnt + 4'd1;
                        end
                        else if (is_eol && (digit_cnt != 4'd0)) begin
                            reg_write <= 1'b1;
                            state     <= S_EXEC;
                        end
                        else if (is_eol) begin
                            resp_kind <= RESP_ERR;
                            resp_idx  <= 3'd0;
                            state     <= S_RESP;
                        end
                        else begin
                            state <= S_SKIP;
                        end
                    end
                end

                S_SKIP: begin
                    if (rx_take && is_eol) begin
                        resp_kind <= RESP_ERR;
                        resp_idx  <= 3'd0;
                        state     <= S_RESP;
                    end
                end

                S_EXEC: begin
                    // reg_write or reg_read is high during this cycle.
                    if (op_write) begin
                        resp_kind <= RESP_OK;
                    end
                    else begin
                        rdata     <= reg_rdata;
                        resp_kind <= RESP_DATA;
                    end
                    resp_idx <= 3'd0;
                    state    <= S_RESP;
                end

                S_RESP: begin
                    if (tx_ready) begin
                        if (resp_idx == resp_last) begin
                            state <= S_CMD;
                        end
                        else begin
                            resp_idx <= resp_idx + 3'd1;
                        end
                    end
                end

                default: begin
                    state <= S_CMD;
                end
            endcase
        end
    end

    // -----------------------------------------------------------------
    // Response characters
    // -----------------------------------------------------------------
    function automatic logic [7:0] hex_char(input logic [3:0] value);
        if (value < 4'd10) begin
            return CH_0 + 8'(value);
        end
        return CH_A_UP + 8'(value - 4'd10);
    endfunction

    always_comb begin
        case (resp_kind)
            RESP_OK: begin
                resp_last = 3'd2;
                case (resp_idx)
                    3'd0:    resp_char = CH_O;
                    3'd1:    resp_char = CH_K;
                    default: resp_char = CH_NL;
                endcase
            end

            RESP_DATA: begin
                resp_last = 3'd4;
                case (resp_idx)
                    3'd0:    resp_char = hex_char(rdata[15:12]);
                    3'd1:    resp_char = hex_char(rdata[11:8]);
                    3'd2:    resp_char = hex_char(rdata[7:4]);
                    3'd3:    resp_char = hex_char(rdata[3:0]);
                    default: resp_char = CH_NL;
                endcase
            end

            default: begin  // RESP_ERR
                resp_last = 3'd3;
                case (resp_idx)
                    3'd0:    resp_char = CH_E;
                    3'd1:    resp_char = CH_R_UP;
                    3'd2:    resp_char = CH_R_UP;
                    default: resp_char = CH_NL;
                endcase
            end
        endcase
    end

endmodule
