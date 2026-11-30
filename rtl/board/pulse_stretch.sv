// Stretches a one-cycle pulse so it can be seen on a LED.
// The output stays high for HOLD_CYCLES cycles after the last pulse.

module pulse_stretch #(
    parameter int HOLD_CYCLES = 5_000_000  // 100 ms at 50 MHz (min. 1)
) (
    input  logic clk,
    input  logic rst_n,
    input  logic pulse,
    output logic out
);

    localparam int             CW   = $clog2(HOLD_CYCLES + 1);
    localparam logic [CW-1:0] HOLD = CW'(HOLD_CYCLES);

    logic [CW-1:0] count;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            count <= '0;
        end
        else if (pulse) begin
            count <= HOLD;
        end
        else if (count != '0) begin
            count <= count - CW'(1);
        end
    end

    assign out = (count != '0);

endmodule
