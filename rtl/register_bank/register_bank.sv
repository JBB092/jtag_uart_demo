// Register bank and board logic, same behavior as the vJTAG demo.
//
// Register map (16-bit data, 32-bit address):
//   0x00000000  counter     read
//   0x00000004  scratchpad  read / write
//   0x00000008  SW[9:0]     read
//   other       0xDEAD      read
//
// Every write, to any address, also updates last_data. configure loads
// last_data into the counter (KEY[1] in the vJTAG demo).
//
// Counter priority: configure, up, down, then the 1 Hz increment when
// auto_count (SW[0]) is high. up and down count once per press.
//
// Inputs are synchronous and active high: the board top level
// synchronizes and inverts the keys.

module register_bank #(
    parameter int CLK_HZ = 50_000_000  // clock frequency, for the 1 Hz pulse
) (
    input  logic        clk,
    input  logic        rst_n,

    // Register access from the command interpreter
    input  logic [31:0] reg_addr,
    input  logic [15:0] reg_wdata,
    input  logic        reg_write,
    output logic [15:0] reg_rdata,

    // Board inputs (synchronized, active high)
    input  logic        configure,
    input  logic        up,
    input  logic        down,
    input  logic        auto_count,
    input  logic [9:0]  sw,

    // Board outputs
    output logic [15:0] counter,
    output logic        pulse_1hz
);

    localparam logic [31:0] ADDR_COUNTER    = 32'h0000_0000;
    localparam logic [31:0] ADDR_SCRATCHPAD = 32'h0000_0004;
    localparam logic [31:0] ADDR_SW         = 32'h0000_0008;
    localparam logic [15:0] UNMAPPED_VALUE  = 16'hDEAD;

    localparam int              DIV_W    = $clog2(CLK_HZ);
    localparam logic [DIV_W-1:0] DIV_LAST = DIV_W'(CLK_HZ - 1);

    logic [15:0]      scratchpad;
    logic [15:0]      last_data;
    logic [DIV_W-1:0] divider;

    logic up_prev;
    logic down_prev;
    logic up_pulse;
    logic down_pulse;

    assign up_pulse   = up & ~up_prev;
    assign down_pulse = down & ~down_prev;

    // -----------------------------------------------------------------
    // Read multiplexer
    // -----------------------------------------------------------------
    always_comb begin
        case (reg_addr)
            ADDR_COUNTER:    reg_rdata = counter;
            ADDR_SCRATCHPAD: reg_rdata = scratchpad;
            ADDR_SW:         reg_rdata = {6'd0, sw};
            default:         reg_rdata = UNMAPPED_VALUE;
        endcase
    end

    // -----------------------------------------------------------------
    // Writes
    // -----------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scratchpad <= 16'd0;
            last_data  <= 16'd0;
        end
        else if (reg_write) begin
            last_data <= reg_wdata;
            if (reg_addr == ADDR_SCRATCHPAD) begin
                scratchpad <= reg_wdata;
            end
        end
    end

    // -----------------------------------------------------------------
    // Key edge detection
    // -----------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            up_prev   <= 1'b0;
            down_prev <= 1'b0;
        end
        else begin
            up_prev   <= up;
            down_prev <= down;
        end
    end

    // -----------------------------------------------------------------
    // 1 Hz pulse (one clock cycle wide)
    // -----------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            divider   <= '0;
            pulse_1hz <= 1'b0;
        end
        else if (divider == DIV_LAST) begin
            divider   <= '0;
            pulse_1hz <= 1'b1;
        end
        else begin
            divider   <= divider + DIV_W'(1);
            pulse_1hz <= 1'b0;
        end
    end

    // -----------------------------------------------------------------
    // Counter
    // -----------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            counter <= 16'd0;
        end
        else if (configure) begin
            counter <= last_data;
        end
        else if (up_pulse) begin
            counter <= counter + 16'd1;
        end
        else if (down_pulse) begin
            counter <= counter - 16'd1;
        end
        else if (pulse_1hz && auto_count) begin
            counter <= counter + 16'd1;
        end
    end

endmodule
