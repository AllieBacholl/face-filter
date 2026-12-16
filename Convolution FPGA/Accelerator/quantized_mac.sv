module quantized_mac #(
    parameter integer MAX_TERMS = 4096
) (
    input  logic               clk,
    input  logic               rst,
    input  logic               start_valid,
    output logic               start_ready,
    output logic               start_error,
    input  logic        [15:0] term_count,
    input  logic        [7:0]  input_zero_point,
    input  logic signed [7:0]  weight_zero_point,
    input  logic signed [31:0] bias,
    input  logic               term_valid,
    output logic               term_ready,
    input  logic        [7:0]  activation,
    input  logic signed [7:0]  weight,
    output logic               result_valid,
    input  logic               result_ready,
    output logic signed [31:0] result,
    output logic               busy
);
    localparam logic signed [33:0] INT32_MAX_WIDE = 34'sd2147483647;
    localparam logic signed [33:0] INT32_MIN_WIDE = -34'sd2147483648;

    logic [15:0] terms_remaining;
    logic [7:0] activation_zero;
    logic signed [7:0] weight_zero;

    // At most 65,535 products of magnitude 255*255 plus a signed 32-bit bias.
    logic signed [33:0] accumulator;
    logic signed [8:0] centered_activation, centered_weight;
    logic signed [17:0] product;
    logic signed [33:0] sum;
    logic valid_count;

    assign valid_count = term_count != 16'd0 && int'({16'd0, term_count}) <= MAX_TERMS;
    assign busy = terms_remaining != 16'd0;
    assign start_ready = !rst && !busy && !result_valid;
    assign start_error = start_valid && start_ready && !valid_count;
    assign term_ready = !rst && busy;

    assign centered_activation = $signed({1'b0, activation}) -
                                 $signed({1'b0, activation_zero});
    assign centered_weight = $signed({weight[7], weight}) -
                             $signed({weight_zero[7], weight_zero});
    assign product = centered_activation * centered_weight;
    assign sum = accumulator + $signed({{16{product[17]}}, product});

    always_ff @(posedge clk) begin
        if (rst) begin
            terms_remaining <= 16'd0;
            activation_zero <= 8'd0;
            weight_zero <= 8'sd0;
            accumulator <= 34'sd0;
            result <= 32'sd0;
            result_valid <= 1'b0;
        end else begin
            if (result_valid && result_ready)
                result_valid <= 1'b0;

            if (start_valid && start_ready && valid_count) begin
                terms_remaining <= term_count;
                activation_zero <= input_zero_point;
                weight_zero <= weight_zero_point;
                accumulator <= $signed({{2{bias[31]}}, bias});
            end else if (term_valid && term_ready) begin
                terms_remaining <= terms_remaining - 16'd1;
                accumulator <= sum;

                if (terms_remaining == 16'd1) begin
                    if (sum > INT32_MAX_WIDE)
                        result <= 32'sh7fff_ffff;
                    else if (sum < INT32_MIN_WIDE)
                        result <= 32'sh8000_0000;
                    else
                        result <= sum[31:0];
                    result_valid <= 1'b1;
                end
            end
        end
    end
endmodule
