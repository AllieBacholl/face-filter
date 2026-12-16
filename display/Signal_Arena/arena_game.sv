module arena_game (
    input  logic       clk, reset, frame_tick,
    input  logic       move_up, move_down, move_left, move_right, fire, start,
    output logic [1:0] game_state,
    output logic [3:0] player_x, player_y, enemy0_x, enemy0_y, enemy1_x, enemy1_y,
    output logic [3:0] shot_x, shot_y,
    output logic [1:0] player_heading, enemy0_heading, enemy1_heading,
    output logic       shot_active, enemy0_alive, enemy1_alive,
    output logic [2:0] shields, wave,
    output logic [7:0] score,
    output logic       hazard0_active, hazard1_active,
    output logic [3:0] hazard0_x, hazard0_y, hazard1_x, hazard1_y
);
    localparam logic [1:0] READY = 2'd0, ACTIVE = 2'd1, VICTORY = 2'd2, DEFEAT = 2'd3;
    localparam logic [1:0] NORTH = 2'd0, EAST = 2'd1, SOUTH = 2'd2, WEST = 2'd3;
    localparam logic [2:0] INITIAL_SHIELDS = 3'd3, MAX_SHIELDS = 3'd4, FINAL_WAVE = 3'd3;

    `include "arena_map.svh"

    typedef struct packed {
        logic [3:0] x, y;
    } cell_t;

    typedef struct packed {
        cell_t      position;
        logic [1:0] heading;
        logic       alive;
    } enemy_t;

    typedef struct packed {
        cell_t      position;
        logic [1:0] heading;
        logic       active;
    } projectile_t;

    typedef struct packed {
        logic [1:0]  mode;
        logic [2:0]  wave, shields;
        logic [7:0]  score;
        cell_t       player;
        logic [1:0]  player_heading;
        enemy_t      sentry, hunter;
        logic        sentry_south;
        projectile_t shot, sentry_shot, hunter_shot;
        logic [2:0]  move_wait;
        logic [1:0]  projectile_wait;
        logic [3:0]  enemy_move_wait;
        logic [5:0]  sentry_fire_wait, hunter_fire_wait, shield_wait;
    } game_t;

    game_t current;
    logic start_held;

    function automatic game_t new_wave(
        input logic [2:0] wave_number,
        input logic [2:0] shield_count,
        input logic [7:0] points
    );
        game_t board;
        board = '0;
        board.mode = ACTIVE;
        board.wave = wave_number;
        board.shields = shield_count;
        board.score = points;
        board.player = {4'd2, 4'd6};
        board.player_heading = EAST;
        board.sentry = {{4'd13, 4'd3}, SOUTH, 1'b1};
        board.hunter = {{4'd13, 4'd8}, WEST, 1'b1};
        board.sentry_south = 1'b1;
        board.enemy_move_wait = 4'd10;
        board.sentry_fire_wait = 6'd28;
        board.hunter_fire_wait = 6'd43;
        return board;
    endfunction

    function automatic game_t ready_board();
        game_t board;
        board = new_wave(3'd1, INITIAL_SHIELDS, 8'd0);
        board.mode = READY;
        return board;
    endfunction

    function automatic cell_t adjacent(input cell_t position, input logic [1:0] heading);
        cell_t target;
        target = position;
        case (heading)
            NORTH: if (position.y != 4'd0)  target.y = position.y - 4'd1;
            EAST:  if (position.x != 4'd15) target.x = position.x + 4'd1;
            SOUTH: if (position.y != 4'd11) target.y = position.y + 4'd1;
            WEST:  if (position.x != 4'd0)  target.x = position.x - 4'd1;
        endcase
        return target;
    endfunction

    function automatic logic can_enter(input cell_t origin, input cell_t target);
        return (origin != target) && !arena_wall(target.x, target.y);
    endfunction

    function automatic logic open_for_enemy(
        input cell_t origin, target, player, other_position,
        input logic other_alive
    );
        return can_enter(origin, target) && (target != player) &&
               !(other_alive && (target == other_position));
    endfunction

    function automatic logic [1:0] aim_at(input cell_t origin, target);
        logic [3:0] dx, dy;
        dx = (target.x >= origin.x) ? target.x - origin.x : origin.x - target.x;
        dy = (target.y >= origin.y) ? target.y - origin.y : origin.y - target.y;
        if (dx >= dy)
            return (target.x >= origin.x) ? EAST : WEST;
        return (target.y >= origin.y) ? SOUTH : NORTH;
    endfunction

    function automatic enemy_t move_sentry(
        input enemy_t sentry,
        input cell_t player, other_position,
        input logic other_alive, patrol_south
    );
        enemy_t next_sentry;
        cell_t target;
        next_sentry = sentry;
        next_sentry.heading = patrol_south ? SOUTH : NORTH;
        if ((sentry.position.y <= 4'd1) || (sentry.position.y >= 4'd5))
            next_sentry.heading = (sentry.position.y <= 4'd1) ? SOUTH : NORTH;

        target = adjacent(sentry.position, next_sentry.heading);
        if (open_for_enemy(sentry.position, target, player, other_position, other_alive))
            next_sentry.position = target;
        else
            next_sentry.heading = next_sentry.heading ^ 2'b10;
        return next_sentry;
    endfunction

    function automatic enemy_t move_hunter(
        input enemy_t hunter,
        input cell_t player, other_position,
        input logic other_alive
    );
        enemy_t next_hunter;
        cell_t target;
        logic [1:0] direct, alternate;
        next_hunter = hunter;
        direct = aim_at(hunter.position, player);
        // Try the other axis when a wall blocks the direct route.
        if (direct == EAST || direct == WEST)
            alternate = (player.y < hunter.position.y) ? NORTH : SOUTH;
        else
            alternate = (player.x < hunter.position.x) ? WEST : EAST;

        target = adjacent(hunter.position, direct);
        if (open_for_enemy(hunter.position, target, player, other_position, other_alive)) begin
            next_hunter.heading = direct;
            next_hunter.position = target;
        end else begin
            target = adjacent(hunter.position, alternate);
            if (open_for_enemy(hunter.position, target, player, other_position, other_alive)) begin
                next_hunter.heading = alternate;
                next_hunter.position = target;
            end else begin
                alternate = alternate ^ 2'b10;
                target = adjacent(hunter.position, alternate);
                if (open_for_enemy(hunter.position, target, player, other_position, other_alive)) begin
                    next_hunter.heading = alternate;
                    next_hunter.position = target;
                end
            end
        end
        return next_hunter;
    endfunction

    function automatic projectile_t fire_from(input cell_t origin, input logic [1:0] heading);
        projectile_t projectile;
        projectile.position = adjacent(origin, heading);
        projectile.heading = heading;
        projectile.active = can_enter(origin, projectile.position);
        return projectile;
    endfunction

    function automatic projectile_t advance_projectile(input projectile_t projectile);
        if (projectile.active)
            return fire_from(projectile.position, projectile.heading);
        return projectile;
    endfunction

    function automatic logic projectile_hits(
        input cell_t old_position, new_position, target,
        input logic old_active, new_active
    );
        // An actor can step into the old cell on the same frame that a shot moves.
        return (old_active && (old_position == target)) || (new_active && (new_position == target));
    endfunction

    function automatic game_t play_frame(
        input game_t board,
        input logic up_pressed, down_pressed, left_pressed, right_pressed, fire_pressed
    );
        game_t next_board;
        cell_t target;
        logic has_direction, hunter_aligned, sentry_hit, hunter_hit;
        logic [1:0] requested_heading;

        next_board = board;
        has_direction = 1'b1;
        requested_heading = board.player_heading;
        if (up_pressed != down_pressed)
            requested_heading = up_pressed ? NORTH : SOUTH;
        else if (left_pressed != right_pressed)
            requested_heading = left_pressed ? WEST : EAST;
        else
            has_direction = 1'b0;

        next_board.player_heading = requested_heading;
        if (board.move_wait != 3'd0)
            next_board.move_wait = board.move_wait - 3'd1;
        else if (has_direction) begin
            next_board.move_wait = 3'd5;
            target = adjacent(board.player, requested_heading);
            if (can_enter(board.player, target) &&
                !(board.sentry.alive && (target == board.sentry.position)) &&
                !(board.hunter.alive && (target == board.hunter.position)))
                next_board.player = target;
        end

        if (board.enemy_move_wait != 4'd0)
            next_board.enemy_move_wait = board.enemy_move_wait - 4'd1;
        else begin
            case (board.wave)
                3'd1: next_board.enemy_move_wait = 4'd13;
                3'd2: next_board.enemy_move_wait = 4'd11;
                default: next_board.enemy_move_wait = 4'd9;
            endcase
            if (board.sentry.alive) begin
                next_board.sentry = move_sentry(board.sentry, next_board.player,
                                               board.hunter.position, board.hunter.alive, board.sentry_south);
                next_board.sentry_south = (next_board.sentry.heading == SOUTH);
            end
            if (board.hunter.alive)
                next_board.hunter = move_hunter(board.hunter, next_board.player,
                                               next_board.sentry.position, next_board.sentry.alive);
        end

        if (board.projectile_wait != 2'd0)
            next_board.projectile_wait = board.projectile_wait - 2'd1;
        else begin
            next_board.projectile_wait = 2'd2;
            next_board.shot = advance_projectile(board.shot);
            next_board.sentry_shot = advance_projectile(board.sentry_shot);
            next_board.hunter_shot = advance_projectile(board.hunter_shot);
        end

        if (fire_pressed && !board.shot.active)
            next_board.shot = fire_from(next_board.player, next_board.player_heading);

        if (board.sentry_fire_wait != 6'd0)
            next_board.sentry_fire_wait = board.sentry_fire_wait - 6'd1;
        else if (board.sentry.alive && !board.sentry_shot.active) begin
            next_board.sentry_fire_wait = (board.wave == 3'd1) ? 6'd49 : 6'd39;
            next_board.sentry.heading = aim_at(next_board.sentry.position, next_board.player);
            next_board.sentry_shot = fire_from(next_board.sentry.position,
                                               next_board.sentry.heading);
        end

        hunter_aligned = (next_board.hunter.position.x == next_board.player.x) ||
                         (next_board.hunter.position.y == next_board.player.y);
        if (board.hunter_fire_wait != 6'd0)
            next_board.hunter_fire_wait = board.hunter_fire_wait - 6'd1;
        else if (board.hunter.alive && !board.hunter_shot.active && hunter_aligned) begin
            next_board.hunter_fire_wait = (board.wave == 3'd3) ? 6'd27 : 6'd37;
            next_board.hunter.heading = aim_at(next_board.hunter.position, next_board.player);
            next_board.hunter_shot = fire_from(next_board.hunter.position,
                                               next_board.hunter.heading);
        end

        if (next_board.sentry.alive &&
            projectile_hits(board.shot.position, next_board.shot.position, next_board.sentry.position,
                            board.shot.active, next_board.shot.active)) begin
            next_board.sentry.alive = 1'b0;
            next_board.shot.active = 1'b0;
            next_board.score = board.score + 8'd10;
        end else if (next_board.hunter.alive &&
                     projectile_hits(board.shot.position, next_board.shot.position, next_board.hunter.position,
                                     board.shot.active, next_board.shot.active)) begin
            next_board.hunter.alive = 1'b0;
            next_board.shot.active = 1'b0;
            next_board.score = board.score + 8'd10;
        end

        sentry_hit = projectile_hits(board.sentry_shot.position, next_board.sentry_shot.position,
                                     next_board.player, board.sentry_shot.active, next_board.sentry_shot.active);
        hunter_hit = projectile_hits(board.hunter_shot.position, next_board.hunter_shot.position,
                                     next_board.player, board.hunter_shot.active, next_board.hunter_shot.active);
        if (sentry_hit)
            next_board.sentry_shot.active = 1'b0;
        if (hunter_hit)
            next_board.hunter_shot.active = 1'b0;
        if (board.shield_wait != 6'd0)
            next_board.shield_wait = board.shield_wait - 6'd1;
        else if (sentry_hit || hunter_hit) begin
            next_board.shields = board.shields - 3'd1;
            next_board.shield_wait = 6'd42;
        end

        if (next_board.shields == 3'd0) begin
            next_board.mode = DEFEAT;
            next_board.shot.active = 1'b0;
            next_board.sentry_shot.active = 1'b0;
            next_board.hunter_shot.active = 1'b0;
        end else if (!next_board.sentry.alive && !next_board.hunter.alive) begin
            next_board.score = next_board.score + 8'd5;
            if (board.wave == FINAL_WAVE) begin
                next_board.mode = VICTORY;
                next_board.sentry_shot.active = 1'b0;
                next_board.hunter_shot.active = 1'b0;
            end else begin
                if (next_board.shields < MAX_SHIELDS)
                    next_board.shields = next_board.shields + 3'd1;
                next_board = new_wave(board.wave + 3'd1, next_board.shields, next_board.score);
            end
        end
        return next_board;
    endfunction

    always_ff @(posedge clk) begin
        if (reset) begin
            current <= ready_board();
            start_held <= 1'b0;
        end else if (frame_tick) begin
            if (start && !start_held)
                current <= new_wave(3'd1, INITIAL_SHIELDS, 8'd0);
            else if (current.mode == ACTIVE)
                current <= play_frame(current, move_up, move_down, move_left, move_right, fire);
            start_held <= start;
        end
    end

    assign game_state = current.mode;
    assign wave = current.wave;
    assign shields = current.shields;
    assign score = current.score;
    assign {player_x, player_y} = current.player;
    assign player_heading = current.player_heading;
    assign {enemy0_x, enemy0_y} = current.sentry.position;
    assign enemy0_heading = current.sentry.heading;
    assign enemy0_alive = current.sentry.alive;
    assign {enemy1_x, enemy1_y} = current.hunter.position;
    assign enemy1_heading = current.hunter.heading;
    assign enemy1_alive = current.hunter.alive;
    assign {shot_x, shot_y} = current.shot.position;
    assign shot_active = current.shot.active;
    assign {hazard0_x, hazard0_y} = current.sentry_shot.position;
    assign hazard0_active = current.sentry_shot.active;
    assign {hazard1_x, hazard1_y} = current.hunter_shot.position;
    assign hazard1_active = current.hunter_shot.active;
endmodule
