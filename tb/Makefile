# Runs every cocotb test folder. Meant to run inside the simulation image.
# Run a single folder with: make TESTS=display

TESTS ?= display jtag_uart_stub jtag_uart_ctrl cmd_interpreter system

.PHONY: all $(TESTS)

all: $(TESTS)

$(TESTS):
	$(MAKE) -C $@
