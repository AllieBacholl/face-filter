module memory2c (
    output logic [31:0] data_out,
    input [31:0] data_in,
    input [1:0] length,
    input [31:0] addr,
    input enable, wr, createdump, sign, clk, rst,
    output logic err
);
    localparam integer RAM_BYTES = 656;
    localparam integer ADDR_WIDTH = $clog2(RAM_BYTES);
    logic [7:0] mem [0:RAM_BYTES-1];
    wire [ADDR_WIDTH-1:0] index = addr[ADDR_WIDTH-1:0];
    logic valid_access;

    always_comb begin
        case (length)
            2'd0: valid_access = addr <= RAM_BYTES - 1;
            2'd1: valid_access = addr <= RAM_BYTES - 2;
            2'd2: valid_access = addr <= RAM_BYTES - 4;
            default: valid_access = 1'b0;
        endcase
    end

    assign err = enable && !valid_access;

    always_comb begin
        data_out = 32'd0;
        if (enable && !wr && valid_access) begin
            case (length)
                2'd0: data_out = {{24{sign && mem[index][7]}}, mem[index]};
                2'd1: data_out = {{16{sign && mem[index + 1'b1][7]}},
                                  mem[index + 1'b1], mem[index]};
                2'd2: data_out = {mem[index + ADDR_WIDTH'(3)], mem[index + ADDR_WIDTH'(2)],
                                  mem[index + 1'b1], mem[index]};
                default: data_out = 32'd0;
            endcase
        end
    end

    always @(negedge clk) begin
        if (!rst && enable && wr && valid_access) begin
            mem[index] <= data_in[7:0];
            if (length != 2'd0)
                mem[index + 1'b1] <= data_in[15:8];
            if (length == 2'd2) begin
                mem[index + ADDR_WIDTH'(2)] <= data_in[23:16];
                mem[index + ADDR_WIDTH'(3)] <= data_in[31:24];
            end
        end
    end
endmodule
