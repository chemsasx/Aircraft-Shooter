// The screen and objects are made SMALL with parameters so the simulation is
// short (same logic, smaller numbers):
//   screen 32 x 24, player 4 x 4, boss 4 x 2, all bullets 1 x 2
//   MAX_HP = 2, each HP point = 2 px, bar height 1
//   -> bars are 4 px wide, start at x = (32 - 4) / 2 = 14,
//      boss bar at y = 4, player bar at y = 24 - 1 - 4 = 19
//
// Small test files (in this folder):
//   tb_pictures.hex : player 4 x 4 (words 0..15), then boss 4 x 2 (words 16..23),
//                     then boss bullet 1 x 2 (words 24..25, both 1e0 orange)
//        player  T W W T      boss  G G G G     T = 1c7 transparent (not drawn)
//                W C C W            T G G T     W = 1ff white, C = 03f cyan
//                W C C W                        G = 124 grey
//                T W W T
//        -> the player prints 12 pixels, the boss prints 6 pixels
//   tb_text.hex : small texts, all 2 rows high, one after another:
//        start 3 x 2 (1 0 1 / 0 1 0), restart 4 x 2 (1 0 0 1 / 0 1 1 0),
//        title 2 x 2 (1 1 / 1 1), win 2 x 2 (1 0 / 0 1), lose 2 x 2 (0 1 / 1 0)
//        two lines, gap 1: upper line y = (24 - 5)/2 = 9, lower line y = 9 + 2 + 1 = 12
//        end screen with player_won = 1:
//          "win"     at x = (32-2)/2 = 15: (15,9) (16,10) in green
//          "restart" at x = (32-4)/2 = 14: (14,12) (17,12) (15,13) (16,13) in white
//   tb_bg_8x6.hex : background, one word per 4 x 4 block (8 x 6 words).
//        word = block_row * 8 + block_col, so an ERASED pixel (x, y) has
//        colour (y/4) * 8 + (x/4). Example: (5,10) -> 2*8 + 1 = 17 = 000010001
//
// frame_tick is given by hand (one 1-clock pulse per "frame").
// Every pixel comes out of draw_rect one clock after it is counted
// (the ROMs need one clock), so the last pixel of a rectangle is printed
// in the same clock as "done".
// Only bullet 1 of each side is used, bullets 2 and 3 stay inactive.
//
// Colours in the Transcript:
// 111111111 = white, 000111111 = cyan (player)   100100100 = grey (boss)
// 011111111 = cyan-blue (p bullet)  111100000 = orange (b bullet picture)
// 111000000 = red (boss HP left) 000100111 = blue (player HP)  010010010 = grey (HP lost)
// anything else while erasing = background word (y/4)*8 + (x/4)
//
// What should happen (scene = GAME_SCREEN for frames 1..4):
//   after reset : the whole 32x24 screen is painted with the background (not printed)
//   FRAME 1 : player at (5,10), boss at (20,8), both HP = 2
//             -> erase old player (0,0) 4x4 and old boss (0,0) 4x2: colour 0 (block 0,0)
//                draw boss (6 px), player (12 px), boss bar 4 px red, player bar 4 px blue
//   FRAME 2 : player moves to (6,10), player bullet at (7,5), boss bullet at (22,12)
//             -> erase player at (5,10): colours 17, 18 (rows 10,11) and 25, 26 (rows 12,13)
//                boss NOT erased (did not move)
//                draw boss, p bullet (7,5)(7,6), b bullet (22,12)(22,13), player, bars
//   FRAME 3 : boss moves to (21,8), p bullet to (7,4), b bullet to (22,14), boss HP = 1
//             -> erase boss at (20,8): colour 21; erase p bullet (7,5)(7,6): colour 9;
//                erase b bullet (22,12)(22,13): colour 29
//                draw everything at the new places,
//                boss bar = 2 px red (14,4)(15,4) + 2 px grey (16,4)(17,4)
//   FRAME 4 : both bullets disappear, player HP = 1
//             -> erase p bullet (7,4)(7,5): colour 9; erase b bullet (22,14)(22,15): colour 29
//                draw boss and player again,
//                player bar = 2 px blue (14,19)(15,19) + 2 px grey (16,19)(17,19)
// (the aim line / laser inputs stay 0 here: steps 8 and 10 are always skipped;
//  laser.v has its own testbench, tb_laser.v)
//   FRAME 5 : scene -> END_SCREEN
//             -> the whole screen is painted with the background again (not printed)
//   FRAME 6 : END_SCREEN, player_won = 1
//             -> no boss, no player, no bars: "win" text (2 green pixels)
//                then the restart text (4 white pixels)
// ============================================================================
`timescale 1ns / 1ns

module tb_display;

    reg        clk, resetn, frame_tick;
    reg  [1:0] scene;
    reg        player_won;
    reg  [9:0] p_x, b_x;
    reg  [8:0] p_y, b_y;
    reg  [9:0] p_bullet_x_1, b_bullet_x_1;
    reg  [8:0] p_bullet_y_1, b_bullet_y_1;
    reg        p_bullet_active_1, b_bullet_active_1;
    reg  [1:0] p_hp, b_hp;              // HP_W = 2

    wire       vga_plot;
    wire [9:0] vga_x;
    wire [8:0] vga_y;
    wire [8:0] vga_colour;

    localparam START_SCREEN = 2'd0, GAME_SCREEN = 2'd1, END_SCREEN = 2'd2;

    // device under test, with a small screen, small objects and small pictures
    display #(
        .SCREEN_WIDTH(32),         .SCREEN_HEIGHT(24),
        .PLAYER_WIDTH(4),          .PLAYER_HEIGHT(4),
        .PLAYER_BULLET_WIDTH(1),   .PLAYER_BULLET_HEIGHT(2),
        .BOSS_WIDTH(4),            .BOSS_HEIGHT(2),
        .BOSS_BULLET_WIDTH(1),     .BOSS_BULLET_HEIGHT(2),
        .HP_W(2), .MAX_HP(2), .HP_UNIT_W(2), .BAR_H(1),
        .PICTURE_AW(5), .PICTURE_FILE("tb_pictures.hex"),             // 16 + 8 + 2 = 26 words
        .START_TEXT_WIDTH(3), .RESTART_TEXT_WIDTH(4), .TEXT_HEIGHT(2),
        .TITLE_TEXT_WIDTH(2), .WIN_TEXT_WIDTH(2), .LOSE_TEXT_WIDTH(2), .TEXT_GAP(1),
        .TEXT_FILE("tb_text.hex"),                                     // 6 + 8 + 4 + 4 + 4 = 26 bits
        .BG_AW(6), .BG_SHIFT(2), .BG_FILE("tb_bg_8x6.hex")            // 8 * 6 = 48 words
    ) dut (
        .clk(clk), .resetn(resetn), .frame_tick(frame_tick), .scene(scene), .player_won(player_won),
        .p_x(p_x), .p_y(p_y),
        .p_bullet_x_1(p_bullet_x_1), .p_bullet_y_1(p_bullet_y_1), .p_bullet_active_1(p_bullet_active_1),
        .p_bullet_x_2(10'd0), .p_bullet_y_2(9'd0), .p_bullet_active_2(1'b0),
        .p_bullet_x_3(10'd0), .p_bullet_y_3(9'd0), .p_bullet_active_3(1'b0),
        .b_x(b_x), .b_y(b_y),
        .b_bullet_x_1(b_bullet_x_1), .b_bullet_y_1(b_bullet_y_1), .b_bullet_active_1(b_bullet_active_1),
        .b_bullet_x_2(10'd0), .b_bullet_y_2(9'd0), .b_bullet_active_2(1'b0),
        .b_bullet_x_3(10'd0), .b_bullet_y_3(9'd0), .b_bullet_active_3(1'b0),
        .p_hp(p_hp), .b_hp(b_hp),
        .beam_active(1'b0), .beam_is_laser(1'b0),                       // no aim line / laser here
        .beam_x(10'd0), .beam_y(9'd0), .beam_w(10'd0), .beam_h(9'd0),  // (tested in tb_laser)
        .vga_plot(vga_plot), .vga_x(vga_x), .vga_y(vga_y), .vga_colour(vga_colour)
    );

    // 50 MHz clock: period 20 ns
    initial clk = 0;
    always #10 clk = ~clk;

    // print pixels, but not the 768 pixels of a full-screen clear
    reg show_pixels;
    always @(posedge clk)
        if (vga_plot && show_pixels)
            $display("%t  plot (%0d, %0d)  colour = %b", $time, vga_x, vga_y, vga_colour);

    initial begin
        // reset, nothing on screen
        resetn = 0;  frame_tick = 0;  show_pixels = 0;  scene = GAME_SCREEN;  player_won = 0;
        p_x = 0;  p_y = 0;  b_x = 0;  b_y = 0;
        p_bullet_x_1 = 0;  p_bullet_y_1 = 0;  p_bullet_active_1 = 0;
        b_bullet_x_1 = 0;  b_bullet_y_1 = 0;  b_bullet_active_1 = 0;
        p_hp = 2;  b_hp = 2;
        @(negedge clk);  @(negedge clk);
        resetn = 1;

        // wait for the full-screen clear (32 * 24 = 768 pixels)
        repeat (1000) @(negedge clk);
        show_pixels = 1;

        // FRAME 1: player and boss appear
        $display("---- FRAME 1: player at (5,10), boss at (20,8), HP 2 / 2 ----");
        p_x = 5;  p_y = 10;  b_x = 20;  b_y = 8;
        frame_tick = 1;  @(negedge clk);  frame_tick = 0;   // 1-clock pulse
        repeat (300) @(negedge clk);

        // FRAME 2: player moves right by 1, one bullet of each side appears
        $display("---- FRAME 2: player to (6,10), p bullet at (7,5), b bullet at (22,12) ----");
        p_x = 6;
        p_bullet_x_1 = 7;   p_bullet_y_1 = 5;   p_bullet_active_1 = 1;
        b_bullet_x_1 = 22;  b_bullet_y_1 = 12;  b_bullet_active_1 = 1;
        frame_tick = 1;  @(negedge clk);  frame_tick = 0;
        repeat (300) @(negedge clk);

        // FRAME 3: boss moves, bullets move, boss loses 1 HP
        $display("---- FRAME 3: boss to (21,8), p bullet to (7,4), b bullet to (22,14), boss HP 1 ----");
        b_x = 21;  p_bullet_y_1 = 4;  b_bullet_y_1 = 14;  b_hp = 1;
        frame_tick = 1;  @(negedge clk);  frame_tick = 0;
        repeat (300) @(negedge clk);

        // FRAME 4: bullets disappear, player loses 1 HP
        $display("---- FRAME 4: bullets disappear, player HP 1 ----");
        p_bullet_active_1 = 0;  b_bullet_active_1 = 0;  p_hp = 1;
        frame_tick = 1;  @(negedge clk);  frame_tick = 0;
        repeat (300) @(negedge clk);

        // FRAME 5: the game ends -> the whole screen is cleared (not printed)
        $display("---- FRAME 5: scene -> END_SCREEN, full-screen clear (not printed) ----");
        scene = END_SCREEN;  player_won = 1;  show_pixels = 0;
        frame_tick = 1;  @(negedge clk);  frame_tick = 0;
        repeat (1000) @(negedge clk);
        show_pixels = 1;

        // FRAME 6: end screen: only the restart text
        $display("---- FRAME 6: END_SCREEN, win text (2 green pixels) + restart text (4 white pixels) ----");
        frame_tick = 1;  @(negedge clk);  frame_tick = 0;
        repeat (300) @(negedge clk);

        $display("---- finished ----");
        $stop;
    end

endmodule
