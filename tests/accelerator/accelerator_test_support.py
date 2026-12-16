from cocotb.triggers import Timer


INT32_MIN = -(1 << 31)
INT32_MAX = (1 << 31) - 1
MAX_TERMS = 4096


def reference_result(terms, activation_zero=0, weight_zero=0, bias=0):
    total = bias + sum((activation - activation_zero) * (weight - weight_zero) for activation, weight in terms)
    return max(INT32_MIN, min(INT32_MAX, total))


def read(signal):
    return int(signal.value)


async def settle():
    await Timer(1, unit="ns")


async def cycle(dut):
    dut.clk.value = 0
    await Timer(4, unit="ns")
    dut.clk.value = 1
    await Timer(5, unit="ns")
