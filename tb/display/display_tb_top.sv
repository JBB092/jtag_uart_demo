// Test harness for the display decoders taken from the vJTAG demo.
// Uses the same configuration as the board: a 16-bit value shown on
// four decimal digits (HEX3-HEX0).

module display_tb_top (
    // Display chain: bin2bcd followed by one bcd2seven decoder per digit
    input  logic [15:0] bin_in,
    output logic [15:0] bcd_out,
    output logic [6:0]  hex0,
    output logic [6:0]  hex1,
    output logic [6:0]  hex2,
    output logic [6:0]  hex3,

    // Separate decoder to check every BCD code, including 10 to 15
    input  logic [3:0]  bcd_in,
    output logic [6:0]  seg_out
);

    localparam int DW         = 16;
    localparam int NUM_DIGITS = 4;

    bin2bcd_decoder_double_dabble #(
        .BIN_WIDTH (DW),
        .NUM_DIGITS(NUM_DIGITS)
    ) u_bin2bcd_decoder (
        .bin_in (bin_in),
        .bcd_out(bcd_out)
    );

    bcd2seven_seg_decoder u_bcd2seven_seg_0 (
        .bcd_in       (bcd_out[3:0]),
        .seven_seg_out(hex0)
    );

    bcd2seven_seg_decoder u_bcd2seven_seg_1 (
        .bcd_in       (bcd_out[7:4]),
        .seven_seg_out(hex1)
    );

    bcd2seven_seg_decoder u_bcd2seven_seg_2 (
        .bcd_in       (bcd_out[11:8]),
        .seven_seg_out(hex2)
    );

    bcd2seven_seg_decoder u_bcd2seven_seg_3 (
        .bcd_in       (bcd_out[15:12]),
        .seven_seg_out(hex3)
    );

    bcd2seven_seg_decoder u_bcd2seven_seg_check (
        .bcd_in       (bcd_in),
        .seven_seg_out(seg_out)
    );

endmodule
