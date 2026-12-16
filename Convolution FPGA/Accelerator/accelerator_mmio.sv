module accelerator_mmio #(
    parameter integer MAX_TERMS = 4096
) (
    input  logic        clk,
    input  logic        rst,
    input  logic        request_valid,
    input  logic        request_write,
    input  logic [5:0]  request_offset,
    input  logic [1:0]  request_size,
    input  logic [31:0] request_wdata,
    output logic [31:0] read_data,
    output logic        request_error
);
    localparam logic [5:0] COMMAND     = 6'h00;
    localparam logic [5:0] STATUS      = 6'h04;
    localparam logic [5:0] COUNT       = 6'h08;
    localparam logic [5:0] ZERO_POINTS = 6'h0c;
    localparam logic [5:0] BIAS        = 6'h10;
    localparam logic [5:0] TERM        = 6'h14;
    localparam logic [5:0] RESULT      = 6'h18;
    localparam logic [31:0] START_COMMAND = 32'd1;
    localparam logic [31:0] ACK_COMMAND   = 32'd2;

    logic        [15:0] term_count;
    logic         [7:0] input_zero_point;
    logic signed  [7:0] weight_zero_point;
    logic signed [31:0] bias;
    logic signed [31:0] result;
    logic start_valid, start_ready, term_valid, term_ready;
    logic result_valid, result_ready, busy;
    logic write_config;
    logic unused_start_error;

    wire valid_access = (request_size == 2'd2) && (request_offset[1:0] == 2'b00);
    wire valid_count = (term_count != 16'd0) && (int'({16'd0, term_count}) <= MAX_TERMS);
    wire upper_half_clear = request_wdata[31:16] == 16'd0;

    // The CPU observes read data and faults in the current cycle. A write
    // only changes a register or advances the MAC at the following edge.
    always_comb begin
        read_data     = 32'd0;
        request_error = 1'b0;
        start_valid   = 1'b0;
        term_valid    = 1'b0;
        result_ready  = 1'b0;
        write_config  = 1'b0;

        if (request_valid && !rst) begin
            request_error = 1'b1;
            if (valid_access) begin
                case ({request_write, request_offset})
                    {1'b0, STATUS}: begin
                        read_data = {28'd0, start_ready, result_valid, term_ready, busy};
                        request_error = 1'b0;
                    end
                    {1'b0, COUNT}: begin
                        read_data = {16'd0, term_count};
                        request_error = 1'b0;
                    end
                    {1'b0, ZERO_POINTS}: begin
                        read_data = {16'd0, weight_zero_point, input_zero_point};
                        request_error = 1'b0;
                    end
                    {1'b0, BIAS}: begin
                        read_data = bias;
                        request_error = 1'b0;
                    end
                    {1'b0, RESULT}: begin
                        if (result_valid) begin
                            read_data = result;
                            request_error = 1'b0;
                        end
                    end
                    {1'b1, COMMAND}: begin
                        start_valid = (request_wdata == START_COMMAND) && start_ready && valid_count;
                        result_ready = (request_wdata == ACK_COMMAND) && result_valid;
                        request_error = !(start_valid || result_ready);
                    end
                    {1'b1, COUNT}, {1'b1, ZERO_POINTS}, {1'b1, BIAS}: begin
                        write_config = start_ready && ((request_offset == BIAS) || upper_half_clear);
                        request_error = !write_config;
                    end
                    {1'b1, TERM}: begin
                        term_valid = term_ready && upper_half_clear;
                        request_error = !term_valid;
                    end
                    default: ;
                endcase
            end
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            term_count        <= 16'd0;
            input_zero_point  <= 8'd0;
            weight_zero_point <= 8'sd0;
            bias              <= 32'sd0;
        end else if (write_config) begin
            case (request_offset)
                COUNT: term_count <= request_wdata[15:0];
                ZERO_POINTS: begin
                    input_zero_point  <= request_wdata[7:0];
                    weight_zero_point <= $signed(request_wdata[15:8]);
                end
                BIAS: bias <= $signed(request_wdata);
                default: ;
            endcase
        end
    end

    quantized_mac #(.MAX_TERMS(MAX_TERMS)) mac (
        .clk(clk),
        .rst(rst),
        .start_valid(start_valid),
        .start_ready(start_ready),
        .start_error(unused_start_error),
        .term_count(term_count),
        .input_zero_point(input_zero_point),
        .weight_zero_point(weight_zero_point),
        .bias(bias),
        .term_valid(term_valid),
        .term_ready(term_ready),
        .activation(request_wdata[7:0]),
        .weight($signed(request_wdata[15:8])),
        .result_valid(result_valid),
        .result_ready(result_ready),
        .result(result),
        .busy(busy)
    );
endmodule
