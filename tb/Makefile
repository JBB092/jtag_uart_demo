# Runs every cocotb test folder. Meant to run inside the simulation image.
# Run a single folder with: make TESTS=display

TESTS ?= display jtag_uart_stub

.PHONY: all $(TESTS)

all: $(TESTS)

$(TESTS):
	$(MAKE) -C $@
