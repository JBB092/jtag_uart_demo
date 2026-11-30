# Platform Designer system with the JTAG UART IP.
#
# Run with qsys-script (scripts/qsys_generate.sh or .ps1 do it). It writes
# jtag_uart_sys.qsys in the current directory.
#
# Ports of the generated module (used by rtl/jtag_uart/jtag_uart_port.sv):
#   clk_clk, reset_reset_n
#   uart_chipselect, uart_address, uart_read_n, uart_write_n,
#   uart_writedata[31:0], uart_readdata[31:0], uart_waitrequest
#
# The avalon_jtag_slave interface of the IP is exported as "uart", so the
# Avalon master is in our own RTL (jtag_uart_avalon_ctrl). The interrupt
# is not used: the controller polls the registers.

package require qsys

create_system jtag_uart_sys

set_project_property DEVICE_FAMILY {Cyclone V}
set_project_property DEVICE {5CSXFC6D6F31C6}

# Clock source: CLOCK_50 and the system reset
add_instance clk_0 clock_source
set_instance_parameter_value clk_0 clockFrequency {50000000.0}
set_instance_parameter_value clk_0 clockFrequencyKnown {1}
set_instance_parameter_value clk_0 resetSynchronousEdges {NONE}

# JTAG UART with 64-character FIFOs (same depth as the simulation stub)
add_instance jtag_uart_0 altera_avalon_jtag_uart
set_instance_parameter_value jtag_uart_0 readBufferDepth {64}
set_instance_parameter_value jtag_uart_0 readIRQThreshold {8}
set_instance_parameter_value jtag_uart_0 writeBufferDepth {64}
set_instance_parameter_value jtag_uart_0 writeIRQThreshold {8}
set_instance_parameter_value jtag_uart_0 useRegistersForReadBuffer {0}
set_instance_parameter_value jtag_uart_0 useRegistersForWriteBuffer {0}

add_connection clk_0.clk jtag_uart_0.clk
add_connection clk_0.clk_reset jtag_uart_0.reset

# Exported interfaces
add_interface clk clock sink
set_interface_property clk EXPORT_OF clk_0.clk_in

add_interface reset reset sink
set_interface_property reset EXPORT_OF clk_0.clk_in_reset

add_interface uart avalon slave
set_interface_property uart EXPORT_OF jtag_uart_0.avalon_jtag_slave

save_system jtag_uart_sys.qsys
