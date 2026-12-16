module accelerator_cpu_tb (
    input  wire       clock,
    input  wire       key_n,
    output wire [9:0] leds,
    output wire [20:0] low_display,
    output wire [31:0] x1, x2, x3, x4
);
    Minilab0 #(.INSTR_HEX("accelerator_cpu.hex")) board (
        .CLOCK_50(clock),
        .KEY(key_n),
        .LEDR(leds),
        .HEX0(low_display[6:0]),
        .HEX1(low_display[13:7]),
        .HEX2(low_display[20:14]),
        .HEX3(), .HEX4(), .HEX5()
    );

    assign x1 = board.accelerator_output[1];
    assign x2 = board.accelerator_output[2];
    assign x3 = board.accelerator_output[3];
    assign x4 = board.accelerator_output[4];
endmodule
