"""System tests on board_top, taken from the vJTAG demo.

DUT: board_top with the JTAG UART stub (Verilator). JtagUartHost plays the
PC and sends the same text commands that juart-terminal sends on the
board. The 1 Hz pulse uses CLK_HZ = 1000 (set in the Makefile), so one
"second" is 1000 clock cycles.
"""

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

from jtag_uart_host import JtagUartHost

CLK_PERIOD_NS = 20   # CLOCK_50
CLK_HZ = 1000        # must match -GCLK_HZ in the Makefile

KEY_RESET = 0
KEY_CONFIGURE = 1
KEY_UP = 2
KEY_DOWN = 3
KEYS_RELEASED = 0b1111  # keys are active low

# Segment patterns from bcd2seven_seg_pkg (active low, bit 6 = g ... bit 0 = a)
SEVEN_SEG = {
    0b1000000: 0,
    0b1111001: 1,
    0b0100100: 2,
    0b0110000: 3,
    0b0011001: 4,
    0b0010010: 5,
    0b0000010: 6,
    0b1111000: 7,
    0b0000000: 8,
    0b0010000: 9,
}

LED_RX = 1
LED_TX = 2


class Board:
    def __init__(self, dut):
        self.dut = dut
        self.host = JtagUartHost(dut.CLOCK_50, dut)

    async def command(self, line):
        """Sends one command line and returns the response."""
        return await self.host.transact(line)

    async def press(self, key, cycles=10):
        """Presses and releases one key."""
        dut = self.dut
        dut.KEY.value = KEYS_RELEASED & ~(1 << key)
        await ClockCycles(dut.CLOCK_50, cycles)
        dut.KEY.value = KEYS_RELEASED
        await ClockCycles(dut.CLOCK_50, cycles)

    def display(self):
        """Number shown on HEX3-HEX0."""
        digits = []
        for name in ("HEX3", "HEX2", "HEX1", "HEX0"):
            pattern = getattr(self.dut, name).value.to_unsigned()
            assert pattern in SEVEN_SEG, f"{name} shows an invalid pattern {pattern:07b}"
            digits.append(SEVEN_SEG[pattern])
        return int("".join(str(d) for d in digits))

    def led(self, index):
        return (self.dut.LEDR.value.to_unsigned() >> index) & 1


async def setup(dut, sw=0):
    Clock(dut.CLOCK_50, CLK_PERIOD_NS, unit="ns").start()
    dut.SW.value = sw
    dut.KEY.value = KEYS_RELEASED & ~(1 << KEY_RESET)
    board = Board(dut)
    await ClockCycles(dut.CLOCK_50, 10)
    dut.KEY.value = KEYS_RELEASED
    await ClockCycles(dut.CLOCK_50, 10)
    return board


async def load_counter(board, value):
    """Writes value and presses KEY[1] (configure), as in the vJTAG demo."""
    assert await board.command(f"W 00000000 {value:04X}") == "OK"
    await board.press(KEY_CONFIGURE)


@cocotb.test()
async def test_read_switches(dut):
    """Reading 0x8 returns SW[9:0] (SW = 0x154)."""
    board = await setup(dut, sw=0x154)

    response = await board.command("R 00000008")
    assert response == "0154", f"response {response!r}, expected '0154'"


@cocotb.test()
async def test_scratchpad(dut):
    """0xCAFE written to the scratchpad (0x4) is read back."""
    board = await setup(dut)

    response = await board.command("W 00000004 CAFE")
    assert response == "OK", f"write response {response!r}, expected 'OK'"
    await ClockCycles(dut.CLOCK_50, 2)
    assert board.led(LED_TX) == 1, "LEDR[2] should light after sending a response"

    response = await board.command("R 00000004")
    assert response == "CAFE", f"response {response!r}, expected 'CAFE'"


@cocotb.test()
async def test_unmapped_address(dut):
    """An unmapped address (0xC) reads 0xDEAD."""
    board = await setup(dut)

    response = await board.command("R 0000000C")
    assert response == "DEAD", f"response {response!r}, expected 'DEAD'"


@cocotb.test()
async def test_configure_loads_counter(dut):
    """KEY[1] loads the last written value (1234) into the counter and HEX."""
    board = await setup(dut)

    assert await board.command("R 00000000") == "0000"
    assert board.display() == 0

    # The counter is read only: the write only updates the last value.
    assert await board.command("W 00000000 04D2") == "OK"
    assert await board.command("R 00000000") == "0000"

    await board.press(KEY_CONFIGURE)
    response = await board.command("R 00000000")
    assert response == "04D2", f"response {response!r}, expected '04D2' (1234)"
    assert board.display() == 1234, f"HEX shows {board.display()}, expected 1234"


@cocotb.test()
async def test_keys_up_down(dut):
    """KEY[2] adds 1 and KEY[3] subtracts 1, once per press."""
    board = await setup(dut)
    await load_counter(board, 1234)

    await board.press(KEY_UP)
    assert board.display() == 1235, f"HEX shows {board.display()}, expected 1235"
    assert await board.command("R 00000000") == f"{1235:04X}"

    await board.press(KEY_DOWN)
    await board.press(KEY_DOWN)
    assert board.display() == 1233, f"HEX shows {board.display()}, expected 1233"
    assert await board.command("R 00000000") == f"{1233:04X}"


@cocotb.test()
async def test_auto_count(dut):
    """With SW[0] = 1 the counter adds 1 every second (CLK_HZ cycles)."""
    board = await setup(dut, sw=0x001)

    await ClockCycles(dut.CLOCK_50, 3 * CLK_HZ + CLK_HZ // 2)
    assert board.display() == 3, f"HEX shows {board.display()}, expected 3"
    assert await board.command("R 00000000") == "0003"
