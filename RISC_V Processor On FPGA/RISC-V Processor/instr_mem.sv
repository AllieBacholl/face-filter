module instr_mem #(parameter INSTR_HEX = "fpga2.hex") (
    input clk,
    input [31:0] addr,
    input rd_en,
    output reg [31:0] instr
);
    // Image addresses are byte PCs, e.g. @0000, @0004, and @0008.
    localparam integer ROM_DEPTH = 1024;
    reg [31:0] instr_mem [0:ROM_DEPTH-1];

    always @(negedge clk) begin
        if (rd_en)
            instr <= (addr < ROM_DEPTH && addr[1:0] == 2'b00) ?
                     instr_mem[addr[9:0]] : 32'd0;
    end

    initial begin
        for (integer address = 0; address < ROM_DEPTH; address = address + 1)
            instr_mem[address] = 32'd0;
        if (INSTR_HEX != "")
            $readmemh(INSTR_HEX, instr_mem);
    end
endmodule
