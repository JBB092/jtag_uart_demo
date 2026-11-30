# JTAG UART demo - entry point for Linux.
# Windows users: run.ps1 provides the same targets.

.DEFAULT_GOAL := help

CLEAN_DIRS  := build sim_build
CLEAN_FILES := results.xml *.vcd *.fst

# Simulation image (Verilator + cocotb)
IMAGE := jtag_uart_demo_sim

# cocotb test folders under tb/ (all of them by default)
TESTS ?=

# Board: bitstream mode (cmd, echo, upper) and JTAG chain position.
# On the DE10-Standard, jtagconfig lists the HPS first and the FPGA second.
MODE         ?= cmd
CABLE        ?= 1
DEVICE_INDEX ?= 2

# Python client: uses .venv if it exists
PYTHON   := $(if $(wildcard .venv/bin/python),.venv/bin/python,python3)
HW_TESTS ?= scripts/hw_tests.txt

QSYS_QIP := build/qsys/jtag_uart_sys/synthesis/jtag_uart_sys.qip
SOF      := build/quartus/board_top_$(MODE).sof

# juart-terminal: on PATH or next to quartus_sh
QUARTUS_BIN    := $(dir $(shell command -v quartus_sh 2>/dev/null))
JUART_TERMINAL ?= $(firstword $(shell command -v juart-terminal 2>/dev/null) \
	$(wildcard $(QUARTUS_BIN)juart-terminal $(QUARTUS_BIN)../linux64/juart-terminal))

# The repository is mounted at /work. The container runs with the host
# user and group so that generated files are not owned by root.
DOCKER_ARGS := --rm \
	-v "$(CURDIR)":/work -w /work \
	--user $(shell id -u):$(shell id -g) -e HOME=/tmp

.PHONY: help clean docker_build docker_shell sim qsys build program jtag terminal \
	venv client hw_test

help:
	@echo "JTAG UART demo - available targets:"
	@echo "  make help           Show this help"
	@echo "  make clean          Remove generated files"
	@echo "  make docker_build   Build the simulation image ($(IMAGE))"
	@echo "  make docker_shell   Open a shell in the simulation image"
	@echo "  make sim            Run the cocotb tests in the simulation image"
	@echo "                      (one folder: make sim TESTS=display)"
	@echo "  make qsys           Generate the Platform Designer system (needs Quartus)"
	@echo "  make build          Compile with Quartus (MODE=cmd|echo|upper, default cmd)"
	@echo "  make program        Program the FPGA with build/quartus/board_top_<MODE>.sof"
	@echo "  make jtag           List the JTAG chain (jtagconfig)"
	@echo "  make terminal       Open juart-terminal on the FPGA JTAG UART"
	@echo "  make venv           Create .venv with requirements.txt"
	@echo "  make client         Python client (write/read with MATCH/MISMATCH)"
	@echo "  make hw_test        Run the hardware tests (HW_TESTS=scripts/hw_tests.txt)"

clean:
	@rm -rf $(CLEAN_DIRS)
	@find . -path ./.venv -prune -o -path ./.git -prune -o \
		-type d -name __pycache__ -prune -exec rm -rf {} +
	@find . -path ./.venv -prune -o -path ./.git -prune -o -type f \
		\( -name results.xml -o -name '*.vcd' -o -name '*.fst' \) -exec rm -f {} +
	@echo "Clean done."

docker_build:
	docker build -t $(IMAGE) docker

docker_shell:
	docker run -it $(DOCKER_ARGS) $(IMAGE) bash

sim:
	docker run $(DOCKER_ARGS) $(IMAGE) make -C tb $(if $(TESTS),TESTS="$(TESTS)")

qsys:
	bash scripts/qsys_generate.sh

$(QSYS_QIP): quartus/qsys/jtag_uart_sys.tcl
	bash scripts/qsys_generate.sh

build: $(QSYS_QIP)
	quartus_sh -t quartus/build.tcl $(MODE)

program:
	@test -f $(SOF) || { echo "error: $(SOF) not found. Run: make build MODE=$(MODE)"; exit 1; }
	quartus_pgm -m jtag -c $(CABLE) -o "p;$(SOF)@$(DEVICE_INDEX)"

jtag:
	jtagconfig

terminal:
	@test -n "$(JUART_TERMINAL)" || { echo "error: juart-terminal not found. Add it to PATH or set JUART_TERMINAL."; exit 1; }
	$(JUART_TERMINAL) -c $(CABLE) -d $(DEVICE_INDEX) -i 0

venv:
	python3 -m venv .venv
	.venv/bin/pip install -r requirements.txt

client:
	$(PYTHON) scripts/jtag_uart_fpga.py -c $(CABLE) -d $(DEVICE_INDEX) \
		$(if $(JUART_TERMINAL),--juart $(JUART_TERMINAL))

hw_test:
	$(PYTHON) scripts/jtag_uart_fpga.py -c $(CABLE) -d $(DEVICE_INDEX) \
		$(if $(JUART_TERMINAL),--juart $(JUART_TERMINAL)) --script $(HW_TESTS)
