// Bring-up loopback: every character received is sent back.
//
// Used in place of the command interpreter to check the JTAG UART path on
// the board before adding the command logic:
//   UPPERCASE = 0: exact echo
//   UPPERCASE = 1: lowercase letters come back in uppercase, which shows
//                  that the characters go through the FPGA logic.

module echo_loopback #(
    parameter bit UPPERCASE = 1'b0
) (
    // Characters from the PC
    input  logic       rx_valid,
    input  logic [7:0] rx_data,
    output logic       rx_ready,

    // Characters to the PC
    output logic       tx_valid,
    output logic [7:0] tx_data,
    input  logic       tx_ready
);

    localparam logic [7:0] CH_A_LOW = "a";
    localparam logic [7:0] CH_Z_LOW = "z";
    localparam logic [7:0] CASE_GAP = 8'h20;  // "a" - "A"

    assign tx_valid = rx_valid;
    assign rx_ready = tx_ready;

    always_comb begin
        tx_data = rx_data;
        if (UPPERCASE && (rx_data >= CH_A_LOW) && (rx_data <= CH_Z_LOW)) begin
            tx_data = rx_data - CASE_GAP;
        end
    end

endmodule
