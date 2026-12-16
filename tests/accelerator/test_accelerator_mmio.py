import cocotb

from accelerator_test_support import INT32_MAX, INT32_MIN, MAX_TERMS, cycle, read, reference_result, settle


COMMAND = 0x00
STATUS = 0x04
COUNT = 0x08
ZERO_POINTS = 0x0C
BIAS = 0x10
TERM = 0x14
RESULT = 0x18

START = 1
ACK = 2
WORD = 2

BUSY = 1 << 0
TERM_READY = 1 << 1
RESULT_VALID = 1 << 2
START_READY = 1 << 3


def pair(activation, weight):
    return ((weight & 0xFF) << 8) | activation


class Mmio:
    def __init__(self, dut):
        self.dut = dut

    async def reset(self):
        dut = self.dut
        dut.clk.value = 0
        dut.rst.value = 1
        dut.request_valid.value = 0
        dut.request_write.value = 0
        dut.request_offset.value = 0
        dut.request_size.value = 0
        dut.request_wdata.value = 0
        await cycle(dut)
        dut.rst.value = 0
        assert await self.load(STATUS) == START_READY

    async def access(self, offset, write, data, size, expect_error):
        dut = self.dut
        dut.request_valid.value = 1
        dut.request_write.value = write
        dut.request_offset.value = offset
        dut.request_size.value = size
        dut.request_wdata.value = data & 0xFFFFFFFF
        await settle()
        got_error = bool(read(dut.request_error))
        operation = "write" if write else "read"
        assert got_error == expect_error, f"{operation} 0x{offset:02x} size {size}: error={got_error}"
        data = read(dut.read_data)
        await cycle(dut)
        dut.request_valid.value = 0
        return data

    async def load(self, offset, *, size=WORD, error=False):
        return await self.access(offset, False, 0, size, error)

    async def store(self, offset, data, *, size=WORD, error=False):
        await self.access(offset, True, data, size, error)

    async def configure(self, count, activation_zero, weight_zero, bias):
        await self.store(COUNT, count)
        await self.store(ZERO_POINTS, pair(activation_zero, weight_zero))
        await self.store(BIAS, bias)

    async def check_config(self, count, activation_zero, weight_zero, bias):
        assert await self.load(COUNT) == count
        assert await self.load(ZERO_POINTS) == pair(activation_zero, weight_zero)
        assert await self.load(BIAS) == bias & 0xFFFFFFFF

    async def evaluate(self, terms, activation_zero=0, weight_zero=0, bias=0):
        await self.configure(len(terms), activation_zero, weight_zero, bias)
        await self.store(COMMAND, START)
        assert await self.load(STATUS) == BUSY | TERM_READY
        for activation, weight in terms:
            await self.store(TERM, pair(activation, weight))
        assert await self.load(STATUS) == RESULT_VALID
        assert await self.load(RESULT) == reference_result(terms, activation_zero, weight_zero, bias) & 0xFFFFFFFF
        await self.store(COMMAND, ACK)
        assert await self.load(STATUS) == START_READY


@cocotb.test()
async def signed_results_and_back_to_back_operations(dut):
    bus = Mmio(dut)
    await bus.reset()
    await bus.check_config(0, 0, 0, 0)
    await bus.evaluate([(255, -128), (0, 127), (110, -71), (87, 9)], 127, -45, -1299)
    await bus.evaluate([(255, 127)] * 3, weight_zero=-128, bias=INT32_MAX - 1)
    await bus.evaluate([(255, -128)] * 3, weight_zero=127, bias=INT32_MIN + 1)
    await bus.evaluate([(3, -3), (7, -3)], 5, -1, -91)


