// six states
// clear_start: clearing = 1, clear the whole screen using a SCREEN_WIDTH*SCREEN_HEIGHT block, rect_start = 1, begin to draw
// clear_wait: clearing = 1, rect_start = 0, wait until rect_done = 1
// wait_frame: do nothing, wait until frame_tick = 1
// latch: record prev location, get the new location
// rect_start: begin to draw the rectangle
// rect_wait: wait until rect_done = 1

// what is drawn depends on the scene (from game_fsm):
//   START_SCREEN : background + "AIRCRAFT SHOOTER" + "CLICK TO START" + player
//   GAME_SCREEN  : background + boss, aim line / laser, 3 player bullets,
//                  3 boss bullets, player, HP bars
//   END_SCREEN   : background + "YOU WIN!" or "YOU LOSE!" + "CLICK TO RESTART"
// Clearing and erasing paint the space background back (background ROM).
// When the scene changes, the whole screen is cleared once (painted with the
// background) at the next frame, then the new scene is drawn.
// sizes are parameters, passed down from top -> display -> datapath / draw_rect


// display_control (no widths inside, so it needs no parameters)
module display_control (
    input  clk,
    input  resetn,
    input  frame_tick, // 60 Hz pulse
    input  scene_changed, // from datapath: the scene is not the one on the screen
    input  rect_done, // from draw_rect: whether current rectangle finished
    input  is_last_step, // from datapath: this is the last rectangle of the frame
    output clearing, // to datapath: select the full-screen rectangle
    output rect_start, // to draw_rect: start the selected rectangle
    output latch, // to datapath: take snapshot, step = 0
    output next_step // to datapath: step = step + 1
);

    localparam S_CLEAR_START = 3'd0, // start the full-screen clear
               S_CLEAR_WAIT = 3'd1, // wait for the clear to finish
               S_WAIT_FRAME = 3'd2, // idle until frame_tick
               S_LATCH = 3'd3, // snapshot + step = 0
               S_RECT_START = 3'd4, // start rectangle number "step"
               S_RECT_WAIT = 3'd5; // wait for draw_rect done

    reg [2:0] state, next_state;

    always @(*) begin
        next_state = state;
        case (state)
            S_CLEAR_START: next_state = S_CLEAR_WAIT;
            S_CLEAR_WAIT: if (rect_done)  next_state = S_WAIT_FRAME;
            S_WAIT_FRAME: if (frame_tick)
                               next_state = scene_changed ? S_CLEAR_START  // new scene: clear the whole screen first
                                                          : S_LATCH;       // same scene: draw the next frame
            S_LATCH: next_state = S_RECT_START;
            S_RECT_START: next_state = S_RECT_WAIT;
            S_RECT_WAIT: if (rect_done)
                               next_state = is_last_step ? S_WAIT_FRAME   // frame finished
                                                         : S_RECT_START;  // next rectangle
            default: next_state = S_CLEAR_START;
        endcase
    end

    always @(posedge clk) begin
        if (!resetn) state <= S_CLEAR_START;
        else state <= next_state;
    end

    assign clearing = (state == S_CLEAR_START) || (state == S_CLEAR_WAIT);
    assign rect_start = (state == S_CLEAR_START) || (state == S_RECT_START);
    assign latch = (state == S_LATCH);
    assign next_step = (state == S_RECT_WAIT) && rect_done && !is_last_step;

endmodule


