# Runs every cocotb test folder. Meant to run inside the simulation image.
# Run a single folder with: make TESTS=display

TESTS ?= display jtag_uart_stub jtag_uart_ctrl cmd_interpreter system echo

# Folders with a plain "make" (echo runs once per bring-up mode)
PLAIN_TESTS := $(filter-out echo,$(TESTS))

.PHONY: all $(TESTS)

all: $(TESTS)

ifneq ($(PLAIN_TESTS),)
$(PLAIN_TESTS):
	$(MAKE) -C $@
endif

echo:
	$(MAKE) -C echo BRINGUP=ECHO
	$(MAKE) -C echo BRINGUP=UPPER
