`default_nettype none

module Minilab0 #(
    parameter INSTR_HEX = "RISC-V Processor/fpga2.hex"
) (
    input  wire       CLOCK_50,
    input  wire [0:0] KEY,
    output reg  [9:0] LEDR,
    output reg  [6:0] HEX0,
    output reg  [6:0] HEX1,
    output reg  [6:0] HEX2,
    output reg  [6:0] HEX3,
    output reg  [6:0] HEX4,
    output reg  [6:0] HEX5
);
    localparam [6:0] BLANK = 7'b1111111;
    localparam [6:0] LETTER_R = 7'b0101111;

    reg [1:0] reset_sync = 2'b11;
    reg       error_seen;
    wire      reset = reset_sync[1];
    wire      cpu_error;
    wire [31:0] accelerator_input [0:7];
    wire [31:0] accelerator_output [0:7];
    wire [31:0] result = accelerator_output[1];

    // KEY[0] asserts reset directly; the two flip-flops release it on CLOCK_50.
    always @(posedge CLOCK_50 or negedge KEY[0]) begin
        if (!KEY[0])
            reset_sync <= 2'b11;
        else
            reset_sync <= {reset_sync[0], 1'b0};
    end

    genvar index;
    generate
        for (index = 0; index < 8; index = index + 1) begin : idle_inputs
            // Accelerator input 7 signals the CPU to proceed.
            assign accelerator_input[index] = (index == 7) ? 32'd1 : 32'd0;
        end
    endgenerate

    proc #(.INSTR_HEX(INSTR_HEX), .ENABLE_ACCELERATOR(1'b1)) cpu (
        .clk(CLOCK_50),
        .rst(reset),
        .EXT(1'b0),
        .register_accelerator_in(accelerator_input),
        .register_accelerator_out(accelerator_output),
        .err(cpu_error)
    );

    always @(posedge CLOCK_50) begin
        if (reset)
            error_seen <= 1'b0;
        else if (cpu_error)
            error_seen <= 1'b1;
    end

    function [6:0] hex_digit;
        input [3:0] digit;
        begin
            case (digit)
                4'h0: hex_digit = 7'b1000000;
                4'h1: hex_digit = 7'b1111001;
                4'h2: hex_digit = 7'b0100100;
                4'h3: hex_digit = 7'b0110000;
                4'h4: hex_digit = 7'b0011001;
                4'h5: hex_digit = 7'b0010010;
                4'h6: hex_digit = 7'b0000010;
                4'h7: hex_digit = 7'b1111000;
                4'h8: hex_digit = 7'b0000000;
                4'h9: hex_digit = 7'b0010000;
                4'ha: hex_digit = 7'b0001000;
                4'hb: hex_digit = 7'b0000011;
                4'hc: hex_digit = 7'b1000110;
                4'hd: hex_digit = 7'b0100001;
                4'he: hex_digit = 7'b0000110;
                4'hf: hex_digit = 7'b0001110;
                default: hex_digit = BLANK;
            endcase
        end
    endfunction

    wire [41:0] result_display = {
        hex_digit(result[23:20]), hex_digit(result[19:16]), hex_digit(result[15:12]),
        hex_digit(result[11:8]), hex_digit(result[7:4]), hex_digit(result[3:0])
    };

    always_comb begin
        LEDR = 10'd0;
        {HEX5, HEX4, HEX3, HEX2, HEX1, HEX0} = {6{BLANK}};
        if (!reset) begin
            if (error_seen) begin
                LEDR[2] = 1'b1;
                {HEX2, HEX1, HEX0} = {hex_digit(4'he), LETTER_R, LETTER_R};
            end else if (result == 32'd0) begin
                LEDR[0] = 1'b1;
            end else begin
                LEDR[1] = 1'b1;
                {HEX5, HEX4, HEX3, HEX2, HEX1, HEX0} = result_display;
            end
        end
    end
endmodule

`default_nettype wire
