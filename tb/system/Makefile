# System tests on board_top (JTAG UART stub), taken from the vJTAG demo.
# From the repository root: make sim TESTS=system

REPO_ROOT := $(abspath $(CURDIR)/../..)
RTL_DIR   := $(REPO_ROOT)/rtl

SIM           ?= verilator
TOPLEVEL_LANG ?= verilog

# Packages go first because the decoders import them.
VERILOG_SOURCES += $(RTL_DIR)/bin2bcd/bin2bcd_pkg.sv
VERILOG_SOURCES += $(RTL_DIR)/bin2bcd/bin2bcd_decoder_double_dabble.sv
VERILOG_SOURCES += $(RTL_DIR)/bcd2seven/bcd2seven_seg_pkg.sv
VERILOG_SOURCES += $(RTL_DIR)/bcd2seven/bcd2seven_seg_decoder.sv
VERILOG_SOURCES += $(RTL_DIR)/jtag_uart/jtag_uart_sim_stub.sv
VERILOG_SOURCES += $(RTL_DIR)/jtag_uart/jtag_uart_avalon_ctrl.sv
VERILOG_SOURCES += $(RTL_DIR)/jtag_uart/jtag_uart_port.sv
VERILOG_SOURCES += $(RTL_DIR)/cmd_interpreter/cmd_interpreter.sv
VERILOG_SOURCES += $(RTL_DIR)/register_bank/register_bank.sv
VERILOG_SOURCES += $(RTL_DIR)/board/pulse_stretch.sv
VERILOG_SOURCES += $(RTL_DIR)/board/board_top.sv

COCOTB_TOPLEVEL     := board_top
COCOTB_TEST_MODULES := test_system

SIM_BUILD := $(REPO_ROOT)/build/sim/system

# One "second" = 1000 cycles, so the 1 Hz logic can be tested quickly.
# Must match CLK_HZ in test_system.py.
COMPILE_ARGS += -GCLK_HZ=1000

# The vJTAG demo decoders are kept unchanged. Show their lint warnings
# without stopping the build.
COMPILE_ARGS += -Wno-fatal

export PYTHONPATH := $(CURDIR):$(REPO_ROOT)/tb/common$(if $(PYTHONPATH),:$(PYTHONPATH))

include $(shell cocotb-config --makefiles)/Makefile.sim
