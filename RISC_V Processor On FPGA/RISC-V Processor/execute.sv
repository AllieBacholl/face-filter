module execute (
    input rst,
    input EXT,
    // control signals input
    input [31:0] pcPlus4_in, pc_in,
    input [31:0] instr_in,
    input jump_EXE, branch_EXE,
    input [1:0] alu_src_sel_B_EXE,
    input [2:0] imm_ctrl_EXE,
    input [4:0] aluOp,


    // data signals input
    input [4:0] rs1_EXE, rs2_EXE, rd_EXE,
    input [31:0] rs1_data_EXE, rs2_data_EXE, // rs2_data = write_data_MEM
    input [31:0] imm_res_EXE,

    // Forwarding
    input [1:0] forwarding_a, forwarding_b,
    input [31:0] rs1_data_MEM,
    input [31:0] rs2_data_MEM,
    input [31:0] rs1_data_WB,
    input [31:0] rs2_data_WB,

    // control signals outputs
    output EXT_out,
    output pc_next_sel,

    // data signals outputs
    output [31:0]  branch_jump_addr,
    output [31:0]  alu_result_EXE ,   // Result of computation
    output [31:0] write_data_EXE
);


wire [31:0] rs1_forwarded = (forwarding_a == 2'b00) ? rs1_data_EXE :
                            (forwarding_a == 2'b01) ? rs1_data_WB : rs1_data_MEM;
wire [31:0] rs2_forwarded = (forwarding_b == 2'b00) ? rs2_data_EXE :
                            (forwarding_b == 2'b01) ? rs2_data_WB : rs2_data_MEM;
wire [31:0] operand_a = (instr_in[6:0] == 7'b0010111) ? pc_in : rs1_forwarded;
wire [31:0] operand_b = (alu_src_sel_B_EXE == 2'b00) ? rs2_forwarded : imm_res_EXE;
logic branch_taken;

assign branch_jump_addr = pc_in + imm_res_EXE;
assign write_data_EXE = rs2_forwarded;
assign EXT_out = EXT;

alu alu(.InA(operand_a), .InB(operand_b), .Oper(aluOp),
    .Out(alu_result_EXE), .zf(), .sf(), .funct3(instr_in[14:12]));

always_comb begin
    case (instr_in[14:12])
        3'b000: branch_taken = rs1_forwarded == rs2_forwarded;
        3'b001: branch_taken = rs1_forwarded != rs2_forwarded;
        3'b100: branch_taken = $signed(rs1_forwarded) < $signed(rs2_forwarded);
        3'b101: branch_taken = $signed(rs1_forwarded) >= $signed(rs2_forwarded);
        3'b110: branch_taken = rs1_forwarded < rs2_forwarded;
        3'b111: branch_taken = rs1_forwarded >= rs2_forwarded;
        default: branch_taken = 1'b0;
    endcase
end

assign pc_next_sel = jump_EXE || (branch_EXE && branch_taken);

endmodule
