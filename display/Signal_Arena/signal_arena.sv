module signal_arena (
    input  logic       CLOCK_50,
    input  logic [3:0] KEY,
    input  logic [1:0] SW,
    input  logic       PS2_CLK, PS2_DAT,
    output logic       VGA_CLK, VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N,
    output logic [7:0] VGA_R, VGA_G, VGA_B
);
    localparam logic [9:0] LAST_X = 10'd799, LAST_Y = 10'd524;

    logic [1:0] reset_sync;
    logic [4:0] controls_sync, controls;
    logic [3:0] keyboard_moves, board_moves, moves;
    logic       keyboard_fire, keyboard_start, previous_start, pending_start;
    logic       pixel_phase;
    logic [9:0] x, y;

    logic [1:0] game_state, player_heading, enemy0_heading, enemy1_heading;
    logic [3:0] player_x, player_y, enemy0_x, enemy0_y, enemy1_x, enemy1_y;
    logic [3:0] shot_x, shot_y, hazard0_x, hazard0_y, hazard1_x, hazard1_y;
    logic [2:0] shields, wave;
    logic [7:0] score, red, green, blue;
    logic       shot_active, enemy0_alive, enemy1_alive, hazard0_active, hazard1_active;

    wire reset       = reset_sync[1];
    wire visible     = (x < 10'd640) && (y < 10'd480);
    wire frame_tick  = pixel_phase && (x == LAST_X) && (y == LAST_Y);
    wire start_event = keyboard_start || (controls[2] && !previous_start);

    assign VGA_CLK    = pixel_phase;
    assign VGA_SYNC_N = 1'b0;
    assign board_moves = controls[4] ? (4'b0001 << controls[1:0]) : 4'b0000;
    assign moves = keyboard_moves | board_moves;

    // The FPGA powers up with reset asserted until the clock has settled.
    initial reset_sync = 2'b11;

    always @(posedge CLOCK_50)
        reset_sync <= {reset_sync[0], !KEY[0]};

    always_ff @(posedge CLOCK_50) begin
        if (reset) begin
            controls_sync  <= '0;
            controls       <= '0;
            previous_start <= 1'b0;
            pending_start  <= 1'b0;
        end else begin
            controls_sync  <= {~KEY[3:1], SW};
            controls       <= controls_sync;
            previous_start <= controls[2];
            if (frame_tick)
                pending_start <= 1'b0;
            else if (start_event)
                pending_start <= 1'b1;
        end
    end

    // Change the DAC inputs on the falling edge of the forwarded pixel clock.
    // All counters, rendering and game state use the board clock.
    always_ff @(posedge CLOCK_50) begin
        if (reset) begin
            pixel_phase <= 1'b0;
            x           <= '0;
            y           <= '0;
            VGA_HS      <= 1'b1;
            VGA_VS      <= 1'b1;
            VGA_BLANK_N <= 1'b0;
            {VGA_R, VGA_G, VGA_B} <= '0;
        end else begin
            pixel_phase <= !pixel_phase;
            if (pixel_phase) begin
                VGA_HS <= (x < 10'd656) || (x >= 10'd752);
                VGA_VS <= (y < 10'd490) || (y >= 10'd492);
                VGA_BLANK_N <= visible;
                {VGA_R, VGA_G, VGA_B} <= {red, green, blue};

                if (x == LAST_X) begin
                    x <= '0;
                    y <= (y == LAST_Y) ? 10'd0 : y + 10'd1;
                end else begin
                    x <= x + 10'd1;
                end
            end
        end
    end

    arena_keyboard keyboard (
        .clk(CLOCK_50), .reset(reset), .keyboard_clock(PS2_CLK), .keyboard_data(PS2_DAT),
        .movement(keyboard_moves), .fire(keyboard_fire), .start_event(keyboard_start)
    );

    arena_game game (
        .clk(CLOCK_50), .reset(reset), .frame_tick(frame_tick),
        .move_up(moves[0]), .move_right(moves[1]), .move_down(moves[2]), .move_left(moves[3]),
        .fire(keyboard_fire || controls[3]), .start(pending_start || start_event),
        .game_state, .player_x, .player_y, .enemy0_x, .enemy0_y, .enemy1_x, .enemy1_y,
        .shot_x, .shot_y, .player_heading, .enemy0_heading, .enemy1_heading,
        .shot_active, .enemy0_alive, .enemy1_alive, .shields, .wave, .score,
        .hazard0_active, .hazard1_active, .hazard0_x, .hazard0_y, .hazard1_x, .hazard1_y
    );

    arena_pixels renderer (
        .pixel_x(x), .pixel_y(y), .visible(visible),
        .game_state, .player_x, .player_y, .enemy0_x, .enemy0_y, .enemy1_x, .enemy1_y,
        .shot_x, .shot_y, .player_heading, .enemy0_heading, .enemy1_heading,
        .shot_active, .enemy0_alive, .enemy1_alive, .shields, .wave, .score,
        .hazard0_active, .hazard1_active, .hazard0_x, .hazard0_y, .hazard1_x, .hazard1_y,
        .red, .green, .blue
    );
endmodule
