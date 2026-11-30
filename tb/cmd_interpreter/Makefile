# cocotb tests for the command interpreter.
# From the repository root: make sim TESTS=cmd_interpreter

REPO_ROOT := $(abspath $(CURDIR)/../..)
RTL_DIR   := $(REPO_ROOT)/rtl

SIM           ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(RTL_DIR)/cmd_interpreter/cmd_interpreter.sv

COCOTB_TOPLEVEL     := cmd_interpreter
COCOTB_TEST_MODULES := test_cmd_interpreter

SIM_BUILD := $(REPO_ROOT)/build/sim/cmd_interpreter

export PYTHONPATH := $(CURDIR):$(REPO_ROOT)/tb/common$(if $(PYTHONPATH),:$(PYTHONPATH))

include $(shell cocotb-config --makefiles)/Makefile.sim
