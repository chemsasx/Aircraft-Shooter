// ============================================================================
// tb_game_fsm.v  -  testbench for game_fsm (scene FSM)
// ----------------------------------------------------------------------------
// state: 0 = START_SCREEN, 1 = GAME_SCREEN, 2 = END_SCREEN
//
// What should happen:
//   after reset                 : state 0, playing 0
//   TEST 1: boss dies at start  : still state 0 (HP only matters in the game)
//   TEST 2: left click          : state 1, playing 1
//   TEST 3: another left click  : still state 1 (a click in the game just fires)
//   TEST 4: boss HP = 0         : state 2, playing 0, player_won 1 ("YOU WIN!")
//   TEST 5: left click          : state 1 again (new game), playing 1, player_won still 1
//   TEST 6: player HP = 0       : state 2, playing 0, player_won 0 ("YOU LOSE!")
// ============================================================================
`timescale 1ns / 1ns

module tb_game_fsm;

    reg  clk, resetn, left_click, p_dead, b_dead;
    wire [1:0] state;
    wire playing, player_won;

    game_fsm dut (
        .clk(clk), .resetn(resetn), .left_click(left_click),
        .p_dead(p_dead), .b_dead(b_dead),
        .state(state), .playing(playing), .player_won(player_won)
    );

    // 50 MHz clock: period 20 ns
    initial clk = 0;
    always #10 clk = ~clk;

    initial begin
        resetn = 0;  left_click = 0;  p_dead = 0;  b_dead = 0;
        @(negedge clk);  @(negedge clk);
        resetn = 1;
        @(negedge clk);
        $display("%t  after reset: state = %0d, playing = %b, player_won = %b", $time, state, playing, player_won);

        b_dead = 1;  repeat (2) @(negedge clk);  b_dead = 0;   // HP = 0 on the start screen
        $display("%t  TEST 1 boss dead at start: state = %0d, playing = %b, player_won = %b", $time, state, playing, player_won);

        left_click = 1;  @(negedge clk);  left_click = 0;      // 1-clock click
        @(negedge clk);
        $display("%t  TEST 2 click: state = %0d, playing = %b, player_won = %b", $time, state, playing, player_won);

        left_click = 1;  @(negedge clk);  left_click = 0;
        @(negedge clk);
        $display("%t  TEST 3 click in game: state = %0d, playing = %b, player_won = %b", $time, state, playing, player_won);

        b_dead = 1;  @(negedge clk);  b_dead = 0;              // boss HP reaches 0
        @(negedge clk);
        $display("%t  TEST 4 boss dead: state = %0d, playing = %b, player_won = %b", $time, state, playing, player_won);

        left_click = 1;  @(negedge clk);  left_click = 0;
        @(negedge clk);
        $display("%t  TEST 5 click to restart: state = %0d, playing = %b, player_won = %b", $time, state, playing, player_won);

        p_dead = 1;  @(negedge clk);  p_dead = 0;              // player HP reaches 0
        @(negedge clk);
        $display("%t  TEST 6 player dead: state = %0d, playing = %b, player_won = %b", $time, state, playing, player_won);

        $display("---- finished ----");
        $stop;
    end

endmodule
