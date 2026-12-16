# Quantized accelerator

The standalone DE1-SoC processor can use a streaming dot-product accelerator for a convolution output or a dense-layer neuron. It computes `bias + sum((activation - activation_zero) * (weight - weight_zero))` for up to 4096 terms. Activations and their zero point are unsigned 8-bit values. Weights and their zero point are signed 8-bit values. The MAC accumulates at full precision and clamps the final result to signed 32-bit range.

A caller supplies the sampled image or feature cells and model coefficients in matching order. Layer sequencing, padding, pooling, requantization, and class selection are software responsibilities. The tests use known coefficients to verify the arithmetic and CPU connection. A trained classifier also needs its trained weights and layer schedule.

## CPU register interface

[`Minilab0.qpf`](../../RISC_V%20Processor%20On%20FPGA/Minilab0.qpf) enables the accelerator at `0x40000000`. Register offsets below are relative to that address. Use aligned 32-bit loads and stores. Invalid requests signal the processor’s existing `err` output without changing accelerator state. The CPU can continue executing while the accelerator is busy.

| Offset | Register | Access and value |
| --- | --- | --- |
| `0x00` | Command | Write `1` to start or `2` to acknowledge a result. |
| `0x04` | Status | Read bit 0 for busy, bit 1 for term ready, bit 2 for result valid, and bit 3 for start ready. |
| `0x08` | Term count | Read or write the count in bits 15–0. Start accepts counts from 1 to 4096. |
| `0x0c` | Zero points | Read or write the activation zero point in bits 7–0 and the signed weight zero point in bits 15–8. |
| `0x10` | Bias | Read or write a signed 32-bit value. |
| `0x14` | Term | Write the activation in bits 7–0 and the signed weight in bits 15–8. |
| `0x18` | Result | Read the signed 32-bit result while status bit 2 is set. Reads leave the result available until acknowledgment. |

1. Wait for start ready, then set the count, zero points, and bias. Write zero in reserved upper bits.
2. Write the start command. When term ready is set, submit the requested number of activation and weight pairs.
3. Poll for a valid result, read it, and acknowledge it before starting another calculation.

Reset clears configuration, partial work, and pending results. Configuration writes are accepted in the start-ready state. Standalone CPU configurations can leave the peripheral disabled.

## Run cocotb tests

From the repository root, install the test dependency in a virtual environment and use Icarus Verilog or Verilator.

```sh
python -m pip install -r tests/requirements.txt
python tests/run.py --sim icarus
python tests/run.py --sim verilator
```

The suites compare calculations with a Python reference, check request and result flow control, exercise invalid register accesses, and run an RV32I ROM through the Minilab0 board wrapper. The ROM writes three terms, reads `55`, copies it through local RAM, acknowledges the result, and verifies that an unmapped register access raises a fault.
