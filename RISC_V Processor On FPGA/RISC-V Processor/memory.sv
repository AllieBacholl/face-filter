`default_nettype none
module memory #(parameter ENABLE_ACCELERATOR = 1'b0) (
    input wire rst, clk,

    // control signals input
    input wire reg_write_MEM, mem_write_en_MEM, mem_read_en_MEM,
    input wire [1:0] length_MEM,
    input wire sign_MEM,

    // data signals input
    input wire [31:0] alu_result_MEM,
    input wire [31:0] write_data_MEM,

    // data signals outputs
    output wire [31:0] mem_data_MEM,
    output wire err
);

    localparam [31:0] ACCELERATOR_BASE = 32'h4000_0000;

    wire access = mem_write_en_MEM || mem_read_en_MEM;
    wire select_accelerator = ENABLE_ACCELERATOR &&
                              alu_result_MEM[31:6] == ACCELERATOR_BASE[31:6];
    wire [31:0] ram_data, accelerator_data;
    wire ram_error, accelerator_error;

    assign mem_data_MEM = select_accelerator ? accelerator_data : ram_data;
    assign err = select_accelerator ? accelerator_error : ram_error;

    memory2c iMEMORY (
        .data_out(ram_data),
        .err(ram_error),
        .data_in(write_data_MEM),
        .length(length_MEM),
        .addr(alu_result_MEM),
        .enable(access && !select_accelerator),
        .wr(mem_write_en_MEM),
        .createdump(1'b0),
        .sign(sign_MEM),
        .clk(clk),
        .rst(rst)
    );

    generate if (ENABLE_ACCELERATOR) begin : accelerator
        accelerator_mmio registers (
            .clk(clk),
            .rst(rst),
            .request_valid(access && select_accelerator),
            .request_write(mem_write_en_MEM),
            .request_offset(alu_result_MEM[5:0]),
            .request_size(length_MEM),
            .request_wdata(write_data_MEM),
            .read_data(accelerator_data),
            .request_error(accelerator_error)
        );
    end else begin : no_accelerator
        assign accelerator_data = 32'd0;
        assign accelerator_error = 1'b0;
    end endgenerate
endmodule
`default_nettype wire
