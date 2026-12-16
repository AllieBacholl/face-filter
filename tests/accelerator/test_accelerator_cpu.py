import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, ReadOnly, RisingEdge


async def run_rom(dut):
    await ClockCycles(dut.clock, 4)
    await FallingEdge(dut.clock)
    dut.key_n.value = 1
    for _ in range(160):
        await RisingEdge(dut.clock)
        await ReadOnly()
        if int(dut.leds.value) & 4:
            break
    else:
        assert False, "the CPU did not finish the MMIO test and raise the expected fault"

    expected_dot_product = -7 + sum((a - 2) * w for a, w in [(10, 3), (1, -2), (20, 2)])
    assert int(dut.x1.value) == expected_dot_product, "first read of ACCELERATOR_RESULT"
    assert int(dut.x2.value) == expected_dot_product, "second read of the unacknowledged result"
    assert int(dut.x3.value) == expected_dot_product, "local RAM remains independently accessible"
    assert int(dut.x4.value) == 8, "ACK restores the start-ready state"
    displayed_error = (0b0000110 << 14) | (0b0101111 << 7) | 0b0101111
    assert int(dut.low_display.value) == displayed_error


@cocotb.test()
async def processor_can_program_and_read_the_accelerator(dut):
    dut.key_n.value = 0
    cocotb.start_soon(Clock(dut.clock, 20, unit="ns").start())
    await run_rom(dut)

    await FallingEdge(dut.clock)
    dut.key_n.value = 0
    await run_rom(dut)
