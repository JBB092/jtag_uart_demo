"""cocotb tests for the display decoders taken from the vJTAG demo.

DUT: display_tb_top (bin2bcd_decoder_double_dabble + bcd2seven_seg_decoder).
"""

import cocotb
from cocotb.triggers import Timer

# Segment patterns from bcd2seven_seg_pkg.
# Active low, bit 6 = segment g ... bit 0 = segment a.
SEVEN_SEG = {
    0: 0b1000000,
    1: 0b1111001,
    2: 0b0100100,
    3: 0b0110000,
    4: 0b0011001,
    5: 0b0010010,
    6: 0b0000010,
    7: 0b1111000,
    8: 0b0000000,
    9: 0b0010000,
}
SEVEN_SEG_ERROR = 0b0000110  # shows "E"

NUM_DIGITS = 4
BITS_PER_DIGIT = 4
HEX_OUTPUTS = ("hex0", "hex1", "hex2", "hex3")


def decimal_digits(value):
    """Lower NUM_DIGITS decimal digits of value, least significant first."""
    return [(value // 10**i) % 10 for i in range(NUM_DIGITS)]


def bcd_word(value):
    """Packed BCD word expected on bcd_out for value."""
    word = 0
    for i, digit in enumerate(decimal_digits(value)):
        word |= digit << (BITS_PER_DIGIT * i)
    return word


async def settle():
    """The decoders are combinational: wait a short time for outputs."""
    await Timer(1, unit="ns")


@cocotb.test()
async def test_bcd2seven_all_codes(dut):
    """Codes 0-9 show their digit; codes 10-15 show the error pattern."""
    for code in range(16):
        dut.bcd_in.value = code
        await settle()
        expected = SEVEN_SEG.get(code, SEVEN_SEG_ERROR)
        got = dut.seg_out.value.to_unsigned()
        assert got == expected, (
            f"bcd_in={code}: seg_out={got:07b}, expected {expected:07b}"
        )


@cocotb.test()
async def test_bin2bcd_full_range(dut):
    """bin2bcd converts every value from 0 to 9999."""
    for value in range(10000):
        dut.bin_in.value = value
        await settle()
        expected = bcd_word(value)
        got = dut.bcd_out.value.to_unsigned()
        assert got == expected, (
            f"bin_in={value}: bcd_out=0x{got:04X}, expected 0x{expected:04X}"
        )


@cocotb.test()
async def test_bin2bcd_above_9999(dut):
    """With four digits, values above 9999 keep their last four digits."""
    for value in (10000, 12345, 54321, 65535):
        dut.bin_in.value = value
        await settle()
        expected = bcd_word(value)
        got = dut.bcd_out.value.to_unsigned()
        assert got == expected, (
            f"bin_in={value}: bcd_out=0x{got:04X}, expected 0x{expected:04X}"
        )


@cocotb.test()
async def test_display_chain(dut):
    """bin_in reaches HEX3-HEX0 through bin2bcd and bcd2seven."""
    for value in (0, 7, 42, 1234, 9999):
        dut.bin_in.value = value
        await settle()
        for digit, name in zip(decimal_digits(value), HEX_OUTPUTS):
            got = getattr(dut, name).value.to_unsigned()
            expected = SEVEN_SEG[digit]
            assert got == expected, (
                f"bin_in={value}: {name}={got:07b}, "
                f"expected {expected:07b} (digit {digit})"
            )
