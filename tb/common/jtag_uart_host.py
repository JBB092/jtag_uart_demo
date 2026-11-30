"""PC side of the JTAG UART simulation stub.

JtagUartHost drives the host ports of jtag_uart_sim_stub. In simulation it
plays the role that juart-terminal plays on the real board: it sends
characters to the FPGA and collects the characters the FPGA sends back.

Timing: the host drives and samples its ports on the falling edge of the
clock. The stub registers on the rising edge, so every value the host
reads is stable.
"""

import cocotb
from cocotb.triggers import FallingEdge


def _to_bytes(data):
    if isinstance(data, str):
        return data.encode("ascii")
    return bytes(data)


class JtagUartHost:
    """Sends and receives characters through the stub's host ports.

    Args:
        clk: clock of the stub.
        stub: handle to the jtag_uart_sim_stub instance.
    """

    def __init__(self, clk, stub):
        self.clk = clk
        self.stub = stub
        self.received = bytearray()
        self.paused = False

        self.stub.host_rx_valid.value = 0
        self.stub.host_rx_data.value = 0
        self.stub.host_tx_ready.value = 0

        self._receiver = cocotb.start_soon(self._receive())

    async def _receive(self):
        """Collects every character the FPGA writes, unless paused."""
        while True:
            await FallingEdge(self.clk)
            ready = 0 if self.paused else 1
            self.stub.host_tx_ready.value = ready
            if ready and int(self.stub.host_tx_valid.value):
                # The transfer happens on the next rising edge.
                self.received.append(self.stub.host_tx_data.value.to_unsigned())

    def pause(self):
        """Stops reading the write FIFO (it fills up, WSPACE goes to 0)."""
        self.paused = True

    def resume(self):
        """Reads the write FIFO again."""
        self.paused = False

    async def send(self, data):
        """Sends a string or bytes to the FPGA, one character per transfer."""
        for byte in _to_bytes(data):
            await FallingEdge(self.clk)
            self.stub.host_rx_valid.value = 1
            self.stub.host_rx_data.value = byte
            while int(self.stub.host_rx_ready.value) == 0:
                await FallingEdge(self.clk)
            # The transfer happens on the next rising edge.
        await FallingEdge(self.clk)
        self.stub.host_rx_valid.value = 0

    async def wait_received(self, count, timeout_cycles=10_000):
        """Waits until at least count characters have been received."""
        for _ in range(timeout_cycles):
            if len(self.received) >= count:
                return
            await FallingEdge(self.clk)
        raise TimeoutError(
            f"expected {count} characters after {timeout_cycles} cycles, "
            f"received {bytes(self.received)!r}"
        )

    def take_received(self):
        """Returns and clears everything received so far."""
        data = bytes(self.received)
        self.received.clear()
        return data

    async def read_line(self, timeout_cycles=10_000):
        """Returns the next line sent by the FPGA, without the final '\\n'."""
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

    async def transact(self, command, timeout_cycles=10_000):
        """Sends one command line and returns the response line."""
        await self.send(command + "\n")
        return await self.read_line(timeout_cycles)