// display_datapath: snapshot registers, step counter, rectangle MUX
module display_datapath #(
    parameter XW = 10, // x bits: 0-639
    parameter YW = 9, // y bits: 0-479
    parameter CW = 9, // colour bits {RRR,GGG,BBB}
    parameter SCREEN_WIDTH  = 640,
    parameter SCREEN_HEIGHT = 480,
    parameter PLAYER_WIDTH  = 36,
    parameter PLAYER_HEIGHT = 48,
    parameter PLAYER_BULLET_WIDTH  = 4,
    parameter PLAYER_BULLET_HEIGHT = 8,
    parameter BOSS_WIDTH  = 64,
    parameter BOSS_HEIGHT = 48,
    parameter BOSS_BULLET_WIDTH  = 4,
    parameter BOSS_BULLET_HEIGHT = 8,
    parameter HP_W   = 5, // HP bits: 0..16
    parameter MAX_HP = 16,
    parameter HP_UNIT_W = 16, // bar pixels per HP point
    parameter BAR_H = 8, // bar height
    parameter PICTURE_AW = 16, // picture / text ROM address bits
    parameter START_TEXT_WIDTH = 415, // "CLICK TO START"   (14 letters, 5 px per font dot)
    parameter RESTART_TEXT_WIDTH = 475, // "CLICK TO RESTART" (16 letters)
    parameter TITLE_TEXT_WIDTH = 475, // "AIRCRAFT SHOOTER" (16 letters)
    parameter WIN_TEXT_WIDTH = 235, // "YOU WIN!"  (8 letters)
    parameter LOSE_TEXT_WIDTH = 265, // "YOU LOSE!" (9 letters)
    parameter TEXT_HEIGHT = 35,
    parameter TEXT_GAP = 15 // space between the two text lines
)(
    input clk,
    input resetn,

    // from game_fsm
    input [1:0] scene,
    input player_won, // 1 = "YOU WIN!", 0 = "YOU LOSE!"

    // from display_control
    input clearing,
    input latch,
    input next_step,

    // live game state (may change at any time)
    input [XW-1:0] p_x,
    input [YW-1:0] p_y,

    input [XW-1:0] p_bullet_x_1,
    input [YW-1:0] p_bullet_y_1,
    input p_bullet_active_1,

    input [XW-1:0] p_bullet_x_2,
    input [YW-1:0] p_bullet_y_2,
    input p_bullet_active_2,

    input [XW-1:0] p_bullet_x_3,
    input [YW-1:0] p_bullet_y_3,
    input p_bullet_active_3,

    input [XW-1:0] b_x,
    input [YW-1:0] b_y,

    input [XW-1:0] b_bullet_x_1,
    input [YW-1:0] b_bullet_y_1,
    input b_bullet_active_1,

    input [XW-1:0] b_bullet_x_2,
    input [YW-1:0] b_bullet_y_2,
    input b_bullet_active_2,

    input [XW-1:0] b_bullet_x_3,
    input [YW-1:0] b_bullet_y_3,
    input b_bullet_active_3,

    input [HP_W-1:0] p_hp,
    input [HP_W-1:0] b_hp,

    // beam from laser.v: thin aim line or thick laser, one rectangle
    input beam_active,
    input beam_is_laser,
    input [XW-1:0] beam_x,
    input [YW-1:0] beam_y,
    input [XW-1:0] beam_w,
    input [YW-1:0] beam_h,

    // to display_control
    output is_last_step,
    output scene_changed,

    // the rectangle draw_rect should draw now
    output reg [XW-1:0] rect_x0,
    output reg [YW-1:0] rect_y0,
    output reg [XW-1:0] rect_w,
    output reg [YW-1:0] rect_h,
    output reg [CW-1:0] rect_colour,
    output reg [1:0] rect_colour_mode, // where draw_rect takes the colour from
    output reg [PICTURE_AW-1:0] rect_picture_base // first ROM word of the picture / text
);

    // scenes (same codes as game_fsm)
    localparam START_SCREEN = 2'd0,
               GAME_SCREEN = 2'd1,
               END_SCREEN = 2'd2;

    // colour modes of draw_rect
    localparam MODE_SOLID = 2'd0, // one colour: rect_colour
               MODE_PICTURE = 2'd1, // player / boss picture from the picture ROM
               MODE_BACKGROUND = 2'd2, // space background from the background ROM
               MODE_TEXT = 2'd3; // text from the text ROM, drawn in rect_colour

    // colours {RRR,GGG,BBB}
    localparam TEXT_COLOUR = 9'b111_111_111;   // white ("CLICK TO ...")
    localparam TITLE_COLOUR = 9'b111_110_000;   // gold ("AIRCRAFT SHOOTER")
    localparam WIN_COLOUR = 9'b000_111_000;   // green ("YOU WIN!")
    localparam LOSE_COLOUR = 9'b111_000_000;   // red ("YOU LOSE!")
    // player side uses the blues of the player's engine flame
    localparam AIM_COLOUR = 9'b000_100_111;   // blue (thin aim line)
    localparam LASER_COLOUR = 9'b011_111_111;   // bright cyan-blue (thick laser)
    localparam P_BULLET_COLOUR = 9'b011_111_111;   // bright cyan-blue
    localparam P_HP_COLOUR = 9'b000_100_111;   // blue (player HP left)
    localparam B_HP_COLOUR = 9'b111_000_000;   // red   (boss HP left)
    localparam HP_LOST_COLOUR = 9'b010_010_010;   // dark grey (HP already lost)

    // where each picture starts in the picture ROM (MIF/pictures.hex)
    localparam PLAYER_PICTURE_BASE = 0;
    localparam BOSS_PICTURE_BASE = PLAYER_WIDTH * PLAYER_HEIGHT; // boss words come after the player
    localparam B_BULLET_PICTURE_BASE = BOSS_PICTURE_BASE + BOSS_WIDTH * BOSS_HEIGHT; // then the boss bullet

    // where each text starts in the text ROM (MIF/text.hex): one after another in this order
    localparam START_TEXT_BASE = 0;
    localparam RESTART_TEXT_BASE = START_TEXT_BASE + START_TEXT_WIDTH * TEXT_HEIGHT;
    localparam TITLE_TEXT_BASE = RESTART_TEXT_BASE + RESTART_TEXT_WIDTH * TEXT_HEIGHT;
    localparam WIN_TEXT_BASE = TITLE_TEXT_BASE + TITLE_TEXT_WIDTH * TEXT_HEIGHT;
    localparam LOSE_TEXT_BASE = WIN_TEXT_BASE + WIN_TEXT_WIDTH * TEXT_HEIGHT;

    // where each text is drawn: every line centred left-right; the two lines
    // (upper: title / result, lower: "CLICK TO ...") are centred together up-down
    localparam START_TEXT_X = (SCREEN_WIDTH - START_TEXT_WIDTH) / 2; // 112
    localparam RESTART_TEXT_X = (SCREEN_WIDTH - RESTART_TEXT_WIDTH) / 2; // 82
    localparam TITLE_TEXT_X = (SCREEN_WIDTH - TITLE_TEXT_WIDTH) / 2; // 82
    localparam WIN_TEXT_X = (SCREEN_WIDTH - WIN_TEXT_WIDTH) / 2; // 202
    localparam LOSE_TEXT_X = (SCREEN_WIDTH - LOSE_TEXT_WIDTH) / 2; // 187
    localparam TEXT_Y_UPPER = (SCREEN_HEIGHT - (2 * TEXT_HEIGHT + TEXT_GAP)) / 2; // 197
    localparam TEXT_Y_LOWER = TEXT_Y_UPPER + TEXT_HEIGHT + TEXT_GAP; // 247

    // HP bar geometry
    // each HP point = HP_UNIT_W (16) px, full bar = 16 * 16 = 256 px, centred: (640 - 256) / 2 = 192
    localparam BAR_X = (SCREEN_WIDTH - MAX_HP * HP_UNIT_W) / 2;
    localparam BOSS_BAR_Y = 4; // boss bar at the top of the screen
    localparam PLAYER_BAR_Y = SCREEN_HEIGHT - BAR_H - 4; // player bar at the bottom (468)

    // drawing order inside one frame: erase everything first, then draw everything
    localparam STEP_ERASE_PLAYER = 5'd0,
               STEP_ERASE_BOSS = 5'd1,
               STEP_ERASE_P_BULLET_1 = 5'd2,
               STEP_ERASE_P_BULLET_2 = 5'd3,
               STEP_ERASE_P_BULLET_3 = 5'd4,
               STEP_ERASE_B_BULLET_1 = 5'd5,
               STEP_ERASE_B_BULLET_2 = 5'd6,
               STEP_ERASE_B_BULLET_3 = 5'd7,
               STEP_ERASE_BEAM = 5'd8,   // aim line / laser
               STEP_DRAW_BOSS = 5'd9,
               STEP_DRAW_BEAM = 5'd10,
               STEP_DRAW_P_BULLET_1 = 5'd11,
               STEP_DRAW_P_BULLET_2 = 5'd12,
               STEP_DRAW_P_BULLET_3 = 5'd13,
               STEP_DRAW_B_BULLET_1 = 5'd14,
               STEP_DRAW_B_BULLET_2 = 5'd15,
               STEP_DRAW_B_BULLET_3 = 5'd16,
               STEP_DRAW_TEXT_UPPER = 5'd17,   // "AIRCRAFT SHOOTER" / "YOU WIN!" / "YOU LOSE!"
               STEP_DRAW_TEXT_LOWER = 5'd18,   // "CLICK TO START" / "CLICK TO RESTART"
               STEP_DRAW_PLAYER = 5'd19,   // player drawn after boss, beam, bullets and text -> player is on top
               STEP_B_BAR_FULL = 5'd20,   // HP bars drawn last -> always on top
               STEP_B_BAR_LOST = 5'd21,
               STEP_P_BAR_FULL = 5'd22,
               STEP_P_BAR_LOST = 5'd23,
               LAST_STEP = 5'd23;

    // snapshot registers
    // curr_ = what this frame will draw   (copied from the inputs on latch)
    // prev_ = what the last frame drew    (what is on the screen right now)
    reg [XW-1:0] curr_p_x, prev_p_x;
    reg [YW-1:0] curr_p_y, prev_p_y;

    reg [XW-1:0] curr_p_bullet_x_1, prev_p_bullet_x_1;
    reg [YW-1:0] curr_p_bullet_y_1, prev_p_bullet_y_1;
    reg curr_p_bullet_active_1, prev_p_bullet_active_1;

    reg [XW-1:0] curr_p_bullet_x_2, prev_p_bullet_x_2;
    reg [YW-1:0] curr_p_bullet_y_2, prev_p_bullet_y_2;
    reg curr_p_bullet_active_2, prev_p_bullet_active_2;

    reg [XW-1:0] curr_p_bullet_x_3, prev_p_bullet_x_3;
    reg [YW-1:0] curr_p_bullet_y_3, prev_p_bullet_y_3;
    reg curr_p_bullet_active_3, prev_p_bullet_active_3;

    reg [XW-1:0] curr_b_x, prev_b_x;
    reg [YW-1:0] curr_b_y, prev_b_y;

    reg [XW-1:0] curr_b_bullet_x_1, prev_b_bullet_x_1;
    reg [YW-1:0] curr_b_bullet_y_1, prev_b_bullet_y_1;
    reg curr_b_bullet_active_1, prev_b_bullet_active_1;

    reg [XW-1:0] curr_b_bullet_x_2, prev_b_bullet_x_2;
    reg [YW-1:0] curr_b_bullet_y_2, prev_b_bullet_y_2;
    reg curr_b_bullet_active_2, prev_b_bullet_active_2;

    reg [XW-1:0] curr_b_bullet_x_3, prev_b_bullet_x_3;
    reg [YW-1:0] curr_b_bullet_y_3, prev_b_bullet_y_3;
    reg curr_b_bullet_active_3, prev_b_bullet_active_3;

    // HP bars are fully redrawn every frame, so no prev_ needed
    reg [HP_W-1:0] curr_p_hp, curr_b_hp;

    reg curr_beam_active, prev_beam_active;
    reg curr_beam_is_laser;                    // only the colour, the old beam is erased with the background
    reg [XW-1:0] curr_beam_x, prev_beam_x, curr_beam_w, prev_beam_w;
    reg [YW-1:0] curr_beam_y, prev_beam_y, curr_beam_h, prev_beam_h;

    always @(posedge clk) begin

        // initialize
        if (!resetn) begin
            curr_p_x <= 0; prev_p_x <= 0;
            curr_p_y <= 0; prev_p_y <= 0;
            curr_p_bullet_x_1 <= 0; prev_p_bullet_x_1 <= 0;
            curr_p_bullet_y_1 <= 0; prev_p_bullet_y_1 <= 0;
            curr_p_bullet_active_1 <= 0; prev_p_bullet_active_1 <= 0;
            curr_p_bullet_x_2 <= 0; prev_p_bullet_x_2 <= 0;
            curr_p_bullet_y_2 <= 0; prev_p_bullet_y_2 <= 0;
            curr_p_bullet_active_2 <= 0; prev_p_bullet_active_2 <= 0;
            curr_p_bullet_x_3 <= 0; prev_p_bullet_x_3 <= 0;
            curr_p_bullet_y_3 <= 0; prev_p_bullet_y_3 <= 0;
            curr_p_bullet_active_3 <= 0; prev_p_bullet_active_3 <= 0;

            curr_b_x <= 0; prev_b_x <= 0;
            curr_b_y <= 0; prev_b_y <= 0;
            curr_b_bullet_x_1 <= 0; prev_b_bullet_x_1 <= 0;
            curr_b_bullet_y_1 <= 0; prev_b_bullet_y_1 <= 0;
            curr_b_bullet_active_1 <= 0; prev_b_bullet_active_1 <= 0;
            curr_b_bullet_x_2 <= 0; prev_b_bullet_x_2 <= 0;
            curr_b_bullet_y_2 <= 0; prev_b_bullet_y_2 <= 0;
            curr_b_bullet_active_2 <= 0; prev_b_bullet_active_2 <= 0;
            curr_b_bullet_x_3 <= 0; prev_b_bullet_x_3 <= 0;
            curr_b_bullet_y_3 <= 0; prev_b_bullet_y_3 <= 0;
            curr_b_bullet_active_3 <= 0; prev_b_bullet_active_3 <= 0;

            curr_p_hp <= 0; curr_b_hp <= 0;

            curr_beam_active <= 0; prev_beam_active <= 0; curr_beam_is_laser <= 0;
            curr_beam_x <= 0; prev_beam_x <= 0; curr_beam_w <= 0; prev_beam_w <= 0;
            curr_beam_y <= 0; prev_beam_y <= 0; curr_beam_h <= 0; prev_beam_h <= 0;
        end

        //latch = 1, store current into previous, store the inputs into current
        else if (latch) begin
            // shift: current -> previous
            prev_p_x <= curr_p_x; prev_p_y <= curr_p_y;
            prev_p_bullet_x_1 <= curr_p_bullet_x_1;
            prev_p_bullet_y_1 <= curr_p_bullet_y_1;
            prev_p_bullet_active_1 <= curr_p_bullet_active_1;

            prev_p_bullet_x_2 <= curr_p_bullet_x_2;
            prev_p_bullet_y_2 <= curr_p_bullet_y_2;
            prev_p_bullet_active_2 <= curr_p_bullet_active_2;

            prev_p_bullet_x_3 <= curr_p_bullet_x_3;
            prev_p_bullet_y_3 <= curr_p_bullet_y_3;
            prev_p_bullet_active_3 <= curr_p_bullet_active_3;

            prev_b_x <= curr_b_x; prev_b_y <= curr_b_y;
            prev_b_bullet_x_1 <= curr_b_bullet_x_1;
            prev_b_bullet_y_1 <= curr_b_bullet_y_1;
            prev_b_bullet_active_1 <= curr_b_bullet_active_1;

            prev_b_bullet_x_2 <= curr_b_bullet_x_2;
            prev_b_bullet_y_2 <= curr_b_bullet_y_2;
            prev_b_bullet_active_2 <= curr_b_bullet_active_2;

            prev_b_bullet_x_3 <= curr_b_bullet_x_3;
            prev_b_bullet_y_3 <= curr_b_bullet_y_3;
            prev_b_bullet_active_3 <= curr_b_bullet_active_3;

            // load: inputs -> current
            curr_p_x <= p_x; curr_p_y <= p_y;
            curr_p_bullet_x_1 <= p_bullet_x_1;
            curr_p_bullet_y_1 <= p_bullet_y_1;
            curr_p_bullet_active_1 <= p_bullet_active_1;

            curr_p_bullet_x_2 <= p_bullet_x_2;
            curr_p_bullet_y_2 <= p_bullet_y_2;
            curr_p_bullet_active_2 <= p_bullet_active_2;

            curr_p_bullet_x_3 <= p_bullet_x_3;
            curr_p_bullet_y_3 <= p_bullet_y_3;
            curr_p_bullet_active_3 <= p_bullet_active_3;

            curr_b_x <= b_x; curr_b_y <= b_y;
            curr_b_bullet_x_1 <= b_bullet_x_1;
            curr_b_bullet_y_1 <= b_bullet_y_1;
            curr_b_bullet_active_1 <= b_bullet_active_1;

            curr_b_bullet_x_2 <= b_bullet_x_2;
            curr_b_bullet_y_2 <= b_bullet_y_2;
            curr_b_bullet_active_2 <= b_bullet_active_2;

            curr_b_bullet_x_3 <= b_bullet_x_3;
            curr_b_bullet_y_3 <= b_bullet_y_3;
            curr_b_bullet_active_3 <= b_bullet_active_3;

            curr_p_hp <= p_hp; curr_b_hp <= b_hp;

            prev_beam_active <= curr_beam_active;
            prev_beam_x <= curr_beam_x;  prev_beam_y <= curr_beam_y;
            prev_beam_w <= curr_beam_w;  prev_beam_h <= curr_beam_h;
            curr_beam_active <= beam_active;  curr_beam_is_laser <= beam_is_laser;
            curr_beam_x <= beam_x;  curr_beam_y <= beam_y;
            curr_beam_w <= beam_w;  curr_beam_h <= beam_h;
        end
    end

    // erase decisions (comparators)
    // Erase an old image only if the object moved or (bullets) disappeared.
    // An object that stands still is just drawn again -> no black flash.
    wire p_moved = (curr_p_x != prev_p_x) || (curr_p_y != prev_p_y);
    wire b_moved = (curr_b_x != prev_b_x) || (curr_b_y != prev_b_y);
    wire p_bullet_moved_1 = (curr_p_bullet_x_1 != prev_p_bullet_x_1) || (curr_p_bullet_y_1 != prev_p_bullet_y_1);
    wire p_bullet_moved_2 = (curr_p_bullet_x_2 != prev_p_bullet_x_2) || (curr_p_bullet_y_2 != prev_p_bullet_y_2);
    wire p_bullet_moved_3 = (curr_p_bullet_x_3 != prev_p_bullet_x_3) || (curr_p_bullet_y_3 != prev_p_bullet_y_3);
    wire b_bullet_moved_1 = (curr_b_bullet_x_1 != prev_b_bullet_x_1) || (curr_b_bullet_y_1 != prev_b_bullet_y_1);
    wire b_bullet_moved_2 = (curr_b_bullet_x_2 != prev_b_bullet_x_2) || (curr_b_bullet_y_2 != prev_b_bullet_y_2);
    wire b_bullet_moved_3 = (curr_b_bullet_x_3 != prev_b_bullet_x_3) || (curr_b_bullet_y_3 != prev_b_bullet_y_3);

    wire erase_p = p_moved;
    wire erase_b = b_moved;

    // only erase when the bullet existed in last frame, and moved or disappear at this frame
    wire erase_p_bullet_1 = prev_p_bullet_active_1 && (p_bullet_moved_1 || !curr_p_bullet_active_1);
    wire erase_p_bullet_2 = prev_p_bullet_active_2 && (p_bullet_moved_2 || !curr_p_bullet_active_2);
    wire erase_p_bullet_3 = prev_p_bullet_active_3 && (p_bullet_moved_3 || !curr_p_bullet_active_3);
    wire erase_b_bullet_1 = prev_b_bullet_active_1 && (b_bullet_moved_1 || !curr_b_bullet_active_1);
    wire erase_b_bullet_2 = prev_b_bullet_active_2 && (b_bullet_moved_2 || !curr_b_bullet_active_2);
    wire erase_b_bullet_3 = prev_b_bullet_active_3 && (b_bullet_moved_3 || !curr_b_bullet_active_3);

    // beam: erase the old one if it was shown and it changed (moved, longer/shorter,
    // thin <-> thick) or it is gone
    wire beam_changed = (curr_beam_x != prev_beam_x) || (curr_beam_y != prev_beam_y)
                     || (curr_beam_w != prev_beam_w) || (curr_beam_h != prev_beam_h);
    wire erase_beam = prev_beam_active && (beam_changed || !curr_beam_active);

    // HP bar widths
    // one bar = two rectangles side by side:
    //   [ full part: hp * 16 px, colour ][ lost part: (MAX_HP - hp) * 16 px, grey ]
    // together they cover the whole bar every frame, so the bar never needs erasing
    // (* HP_UNIT_W is a constant multiply; 16 = shift left by 4, no real multiplier is built)
    wire [HP_W-1:0] p_hp_lost = MAX_HP - curr_p_hp;   // subtractor
    wire [HP_W-1:0] b_hp_lost = MAX_HP - curr_b_hp;

    wire [XW-1:0] p_bar_full_w = curr_p_hp * HP_UNIT_W;
    wire [XW-1:0] p_bar_lost_w = p_hp_lost * HP_UNIT_W;
    wire [XW-1:0] p_bar_lost_x0 = BAR_X + p_bar_full_w;   // adder: grey part starts where colour ends

    wire [XW-1:0] b_bar_full_w = curr_b_hp * HP_UNIT_W;
    wire [XW-1:0] b_bar_lost_w = b_hp_lost * HP_UNIT_W;
    wire [XW-1:0] b_bar_lost_x0 = BAR_X + b_bar_full_w;

    // scene on the screen
    // drawn_scene = the scene the screen was last cleared for. It follows "scene"
    // only while the screen is being cleared, so objects of a new scene are drawn
    // only after the old scene has been wiped off.
    reg [1:0] drawn_scene;

    always @(posedge clk) begin
        if (!resetn)       drawn_scene <= START_SCREEN;
        else if (clearing) drawn_scene <= scene;
    end

    assign scene_changed = (scene != drawn_scene); // comparator -> display_control

    wire show_game = (drawn_scene == GAME_SCREEN); // boss, bullets, HP bars
    wire show_player = (drawn_scene != END_SCREEN); // start screen and game
    wire show_start_text = (drawn_scene == START_SCREEN);
    wire show_restart_text = (drawn_scene == END_SCREEN);

    // step counter
    reg [4:0] step;

    always @(posedge clk) begin
        if (!resetn || latch) step <= 5'd0;
        else if (next_step)   step <= step + 1'b1;
    end

    assign is_last_step = (step == LAST_STEP);

    // rectangle MUX
    // width 0 = "skip": draw_rect sees an empty rectangle and is done at once
    always @(*) begin
        rect_x0 = 0;  rect_y0 = 0;  rect_w = 0;  rect_h = 0;  rect_colour = 0; // default value
        rect_colour_mode = MODE_BACKGROUND;  rect_picture_base = 0; // default: paint the background (clear and erase)

        if (clearing) begin // clearing = 1, paint the whole screen with the background
            rect_w = SCREEN_WIDTH;
            rect_h = SCREEN_HEIGHT;
        end
        else begin
            case (step)
                // erase old images, painting the background back (default mode)
                STEP_ERASE_PLAYER: begin
                    rect_x0 = prev_p_x;   rect_y0 = prev_p_y;
                    // moved - width needed to be erased is PLAYER_WIDTH, else 0
                    rect_w  = erase_p ? PLAYER_WIDTH : 0;   rect_h = PLAYER_HEIGHT;
                end
                STEP_ERASE_BOSS: begin
                    rect_x0 = prev_b_x;   rect_y0 = prev_b_y;
                    rect_w  = erase_b ? BOSS_WIDTH : 0;   rect_h = BOSS_HEIGHT;
                end
                STEP_ERASE_P_BULLET_1: begin
                    rect_x0 = prev_p_bullet_x_1;   rect_y0 = prev_p_bullet_y_1;
                    rect_w  = erase_p_bullet_1 ? PLAYER_BULLET_WIDTH : 0;   rect_h = PLAYER_BULLET_HEIGHT;
                end
                STEP_ERASE_P_BULLET_2: begin
                    rect_x0 = prev_p_bullet_x_2;   rect_y0 = prev_p_bullet_y_2;
                    rect_w  = erase_p_bullet_2 ? PLAYER_BULLET_WIDTH : 0;   rect_h = PLAYER_BULLET_HEIGHT;
                end
                STEP_ERASE_P_BULLET_3: begin
                    rect_x0 = prev_p_bullet_x_3;   rect_y0 = prev_p_bullet_y_3;
                    rect_w  = erase_p_bullet_3 ? PLAYER_BULLET_WIDTH : 0;   rect_h = PLAYER_BULLET_HEIGHT;
                end
                STEP_ERASE_B_BULLET_1: begin
                    rect_x0 = prev_b_bullet_x_1;   rect_y0 = prev_b_bullet_y_1;
                    rect_w  = erase_b_bullet_1 ? BOSS_BULLET_WIDTH : 0;   rect_h = BOSS_BULLET_HEIGHT;
                end
                STEP_ERASE_B_BULLET_2: begin
                    rect_x0 = prev_b_bullet_x_2;   rect_y0 = prev_b_bullet_y_2;
                    rect_w  = erase_b_bullet_2 ? BOSS_BULLET_WIDTH : 0;   rect_h = BOSS_BULLET_HEIGHT;
                end
                STEP_ERASE_B_BULLET_3: begin
                    rect_x0 = prev_b_bullet_x_3;   rect_y0 = prev_b_bullet_y_3;
                    rect_w  = erase_b_bullet_3 ? BOSS_BULLET_WIDTH : 0;   rect_h = BOSS_BULLET_HEIGHT;
                end
                STEP_ERASE_BEAM: begin
                    rect_x0 = prev_beam_x;   rect_y0 = prev_beam_y;
                    rect_w  = erase_beam ? prev_beam_w : 0;   rect_h = prev_beam_h;
                end

                // draw new images (inactive bullet -> width 0 -> skipped)
                STEP_DRAW_BOSS: begin
                    rect_x0 = curr_b_x;     rect_y0 = curr_b_y;
                    rect_w  = show_game ? BOSS_WIDTH : 0;   rect_h  = BOSS_HEIGHT;
                    rect_colour_mode = MODE_PICTURE;   rect_picture_base = BOSS_PICTURE_BASE;
                end
                STEP_DRAW_BEAM: begin
                    rect_x0 = curr_beam_x;   rect_y0 = curr_beam_y;
                    rect_w  = (show_game && curr_beam_active) ? curr_beam_w : 0;   rect_h = curr_beam_h;
                    rect_colour = curr_beam_is_laser ? LASER_COLOUR : AIM_COLOUR;   rect_colour_mode = MODE_SOLID;
                end
                STEP_DRAW_P_BULLET_1: begin
                    rect_x0 = curr_p_bullet_x_1;   rect_y0 = curr_p_bullet_y_1;
                    rect_w  = (show_game && curr_p_bullet_active_1) ? PLAYER_BULLET_WIDTH : 0;   rect_h = PLAYER_BULLET_HEIGHT;
                    rect_colour = P_BULLET_COLOUR;   rect_colour_mode = MODE_SOLID;
                end
                STEP_DRAW_P_BULLET_2: begin
                    rect_x0 = curr_p_bullet_x_2;   rect_y0 = curr_p_bullet_y_2;
                    rect_w  = (show_game && curr_p_bullet_active_2) ? PLAYER_BULLET_WIDTH : 0;   rect_h = PLAYER_BULLET_HEIGHT;
                    rect_colour = P_BULLET_COLOUR;   rect_colour_mode = MODE_SOLID;
                end
                STEP_DRAW_P_BULLET_3: begin
                    rect_x0 = curr_p_bullet_x_3;   rect_y0 = curr_p_bullet_y_3;
                    rect_w  = (show_game && curr_p_bullet_active_3) ? PLAYER_BULLET_WIDTH : 0;   rect_h = PLAYER_BULLET_HEIGHT;
                    rect_colour = P_BULLET_COLOUR;   rect_colour_mode = MODE_SOLID;
                end
                STEP_DRAW_B_BULLET_1: begin
                    rect_x0 = curr_b_bullet_x_1;   rect_y0 = curr_b_bullet_y_1;
                    rect_w  = (show_game && curr_b_bullet_active_1) ? BOSS_BULLET_WIDTH : 0;   rect_h = BOSS_BULLET_HEIGHT;
                    rect_colour_mode = MODE_PICTURE;   rect_picture_base = B_BULLET_PICTURE_BASE;
                end
                STEP_DRAW_B_BULLET_2: begin
                    rect_x0 = curr_b_bullet_x_2;   rect_y0 = curr_b_bullet_y_2;
                    rect_w  = (show_game && curr_b_bullet_active_2) ? BOSS_BULLET_WIDTH : 0;   rect_h = BOSS_BULLET_HEIGHT;
                    rect_colour_mode = MODE_PICTURE;   rect_picture_base = B_BULLET_PICTURE_BASE;
                end
                STEP_DRAW_B_BULLET_3: begin
                    rect_x0 = curr_b_bullet_x_3;   rect_y0 = curr_b_bullet_y_3;
                    rect_w  = (show_game && curr_b_bullet_active_3) ? BOSS_BULLET_WIDTH : 0;   rect_h = BOSS_BULLET_HEIGHT;
                    rect_colour_mode = MODE_PICTURE;   rect_picture_base = B_BULLET_PICTURE_BASE;
                end
                STEP_DRAW_TEXT_UPPER: begin // start screen: title, end screen: who won
                    rect_y0 = TEXT_Y_UPPER;   rect_h = TEXT_HEIGHT;   rect_colour_mode = MODE_TEXT;
                    if (show_start_text) begin
                        rect_x0 = TITLE_TEXT_X;   rect_w = TITLE_TEXT_WIDTH;
                        rect_picture_base = TITLE_TEXT_BASE;   rect_colour = TITLE_COLOUR;
                    end
                    else if (show_restart_text && player_won) begin
                        rect_x0 = WIN_TEXT_X;   rect_w = WIN_TEXT_WIDTH;
                        rect_picture_base = WIN_TEXT_BASE;   rect_colour = WIN_COLOUR;
                    end
                    else if (show_restart_text) begin
                        rect_x0 = LOSE_TEXT_X;   rect_w = LOSE_TEXT_WIDTH;
                        rect_picture_base = LOSE_TEXT_BASE;   rect_colour = LOSE_COLOUR;
                    end
                    // game screen: rect_w stays 0 -> no text
                end
                STEP_DRAW_TEXT_LOWER: begin // "CLICK TO START" / "CLICK TO RESTART"
                    rect_y0 = TEXT_Y_LOWER;   rect_h = TEXT_HEIGHT;
                    rect_colour = TEXT_COLOUR;   rect_colour_mode = MODE_TEXT;
                    if (show_start_text) begin
                        rect_x0 = START_TEXT_X;   rect_w = START_TEXT_WIDTH;
                        rect_picture_base = START_TEXT_BASE;
                    end
                    else if (show_restart_text) begin
                        rect_x0 = RESTART_TEXT_X;   rect_w = RESTART_TEXT_WIDTH;
                        rect_picture_base = RESTART_TEXT_BASE;
                    end
                end
                STEP_DRAW_PLAYER: begin
                    rect_x0 = curr_p_x;       rect_y0 = curr_p_y;
                    rect_w  = show_player ? PLAYER_WIDTH : 0;   rect_h  = PLAYER_HEIGHT;
                    rect_colour_mode = MODE_PICTURE;   rect_picture_base = PLAYER_PICTURE_BASE;
                end

                // HP bars (full part width 0 when HP = 0, lost part width 0 when HP = MAX -> skipped)
                STEP_B_BAR_FULL: begin
                    rect_x0 = BAR_X;          rect_y0 = BOSS_BAR_Y;
                    rect_w  = show_game ? b_bar_full_w : 0;   rect_h  = BAR_H;
                    rect_colour = B_HP_COLOUR;      rect_colour_mode = MODE_SOLID;
                end
                STEP_B_BAR_LOST: begin
                    rect_x0 = b_bar_lost_x0;  rect_y0 = BOSS_BAR_Y;
                    rect_w  = show_game ? b_bar_lost_w : 0;   rect_h  = BAR_H;
                    rect_colour = HP_LOST_COLOUR;   rect_colour_mode = MODE_SOLID;
                end
                STEP_P_BAR_FULL: begin
                    rect_x0 = BAR_X;          rect_y0 = PLAYER_BAR_Y;
                    rect_w  = show_game ? p_bar_full_w : 0;   rect_h  = BAR_H;
                    rect_colour = P_HP_COLOUR;      rect_colour_mode = MODE_SOLID;
                end
                STEP_P_BAR_LOST: begin
                    rect_x0 = p_bar_lost_x0;  rect_y0 = PLAYER_BAR_Y;
                    rect_w  = show_game ? p_bar_lost_w : 0;   rect_h  = BAR_H;
                    rect_colour = HP_LOST_COLOUR;   rect_colour_mode = MODE_SOLID;
                end

                default: ; // keep the "empty" defaults
            endcase
        end
    end

