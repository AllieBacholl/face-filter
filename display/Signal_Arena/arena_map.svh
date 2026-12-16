function automatic logic arena_wall(input logic [3:0] col, row);
    arena_wall = (col == 4'd6 && row >= 4'd2 && row <= 4'd4) ||
                 (col == 4'd9 && row >= 4'd7 && row <= 4'd9) ||
                 (row == 4'd5 && col >= 4'd8 && col <= 4'd10) ||
                 (row == 4'd9 && col >= 4'd4 && col <= 4'd6);
endfunction
