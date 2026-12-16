module hazard_detection (
    input interrupt_ctrl, pc_next_sel,
    input use_rs1_ID, use_rs2_ID, mem_read_EXE, mem_read_MEM,
    input reg_write_MEM, reg_write_WB,
    input [4:0] rs1_ID, rs2_ID, rs1_EXE, rs2_EXE, rd_EXE, rd_MEM, rd_WB,
    output logic flush_IF_ID, flush_ID_EXE, stall_IF, stall_IF_ID,
    output logic interrupt_en,
    output logic [1:0] forwarding_A, forwarding_B
);
    wire load_use_hazard = mem_read_EXE && rd_EXE != 5'd0 &&
                           ((use_rs1_ID && rd_EXE == rs1_ID) ||
                            (use_rs2_ID && rd_EXE == rs2_ID));
    wire forward_MEM = reg_write_MEM && !mem_read_MEM && rd_MEM != 5'd0;
    wire forward_WB = reg_write_WB && rd_WB != 5'd0;

    assign forwarding_A = (forward_MEM && rd_MEM == rs1_EXE) ? 2'b10 :
                          (forward_WB && rd_WB == rs1_EXE) ? 2'b01 : 2'b00;
    assign forwarding_B = (forward_MEM && rd_MEM == rs2_EXE) ? 2'b10 :
                          (forward_WB && rd_WB == rs2_EXE) ? 2'b01 : 2'b00;

    // Hold fetch and decode for one cycle while the load progresses into MEM.
    assign stall_IF = load_use_hazard && !pc_next_sel;
    assign stall_IF_ID = stall_IF;
    assign interrupt_en = interrupt_ctrl && !pc_next_sel && !load_use_hazard;
    assign flush_IF_ID = pc_next_sel || interrupt_en;
    assign flush_ID_EXE = flush_IF_ID || load_use_hazard;
endmodule
