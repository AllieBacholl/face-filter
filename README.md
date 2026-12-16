# Traffic Sign Detector

Traffic Signs Detector

## Traffic-sign recognition

The [C recognizer](tools/traffic-sign/) identifies signs from still images and RGB332 camera captures using the repository’s labeled reference images.

## RISC-V processor

The [standalone DE1-SoC processor project](RISC_V%20Processor%20On%20FPGA/) contains the RV32I pipeline, Quartus project, and simulation instructions.

## AI accelerator

The [quantized accelerator](Convolution%20FPGA/Accelerator/) includes the processor’s memory-mapped interface and cocotb tests for arithmetic, register access, and end-to-end execution.
