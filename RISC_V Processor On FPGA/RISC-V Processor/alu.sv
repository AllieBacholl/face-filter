module alu (InA, InB, Oper, Out, zf, sf, funct3);

    parameter OPERAND_WIDTH = 32;    
    parameter NUM_OPERATIONS = 5;
       
    input  [OPERAND_WIDTH-1:0]  InA ; // Input operand A
    input  [OPERAND_WIDTH-1:0]  InB ; // Input operand B
    input  [NUM_OPERATIONS-1:0] Oper; // Operation type
    input [2:0] funct3;
    output [OPERAND_WIDTH-1:0]  Out ; // Result of computation
    output                      sf  ; // Signal if Out is negative or positive
    output                      zf  ; // Signal if Out is 0

    localparam SHIFT_WIDTH = $clog2(OPERAND_WIDTH);
    wire [SHIFT_WIDTH-1:0] shift_amount = InB[SHIFT_WIDTH-1:0];
    wire subtract = Oper == 5'b11000 || Oper == 5'b10010;
    wire [OPERAND_WIDTH-1:0] sum = subtract ? InA - InB : InA + InB;
    wire [OPERAND_WIDTH-1:0] arithmetic_shift = $signed(InA) >>> shift_amount;
    wire less_signed = $signed(InA) < $signed(InB);
    wire less_unsigned = InA < InB;

    assign zf = sum == '0;
    assign sf = subtract ? less_signed : sum[OPERAND_WIDTH-1];

    assign Out = (Oper == 5'b01000 || Oper == 5'b10000 ||
                  Oper == 5'b11000 || Oper == 5'b00000) ? sum :
                 (Oper == 5'b10001) ? InA << shift_amount :
                 (Oper == 5'b10101) ? InA >> shift_amount :
                 (Oper == 5'b11101) ? arithmetic_shift :
                 (Oper == 5'b10100) ? InA ^ InB :
                 (Oper == 5'b10110) ? InA | InB :
                 (Oper == 5'b10111) ? InA & InB :
                 (Oper == 5'b10010 && funct3 == 3'b010) ? {{(OPERAND_WIDTH-1){1'b0}}, less_signed} :
                 (Oper == 5'b10011 && funct3 == 3'b011) ? {{(OPERAND_WIDTH-1){1'b0}}, less_unsigned} :
                 InB;
endmodule
