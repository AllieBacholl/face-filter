`timescale 1ns/1ps

module proc_hier_bench;
    logic clk = 1'b0;
    logic rst = 1'b1;
    logic accelerator_run = 1'b1;
    wire [31:0] accelerator_in [0:7];
    wire [31:0] accelerator_out [0:7];
    wire err;
    integer faults = 0;
    logic [31:0] paused_pc;

    assign accelerator_in[0] = 32'd0;
    assign accelerator_in[1] = 32'hdeadbeef;
    assign accelerator_in[2] = 32'd0;
    assign accelerator_in[3] = 32'd0;
    assign accelerator_in[4] = 32'd0;
    assign accelerator_in[5] = 32'd0;
    assign accelerator_in[6] = 32'd0;
    assign accelerator_in[7] = {31'd0, accelerator_run};

    proc #(.INSTR_HEX("")) DUT(
        .clk(clk), .rst(rst), .EXT(1'b0),
        .register_accelerator_in(accelerator_in),
        .register_accelerator_out(accelerator_out), .err(err)
    );

    always #5 clk = !clk;
    always @(posedge clk)
        if (err)
            faults <= faults + 1;

    task automatic check_register(input integer index, input logic [31:0] expected);
        if (DUT.decode.RF.rf.readReg[index] !== expected)
            $fatal(1, "x%0d: expected %h, got %h", index, expected,
                   DUT.decode.RF.rf.readReg[index]);
    endtask

    initial begin
        #1;
        DUT.fetch.IM.instr_mem[  0] = 32'h80000137; // lui x2, 0x80000
        DUT.fetch.IM.instr_mem[  4] = 32'h00100193; // addi x3, x0, 1
        DUT.fetch.IM.instr_mem[  8] = 32'h02000213; // addi x4, x0, 32
        DUT.fetch.IM.instr_mem[ 12] = 32'h403152b3; // sra x5, x2, x3
        DUT.fetch.IM.instr_mem[ 16] = 32'h00419333; // sll x6, x3, x4
        DUT.fetch.IM.instr_mem[ 20] = 32'h00510413; // addi x8, x2, 5
        DUT.fetch.IM.instr_mem[ 24] = 32'h00802023; // sw x8, 0(x0)
        DUT.fetch.IM.instr_mem[ 28] = 32'h00002483; // lw x9, 0(x0)
        DUT.fetch.IM.instr_mem[ 32] = 32'h00748513; // addi x10, x9, 7
        DUT.fetch.IM.instr_mem[ 36] = 32'h00002583; // lw x11, 0(x0)
        DUT.fetch.IM.instr_mem[ 40] = 32'h00b02223; // sw x11, 4(x0)
        DUT.fetch.IM.instr_mem[ 44] = 32'h00402603; // lw x12, 4(x0)
        DUT.fetch.IM.instr_mem[ 48] = 32'h00366463; // bltu x12, x3, +8 (not taken)
        DUT.fetch.IM.instr_mem[ 52] = 32'h01100093; // addi x1, x0, 17
        DUT.fetch.IM.instr_mem[ 56] = 32'h00c1e463; // bltu x3, x12, +8
        DUT.fetch.IM.instr_mem[ 60] = 32'h06300093; // flushed instruction
        DUT.fetch.IM.instr_mem[ 64] = 32'h00364463; // blt x12, x3, +8
        DUT.fetch.IM.instr_mem[ 68] = 32'h00302223; // flushed store
        DUT.fetch.IM.instr_mem[ 72] = 32'h00c006ef; // jal x13, +12
        DUT.fetch.IM.instr_mem[ 76] = 32'h06300093; // flushed instruction
        DUT.fetch.IM.instr_mem[ 80] = 32'h00302223; // flushed store
        DUT.fetch.IM.instr_mem[ 84] = 32'h00168713; // addi x14, x13, 1
        DUT.fetch.IM.instr_mem[ 88] = 32'h00001797; // auipc x15, 0x1
        DUT.fetch.IM.instr_mem[ 92] = 32'h06900813; // addi x16, x0, 105
        DUT.fetch.IM.instr_mem[ 96] = 32'h000808e7; // jalr x17, 0(x16)
        DUT.fetch.IM.instr_mem[100] = 32'h06200093; // flushed instruction
        DUT.fetch.IM.instr_mem[104] = 32'h08000913; // addi x18, x0, 128
        DUT.fetch.IM.instr_mem[108] = 32'h01200423; // sb x18, 8(x0)
        DUT.fetch.IM.instr_mem[112] = 32'h00800983; // lb x19, 8(x0)
        DUT.fetch.IM.instr_mem[116] = 32'h00804a03; // lbu x20, 8(x0)
        DUT.fetch.IM.instr_mem[120] = 32'h05800013; // addi x0, x0, 88
        DUT.fetch.IM.instr_mem[124] = 32'h01300a93; // addi x21, x0, 19
        DUT.fetch.IM.instr_mem[128] = 32'h00000b00; // illegal opcode with rd=x22
        DUT.fetch.IM.instr_mem[132] = 32'h28e00b93; // addi x23, x0, 654
        DUT.fetch.IM.instr_mem[136] = 32'h003ba023; // out-of-range word store
        DUT.fetch.IM.instr_mem[140] = 32'h00108093; // addi x1, x1, 1
        DUT.fetch.IM.instr_mem[144] = 32'h00312cb3; // slt x25, x2, x3
        DUT.fetch.IM.instr_mem[148] = 32'h00313d33; // sltu x26, x2, x3
        DUT.fetch.IM.instr_mem[152] = 32'h07f00d93; // addi x27, x0, 127
        DUT.fetch.IM.instr_mem[156] = 32'h00302da3; // sw x3, 27(x0), rd field aliases x27
        DUT.fetch.IM.instr_mem[160] = 32'h001d8e13; // addi x28, x27, 1
        DUT.fetch.IM.instr_mem[164] = 32'h01202623; // sw x18, 12(x0)
        DUT.fetch.IM.instr_mem[168] = 32'h00c02e83; // lw x29, 12(x0)
        DUT.fetch.IM.instr_mem[172] = 32'h003ea023; // sw x3, 0(x29)
        DUT.fetch.IM.instr_mem[176] = 32'h08002f83; // lw x31, 128(x0)
        DUT.fetch.IM.instr_mem[180] = 32'h0000006f; // jal x0, 0

        // An out-of-range word store must leave both in-range bytes untouched.
        DUT.memory.iMEMORY.mem[654] = 8'hA7;
        DUT.memory.iMEMORY.mem[655] = 8'h5C;

        repeat (3) @(negedge clk);
        #1 rst = 1'b0;
        wait (DUT.pc_FETCH == 32'd40);
        accelerator_run = 1'b0;
        repeat (2) @(negedge clk);
        paused_pc = DUT.pc_FETCH;
        repeat (3) @(negedge clk);
        if (DUT.pc_FETCH !== paused_pc)
            $fatal(1, "Fetch did not hold its PC while paused");
        accelerator_run = 1'b1;

        repeat (100) @(negedge clk);
        check_register(0, 32'd0);
        check_register(1, 32'd18);
        check_register(5, 32'hc0000000);
        check_register(6, 32'd1);
        check_register(8, 32'h80000005);
        check_register(9, 32'h80000005);
        check_register(10, 32'h8000000c);
        check_register(12, 32'h80000005);
        check_register(13, 32'd76);
        check_register(14, 32'd77);
        check_register(15, 32'h1058);
        check_register(17, 32'd100);
        check_register(19, 32'hffffff80);
        check_register(20, 32'd128);
        check_register(21, 32'd19);
        check_register(22, 32'd0);
        check_register(25, 32'd1);
        check_register(26, 32'd0);
        check_register(28, 32'd128);
        check_register(31, 32'd1);

        if (accelerator_out[0] !== 32'd0 || accelerator_out[1] !== 32'd18)
            $fatal(1, "Accelerator mirror did not preserve architectural writes");
        if ({DUT.memory.iMEMORY.mem[655], DUT.memory.iMEMORY.mem[654]} !== 16'h5ca7)
            $fatal(1, "Out-of-range store partially overwrote memory");
        if ({DUT.memory.iMEMORY.mem[7], DUT.memory.iMEMORY.mem[6],
             DUT.memory.iMEMORY.mem[5], DUT.memory.iMEMORY.mem[4]} !== 32'h80000005)
            $fatal(1, "A wrong-path store overwrote memory");
        if (faults != 2)
            $fatal(1, "Expected two error cycles, got %0d", faults);
        $display("RV32I directed pipeline regression passed");
        $finish;
    end

    initial begin
        #1500;
        $fatal(1, "Timed out waiting for pipeline regression");
    end
endmodule
