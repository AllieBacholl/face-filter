module interrupt_handler(
    input clk, rst,
    input external,
    output [31:0] interrupt_handling_addr,
    output interrupt_ctrl
);
    // This standalone RV32I core does not implement privileged interrupt CSRs.
    assign interrupt_handling_addr = 32'd0;
    assign interrupt_ctrl = 1'b0;
endmodule