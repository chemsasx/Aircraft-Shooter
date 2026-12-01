// ============================================================================
// tb_laser.v  -  testbench for laser (aim line, laser, cooldown, laser hit)
// ----------------------------------------------------------------------------
// Small numbers:
//   player 4 wide  -> nose x = p_x + 2
//   boss 6 x 3 at (10,2) -> covers x 10..15, y 2..4, bottom edge y = 5
//   aim line 2 wide (x = nose - 1), laser 4 wide (x = nose - 2)
//   laser shown 3 frames, cooldown 6 frames
// frame_tick is given by hand (one 1-clock pulse per "frame").
//
// What should happen (beam = x, y, w, h):
//   TEST 1: aim, player (10,20), boss in front -> thin line 11, 5, 2, 15  (stops at the boss)
//   TEST 2: aim, player (20,20), no boss       -> thin line 21, 0, 2, 20  (to the top)
//   TEST 3: fire at (10,20)                    -> laser_hit 1 clock, laser 10, 5, 4, 15, ready = 0
//   TEST 4: player moves to (20,20), 2 frames  -> laser stays at 10, 5, 4, 15
//   TEST 5: 1 more frame (3 in total)          -> laser gone, thin line 21, 0, 2, 20
//   TEST 6: fire again (cooldown not finished) -> ignored: no hit, still the thin line
//   TEST 7: 3 more frames (6 in total), fire   -> ready = 1 before, laser 20, 0, 4, 20, NO hit
//                                                 (no boss in front)
//   TEST 8: right button released, 3 frames    -> beam_active = 0
// ============================================================================
`timescale 1ns / 1ns

module tb_laser;

    reg        clk, resetn, frame_tick, aim_active, laser_fire;
    reg  [9:0] p_x, b_x;
    reg  [8:0] p_y, b_y;

    wire       beam_active, beam_is_laser, laser_hit, laser_ready;
    wire [9:0] beam_x, beam_w;
    wire [8:0] beam_y, beam_h;

    laser #(
        .PLAYER_WIDTH(4), .BOSS_WIDTH(6), .BOSS_HEIGHT(3),
        .AIM_WIDTH(2), .LASER_WIDTH(4),
        .SHOW_FRAMES(3), .COOLDOWN_FRAMES(6), .COUNT_W(4)
    ) dut (
        .clk(clk), .resetn(resetn), .frame_tick(frame_tick),
        .aim_active(aim_active), .laser_fire(laser_fire),
        .p_x(p_x), .p_y(p_y), .b_x(b_x), .b_y(b_y),
        .beam_active(beam_active), .beam_is_laser(beam_is_laser),
        .beam_x(beam_x), .beam_y(beam_y), .beam_w(beam_w), .beam_h(beam_h),
        .laser_hit(laser_hit), .laser_ready(laser_ready)
    );

    // 50 MHz clock: period 20 ns
    initial clk = 0;
    always #10 clk = ~clk;

    // print every laser hit
    always @(posedge clk)
        if (laser_hit) $display("%t      laser_hit (boss loses 1 HP)", $time);

    initial begin
        resetn = 0;  frame_tick = 0;  aim_active = 0;  laser_fire = 0;
        p_x = 10;  p_y = 20;  b_x = 10;  b_y = 2;
        @(negedge clk);  @(negedge clk);
        resetn = 1;
        @(negedge clk);

        aim_active = 1;  @(negedge clk);
        $display("TEST 1 aim, boss in front : active %b laser %b  x %0d y %0d w %0d h %0d  ready %b",
                 beam_active, beam_is_laser, beam_x, beam_y, beam_w, beam_h, laser_ready);

        p_x = 20;  @(negedge clk);
        $display("TEST 2 aim, no boss       : active %b laser %b  x %0d y %0d w %0d h %0d  ready %b",
                 beam_active, beam_is_laser, beam_x, beam_y, beam_w, beam_h, laser_ready);

        p_x = 10;  @(negedge clk);
        laser_fire = 1;  @(negedge clk);  laser_fire = 0;     // 1-clock fire pulse
        $display("TEST 3 fire at (10,20)    : active %b laser %b  x %0d y %0d w %0d h %0d  ready %b",
                 beam_active, beam_is_laser, beam_x, beam_y, beam_w, beam_h, laser_ready);

        p_x = 20;
        repeat (2) begin frame_tick = 1;  @(negedge clk);  frame_tick = 0;  @(negedge clk); end
        $display("TEST 4 moved, 2 frames    : active %b laser %b  x %0d y %0d w %0d h %0d  ready %b",
                 beam_active, beam_is_laser, beam_x, beam_y, beam_w, beam_h, laser_ready);

        frame_tick = 1;  @(negedge clk);  frame_tick = 0;  @(negedge clk);
        $display("TEST 5 3 frames           : active %b laser %b  x %0d y %0d w %0d h %0d  ready %b",
                 beam_active, beam_is_laser, beam_x, beam_y, beam_w, beam_h, laser_ready);

        laser_fire = 1;  @(negedge clk);  laser_fire = 0;
        $display("TEST 6 fire in cooldown   : active %b laser %b  x %0d y %0d w %0d h %0d  ready %b",
                 beam_active, beam_is_laser, beam_x, beam_y, beam_w, beam_h, laser_ready);

        repeat (3) begin frame_tick = 1;  @(negedge clk);  frame_tick = 0;  @(negedge clk); end
        $display("TEST 7 6 frames, ready?   : ready %b", laser_ready);
        laser_fire = 1;  @(negedge clk);  laser_fire = 0;
        $display("TEST 7 fire, no boss      : active %b laser %b  x %0d y %0d w %0d h %0d  ready %b",
                 beam_active, beam_is_laser, beam_x, beam_y, beam_w, beam_h, laser_ready);

        aim_active = 0;
        repeat (3) begin frame_tick = 1;  @(negedge clk);  frame_tick = 0;  @(negedge clk); end
        $display("TEST 8 released, 3 frames : active %b", beam_active);

        $display("---- finished ----");
        $stop;
    end

endmodule
