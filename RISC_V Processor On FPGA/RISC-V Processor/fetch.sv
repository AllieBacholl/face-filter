module fetch #(parameter INSTR_HEX = "fpga2.hex") (
    input clk, rst, EXT_in, interrupt_en,
    input [31:0] interrupt_handling_addr,
    input [31:0] branch_jump_addr, alu_result_EXE, // pc from id stage
    input pc_next_sel, pcJalSrc_EXE,
    input stall, 
    input jalr_en,
    output [31:0] pcPlus4, pc, // pc is current_pc
    output [31:0] instr,
    output err
);

    wire [31:0] pc_back, pc_next;
    reg [31:0] pc_reg;
    
    assign err = (pc_reg[1:0] != 2'b00) || (pc_reg >= 32'd1024);
    assign pc_back = pc_next_sel ?
                     (jalr_en ? (alu_result_EXE & 32'hfffffffe) : branch_jump_addr) :
                     pcPlus4;
    assign pc_next = interrupt_en ? interrupt_handling_addr : pc_back;

    // PC register with reset and stall capability
    always @(posedge clk or posedge rst) begin
        if (rst) 
            pc_reg <= 32'h0; // Reset to initial value of 0
        else if (!stall)
            pc_reg <= pc_next; // Update PC when not stalled
    end
    
    // Assign pc output from pc_reg
    assign pc = pc_reg;
    
    // Calculate PC+4
    assign pcPlus4 = pc + 4;
    
    instr_mem #(.INSTR_HEX(INSTR_HEX)) IM(
        .clk(clk), .addr(pc), .rd_en(1'b1), .instr(instr)
    );
endmodule
