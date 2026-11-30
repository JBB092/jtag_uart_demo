"""cocotb tests for the JTAG UART Avalon controller.

DUT: jtag_uart_ctrl_tb_top (jtag_uart_avalon_ctrl + jtag_uart_sim_stub).
JtagUartHost plays the PC; ByteStreamSource and ByteStreamSink play the
command interpreter.
"""

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

from byte_stream import ByteStreamSink, ByteStreamSource
from jtag_uart_host import JtagUartHost

CLK_PERIOD_NS = 20  # CLOCK_50
TX_DEPTH = 64       # write FIFO of the stub


async def setup(dut):
    Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start()
    host = JtagUartHost(dut.clk, dut)
    sink = ByteStreamSink(dut.clk, dut.rx_valid, dut.rx_data, dut.rx_ready)
    source = ByteStreamSource(dut.clk, dut.tx_valid, dut.tx_data, dut.tx_ready)
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)
    return host, sink, source


def is_data_read(dut):
    """True if a DATA read completes in the current cycle."""
    return (
        int(dut.av_chipselect.value)
        and int(dut.av_address.value) == 0
        and int(dut.av_read_n.value) == 0
        and int(dut.av_waitrequest.value) == 0
    )


def is_data_write(dut):
    """True if a DATA write completes in the current cycle."""
    return (
        int(dut.av_chipselect.value)
        and int(dut.av_address.value) == 0
        and int(dut.av_write_n.value) == 0
        and int(dut.av_waitrequest.value) == 0
    )


@cocotb.test()
async def test_rx_passthrough(dut):
    """Characters from the PC come out of rx_* in order."""
    host, sink, _ = await setup(dut)

    command = b"W 00000004 CAFE\n"
    await host.send(command)
    await sink.wait_received(len(command))
    received = sink.take_received()
    assert received == command, f"received {received!r}, expected {command!r}"


@cocotb.test()
async def test_rvalid_zero(dut):
    """With nothing to receive, DATA is polled and rx_valid stays low."""
    _, sink, _ = await setup(dut)

    data_reads = 0
    for _ in range(200):
        await FallingEdge(dut.clk)
        assert int(dut.rx_valid.value) == 0, "rx_valid went high with RVALID = 0"
        if is_data_read(dut):
            data_reads += 1

    assert data_reads >= 20, f"only {data_reads} DATA reads in 200 cycles"
    assert len(sink.received) == 0, f"unexpected bytes {bytes(sink.received)!r}"


@cocotb.test()
async def test_rx_byte_held(dut):
    """While the interpreter is busy, the byte is held and DATA is not read."""
    host, sink, _ = await setup(dut)
    sink.hold()

    await host.send("AB")

    seen_valid = False
    for _ in range(100):
        await FallingEdge(dut.clk)
        if int(dut.rx_valid.value):
            seen_valid = True
            got = dut.rx_data.value.to_unsigned()
            assert got == ord("A"), f"rx_data changed to {got:#04x} while held"
            assert not is_data_read(dut), "DATA was read while a byte was held"
    assert seen_valid, "rx_valid never went high"

    sink.release()
    await sink.wait_received(2)
    received = sink.take_received()
    assert received == b"AB", f"received {received!r}, expected b'AB'"


@cocotb.test()
async def test_tx_passthrough(dut):
    """Characters on tx_* reach the PC."""
    host, _, source = await setup(dut)

    await source.send("0154\n")
    line = await host.read_line()
    assert line == "0154", f"PC received {line!r}, expected '0154'"


@cocotb.test()
async def test_wspace_zero(dut):
    """With the write FIFO full, the controller stops writing and nothing is lost."""
    host, _, source = await setup(dut)
    host.pause()

    message = bytes(ord("a") + (i % 26) for i in range(TX_DEPTH + 6))
    sender = cocotb.start_soon(source.send(message))

    data_writes = 0
    for _ in range(3000):
        await FallingEdge(dut.clk)
        if is_data_write(dut):
            data_writes += 1

    assert source.sent == TX_DEPTH, (
        f"{source.sent} bytes accepted with the PC paused, expected {TX_DEPTH}"
    )
    assert data_writes == TX_DEPTH, (
        f"{data_writes} DATA writes, expected {TX_DEPTH} (none with WSPACE = 0)"
    )

    host.resume()
    await sender
    await host.wait_received(len(message))
    received = host.take_received()
    assert received == message, (
        f"PC received {len(received)} bytes, expected {len(message)} in order"
    )


@cocotb.test()
async def test_rx_while_tx_blocked(dut):
    """Receiving keeps working while the write FIFO is full."""
    host, sink, source = await setup(dut)
    host.pause()

    message = b"x" * (TX_DEPTH + 4)
    cocotb.start_soon(source.send(message))
    await ClockCycles(dut.clk, 1000)
    assert source.sent == TX_DEPTH, "the write FIFO should be full"

    await host.send("R")
    await sink.wait_received(1, timeout_cycles=500)
    received = sink.take_received()
    assert received == b"R", f"received {received!r}, expected b'R'"
