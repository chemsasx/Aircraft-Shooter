// ============================================================================
// game_fsm.v  -  which screen (scene) the game is on
// ----------------------------------------------------------------------------
//   START_SCREEN : background + "CLICK TO START" + the player (can move).
//                  No boss, no bullets, no HP bars.
//                  left click -> GAME_SCREEN
//   GAME_SCREEN  : the normal game on the background.
//                  player HP = 0 or boss HP = 0 -> END_SCREEN
//   END_SCREEN   : background + "CLICK TO RESTART" only.
//                  left click -> GAME_SCREEN (a new game)
//
// playing = 1 only in GAME_SCREEN. top.v uses it to
//   - hold the boss, boss bullets and player bullets in reset when not playing
//     (so they start fresh at every new game, and the click that starts the
//     game does not fire a bullet)
//   - keep both HP full when not playing (hp_update restart)
// playing is a register (not decoded from state) so it never glitches.
// ============================================================================
module game_fsm (
    input clk,
    input resetn,
    input left_click, // 1-clock pulse from mouse_decoder
    input p_dead, // player HP = 0
    input b_dead, // boss HP = 0
    output reg [1:0] state, // current scene, to display
    output reg playing // 1 = GAME_SCREEN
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
        end
        else begin
            state <= next_state;
            playing <= (next_state == GAME_SCREEN);
        end
    end

endmodule
