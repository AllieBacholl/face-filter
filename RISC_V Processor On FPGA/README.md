# DE1-SoC RISC-V processor

Open [`Minilab0.qpf`](Minilab0.qpf) in Quartus Prime with Cyclone V device support. Compile from this directory with `quartus_sh --flow compile Minilab0`. After programming `output_files/Minilab0.sof`, press KEY0 to reset. The six seven-segment displays show the low 24 bits of register `x1` when it holds a nonzero result. The board displays `Err` if the core reports a fault.

The board project loads [`RISC-V Processor/fpga2.hex`](RISC-V%20Processor/fpga2.hex). Its `@` records are byte addresses, so consecutive 32-bit instructions start at `@0000`, `@0004`, `@0008`, and so on. The standalone board project runs a bring-up ROM. The C traffic-sign tool has its own [host build and usage instructions](../tools/traffic-sign/).

The board also maps the quantized accelerator at `0x40000000`. The [register map and cocotb instructions](../Convolution%20FPGA/Accelerator/) describe how to run and verify accelerator transactions from the CPU.

## Pipeline regression

From this directory, use Icarus Verilog to exercise the processor’s arithmetic, control flow, forwarding, data accesses, pause input, and fault reporting.

```sh
iverilog -g2012 -s proc_hier_bench -o /tmp/face-filter-rv32i 'RISC-V Processor/'*.sv
vvp /tmp/face-filter-rv32i
```
