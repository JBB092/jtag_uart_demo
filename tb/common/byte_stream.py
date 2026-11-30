"""Source and sink for the valid/ready byte streams of the design.

Used to drive and observe the streams between the JTAG UART controller and
the command interpreter. Same timing as JtagUartHost: ports are driven and
sampled on the falling edge of the clock.
"""

import cocotb
from cocotb.triggers import FallingEdge


def _to_bytes(data):
    if isinstance(data, str):
        return data.encode("ascii")
    return bytes(data)


class ByteStreamSource:
    """Drives valid/data and waits for ready, one byte per transfer."""

    def __init__(self, clk, valid, data, ready):
        self.clk = clk
        self.valid = valid
        self.data = data
        self.ready = ready
        self.sent = 0  # bytes accepted so far

        self.valid.value = 0
        self.data.value = 0

    async def send(self, data):
        for byte in _to_bytes(data):
            await FallingEdge(self.clk)
            self.valid.value = 1
            self.data.value = byte
            while int(self.ready.value) == 0:
                await FallingEdge(self.clk)
            # The transfer happens on the next rising edge.
            self.sent += 1
        await FallingEdge(self.clk)
        self.valid.value = 0


class ByteStreamSink:
    """Drives ready and collects every byte transferred."""

    def __init__(self, clk, valid, data, ready):
        self.clk = clk
        self.valid = valid
        self.data = data
        self.ready = ready
        self.received = bytearray()
        self.accepting = True

        self.ready.value = 0
        self._task = cocotb.start_soon(self._run())

    async def _run(self):
        while True:
            await FallingEdge(self.clk)
            ready = 1 if self.accepting else 0
            self.ready.value = ready
            if ready and int(self.valid.value):
                # The transfer happens on the next rising edge.
                self.received.append(self.data.value.to_unsigned())

    def hold(self):
        """Keeps ready low: the producer must hold its byte."""
        self.accepting = False

    def release(self):
        """Accepts bytes again."""
        self.accepting = True

    async def wait_received(self, count, timeout_cycles=10_000):
        for _ in range(timeout_cycles):
            if len(self.received) >= count:
                return
            await FallingEdge(self.clk)
        raise TimeoutError(
            f"expected {count} bytes after {timeout_cycles} cycles, "
            f"received {bytes(self.received)!r}"
        )

    def take_received(self):
        data = bytes(self.received)
        self.received.clear()
        return data

    async def read_line(self, timeout_cycles=10_000):
        """Returns the next line received, without the final '\\n'."""
        for _ in range(timeout_cycles):
            end = self.received.find(b"\n")
            if end >= 0:
                line = bytes(self.received[:end])
                del self.received[: end + 1]
                return line.decode("ascii")
            await FallingEdge(self.clk)
        raise TimeoutError(
            f"no complete line after {timeout_cycles} cycles, "
            f"received {bytes(self.received)!r}"
        )
