# DE10-Standard pin assignments for board_top.
# Taken unchanged from the vJTAG demo (vjtag_demo_top.qsf).
# Sourced by quartus/build.tcl after the project is created.

# Clock
set_location_assignment PIN_AF14 -to CLOCK_50
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to CLOCK_50

# Red LEDs
set_location_assignment PIN_AA24 -to {LEDR[0]}
set_location_assignment PIN_AB23 -to {LEDR[1]}
set_location_assignment PIN_AC23 -to {LEDR[2]}
set_location_assignment PIN_AD24 -to {LEDR[3]}
set_location_assignment PIN_AG25 -to {LEDR[4]}
set_location_assignment PIN_AF25 -to {LEDR[5]}
set_location_assignment PIN_AE24 -to {LEDR[6]}
set_location_assignment PIN_AF24 -to {LEDR[7]}
set_location_assignment PIN_AB22 -to {LEDR[8]}
set_location_assignment PIN_AC22 -to {LEDR[9]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {LEDR[0]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {LEDR[1]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {LEDR[2]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {LEDR[3]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {LEDR[4]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {LEDR[5]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {LEDR[6]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {LEDR[7]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {LEDR[8]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {LEDR[9]}

# Push buttons (active low)
set_location_assignment PIN_AJ4 -to {KEY[0]}
set_location_assignment PIN_AK4 -to {KEY[1]}
set_location_assignment PIN_AA14 -to {KEY[2]}
set_location_assignment PIN_AA15 -to {KEY[3]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {KEY[0]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {KEY[1]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {KEY[2]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {KEY[3]}

# Slide switches
set_location_assignment PIN_AB30 -to {SW[0]}
set_location_assignment PIN_Y27 -to {SW[1]}
set_location_assignment PIN_AB28 -to {SW[2]}
set_location_assignment PIN_AC30 -to {SW[3]}
set_location_assignment PIN_W25 -to {SW[4]}
set_location_assignment PIN_V25 -to {SW[5]}
set_location_assignment PIN_AC28 -to {SW[6]}
set_location_assignment PIN_AD30 -to {SW[7]}
set_location_assignment PIN_AC29 -to {SW[8]}
set_location_assignment PIN_AA30 -to {SW[9]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {SW[0]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {SW[1]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {SW[2]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {SW[3]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {SW[4]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {SW[5]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {SW[6]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {SW[7]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {SW[8]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {SW[9]}

# Seven-segment display HEX0
set_location_assignment PIN_W17 -to {HEX0[0]}
set_location_assignment PIN_V18 -to {HEX0[1]}
set_location_assignment PIN_AG17 -to {HEX0[2]}
set_location_assignment PIN_AG16 -to {HEX0[3]}
set_location_assignment PIN_AH17 -to {HEX0[4]}
set_location_assignment PIN_AG18 -to {HEX0[5]}
set_location_assignment PIN_AH18 -to {HEX0[6]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX0[0]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX0[1]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX0[2]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX0[3]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX0[4]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX0[5]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX0[6]}

# Seven-segment display HEX1
set_location_assignment PIN_AF16 -to {HEX1[0]}
set_location_assignment PIN_V16 -to {HEX1[1]}
set_location_assignment PIN_AE16 -to {HEX1[2]}
set_location_assignment PIN_AD17 -to {HEX1[3]}
set_location_assignment PIN_AE18 -to {HEX1[4]}
set_location_assignment PIN_AE17 -to {HEX1[5]}
set_location_assignment PIN_V17 -to {HEX1[6]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX1[0]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX1[1]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX1[2]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX1[3]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX1[4]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX1[5]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX1[6]}

# Seven-segment display HEX2
set_location_assignment PIN_AA21 -to {HEX2[0]}
set_location_assignment PIN_AB17 -to {HEX2[1]}
set_location_assignment PIN_AA18 -to {HEX2[2]}
set_location_assignment PIN_Y17 -to {HEX2[3]}
set_location_assignment PIN_Y18 -to {HEX2[4]}
set_location_assignment PIN_AF18 -to {HEX2[5]}
set_location_assignment PIN_W16 -to {HEX2[6]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX2[0]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX2[1]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX2[2]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX2[3]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX2[4]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX2[5]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX2[6]}

# Seven-segment display HEX3
set_location_assignment PIN_Y19 -to {HEX3[0]}
set_location_assignment PIN_W19 -to {HEX3[1]}
set_location_assignment PIN_AD19 -to {HEX3[2]}
set_location_assignment PIN_AA20 -to {HEX3[3]}
set_location_assignment PIN_AC20 -to {HEX3[4]}
set_location_assignment PIN_AA19 -to {HEX3[5]}
set_location_assignment PIN_AD20 -to {HEX3[6]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX3[0]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX3[1]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX3[2]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX3[3]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX3[4]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX3[5]}
set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to {HEX3[6]}
