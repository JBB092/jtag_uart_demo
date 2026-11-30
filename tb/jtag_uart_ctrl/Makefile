# cocotb tests for the JTAG UART Avalon controller (with the stub).
# From the repository root: make sim TESTS=jtag_uart_ctrl

REPO_ROOT := $(abspath $(CURDIR)/../..)
RTL_DIR   := $(REPO_ROOT)/rtl

SIM           ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(RTL_DIR)/jtag_uart/jtag_uart_sim_stub.sv
VERILOG_SOURCES += $(RTL_DIR)/jtag_uart/jtag_uart_avalon_ctrl.sv
VERILOG_SOURCES += $(CURDIR)/jtag_uart_ctrl_tb_top.sv

COCOTB_TOPLEVEL     := jtag_uart_ctrl_tb_top
COCOTB_TEST_MODULES := test_jtag_uart_ctrl

SIM_BUILD := $(REPO_ROOT)/build/sim/jtag_uart_ctrl

export PYTHONPATH := $(CURDIR):$(REPO_ROOT)/tb/common$(if $(PYTHONPATH),:$(PYTHONPATH))

include $(shell cocotb-config --makefiles)/Makefile.sim
