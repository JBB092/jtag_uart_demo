# cocotb tests for the JTAG UART simulation stub.
# From the repository root: make sim TESTS=jtag_uart_stub

REPO_ROOT := $(abspath $(CURDIR)/../..)
RTL_DIR   := $(REPO_ROOT)/rtl

SIM           ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(RTL_DIR)/jtag_uart/jtag_uart_sim_stub.sv

COCOTB_TOPLEVEL     := jtag_uart_sim_stub
COCOTB_TEST_MODULES := test_jtag_uart_stub

SIM_BUILD := $(REPO_ROOT)/build/sim/jtag_uart_stub

export PYTHONPATH := $(CURDIR):$(REPO_ROOT)/tb/common$(if $(PYTHONPATH),:$(PYTHONPATH))

include $(shell cocotb-config --makefiles)/Makefile.sim
