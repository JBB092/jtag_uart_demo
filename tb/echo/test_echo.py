"""Bring-up modes of board_top: echo and uppercase echo.

DUT: board_top built with BRINGUP_ECHO or BRINGUP_UPPER (set by the
Makefile, which also exports BRINGUP to this module).
"""

import os

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

from jtag_uart_host import JtagUartHost

CLK_PERIOD_NS = 20  # CLOCK_50
KEYS_RELEASED = 0b1111

MODE = os.environ["BRINGUP"]  # "ECHO" or "UPPER"
MODE_LEDS = {"ECHO": 0b01, "UPPER": 0b10}


def expected_echo(text):
    return text.upper() if MODE == "UPPER" else text


async def setup(dut):
    Clock(dut.CLOCK_50, CLK_PERIOD_NS, unit="ns").start()
    dut.SW.value = 0
    dut.KEY.value = KEYS_RELEASED & ~1  # KEY[0]: reset
    host = JtagUartHost(dut.CLOCK_50, dut)
    await ClockCycles(dut.CLOCK_50, 10)
    dut.KEY.value = KEYS_RELEASED
    await ClockCycles(dut.CLOCK_50, 10)
    return host


@cocotb.test()
async def test_echo_line(dut):
    """A line comes back as sent (ECHO) or in uppercase (UPPER)."""
    host = await setup(dut)

    text = "Hello, FPGA! w 4 cafe 123"
    await host.send(text + "\r\n")
    line = await host.read_line()
    assert line == expected_echo(text) + "\r", (
        f"{MODE}: received {line!r}, expected {expected_echo(text) + chr(13)!r}"
    )


@cocotb.test()
async def test_echo_long_text(dut):
    """More characters than the FIFOs hold come back complete and in order."""
    host = await setup(dut)

    text = "".join(chr(ord("a") + (i % 26)) for i in range(200))
    await host.send(text + "\n")
    line = await host.read_line(timeout_cycles=50_000)
    assert line == expected_echo(text), (
        f"{MODE}: received {len(line)} characters, expected 200 in order"
    )


@cocotb.test()
async def test_mode_leds(dut):
    """LEDR[9:8] show the bring-up mode."""
    await setup(dut)

    leds = dut.LEDR.value.to_unsigned() >> 8
    assert leds == MODE_LEDS[MODE], f"LEDR[9:8] = {leds:02b}, expected {MODE_LEDS[MODE]:02b}"
