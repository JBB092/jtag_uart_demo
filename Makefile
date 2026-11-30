# JTAG UART demo - entry point for Linux.
# Windows users: run.ps1 provides the same targets.

.DEFAULT_GOAL := help

CLEAN_DIRS  := build sim_build
CLEAN_FILES := results.xml *.vcd *.fst

# Simulation image (Verilator + cocotb)
IMAGE := jtag_uart_demo_sim

# cocotb test folders under tb/ (all of them by default)
TESTS ?=

# The repository is mounted at /work. The container runs with the host
# user and group so that generated files are not owned by root.
DOCKER_ARGS := --rm \
	-v "$(CURDIR)":/work -w /work \
	--user $(shell id -u):$(shell id -g) -e HOME=/tmp

.PHONY: help clean docker_build docker_shell sim qsys

help:
	@echo "JTAG UART demo - available targets:"
	@echo "  make help           Show this help"
	@echo "  make clean          Remove generated files"
	@echo "  make docker_build   Build the simulation image ($(IMAGE))"
	@echo "  make docker_shell   Open a shell in the simulation image"
	@echo "  make sim            Run the cocotb tests in the simulation image"
	@echo "                      (one folder: make sim TESTS=display)"
	@echo "  make qsys           Generate the Platform Designer system (needs Quartus)"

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
