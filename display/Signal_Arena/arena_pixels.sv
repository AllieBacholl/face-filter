module arena_pixels (
    input  logic [9:0] pixel_x, pixel_y,
    input  logic       visible,
    input  logic [1:0] game_state,
    input  logic [3:0] player_x, player_y, enemy0_x, enemy0_y, enemy1_x, enemy1_y,
    input  logic [3:0] shot_x, shot_y,
    input  logic [1:0] player_heading, enemy0_heading, enemy1_heading,
    input  logic       shot_active, enemy0_alive, enemy1_alive,
    input  logic [2:0] shields, wave,
    input  logic [7:0] score,
    input  logic       hazard0_active, hazard1_active,
    input  logic [3:0] hazard0_x, hazard0_y, hazard1_x, hazard1_y,
    output logic [7:0] red, green, blue
);
    `include "arena_map.svh"

    localparam logic [9:0] ARENA_X = 10'd64;
    localparam logic [9:0] ARENA_Y = 10'd72;
    localparam logic [9:0] ARENA_RIGHT = ARENA_X + 10'd512;
    localparam logic [9:0] ARENA_BOTTOM = ARENA_Y + 10'd384;
    localparam logic [1:0] READY = 2'd0;
    localparam logic [1:0] ACTIVE = 2'd1;
    localparam logic [1:0] VICTORY = 2'd2;

    localparam logic [23:0] CANVAS = 24'h0b1321;
    localparam logic [23:0] FRAME = 24'h324752;
    localparam logic [23:0] MUTED = 24'ha4bac7;
    localparam logic [23:0] WHITE = 24'hf1f7ed;
    localparam logic [23:0] MINT = 24'h70ebc4;
    localparam logic [23:0] GOLD = 24'hffbc68;
    localparam logic [23:0] ROSE = 24'hff849a;

    logic [8:0] arena_offset_x, arena_offset_y;
    logic [3:0] cell_x, cell_y;
    logic [4:0] local_x, local_y;
    logic [4:0] center_dx, center_dy;
    logic [5:0] center_distance;
    logic       in_arena;
    logic       on_hazard;

    assign arena_offset_x = pixel_x[8:0] - ARENA_X[8:0];
    assign arena_offset_y = pixel_y[8:0] - ARENA_Y[8:0];
    assign cell_x = arena_offset_x[8:5];
    assign cell_y = arena_offset_y[8:5];
    assign local_x = arena_offset_x[4:0];
    assign local_y = arena_offset_y[4:0];
    assign in_arena = pixel_x >= ARENA_X && pixel_x < ARENA_RIGHT &&
                      pixel_y >= ARENA_Y && pixel_y < ARENA_BOTTOM;
    assign center_dx = local_x[4] ? local_x - 5'd16 : 5'd15 - local_x;
    assign center_dy = local_y[4] ? local_y - 5'd16 : 5'd15 - local_y;
    assign center_distance = {1'b0, center_dx} + {1'b0, center_dy};
    assign on_hazard = (hazard0_active && cell_x == hazard0_x && cell_y == hazard0_y) ||
                       (hazard1_active && cell_x == hazard1_x && cell_y == hazard1_y);

    // Three hexadecimal nibbles hold the decimal digits from the shift/add-3 converter.
    function automatic logic [11:0] decimal_digits(input logic [7:0] value);
        logic [11:0] digits;
        integer bit_index;
        begin
            digits = 12'd0;
            for (bit_index = 7; bit_index >= 0; bit_index = bit_index - 1) begin
                if (digits[3:0] >= 4'd5) digits[3:0] = digits[3:0] + 4'd3;
                if (digits[7:4] >= 4'd5) digits[7:4] = digits[7:4] + 4'd3;
                digits = {digits[10:0], value[bit_index]};
            end
            return digits;
        end
    endfunction

    function automatic logic [7:0] digit_character(input logic [3:0] digit);
        return 8'h30 + {4'd0, digit};
    endfunction

    function automatic logic glyph_pixel (
        input logic [7:0] character,
        input logic [2:0] column, row
    );
        logic [34:0] bitmap;
        logic [4:0] row_bits;
        begin
            case (character)
                "0": bitmap = 35'b01110_10001_10011_10101_11001_10001_01110;
                "1": bitmap = 35'b00100_01100_00100_00100_00100_00100_01110;
                "2": bitmap = 35'b01110_10001_00001_00110_01000_10000_11111;
                "3": bitmap = 35'b11110_00001_00001_01110_00001_00001_11110;
                "4": bitmap = 35'b00010_00110_01010_10010_11111_00010_00010;
                "5": bitmap = 35'b11111_10000_10000_11110_00001_00001_11110;
                "6": bitmap = 35'b01110_10000_10000_11110_10001_10001_01110;
                "7": bitmap = 35'b11111_00001_00010_00100_01000_01000_01000;
                "8": bitmap = 35'b01110_10001_10001_01110_10001_10001_01110;
                "9": bitmap = 35'b01110_10001_10001_01111_00001_00001_01110;
                "A": bitmap = 35'b01110_10001_10001_11111_10001_10001_10001;
                "C": bitmap = 35'b01111_10000_10000_10000_10000_10000_01111;
                "D": bitmap = 35'b11110_10001_10001_10001_10001_10001_11110;
                "E": bitmap = 35'b11111_10000_10000_11110_10000_10000_11111;
                "F": bitmap = 35'b11111_10000_10000_11110_10000_10000_10000;
                "H": bitmap = 35'b10001_10001_10001_11111_10001_10001_10001;
                "I": bitmap = 35'b11111_00100_00100_00100_00100_00100_11111;
                "L": bitmap = 35'b10000_10000_10000_10000_10000_10000_11111;
                "O": bitmap = 35'b01110_10001_10001_10001_10001_10001_01110;
                "P": bitmap = 35'b11110_10001_10001_11110_10000_10000_10000;
                "R": bitmap = 35'b11110_10001_10001_11110_10100_10010_10001;
                "S": bitmap = 35'b01111_10000_10000_01110_00001_00001_11110;
                "T": bitmap = 35'b11111_00100_00100_00100_00100_00100_00100;
                "V": bitmap = 35'b10001_10001_10001_10001_10001_01010_00100;
                "W": bitmap = 35'b10001_10001_10001_10101_10101_11011_10001;
                "Y": bitmap = 35'b10001_10001_01010_00100_00100_00100_00100;
                default: bitmap = 35'd0;
            endcase
            case (row)
                3'd0: row_bits = bitmap[34:30];
                3'd1: row_bits = bitmap[29:25];
                3'd2: row_bits = bitmap[24:20];
                3'd3: row_bits = bitmap[19:15];
                3'd4: row_bits = bitmap[14:10];
                3'd5: row_bits = bitmap[9:5];
                3'd6: row_bits = bitmap[4:0];
                default: row_bits = 5'd0;
            endcase
            return column < 3'd5 && row_bits[3'd4 - column];
        end
    endfunction

    function automatic logic [7:0] label_character (
        input logic [87:0] label,
        input logic [3:0] index
    );
        return label[7'd87 - {index, 3'b000} -: 8];
    endfunction

    // Bit 24 distinguishes a tank pixel from the transparent area around it.
    function automatic logic [24:0] tank_pixel (
        input logic [4:0] x, y,
        input logic [1:0] heading,
        input logic [23:0] plating
    );
        logic [4:0] u, v;
        logic [24:0] result;
        begin
            case (heading)
                2'd0: begin u = x;          v = y;          end
                2'd1: begin u = y;          v = 5'd31 - x; end
                2'd2: begin u = 5'd31 - x; v = 5'd31 - y; end
                default: begin u = 5'd31 - y; v = x;        end
            endcase

            result = 25'd0;
            if (u >= 5'd5 && u <= 5'd26 && v >= 5'd12 && v <= 5'd28)
                result = {1'b1, 24'h101822};
            if (((u >= 5'd6 && u <= 5'd10) || (u >= 5'd21 && u <= 5'd25)) &&
                v >= 5'd9 && v <= 5'd26)
                result = {1'b1, v[1:0] == 2'd0 ? 24'h789098 : 24'h31434a};
            if ((u >= 5'd11 && u <= 5'd20 && v >= 5'd8 && v <= 5'd25) ||
                (u >= 5'd9 && u <= 5'd22 && v >= 5'd11 && v <= 5'd22))
                result = {1'b1, plating};
            if (u >= 5'd12 && u <= 5'd19 && v >= 5'd13 && v <= 5'd21)
                result = {1'b1, 24'h182d3d};
            if (u >= 5'd14 && u <= 5'd17 && v >= 5'd2 && v <= 5'd17)
                result = {1'b1, v <= 5'd4 ? WHITE : plating};
            if ((u == 5'd12 || u == 5'd19) && v == 5'd23)
                result = {1'b1, WHITE};
            return result;
        end
    endfunction

    logic [11:0] score_digits;
    logic [9:0] hud_x, hud_y, shield_x;
    logic [9:0] title_left, title_right, title_y, prompt_x, prompt_y;
    logic [6:0] title_column;
    logic [87:0] title;
    logic [23:0] accent, color, text_color, tank_color;
    logic [24:0] tank;
    logic [1:0]  heading;
    logic        draw_tank;
    logic [7:0]  character;
    logic [2:0]  glyph_x, glyph_y;

    assign score_digits = decimal_digits(score);
    assign hud_x = pixel_x - 10'd72;
    assign hud_y = pixel_y - 10'd29;
    assign shield_x = pixel_x - 10'd184;
    assign title_y = pixel_y - 10'd207;
    assign prompt_x = pixel_x - 10'd235;
    assign prompt_y = pixel_y - 10'd264;
    assign {red, green, blue} = color;

    always @* begin
        draw_tank = 1'b1;
        if (cell_x == player_x && cell_y == player_y) begin
            heading = player_heading;
            tank_color = MINT;
        end else if (enemy0_alive && cell_x == enemy0_x && cell_y == enemy0_y) begin
            heading = enemy0_heading;
            tank_color = GOLD;
        end else if (enemy1_alive && cell_x == enemy1_x && cell_y == enemy1_y) begin
            heading = enemy1_heading;
            tank_color = ROSE;
        end else begin
            draw_tank = 1'b0;
            heading = 2'd0;
            tank_color = 24'd0;
        end
        tank = tank_pixel(local_x, local_y, heading, tank_color);
    end

    always @* begin
        case (game_state)
            READY: begin
                title = "READY      ";
                title_left = 10'd246;
                title_right = 10'd406;
                accent = MINT;
            end
            VICTORY: begin
                title = "VICTORY    ";
                title_left = 10'd214;
                title_right = 10'd438;
                accent = GOLD;
            end
            default: begin
                title = "DEFEAT     ";
                title_left = 10'd230;
                title_right = 10'd422;
                accent = ROSE;
            end
        endcase
        title_column = 7'((pixel_x - title_left) >> 2);
    end

    always @* begin
        color = 24'd0;
        character = " ";
        text_color = MUTED;
        glyph_x = 3'd0;
        glyph_y = 3'd0;

        if (visible) begin
            color = CANVAS;

            if (pixel_x >= 10'd60 && pixel_x < 10'd580 &&
                pixel_y >= 10'd68 && pixel_y < 10'd460)
                color = FRAME;

            if (in_arena) begin
                if (arena_wall(cell_x, cell_y)) begin
                    color = 24'h364e61;
                    if (local_x == 5'd0 || local_y == 5'd0)
                        color = 24'h577184;
                    else if (local_x >= 5'd29 || local_y >= 5'd29)
                        color = 24'h223445;
                    else if (local_x[2:0] == 3'd4 && local_y[2:0] == 3'd4)
                        color = 24'h40596b;
                end else begin
                    color = (cell_x[0] ^ cell_y[0]) ? 24'h1c2d40 : 24'h1b293a;
                    if (local_x == 5'd0 || local_y == 5'd0)
                        color = 24'h172331;
                end

                if (on_hazard) begin
                    if (center_distance <= 6'd14) color = 24'h633a36;
                    if (center_distance == 6'd14 || center_distance == 6'd10)
                        color = GOLD;
                    if ((center_dx <= 5'd1 && center_dy >= 5'd3 && center_dy <= 5'd6) ||
                        (center_dx <= 5'd1 && center_dy == 5'd0))
                        color = WHITE;
                end

                if (draw_tank && tank[24]) color = tank[23:0];
                if (shot_active && cell_x == shot_x && cell_y == shot_y) begin
                    if (center_distance <= 6'd5) color = 24'hd1914c;
                    if (center_distance <= 6'd2) color = WHITE;
                end
            end

            if (pixel_x >= ARENA_X && pixel_x < ARENA_RIGHT &&
                pixel_y >= 10'd16 && pixel_y < 10'd57) begin
                color = pixel_y == 10'd16 ? FRAME : 24'h182638;
                if (shield_x < 10'd56 && shield_x[2:0] < 3'd6 &&
                    pixel_y >= 10'd27 && pixel_y < 10'd45) begin
                    color = shield_x[5:3] < shields ? MINT : 24'h384d59;
                end

                if (hud_x < 10'd496 && hud_y < 10'd14) begin
                    glyph_x = hud_x[3:1];
                    glyph_y = hud_y[3:1];
                    case (hud_x[8:4])
                        5'd0, 5'd6, 5'd22: character = "S";
                        5'd1: character = "H";
                        5'd2: character = "I";
                        5'd3, 5'd16, 5'd26: character = "E";
                        5'd4: character = "L";
                        5'd5: character = "D";
                        5'd13: character = "W";
                        5'd14: character = "A";
                        5'd15: character = "V";
                        5'd18: begin character = digit_character({1'b0, wave}); text_color = GOLD; end
                        5'd23: character = "C";
                        5'd24: character = "O";
                        5'd25: character = "R";
                        5'd28: begin character = digit_character(score_digits[11:8]); text_color = WHITE; end
                        5'd29: begin character = digit_character(score_digits[7:4]);  text_color = WHITE; end
                        5'd30: begin character = digit_character(score_digits[3:0]);  text_color = WHITE; end
                        default: character = " ";
                    endcase
                end
            end

            if (game_state != ACTIVE && pixel_x >= 10'd155 && pixel_x < 10'd485 &&
                pixel_y >= 10'd179 && pixel_y < 10'd301) begin
                color = FRAME;
                if (pixel_x >= 10'd158 && pixel_x < 10'd482 &&
                    pixel_y >= 10'd182 && pixel_y < 10'd298)
                    color = 24'h121d2b;
                if (pixel_x >= 10'd291 && pixel_x < 10'd349 &&
                    pixel_y >= 10'd247 && pixel_y < 10'd249)
                    color = accent;

                if (pixel_x >= title_left && pixel_x < title_right && title_y < 10'd28) begin
                    character = label_character(title, title_column[6:3]);
                    glyph_x = title_column[2:0];
                    glyph_y = title_y[4:2];
                    text_color = accent;
                end else if (prompt_x < 10'd176 && prompt_y < 10'd14) begin
                    character = label_character("PRESS START", prompt_x[7:4]);
                    glyph_x = prompt_x[3:1];
                    glyph_y = prompt_y[3:1];
                    text_color = WHITE;
                end
            end

            if (glyph_pixel(character, glyph_x, glyph_y)) color = text_color;
        end
    end
endmodule
