# JTAG UART demo - entry point for Linux.
# Windows users: run.ps1 provides the same targets.

.DEFAULT_GOAL := help

CLEAN_DIRS  := build sim_build
CLEAN_FILES := results.xml *.vcd *.fst

.PHONY: help clean

help:
	@echo "JTAG UART demo - available targets:"
	@echo "  make help    Show this help"
	@echo "  make clean   Remove generated files"

clean:
	@rm -rf $(CLEAN_DIRS)
	@find . -path ./.venv -prune -o -path ./.git -prune -o \
		-type d -name __pycache__ -prune -exec rm -rf {} +
	@find . -path ./.venv -prune -o -path ./.git -prune -o -type f \
		\( -name results.xml -o -name '*.vcd' -o -name '*.fst' \) -exec rm -f {} +
	@echo "Clean done."
