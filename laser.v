// ============================================================================
// laser.v  -  aim line and laser
// ----------------------------------------------------------------------------
// Right button held (aim_active = 1):
//   a thin blue line goes straight up from the player's nose.
//   - boss in front : the line stops at the bottom of the boss
//   - no boss       : the line goes up to the top of the screen (y = 0)
// Right button held + left click (laser_fire = 1-clock pulse):
//   if the laser is ready (cooldown finished), it fires:
//   - the beam becomes a thick laser, drawn where it was fired for SHOW_FRAMES
//     frames (60 = 1 second), then disappears
//   - if the boss is in front, laser_hit = 1 for one clock -> boss loses 1 HP
//   - the next laser can only be fired COOLDOWN_FRAMES frames later (300 = 5 s)
//
// The output is ONE rectangle, the "beam", for display:
//   laser showing  -> the thick laser (fixed where it was fired), beam_is_laser = 1
//   else aiming    -> the thin aim line (follows the player),     beam_is_laser = 0
//   else           -> beam_active = 0
//
// "Boss in front": the player's nose column x = p_x + PLAYER_WIDTH/2 is inside
// the boss (b_x <= x < b_x + BOSS_WIDTH) and the boss top is above the player.
// Hardware: adders, comparators, MUXes, two frame down-counters, registers.
// ============================================================================
module laser #(
    parameter XW = 10,
    parameter YW = 9,
    parameter PLAYER_WIDTH = 37,
    parameter BOSS_WIDTH = 112,
    parameter BOSS_HEIGHT = 117,
    parameter AIM_WIDTH = 2, // thin aim line width (pixels)
    parameter LASER_WIDTH = 8, // thick laser width (pixels)
    parameter SHOW_FRAMES = 60, // laser stays on the screen for 1 s
    parameter COOLDOWN_FRAMES = 300, // 5 s between two lasers
    parameter COUNT_W = 9 // counter bits: 300 < 512
)(
    input clk,
    input resetn,
    input frame_tick, // 60 Hz pulse
    input aim_active, // from player: right button held
    input laser_fire, // from player: 1-clock pulse, right button held + left click
    input [XW-1:0] p_x,
    input [YW-1:0] p_y,
    input [XW-1:0] b_x,
    input [YW-1:0] b_y,

    output beam_active, // to display: draw the beam
    output beam_is_laser, // to display: 1 = thick laser colour, 0 = thin aim line colour
    output [XW-1:0] beam_x, // to display: beam rectangle (top-left, width, height)
    output [YW-1:0] beam_y,
    output [XW-1:0] beam_w,
    output [YW-1:0] beam_h,
    output laser_hit, // to hp_update: 1-clock pulse, boss loses 1 HP
    output laser_ready // cooldown finished (shown on an LED)
);

    // ------------------------------------------------------------------------
    // Geometry of the beam right now (combinational)
    // ------------------------------------------------------------------------
    wire [XW:0] nose_x = {1'b0, p_x} + PLAYER_WIDTH / 2; // middle column of the player (adder)
    wire [XW:0] boss_right = {1'b0, b_x} + BOSS_WIDTH; // adder
    wire [YW:0] boss_bottom = {1'b0, b_y} + BOSS_HEIGHT; // adder

    // comparators: is the boss straight above the player's nose?
    wire boss_in_front = ({1'b0, b_x} <= nose_x) && (nose_x < boss_right) && (b_y < p_y);

    // the beam goes from beam_top down to the player's top edge (p_y)
    wire [YW:0] beam_top = boss_in_front ? boss_bottom : 0; // MUX: stop at the boss or at y = 0
    wire [YW:0] beam_len = ({1'b0, p_y} > beam_top) ? ({1'b0, p_y} - beam_top) : 0; // subtractor; 0 if blocked

    wire [XW-1:0] aim_x = nose_x[XW-1:0] - AIM_WIDTH / 2; // thin line centred on the nose
    wire [XW-1:0] laser_x_now = nose_x[XW-1:0] - LASER_WIDTH / 2; // thick laser centred on the nose

    // ------------------------------------------------------------------------
    // Cooldown and show timers (count frames down to 0)
    // ------------------------------------------------------------------------
    reg [COUNT_W-1:0] cooldown_count; // frames until the next laser is allowed
    reg [COUNT_W-1:0] show_count; // frames the laser is still shown

    assign laser_ready = (cooldown_count == 0);
    wire fire_now = laser_fire && laser_ready; // a laser is really fired this clock
    wire laser_on = (show_count != 0);

    // where the laser was fired (kept while it is shown)
    reg [XW-1:0] laser_x;
    reg [YW-1:0] laser_y, laser_h;

    always @(posedge clk) begin
        if (!resetn) begin
            cooldown_count <= 0;
            show_count <= 0;
            laser_x <= 0;  laser_y <= 0;  laser_h <= 0;
        end
        else if (fire_now) begin
            cooldown_count <= COOLDOWN_FRAMES;
            show_count <= SHOW_FRAMES;
            laser_x <= laser_x_now;              // remember the laser rectangle
            laser_y <= beam_top[YW-1:0];
            laser_h <= beam_len[YW-1:0];
        end
        else if (frame_tick) begin
            if (cooldown_count != 0) cooldown_count <= cooldown_count - 1'b1;
            if (show_count != 0)     show_count <= show_count - 1'b1;
        end
    end

    // boss in front when the laser fires -> boss loses 1 HP (one clock only,
    // because laser_fire is a 1-clock pulse)
    assign laser_hit = fire_now && boss_in_front;

    // ------------------------------------------------------------------------
    // Output MUX: laser first, then the aim line
    // ------------------------------------------------------------------------
    assign beam_is_laser = laser_on;
    assign beam_active = laser_on || aim_active;
    assign beam_x = laser_on ? laser_x : aim_x;
    assign beam_y = laser_on ? laser_y : beam_top[YW-1:0];
    assign beam_w = laser_on ? LASER_WIDTH : AIM_WIDTH;
    assign beam_h = laser_on ? laser_h : beam_len[YW-1:0];

endmodule
