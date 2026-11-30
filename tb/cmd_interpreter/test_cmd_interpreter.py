"""cocotb tests for the command interpreter.

DUT: cmd_interpreter. ByteStreamSource sends the command characters,
ByteStreamSink collects the response, and RegisterMonitor records every
register access. The tests drive reg_rdata with a fixed value.
"""

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

from byte_stream import ByteStreamSink, ByteStreamSource

CLK_PERIOD_NS = 20  # CLOCK_50


class RegisterMonitor:
    """Records (address, data) of every write and the address of every read."""

    def __init__(self, dut):
        self.dut = dut
        self.writes = []
        self.reads = []
        self._task = cocotb.start_soon(self._run())

    async def _run(self):
        dut = self.dut
        while True:
            await FallingEdge(dut.clk)
            if int(dut.reg_write.value):
                self.writes.append(
                    (dut.reg_addr.value.to_unsigned(), dut.reg_wdata.value.to_unsigned())
                )
            if int(dut.reg_read.value):
                self.reads.append(dut.reg_addr.value.to_unsigned())

    def clear(self):
        self.writes.clear()
        self.reads.clear()


class Env:
    def __init__(self, dut):
        self.dut = dut
        self.source = ByteStreamSource(dut.clk, dut.rx_valid, dut.rx_data, dut.rx_ready)
        self.sink = ByteStreamSink(dut.clk, dut.tx_valid, dut.tx_data, dut.tx_ready)
        self.regs = RegisterMonitor(dut)
        dut.reg_rdata.value = 0

    async def transact(self, line):
        """Sends one command line and returns the response line."""
        await self.source.send(line)
        return await self.sink.read_line()

    async def expect_silence(self, cycles=200):
        """Checks that no response arrives during the given cycles."""
        await ClockCycles(self.dut.clk, cycles)
        extra = self.sink.take_received()
        assert extra == b"", f"unexpected response {extra!r}"


async def setup(dut):
    Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start()
    env = Env(dut)
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)
    return env


@cocotb.test()
async def test_write_ok(dut):
    """A write responds OK and writes the data once."""
    env = await setup(dut)

    response = await env.transact("W 00000004 CAFE\n")
    assert response == "OK", f"response {response!r}, expected 'OK'"
    assert env.regs.writes == [(0x4, 0xCAFE)], f"writes {env.regs.writes}"
    assert env.regs.reads == [], f"unexpected reads {env.regs.reads}"


@cocotb.test()
async def test_read_data(dut):
    """A read responds with the register value in 4 uppercase hex digits."""
    env = await setup(dut)

    for value, expected in ((0x0154, "0154"), (0x00FF, "00FF"), (0xDEAD, "DEAD")):
        dut.reg_rdata.value = value
        env.regs.clear()
        response = await env.transact("R 00000008\n")
        assert response == expected, f"response {response!r}, expected {expected!r}"
        assert env.regs.reads == [0x8], f"reads {env.regs.reads}"
        assert env.regs.writes == [], f"unexpected writes {env.regs.writes}"


@cocotb.test()
async def test_lowercase(dut):
    """Lowercase command letters and hex digits are accepted."""
    env = await setup(dut)

    response = await env.transact("w 0000000a cafe\n")
    assert response == "OK", f"response {response!r}, expected 'OK'"
    assert env.regs.writes == [(0xA, 0xCAFE)], f"writes {env.regs.writes}"

    dut.reg_rdata.value = 0xBEEF
    response = await env.transact("r ab\n")
    assert response == "BEEF", f"response {response!r}, expected 'BEEF'"
    assert env.regs.reads == [0xAB], f"reads {env.regs.reads}"


@cocotb.test()
async def test_short_fields(dut):
    """Addresses and data may have fewer digits than the full width."""
    env = await setup(dut)

    response = await env.transact("W 4 1\n")
    assert response == "OK", f"response {response!r}, expected 'OK'"
    response = await env.transact("W FFFFFFFF 12\n")
    assert response == "OK", f"response {response!r}, expected 'OK'"
    assert env.regs.writes == [(0x4, 0x1), (0xFFFFFFFF, 0x12)], f"writes {env.regs.writes}"

    dut.reg_rdata.value = 0x0007
    response = await env.transact("R 0\n")
    assert response == "0007", f"response {response!r}, expected '0007'"
    assert env.regs.reads == [0x0], f"reads {env.regs.reads}"


@cocotb.test()
async def test_line_endings(dut):
    """'\\r', '\\n' and '\\r\\n' end a line; '\\r\\n' gives a single response."""
    env = await setup(dut)
    dut.reg_rdata.value = 0x1234

    assert await env.transact("W 4 1234\r") == "OK"
    assert await env.transact("R 4\r\n") == "1234"
    assert await env.transact("W 0 1\n") == "OK"
    await env.expect_silence()
    assert len(env.regs.writes) == 2 and len(env.regs.reads) == 1


@cocotb.test()
async def test_empty_lines_ignored(dut):
    """Empty lines produce no response and no register access."""
    env = await setup(dut)

    await env.source.send("\n\r\n\r")
    await env.expect_silence()
    assert env.regs.writes == [] and env.regs.reads == []


@cocotb.test()
async def test_errors(dut):
    """Invalid lines respond ERR without touching the registers."""
    env = await setup(dut)

    invalid_lines = [
        "X 12\n",            # unknown command letter
        "WR 4\n",            # no space after the letter
        "W\n",               # missing fields
        "W \n",              # missing address
        "W 4\n",             # write without data
        "W 4 \n",            # empty data
        "R\n",               # missing address
        "R \n",              # missing address
        "R 4 5\n",           # read with data
        "W 4G 1\n",          # invalid hex character
        "R 0x4\n",           # "0x" prefix is not accepted
        "W 123456789 1\n",   # 9 address digits
        "W 4 12345\n",       # 5 data digits
        "W  4 1\n",          # two spaces
        " W 4 1\n",          # leading space
        "W 4 1 \n",          # trailing space
    ]
    for line in invalid_lines:
        response = await env.transact(line)
        assert response == "ERR", f"{line!r}: response {response!r}, expected 'ERR'"
    assert env.regs.writes == [], f"unexpected writes {env.regs.writes}"
    assert env.regs.reads == [], f"unexpected reads {env.regs.reads}"

    # A valid command still works after the errors.
    dut.reg_rdata.value = 0x0154
    response = await env.transact("R 8\n")
    assert response == "0154", f"response {response!r}, expected '0154'"


@cocotb.test()
async def test_back_to_back(dut):
    """Several commands sent at once get one response each, in order."""
    env = await setup(dut)
    dut.reg_rdata.value = 0x0002

    await env.source.send("W 4 1\nW 4 2\nX\nR 4\n")
    responses = [await env.sink.read_line() for _ in range(4)]
    assert responses == ["OK", "OK", "ERR", "0002"], f"responses {responses}"
    assert env.regs.writes == [(0x4, 0x1), (0x4, 0x2)], f"writes {env.regs.writes}"
    assert env.regs.reads == [0x4], f"reads {env.regs.reads}"
    await env.expect_silence()
