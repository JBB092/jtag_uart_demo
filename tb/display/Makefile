# cocotb tests for the display decoders (bin2bcd and bcd2seven).
# From the repository root: make sim TESTS=display

REPO_ROOT := $(abspath $(CURDIR)/../..)
RTL_DIR   := $(REPO_ROOT)/rtl

SIM           ?= verilator
TOPLEVEL_LANG ?= verilog

# Packages go first because the decoders import them.
VERILOG_SOURCES += $(RTL_DIR)/bin2bcd/bin2bcd_pkg.sv
VERILOG_SOURCES += $(RTL_DIR)/bin2bcd/bin2bcd_decoder_double_dabble.sv
VERILOG_SOURCES += $(RTL_DIR)/bcd2seven/bcd2seven_seg_pkg.sv
VERILOG_SOURCES += $(RTL_DIR)/bcd2seven/bcd2seven_seg_decoder.sv
VERILOG_SOURCES += $(CURDIR)/display_tb_top.sv

COCOTB_TOPLEVEL     := display_tb_top
COCOTB_TEST_MODULES := test_display

SIM_BUILD := $(REPO_ROOT)/build/sim/display

# The vJTAG demo blocks are kept unchanged. Show their lint warnings
# without stopping the build.
COMPILE_ARGS += -Wno-fatal

export PYTHONPATH := $(CURDIR)$(if $(PYTHONPATH),:$(PYTHONPATH))

include $(shell cocotb-config --makefiles)/Makefile.sim
