"""cocotb tests for the JTAG UART simulation stub.

DUT: jtag_uart_sim_stub. The tests act as the Avalon master (the role of
the controller added in the next step) and use JtagUartHost as the PC.
"""

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, ReadOnly

from jtag_uart_host import JtagUartHost

CLK_PERIOD_NS = 20  # CLOCK_50

DATA = 0
CONTROL = 1

TX_DEPTH = 64
WAIT_STATES = 1

AC_BIT = 1 << 10


class AvalonMaster:
    """Minimal Avalon-MM master with the IP polarities (read_n, write_n)."""

    def __init__(self, dut):
        self.dut = dut
        self.last_wait_cycles = 0
        dut.av_chipselect.value = 0
        dut.av_address.value = 0
        dut.av_read_n.value = 1
        dut.av_write_n.value = 1
        dut.av_writedata.value = 0

    async def _access(self, address, write, writedata=0):
        dut = self.dut
        await FallingEdge(dut.clk)
        dut.av_chipselect.value = 1
        dut.av_address.value = address
        dut.av_read_n.value = 1 if write else 0
        dut.av_write_n.value = 0 if write else 1
        dut.av_writedata.value = writedata

        wait_cycles = 0
        while True:
            await ReadOnly()
            if int(dut.av_waitrequest.value) == 0:
                break
            wait_cycles += 1
            await FallingEdge(dut.clk)
        readdata = dut.av_readdata.value.to_unsigned()

        # The access completes on the next rising edge.
        await FallingEdge(dut.clk)
        dut.av_chipselect.value = 0
        dut.av_read_n.value = 1
        dut.av_write_n.value = 1
        self.last_wait_cycles = wait_cycles
        return readdata

    async def read(self, address):
        return await self._access(address, write=False)

    async def write(self, address, value):
        await self._access(address, write=True, writedata=value)


def data_fields(value):
    """(character, RVALID, RAVAIL) from a DATA read."""
    return value & 0xFF, (value >> 15) & 1, value >> 16


def wspace(value):
    """WSPACE from a CONTROL read."""
    return value >> 16


async def setup(dut):
    Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start()
    master = AvalonMaster(dut)
    host = JtagUartHost(dut.clk, dut)
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)
    return master, host


@cocotb.test()
async def test_reset_state(dut):
    """After reset: read FIFO empty, write FIFO with all its space, AC = 0."""
    master, _ = await setup(dut)

    char, rvalid, ravail = data_fields(await master.read(DATA))
    assert rvalid == 0, "RVALID should be 0 with an empty read FIFO"
    assert ravail == 0, f"RAVAIL={ravail}, expected 0"

    control = await master.read(CONTROL)
    assert wspace(control) == TX_DEPTH, f"WSPACE={wspace(control)}, expected {TX_DEPTH}"
    assert control & AC_BIT == 0, "AC should be 0 after reset"


@cocotb.test()
async def test_waitrequest(dut):
    """Every access waits WAIT_STATES cycles, as the IP does."""
    master, _ = await setup(dut)

    await master.read(CONTROL)
    assert master.last_wait_cycles == WAIT_STATES, (
        f"read waited {master.last_wait_cycles} cycles, expected {WAIT_STATES}"
    )
    await master.write(DATA, ord("x"))
    assert master.last_wait_cycles == WAIT_STATES, (
        f"write waited {master.last_wait_cycles} cycles, expected {WAIT_STATES}"
    )


@cocotb.test()
async def test_host_to_fpga(dut):
    """Characters sent by the host are read from DATA in order."""
    master, host = await setup(dut)

    await host.send("AB")
    await ClockCycles(dut.clk, 2)

    char, rvalid, ravail = data_fields(await master.read(DATA))
    assert (chr(char), rvalid, ravail) == ("A", 1, 1), (
        f"first read: char={char:#04x} RVALID={rvalid} RAVAIL={ravail}"
    )
    char, rvalid, ravail = data_fields(await master.read(DATA))
    assert (chr(char), rvalid, ravail) == ("B", 1, 0), (
        f"second read: char={char:#04x} RVALID={rvalid} RAVAIL={ravail}"
    )
    _, rvalid, _ = data_fields(await master.read(DATA))
    assert rvalid == 0, "RVALID should be 0 once the read FIFO is empty"


@cocotb.test()
async def test_fpga_to_host(dut):
    """Characters written to DATA reach the host; AC tracks host activity."""
    master, host = await setup(dut)

    for char in "OK\n":
        await master.write(DATA, ord(char))
    line = await host.read_line()
    assert line == "OK", f"host received {line!r}, expected 'OK'"

    control = await master.read(CONTROL)
    assert control & AC_BIT, "AC should be 1 after the host read characters"

    await master.write(CONTROL, AC_BIT)
    control = await master.read(CONTROL)
    assert control & AC_BIT == 0, "writing 1 to bit 10 should clear AC"


@cocotb.test()
async def test_write_fifo_full(dut):
    """With the host paused, WSPACE drops to 0 and extra characters are lost."""
    master, host = await setup(dut)
    host.pause()

    message = bytes(ord("a") + (i % 26) for i in range(TX_DEPTH))
    for byte in message:
        await master.write(DATA, byte)

    control = await master.read(CONTROL)
    assert wspace(control) == 0, f"WSPACE={wspace(control)}, expected 0"

    await master.write(DATA, ord("#"))  # no space: the IP drops it

    host.resume()
    await host.wait_received(TX_DEPTH)
    await ClockCycles(dut.clk, 10)
    received = host.take_received()
    assert received == message, (
        f"host received {len(received)} characters, expected {TX_DEPTH} "
        f"without the dropped '#'"
    )

    control = await master.read(CONTROL)
    assert wspace(control) == TX_DEPTH, f"WSPACE={wspace(control)}, expected {TX_DEPTH}"
