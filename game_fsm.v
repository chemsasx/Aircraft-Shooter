module game_fsm (
    input clk,
    input resetn,
    input left_click, // 1-clock pulse from mouse_decoder
    input p_dead, // player HP = 0
    input b_dead, // boss HP = 0
    output reg [1:0] state, // current scene, to display
    output reg playing, // 1 = GAME_SCREEN
    output reg player_won // who won the last game, to display
);

    localparam START_SCREEN = 2'd0,
               GAME_SCREEN = 2'd1,
               END_SCREEN = 2'd2;

    reg [1:0] next_state;

    always @(*) begin
        next_state = state; // default: stay
        case (state)
            START_SCREEN: if (left_click)        next_state = GAME_SCREEN;
            GAME_SCREEN:  if (p_dead || b_dead)  next_state = END_SCREEN;
            END_SCREEN:   if (left_click)        next_state = GAME_SCREEN;
            default:                             next_state = START_SCREEN;
        endcase
    end

    always @(posedge clk) begin
        if (!resetn) begin
            state <= START_SCREEN;
            playing <= 1'b0;
            player_won <= 1'b0;
        end
        else begin
            state <= next_state;
            playing <= (next_state == GAME_SCREEN);

            // the game ends: remember the winner (kept until the next game ends)
            if (state == GAME_SCREEN && b_dead)
                player_won <= 1'b1;
            else if (state == GAME_SCREEN && p_dead)
                player_won <= 1'b0;
        end
    end

endmodule
