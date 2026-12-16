`timescale 1ns/1ps

module fetch_tb;
    logic clk = 1'b0;
    logic rst = 1'b1;
    logic stall = 1'b0;
    logic redirect = 1'b0;
    logic jalr = 1'b0;
    logic interrupt = 1'b0;
    logic [31:0] branch_target = 32'd12;
    logic [31:0] alu_target = 32'd17;
    wire [31:0] pcPlus4, pc, instr;
    wire err;

    fetch #(.INSTR_HEX("")) uut (
        .clk(clk), .rst(rst), .EXT_in(1'b0), .interrupt_en(interrupt),
        .interrupt_handling_addr(32'd20), .branch_jump_addr(branch_target),
        .alu_result_EXE(alu_target), .pc_next_sel(redirect), .pcJalSrc_EXE(jalr),
        .stall(stall), .jalr_en(jalr), .pcPlus4(pcPlus4), .pc(pc), .instr(instr), .err(err)
    );

    always #5 clk = !clk;

    task automatic check_cycle(
        input logic [31:0] expected_pc, expected_instr,
        input logic expected_err
    );
        @(negedge clk);
        #1;
        if (pc !== expected_pc || pcPlus4 !== expected_pc + 32'd4 ||
            instr !== expected_instr || err !== expected_err)
            $fatal(1, "Fetch PC=%h I=%h err=%b, expected PC=%h I=%h err=%b",
                   pc, instr, err, expected_pc, expected_instr, expected_err);
    endtask

    initial begin
        #1;
        uut.IM.instr_mem[0] = 32'h10100093;
        uut.IM.instr_mem[4] = 32'h20200113;
        uut.IM.instr_mem[12] = 32'h30300193;
        uut.IM.instr_mem[16] = 32'h40400213;
        uut.IM.instr_mem[20] = 32'h50500293;

        check_cycle(32'd0, 32'h10100093, 1'b0);
        rst = 1'b0;
        check_cycle(32'd4, 32'h20200113, 1'b0);

        stall = 1'b1;
        redirect = 1'b1;
        check_cycle(32'd4, 32'h20200113, 1'b0);
        stall = 1'b0;
        check_cycle(32'd12, 32'h30300193, 1'b0);

        jalr = 1'b1;
        check_cycle(32'd16, 32'h40400213, 1'b0);
        interrupt = 1'b1;
        check_cycle(32'd20, 32'h50500293, 1'b0);

        interrupt = 1'b0;
        jalr = 1'b0;
        branch_target = 32'd18;
        check_cycle(32'd18, 32'd0, 1'b1);
        branch_target = 32'd1024;
        check_cycle(32'd1024, 32'd0, 1'b1);
        $display("RV32I directed fetch regression passed");
        $finish;
    end
endmodule