@cocotb.test()
async def rejects_invalid_addresses_sizes_lengths_and_commands(dut):
    bus = Mmio(dut)
    await bus.reset()
    await bus.configure(5, 19, -77, 2140)

    for offset in (0x01, 0x05, 0x09, 0x1C, 0x20, 0x3C):
        await bus.load(offset, error=True)
        await bus.store(offset, 0x200, error=True)
    for offset in (COMMAND, TERM, RESULT):
        await bus.load(offset, error=True)
    for offset in (STATUS, RESULT, TERM):
        await bus.store(offset, 1, error=True)
    for size in (0, 1, 3):
        await bus.load(COUNT, size=size, error=True)
        await bus.store(COUNT, 1, size=size, error=True)
    for command in (0, ACK, 3, 0x10001, 0xFFFFFFFF):
        await bus.store(COMMAND, command, error=True)
    for offset in (COUNT, ZERO_POINTS):
        await bus.store(offset, 0x10000, error=True)
    await bus.check_config(5, 19, -77, 2140)
    assert await bus.load(STATUS) == START_READY

    # The stored count field is 16 bits. START rejects values outside 1..MAX_TERMS.
    for count in (0, MAX_TERMS + 1, 0xFFFF):
        await bus.store(COUNT, count)
        await bus.store(COMMAND, START, error=True)
        assert await bus.load(STATUS) == START_READY
        assert await bus.load(COUNT) == count

    dut.request_valid.value = 0
    dut.request_write.value = 1
    dut.request_offset.value = COUNT
    dut.request_size.value = WORD
    dut.request_wdata.value = 77
    await settle()
    assert read(dut.request_error) == 0
    await cycle(dut)
    assert await bus.load(COUNT) == 0xFFFF
    await bus.evaluate([(12, -17)], 32, -9, 300)


@cocotb.test()
async def rejected_writes_leave_active_and_pending_operations_intact(dut):
    bus = Mmio(dut)
    await bus.reset()
    terms = [(31, -128), (17, 127)]
    activation_zero, weight_zero, bias = 17, -45, -339
    await bus.configure(len(terms), activation_zero, weight_zero, bias)
    await bus.store(COMMAND, START)
    assert await bus.load(STATUS) == BUSY | TERM_READY

    await bus.store(COMMAND, START, error=True)
    await bus.store(COMMAND, ACK, error=True)
    await bus.store(TERM, 0x1FFFF, error=True)
    await bus.store(TERM, 0xA123, size=1, error=True)
    await bus.store(TERM + 1, 0xA123, error=True)
    for offset in (COUNT, ZERO_POINTS, BIAS):
        await bus.store(offset, 0x45, error=True)
    await bus.check_config(len(terms), activation_zero, weight_zero, bias)
    await bus.load(RESULT, error=True)

    await bus.store(TERM, pair(*terms[0]))
    assert await bus.load(STATUS) == BUSY | TERM_READY
    await bus.store(TERM, pair(*terms[1]))
    assert await bus.load(STATUS) == RESULT_VALID

    expected = reference_result(terms, activation_zero, weight_zero, bias) & 0xFFFFFFFF
    assert await bus.load(RESULT) == expected
    await bus.store(COMMAND, START, error=True)
    await bus.store(COMMAND, 0x00010002, error=True)
    await bus.store(COMMAND, ACK, size=1, error=True)
    await bus.store(TERM, pair(67, -7), error=True)
    await bus.store(RESULT, 0, error=True)
    for offset in (COUNT, ZERO_POINTS, BIAS):
        await bus.store(offset, 0x89, error=True)
    await bus.check_config(len(terms), activation_zero, weight_zero, bias)
    assert await bus.load(RESULT) == expected
    assert await bus.load(STATUS) == RESULT_VALID
    await bus.store(COMMAND, ACK)
    assert await bus.load(STATUS) == START_READY
    await bus.load(RESULT, error=True)
    await bus.store(COMMAND, ACK, error=True)


@cocotb.test()
async def reset_clears_configuration_partial_work_and_unread_results(dut):
    bus = Mmio(dut)
    await bus.reset()
    await bus.configure(3, 128, -128, 2147)
    await bus.store(COMMAND, START)
    await bus.store(TERM, pair(255, 127))
    await bus.reset()
    await bus.check_config(0, 0, 0, 0)
    await bus.store(TERM, pair(20, 7), error=True)

    await bus.configure(1, 7, 6, -71)
    await bus.store(COMMAND, START)
    await bus.store(TERM, pair(9, 5))
    assert await bus.load(STATUS) == RESULT_VALID
    await bus.reset()
    await bus.load(RESULT, error=True)
    await bus.check_config(0, 0, 0, 0)
    await bus.evaluate([(31, -17)], 11, -8, -23)
