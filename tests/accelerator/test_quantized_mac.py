import random

import cocotb

from accelerator_test_support import INT32_MAX, INT32_MIN, MAX_TERMS, cycle, read, reference_result, settle


def check_state(dut, expected):
    state = (read(dut.start_ready), read(dut.term_ready), read(dut.result_valid), read(dut.busy))
    assert state == expected, f"(start_ready, term_ready, result_valid, busy) = {state}, expected {expected}"


async def reset(dut):
    dut.clk.value = 0
    dut.rst.value = 1
    dut.start_valid.value = 0
    dut.term_count.value = 0
    dut.input_zero_point.value = 0
    dut.weight_zero_point.value = 0
    dut.bias.value = 0
    dut.term_valid.value = 0
    dut.activation.value = 0
    dut.weight.value = 0
    dut.result_ready.value = 0
    await cycle(dut)
    dut.rst.value = 0
    await settle()
    check_state(dut, (1, 0, 0, 0))
    assert read(dut.start_error) == 0


async def start(dut, count, activation_zero, weight_zero, bias):
    dut.term_count.value = count
    dut.input_zero_point.value = activation_zero
    dut.weight_zero_point.value = weight_zero & 0xFF
    dut.bias.value = bias & 0xFFFFFFFF
    dut.start_valid.value = 1
    await settle()
    assert read(dut.start_ready) == 1
    assert read(dut.start_error) == 0
    await cycle(dut)
    dut.start_valid.value = 0
    check_state(dut, (0, 1, 0, 1))


async def submit(dut, activation, weight):
    assert read(dut.term_ready) == 1
    dut.activation.value = activation
    dut.weight.value = weight & 0xFF
    dut.term_valid.value = 1
    await cycle(dut)
    dut.term_valid.value = 0


async def take_result(dut, expected):
    check_state(dut, (0, 0, 1, 0))
    assert dut.result.value.to_signed() == expected
    dut.result_ready.value = 1
    await cycle(dut)
    dut.result_ready.value = 0
    check_state(dut, (1, 0, 0, 0))


async def evaluate(dut, terms, activation_zero=0, weight_zero=0, bias=0):
    await start(dut, len(terms), activation_zero, weight_zero, bias)
    for activation, weight in terms:
        await submit(dut, activation, weight)
    await take_result(dut, reference_result(terms, activation_zero, weight_zero, bias))


@cocotb.test()
async def seeded_dot_products_and_maximum_supported_length(dut):
    await reset(dut)
    await evaluate(dut, [(0, 127)], activation_zero=255, weight_zero=-128, bias=77)
    await evaluate(dut, [(255, -128)], activation_zero=0, weight_zero=127, bias=-123)
    rng = random.Random(0x251B)
    for count in (1, 2, 9, 33, 129, MAX_TERMS):
        terms = [(rng.randrange(256), rng.randrange(-128, 128)) for _ in range(count)]
        await evaluate(dut, terms, rng.randrange(256), rng.randrange(-128, 128), rng.randrange(-100000, 100001))


@cocotb.test()
async def clamps_only_the_final_sum(dut):
    await reset(dut)
    await evaluate(dut, [(255, 127)] * 3, weight_zero=-128, bias=INT32_MAX - 1)
    await evaluate(dut, [(255, -128)] * 3, weight_zero=127, bias=INT32_MIN + 1)
    await evaluate(dut, [(255, 127), (255, -127)], bias=INT32_MAX - 5)
    await evaluate(dut, [(255, -127), (255, 127)], bias=INT32_MIN + 5)
    await evaluate(dut, [(40, -90)], activation_zero=40, bias=INT32_MAX)
    await evaluate(dut, [(40, -90)], weight_zero=-90, bias=INT32_MIN)


@cocotb.test()
async def handshake_bubbles_and_output_backpressure(dut):
    await reset(dut)

    # Traffic on the wrong channel cannot change the idle state.
    dut.term_valid.value = 1
    dut.activation.value = 255
    dut.weight.value = 127
    await cycle(dut)
    dut.term_valid.value = 0
    check_state(dut, (1, 0, 0, 0))

    terms = [(41, 5), (255, -128), (0, 127)]
    await start(dut, len(terms), 42, -30, -1660)

    # Later start parameters are ignored while the operation is active.
    dut.start_valid.value = 1
    dut.term_count.value = 1
    dut.input_zero_point.value = 0
    dut.weight_zero_point.value = 0
    dut.bias.value = 123
    dut.activation.value = 180
    dut.weight.value = 86
    await cycle(dut)
    dut.start_valid.value = 0
    check_state(dut, (0, 1, 0, 1))

    for index, (activation, weight) in enumerate(terms):
        await submit(dut, activation, weight)
        if index < len(terms) - 1:
            await cycle(dut)
            check_state(dut, (0, 1, 0, 1))

    expected = reference_result(terms, 42, -30, -1660)
    dut.term_valid.value = 1
    dut.start_valid.value = 1
    for _ in range(5):
        await cycle(dut)
        check_state(dut, (0, 0, 1, 0))
        assert dut.result.value.to_signed() == expected
        assert read(dut.start_error) == 0
    dut.start_valid.value = 0
    dut.term_valid.value = 0
    await take_result(dut, expected)


@cocotb.test()
async def invalid_lengths_and_reset_cancel_work(dut):
    await reset(dut)
    for count in (0, MAX_TERMS + 1, 65535):
        dut.start_valid.value = 1
        dut.term_count.value = count
        await settle()
        assert read(dut.start_error) == 1, f"missing start_error for term count {count}"
        await cycle(dut)
        check_state(dut, (1, 0, 0, 0))
        dut.start_valid.value = 0
        await settle()
        assert read(dut.start_error) == 0

    await start(dut, 2, 128, -64, INT32_MIN)
    await submit(dut, 255, 127)
    check_state(dut, (0, 1, 0, 1))
    await reset(dut)

    await start(dut, 1, 0, 0, 20)
    await submit(dut, 3, 5)
    check_state(dut, (0, 0, 1, 0))
    await reset(dut)
    await evaluate(dut, [(9, -3)], activation_zero=1, weight_zero=5, bias=7)
