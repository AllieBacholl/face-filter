module arena_keyboard (
    input  logic       clk, reset,
    input  logic       keyboard_clock, keyboard_data,
    output logic [3:0] movement,
    output logic       fire, start_event
);
    localparam logic [18:0] TIMEOUT = 19'd500000;

    logic [1:0] clock_sync, data_sync;
    logic [7:0] clock_samples;
    logic       filtered_clock;
    logic [18:0] idle_cycles;
    logic [3:0] bit_count;
    logic [7:0] scan_code;
    logic       odd_parity, extended, released;
    logic [3:0] arrows, wasd;
    logic [1:0] enter_held;

    wire falling_edge = filtered_clock && (clock_samples == 8'h00);
    assign movement = arrows | wasd;

    always_ff @(posedge clk) begin
        if (reset) begin
            clock_sync     <= '1;
            data_sync      <= '1;
            clock_samples  <= '1;
            filtered_clock <= 1'b1;
        end else begin
            clock_sync    <= {clock_sync[0], keyboard_clock};
            data_sync     <= {data_sync[0], keyboard_data};
            clock_samples <= {clock_samples[6:0], clock_sync[1]};
            if (clock_samples == 8'h00 || clock_samples == 8'hff)
                filtered_clock <= clock_samples[0];
        end
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            idle_cycles <= '0;
            bit_count   <= '0;
            scan_code   <= '0;
            odd_parity  <= 1'b0;
            extended    <= 1'b0;
            released    <= 1'b0;
            arrows      <= '0;
            wasd        <= '0;
            fire        <= 1'b0;
            enter_held  <= '0;
            start_event <= 1'b0;
        end else begin
            start_event <= 1'b0;
            if (falling_edge) begin
                idle_cycles <= '0;
                case (bit_count)
                    4'd0: if (!data_sync[1]) bit_count <= 4'd1;
                    4'd9: begin
                        odd_parity <= ^{scan_code, data_sync[1]};
                        bit_count  <= 4'd10;
                    end
                    4'd10: begin
                        bit_count <= '0;
                        if (!odd_parity || !data_sync[1]) begin
                            extended <= 1'b0;
                            released <= 1'b0;
                        end else if (scan_code == 8'he0) begin
                            extended <= 1'b1;
                        end else if (scan_code == 8'hf0) begin
                            released <= 1'b1;
                        end else begin
                            extended <= 1'b0;
                            released <= 1'b0;
                            case ({extended, scan_code})
                                9'h175: arrows[0] <= !released;
                                9'h174: arrows[1] <= !released;
                                9'h172: arrows[2] <= !released;
                                9'h16b: arrows[3] <= !released;
                                9'h01d: wasd[0]   <= !released;
                                9'h023: wasd[1]   <= !released;
                                9'h01b: wasd[2]   <= !released;
                                9'h01c: wasd[3]   <= !released;
                                9'h029: fire      <= !released;
                                9'h05a, 9'h15a: begin
                                    start_event          <= !released && !enter_held[extended];
                                    enter_held[extended] <= !released;
                                end
                                default: ;
                            endcase
                        end
                    end
                    default: begin
                        scan_code <= {data_sync[1], scan_code[7:1]};
                        bit_count <= bit_count + 4'd1;
                    end
                endcase
            end else if (bit_count != 0 || extended || released) begin
                if (idle_cycles == TIMEOUT) begin
                    bit_count <= '0;
                    extended  <= 1'b0;
                    released  <= 1'b0;
                end else begin
                    idle_cycles <= idle_cycles + 19'd1;
                end
            end
        end
    end
endmodule