endmodule


// display: connects control + datapath + draw_rect
// vga_* outputs go straight to vga_adapter (.write .x .y .color)
module display #(
    parameter XW = 10,
    parameter YW = 9,
    parameter CW = 9,
    parameter SCREEN_WIDTH  = 640,
    parameter SCREEN_HEIGHT = 480,
    parameter PLAYER_WIDTH  = 36,
    parameter PLAYER_HEIGHT = 48,
    parameter PLAYER_BULLET_WIDTH  = 4,
    parameter PLAYER_BULLET_HEIGHT = 8,
    parameter BOSS_WIDTH  = 64,
    parameter BOSS_HEIGHT = 48,
    parameter BOSS_BULLET_WIDTH  = 4,
    parameter BOSS_BULLET_HEIGHT = 8,
    parameter HP_W   = 5,
    parameter MAX_HP = 16,
    parameter HP_UNIT_W = 16,
    parameter BAR_H = 8,
    // picture ROM: player picture, then boss picture, then boss bullet picture
    // text ROM   : "CLICK TO START", "CLICK TO RESTART", "AIRCRAFT SHOOTER",
    //              "YOU WIN!", "YOU LOSE!" one after another (1 bit per pixel)
    // both ROMs are read with the same address counter, so they share PICTURE_AW
    parameter PICTURE_AW = 16,
    parameter PICTURE_FILE = "MIF/pictures.hex",
    parameter START_TEXT_WIDTH = 415,
    parameter RESTART_TEXT_WIDTH = 475,
    parameter TITLE_TEXT_WIDTH = 475,
    parameter WIN_TEXT_WIDTH = 235,
    parameter LOSE_TEXT_WIDTH = 265,
    parameter TEXT_HEIGHT = 35,
    parameter TEXT_GAP = 15,
    parameter TEXT_FILE = "MIF/text.hex",
    // background ROM: the background at 1 / 2^BG_SHIFT size (160 x 120)
    parameter BG_AW = 15,
    parameter BG_SHIFT = 2,
    parameter BG_FILE = "MIF/space_bg_160x120.hex"
)(
    input clk,
    input resetn,
    input frame_tick,
    input [1:0] scene, // from game_fsm
    input player_won, // from game_fsm

    input [XW-1:0] p_x,
    input [YW-1:0] p_y,
    input [XW-1:0] p_bullet_x_1,
    input [YW-1:0] p_bullet_y_1,
    input p_bullet_active_1,
    input [XW-1:0] p_bullet_x_2,
    input [YW-1:0] p_bullet_y_2,
    input p_bullet_active_2,
    input [XW-1:0] p_bullet_x_3,
    input [YW-1:0] p_bullet_y_3,
    input p_bullet_active_3,

    input [XW-1:0] b_x,
    input [YW-1:0] b_y,
    input [XW-1:0] b_bullet_x_1,
    input [YW-1:0] b_bullet_y_1,
    input b_bullet_active_1,
    input [XW-1:0] b_bullet_x_2,
    input [YW-1:0] b_bullet_y_2,
    input b_bullet_active_2,
    input [XW-1:0] b_bullet_x_3,
    input [YW-1:0] b_bullet_y_3,
    input b_bullet_active_3,

    input [HP_W-1:0] p_hp,
    input [HP_W-1:0] b_hp,

    // beam from laser.v: thin aim line or thick laser, one rectangle
    input beam_active,
    input beam_is_laser,
    input [XW-1:0] beam_x,
    input [YW-1:0] beam_y,
    input [XW-1:0] beam_w,
    input [YW-1:0] beam_h,

    output vga_plot,
    output [XW-1:0] vga_x,
    output [YW-1:0] vga_y,
    output [CW-1:0] vga_colour
);

    wire clearing, rect_start, latch, next_step, is_last_step, scene_changed;   // control <-> datapath
    wire [XW-1:0] rect_x0, rect_w; // datapath -> draw_rect
    wire [YW-1:0] rect_y0, rect_h;
    wire [CW-1:0] rect_colour;
    wire [1:0] rect_colour_mode;
    wire [PICTURE_AW-1:0] rect_picture_base;
    wire rect_done; // draw_rect -> control
    wire [PICTURE_AW-1:0] picture_addr; // draw_rect -> picture ROM and text ROM
    wire [CW-1:0] picture_colour; // picture ROM -> draw_rect
    wire text_bit; // text ROM -> draw_rect
    wire [BG_AW-1:0] bg_addr; // draw_rect -> background ROM
    wire [CW-1:0] bg_colour; // background ROM -> draw_rect

    display_control u_control (
        .clk(clk), .resetn(resetn),
        .frame_tick(frame_tick), .scene_changed(scene_changed),
        .rect_done(rect_done), .is_last_step(is_last_step),
        .clearing(clearing), .rect_start(rect_start), .latch(latch), .next_step(next_step)
    );

    display_datapath #(
        .XW(XW), .YW(YW), .CW(CW),
        .SCREEN_WIDTH(SCREEN_WIDTH), .SCREEN_HEIGHT(SCREEN_HEIGHT),
        .PLAYER_WIDTH(PLAYER_WIDTH), .PLAYER_HEIGHT(PLAYER_HEIGHT),
        .PLAYER_BULLET_WIDTH(PLAYER_BULLET_WIDTH), .PLAYER_BULLET_HEIGHT(PLAYER_BULLET_HEIGHT),
        .BOSS_WIDTH(BOSS_WIDTH), .BOSS_HEIGHT(BOSS_HEIGHT),
        .BOSS_BULLET_WIDTH(BOSS_BULLET_WIDTH), .BOSS_BULLET_HEIGHT(BOSS_BULLET_HEIGHT),
        .HP_W(HP_W), .MAX_HP(MAX_HP), .HP_UNIT_W(HP_UNIT_W), .BAR_H(BAR_H),
        .PICTURE_AW(PICTURE_AW), .START_TEXT_WIDTH(START_TEXT_WIDTH),
        .RESTART_TEXT_WIDTH(RESTART_TEXT_WIDTH), .TITLE_TEXT_WIDTH(TITLE_TEXT_WIDTH),
        .WIN_TEXT_WIDTH(WIN_TEXT_WIDTH), .LOSE_TEXT_WIDTH(LOSE_TEXT_WIDTH),
        .TEXT_HEIGHT(TEXT_HEIGHT), .TEXT_GAP(TEXT_GAP)
    ) u_datapath (
        .clk(clk), .resetn(resetn), .scene(scene), .player_won(player_won),
        .clearing(clearing), .latch(latch), .next_step(next_step),
        .p_x(p_x), .p_y(p_y),
        .p_bullet_x_1(p_bullet_x_1), .p_bullet_y_1(p_bullet_y_1), .p_bullet_active_1(p_bullet_active_1),
        .p_bullet_x_2(p_bullet_x_2), .p_bullet_y_2(p_bullet_y_2), .p_bullet_active_2(p_bullet_active_2),
        .p_bullet_x_3(p_bullet_x_3), .p_bullet_y_3(p_bullet_y_3), .p_bullet_active_3(p_bullet_active_3),
        .b_x(b_x), .b_y(b_y),
        .b_bullet_x_1(b_bullet_x_1), .b_bullet_y_1(b_bullet_y_1), .b_bullet_active_1(b_bullet_active_1),
        .b_bullet_x_2(b_bullet_x_2), .b_bullet_y_2(b_bullet_y_2), .b_bullet_active_2(b_bullet_active_2),
        .b_bullet_x_3(b_bullet_x_3), .b_bullet_y_3(b_bullet_y_3), .b_bullet_active_3(b_bullet_active_3),
        .p_hp(p_hp), .b_hp(b_hp),
        .beam_active(beam_active), .beam_is_laser(beam_is_laser),
        .beam_x(beam_x), .beam_y(beam_y), .beam_w(beam_w), .beam_h(beam_h),
        .is_last_step(is_last_step), .scene_changed(scene_changed),
        .rect_x0(rect_x0), .rect_y0(rect_y0), .rect_w(rect_w), .rect_h(rect_h),
        .rect_colour(rect_colour), .rect_colour_mode(rect_colour_mode),
        .rect_picture_base(rect_picture_base)
    );

    // picture ROM: player, then boss, then boss bullet (W x H words each)
    image_rom #(
        .AW(PICTURE_AW), .CW(CW),
        .DEPTH(PLAYER_WIDTH * PLAYER_HEIGHT + BOSS_WIDTH * BOSS_HEIGHT + BOSS_BULLET_WIDTH * BOSS_BULLET_HEIGHT),
        .INIT_FILE(PICTURE_FILE)
    ) u_picture_rom (
        .clk(clk), .address(picture_addr), .colour(picture_colour)
    );

    // text ROM: 1 bit per pixel, 1 = letter, 0 = not drawn
    image_rom #(
        .AW(PICTURE_AW), .CW(1),
        .DEPTH((START_TEXT_WIDTH + RESTART_TEXT_WIDTH + TITLE_TEXT_WIDTH + WIN_TEXT_WIDTH
                + LOSE_TEXT_WIDTH) * TEXT_HEIGHT), // 65275 bits
        .INIT_FILE(TEXT_FILE)
    ) u_text_rom (
        .clk(clk), .address(picture_addr), .colour(text_bit)
    );

    // background ROM: one word per 4 x 4 block of the screen (160 x 120 words)
    image_rom #(
        .AW(BG_AW), .CW(CW),
        .DEPTH((SCREEN_WIDTH >> BG_SHIFT) * (SCREEN_HEIGHT >> BG_SHIFT)),
        .INIT_FILE(BG_FILE)
    ) u_background_rom (
        .clk(clk), .address(bg_addr), .colour(bg_colour)
    );

    draw_rect #(
        .XW(XW), .YW(YW), .CW(CW),
        .SCREEN_WIDTH(SCREEN_WIDTH), .SCREEN_HEIGHT(SCREEN_HEIGHT),
        .PICTURE_AW(PICTURE_AW), .BG_AW(BG_AW), .BG_SHIFT(BG_SHIFT)
    ) u_draw_rect (
        .clk(clk), .resetn(resetn), .start(rect_start),
        .x0(rect_x0), .y0(rect_y0), .w(rect_w), .h(rect_h), .colour_in(rect_colour),
        .colour_mode(rect_colour_mode), .picture_base(rect_picture_base),
        .picture_colour(picture_colour), .text_bit(text_bit), .bg_colour(bg_colour),
        .picture_addr(picture_addr), .bg_addr(bg_addr),
        .plot(vga_plot), .x(vga_x), .y(vga_y), .colour(vga_colour), .done(rect_done)
    );

endmodule
