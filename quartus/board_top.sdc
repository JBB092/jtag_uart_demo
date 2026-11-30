# Timing constraints for board_top (DE10-Standard).

# 50 MHz board clock
create_clock -name CLOCK_50 -period 20.000 [get_ports CLOCK_50]

# JTAG clock of the USB-Blaster, used by the JTAG UART IP. It is not
# related to CLOCK_50: the IP crosses between both clock domains.
create_clock -name altera_reserved_tck -period 33.333 [get_ports altera_reserved_tck]
set_clock_groups -asynchronous -group [get_clocks altera_reserved_tck]

derive_pll_clocks
derive_clock_uncertainty

# Keys and switches go through synchronizers; LEDs and displays are slow.
set_false_path -from [get_ports {KEY[*] SW[*]}]
set_false_path -to [get_ports {LEDR[*] HEX0[*] HEX1[*] HEX2[*] HEX3[*]}]
