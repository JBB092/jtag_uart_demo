# Creates the Quartus project for board_top and compiles it.
#
# Usage (from the repository root):
#   quartus_sh -t quartus/build.tcl [cmd|echo|upper]
#
#   cmd    command interpreter (default)
#   echo   bring-up: echo        (macro BRINGUP_ECHO)
#   upper  bring-up: uppercase   (macro BRINGUP_UPPER)
#
# The project is created from scratch in build/quartus/ on every run, so
# nothing under quartus/ is modified. The result is copied to
# build/quartus/board_top_<mode>.sof.
#
# Requires the Platform Designer system: make qsys (or .\run.ps1 qsys).

load_package flow

set mode "cmd"
if {[llength $quartus(args)] > 0} {
    set mode [lindex $quartus(args) 0]
}

switch -- $mode {
    cmd     { set macro "" }
    echo    { set macro "BRINGUP_ECHO=1" }
    upper   { set macro "BRINGUP_UPPER=1" }
    default {
        post_message -type error "Unknown mode '$mode'. Use cmd, echo or upper."
        qexit -error
    }
}

set script_dir [file dirname [file normalize [info script]]]
set repo_root  [file dirname $script_dir]
set build_dir  [file join $repo_root build quartus]
set qip_file   [file join $repo_root build qsys jtag_uart_sys synthesis jtag_uart_sys.qip]

if {![file exists $qip_file]} {
    post_message -type error "$qip_file not found. Run 'make qsys' first."
    qexit -error
}

# Source files, in compilation order (packages first)
set sv_files {
    rtl/bin2bcd/bin2bcd_pkg.sv
    rtl/bin2bcd/bin2bcd_decoder_double_dabble.sv
    rtl/bcd2seven/bcd2seven_seg_pkg.sv
    rtl/bcd2seven/bcd2seven_seg_decoder.sv
    rtl/jtag_uart/jtag_uart_avalon_ctrl.sv
    rtl/jtag_uart/jtag_uart_port.sv
    rtl/cmd_interpreter/cmd_interpreter.sv
    rtl/bringup/echo_loopback.sv
    rtl/register_bank/register_bank.sv
    rtl/board/pulse_stretch.sv
    rtl/board/board_top.sv
}

file mkdir $build_dir
cd $build_dir

project_new board_top -overwrite

set_global_assignment -name FAMILY "Cyclone V"
set_global_assignment -name DEVICE 5CSXFC6D6F31C6
set_global_assignment -name TOP_LEVEL_ENTITY board_top
set_global_assignment -name PROJECT_OUTPUT_DIRECTORY output_files
set_global_assignment -name MIN_CORE_JUNCTION_TEMP 0
set_global_assignment -name MAX_CORE_JUNCTION_TEMP 85

foreach f $sv_files {
    set_global_assignment -name SYSTEMVERILOG_FILE [file join $repo_root $f]
}
set_global_assignment -name QIP_FILE $qip_file
set_global_assignment -name SDC_FILE [file join $script_dir board_top.sdc]

source [file join $script_dir board_top_pins.tcl]

if {$macro ne ""} {
    set_global_assignment -name VERILOG_MACRO $macro
}

export_assignments

post_message "Compiling board_top, mode '$mode'"
if {[catch {execute_flow -compile} result]} {
    post_message -type error "Compilation failed: $result"
    project_close
    qexit -error
}
project_close

set sof_src [file join $build_dir output_files board_top.sof]
set sof_dst [file join $build_dir board_top_${mode}.sof]
file copy -force $sof_src $sof_dst
post_message "Bitstream: $sof_dst"
