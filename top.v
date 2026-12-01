module top #(
    parameter SCREEN_WIDTH = 640,
    parameter SCREEN_HEIGHT = 480,
    parameter XW = 10,// x position digits
    parameter YW = 9,// y position digits
    parameter CW = 9,// RGB

    // player = the picture at the start of MIF/pictures.hex (drawn by display through the picture ROM)
    parameter PLAYER_WIDTH = 37,
    parameter PLAYER_HEIGHT = 66,

    parameter PLAYER_BULLET_WIDTH = 4,
    parameter PLAYER_BULLET_HEIGHT = 8,
    parameter integer PLAYER_BULLET_RELATIVE_X = 16, // (37 - 4) / 2: bullet leaves from the nose (column 18)
    parameter integer PLAYER_BULLET_RELATIVE_Y = -8,
    parameter BULLET_SPEED = 4,
    parameter BURST_GAP_TICKS = 6,

    // boss (values from boss.v / boss_bullet.v) 
    parameter BOSS_WIDTH = 112,                // boss = the picture in MIF/pictures.hex (after the player)
    parameter BOSS_HEIGHT = 117,
    parameter BOSS_Y = 16,                     // boss.v default is 0; 16 leaves room for the boss HP bar (y = 4..11)
    parameter BOSS_SPEED = 2,                  // pixels per frame
    parameter BOSS_FIRE_CYCLES = 100000000,    // one burst every 2 s
    parameter BOSS_BULLET_WIDTH = 40,          // boss bullet = two red orbs, picture in MIF/pictures.hex (last)
    parameter BOSS_BULLET_HEIGHT = 10,
    parameter BOSS_BULLET_SPEED = 8,           // steps per frame

    // laser (laser.v)
    parameter AIM_WIDTH = 2,                   // thin aim line
    parameter LASER_WIDTH = 8,                 // thick laser
    parameter LASER_SHOW_FRAMES = 60,          // laser stays 1 s
    parameter LASER_COOLDOWN_FRAMES = 300,     // 5 s between two lasers

    // HP
    parameter HP_W = 5,                        // 0..16 needs 5 bits
    parameter MAX_HP = 16,

    parameter FRAME_CYCLES = 833333, // 60 Hz at CLOCK_50, 60fps
    parameter COUNT_W = 20
)(
    input CLOCK_50,
    input [3:0] KEY,
    inout PS2_CLK,
    inout PS2_DAT,
    output [9:0] LEDR,
    output [7:0] VGA_R, VGA_G, VGA_B,
    output VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK
);

wire resetn;
assign resetn = KEY[0];

// game scene (from game_fsm, below)
wire [1:0] game_state; // START_SCREEN / GAME_SCREEN / END_SCREEN
wire playing; // 1 = GAME_SCREEN
wire player_won; // who won the last game (for "YOU WIN!" / "YOU LOSE!")
wire play_resetn; // boss, boss bullets, player bullets only run while playing
assign play_resetn = resetn && playing;

wire frame_tick;

frame_tick #(
    .FRAME_CYCLES(FRAME_CYCLES),
    .COUNT_W(COUNT_W)
) u_frame_tick (
    .clk(CLOCK_50),
    .resetn(resetn),
    .frame_tick(frame_tick)
);

wire left_click, right_down;
wire signed [8:0] dx, dy;

mouse_decoder m (
    .clock(CLOCK_50),
    .resetn(resetn),
    .PS2_CLK(PS2_CLK),
    .PS2_DAT(PS2_DAT),
    .dx(dx),
    .dy(dy),
    .left_click(left_click),
    .right_down(right_down)
);

wire move_en;
assign move_en = (dx != 9'sd0) || (dy != 9'sd0);

// player
wire [XW-1:0] p_x;
wire [YW-1:0] p_y;
wire p_bullet_fire, p_laser_fire; // left click: bullets; right held + left click: laser
wire aim_active; // right button held: aim line

player #(
    .SCREEN_WIDTH(SCREEN_WIDTH),
    .SCREEN_HEIGHT(SCREEN_HEIGHT),
    .PLAYER_WIDTH(PLAYER_WIDTH),
    .PLAYER_HEIGHT(PLAYER_HEIGHT)
) p (
    .CLOCK_50(CLOCK_50),
    .resetn(resetn),
    .move_en(move_en),
    .dx(dx),
    .dy(dy),
    .left_click(left_click),
    .right_down(right_down),
    .p_x(p_x),
    .p_y(p_y),
    .p_bullet_fire(p_bullet_fire),
    .p_laser_fire(p_laser_fire),
    .aim_active(aim_active)
);

// player bullets
wire p_bullet_active_1, p_bullet_active_2, p_bullet_active_3;
wire [XW-1:0] p_bullet_x_1, p_bullet_x_2, p_bullet_x_3;
wire [YW-1:0] p_bullet_y_1, p_bullet_y_2, p_bullet_y_3;
wire p_bullet_rest_1, p_bullet_rest_2, p_bullet_rest_3; // from damage_detect

player_bullet #(
    .PLAYER_BULLET_RELATIVE_X(PLAYER_BULLET_RELATIVE_X),
    .PLAYER_BULLET_RELATIVE_Y(PLAYER_BULLET_RELATIVE_Y),
    .PLAYER_BULLET_WIDTH(PLAYER_BULLET_WIDTH),
    .PLAYER_BULLET_HEIGHT(PLAYER_BULLET_HEIGHT),
    .BULLET_SPEED(BULLET_SPEED),
    .BURST_GAP_TICKS(BURST_GAP_TICKS)
) p_bullet (
    .CLOCK_50(CLOCK_50),
    .resetn(play_resetn), // no bullets outside the game
    .move_tick(frame_tick),
    .p_bullet_fire(p_bullet_fire),
    .p_x(p_x),
    .p_y(p_y),
    .p_bullet_rest_1(p_bullet_rest_1),
    .p_bullet_rest_2(p_bullet_rest_2),
    .p_bullet_rest_3(p_bullet_rest_3),
    .p_bullet_active_1(p_bullet_active_1),
    .p_bullet_active_2(p_bullet_active_2),
    .p_bullet_active_3(p_bullet_active_3),
    .p_bullet_x_1(p_bullet_x_1),
    .p_bullet_x_2(p_bullet_x_2),
    .p_bullet_x_3(p_bullet_x_3),
    .p_bullet_y_1(p_bullet_y_1),
    .p_bullet_y_2(p_bullet_y_2),
    .p_bullet_y_3(p_bullet_y_3)
);

// boss
wire [XW-1:0] b_x;
wire [YW-1:0] b_y;
wire b_bullet_fire;

boss #(
    .SCREEN_WIDTH(SCREEN_WIDTH),
    .BOSS_WIDTH(BOSS_WIDTH),
    .BOSS_Y(BOSS_Y),
    .BOSS_SPEED(BOSS_SPEED),
    .MOVE_CYCLES(FRAME_CYCLES),
    .FIRE_CYCLES(BOSS_FIRE_CYCLES)
) b (
    .CLOCK_50(CLOCK_50),
    .resetn(play_resetn), // boss starts again at every new game
    .b_x(b_x),
    .b_y(b_y),
    .b_bullet_fire(b_bullet_fire)
);

// ---------------------------------------------------------------- boss bullets
wire b_bullet_active_1, b_bullet_active_2, b_bullet_active_3;
wire [XW-1:0] b_bullet_x_1, b_bullet_x_2, b_bullet_x_3;
wire [YW-1:0] b_bullet_y_1, b_bullet_y_2, b_bullet_y_3;
wire b_bullet_rest_1, b_bullet_rest_2, b_bullet_rest_3; // from damage_detect

boss_bullet #(
    .SCREEN_WIDTH(SCREEN_WIDTH),
    .SCREEN_HEIGHT(SCREEN_HEIGHT),
    .BOSS_WIDTH(BOSS_WIDTH),
    .BOSS_HEIGHT(BOSS_HEIGHT),
    .PLAYER_WIDTH(PLAYER_WIDTH),
    .PLAYER_HEIGHT(PLAYER_HEIGHT),
    .BOSS_BULLET_WIDTH(BOSS_BULLET_WIDTH),
    .BOSS_BULLET_HEIGHT(BOSS_BULLET_HEIGHT),
    .BULLET_SPEED(BOSS_BULLET_SPEED),
    .MOVE_CYCLES(FRAME_CYCLES),
    .BURST_GAP_TICKS(BURST_GAP_TICKS)
) b_bullet (
    .CLOCK_50(CLOCK_50),
    .resetn(play_resetn),
    .b_bullet_fire(b_bullet_fire),
    .b_x(b_x),
    .p_x(p_x),
    .b_y(b_y),
    .p_y(p_y),
    .b_bullet_rest_1(b_bullet_rest_1),
    .b_bullet_rest_2(b_bullet_rest_2),
    .b_bullet_rest_3(b_bullet_rest_3),
    .b_bullet_active_1(b_bullet_active_1),
    .b_bullet_active_2(b_bullet_active_2),
    .b_bullet_active_3(b_bullet_active_3),
    .b_bullet_x_1(b_bullet_x_1),
    .b_bullet_x_2(b_bullet_x_2),
    .b_bullet_x_3(b_bullet_x_3),
    .b_bullet_y_1(b_bullet_y_1),
    .b_bullet_y_2(b_bullet_y_2),
    .b_bullet_y_3(b_bullet_y_3)
);

// laser: aim line, laser, cooldown, laser hit
wire beam_active, beam_is_laser;
wire [XW-1:0] beam_x, beam_w;
wire [YW-1:0] beam_y, beam_h;
wire laser_hit, laser_ready;

laser #(
    .XW(XW), .YW(YW),
    .PLAYER_WIDTH(PLAYER_WIDTH),
    .BOSS_WIDTH(BOSS_WIDTH), .BOSS_HEIGHT(BOSS_HEIGHT),
    .AIM_WIDTH(AIM_WIDTH), .LASER_WIDTH(LASER_WIDTH),
    .SHOW_FRAMES(LASER_SHOW_FRAMES), .COOLDOWN_FRAMES(LASER_COOLDOWN_FRAMES)
) u_laser (
    .clk(CLOCK_50),
    .resetn(play_resetn), // only in the game; cooldown starts fresh every game
    .frame_tick(frame_tick),
    .aim_active(aim_active),
    .laser_fire(p_laser_fire),
    .p_x(p_x), .p_y(p_y),
    .b_x(b_x), .b_y(b_y),
    .beam_active(beam_active), .beam_is_laser(beam_is_laser),
    .beam_x(beam_x), .beam_y(beam_y), .beam_w(beam_w), .beam_h(beam_h),
    .laser_hit(laser_hit),
    .laser_ready(laser_ready)
);

// damage + HP
wire p_damage, b_damage;
wire [HP_W-1:0] p_hp, b_hp;

damage_detect #(
    .XW(XW), .YW(YW),
    .PLAYER_WIDTH(PLAYER_WIDTH), .PLAYER_HEIGHT(PLAYER_HEIGHT),
    .BOSS_WIDTH(BOSS_WIDTH), .BOSS_HEIGHT(BOSS_HEIGHT),
    .PLAYER_BULLET_WIDTH(PLAYER_BULLET_WIDTH), .PLAYER_BULLET_HEIGHT(PLAYER_BULLET_HEIGHT),
    .BOSS_BULLET_WIDTH(BOSS_BULLET_WIDTH), .BOSS_BULLET_HEIGHT(BOSS_BULLET_HEIGHT)
) u_damage (
    .clk(CLOCK_50),
    .resetn(resetn),
    .p_x(p_x), .p_y(p_y),
    .b_x(b_x), .b_y(b_y),
    .p_bullet_x_1(p_bullet_x_1), .p_bullet_x_2(p_bullet_x_2), .p_bullet_x_3(p_bullet_x_3),
    .p_bullet_y_1(p_bullet_y_1), .p_bullet_y_2(p_bullet_y_2), .p_bullet_y_3(p_bullet_y_3),
    .p_bullet_active_1(p_bullet_active_1), .p_bullet_active_2(p_bullet_active_2), .p_bullet_active_3(p_bullet_active_3),
    .b_bullet_x_1(b_bullet_x_1), .b_bullet_x_2(b_bullet_x_2), .b_bullet_x_3(b_bullet_x_3),
    .b_bullet_y_1(b_bullet_y_1), .b_bullet_y_2(b_bullet_y_2), .b_bullet_y_3(b_bullet_y_3),
    .b_bullet_active_1(b_bullet_active_1), .b_bullet_active_2(b_bullet_active_2), .b_bullet_active_3(b_bullet_active_3),
    .b_damage(b_damage),
    .p_bullet_rest_1(p_bullet_rest_1), .p_bullet_rest_2(p_bullet_rest_2), .p_bullet_rest_3(p_bullet_rest_3),
    .p_damage(p_damage),
    .b_bullet_rest_1(b_bullet_rest_1), .b_bullet_rest_2(b_bullet_rest_2), .b_bullet_rest_3(b_bullet_rest_3)
);

hp_update #(
    .HP_W(HP_W),
    .MAX_HP(MAX_HP)
) u_hp (
    .clk(CLOCK_50),
    .resetn(resetn),
    .restart(!playing), // both HP stay full until the game starts
    .p_damage(p_damage),
    .b_damage(b_damage || laser_hit), // bullet hit or laser hit
    .p_hp(p_hp),
    .b_hp(b_hp)
);

// game scene FSM
game_fsm u_game_fsm (
    .clk(CLOCK_50),
    .resetn(resetn),
    .left_click(left_click),
    .p_dead(p_hp == 0),
    .b_dead(b_hp == 0),
    .state(game_state),
    .playing(playing),
    .player_won(player_won)
);

// display + VGA
wire vga_plot;
wire [XW-1:0] vga_x;
wire [YW-1:0] vga_y;
wire [CW-1:0] vga_colour;

display #(
    .XW(XW),
    .YW(YW),
    .CW(CW),
    .SCREEN_WIDTH(SCREEN_WIDTH),
    .SCREEN_HEIGHT(SCREEN_HEIGHT),
    .PLAYER_WIDTH(PLAYER_WIDTH),
    .PLAYER_HEIGHT(PLAYER_HEIGHT),
    .PLAYER_BULLET_WIDTH(PLAYER_BULLET_WIDTH),
    .PLAYER_BULLET_HEIGHT(PLAYER_BULLET_HEIGHT),
    .BOSS_WIDTH(BOSS_WIDTH),
    .BOSS_HEIGHT(BOSS_HEIGHT),
    .BOSS_BULLET_WIDTH(BOSS_BULLET_WIDTH),
    .BOSS_BULLET_HEIGHT(BOSS_BULLET_HEIGHT),
    .HP_W(HP_W),
    .MAX_HP(MAX_HP)
) u_display (
    .clk(CLOCK_50),
    .resetn(resetn),
    .scene(game_state),
    .player_won(player_won),
    .frame_tick(frame_tick),
    .p_x(p_x),
    .p_y(p_y),
    .p_bullet_x_1(p_bullet_x_1), .p_bullet_y_1(p_bullet_y_1), .p_bullet_active_1(p_bullet_active_1),
    .p_bullet_x_2(p_bullet_x_2), .p_bullet_y_2(p_bullet_y_2), .p_bullet_active_2(p_bullet_active_2),
    .p_bullet_x_3(p_bullet_x_3), .p_bullet_y_3(p_bullet_y_3), .p_bullet_active_3(p_bullet_active_3),
    .b_x(b_x),
    .b_y(b_y),
    .b_bullet_x_1(b_bullet_x_1), .b_bullet_y_1(b_bullet_y_1), .b_bullet_active_1(b_bullet_active_1),
    .b_bullet_x_2(b_bullet_x_2), .b_bullet_y_2(b_bullet_y_2), .b_bullet_active_2(b_bullet_active_2),
    .b_bullet_x_3(b_bullet_x_3), .b_bullet_y_3(b_bullet_y_3), .b_bullet_active_3(b_bullet_active_3),
    .p_hp(p_hp),
    .b_hp(b_hp),
    .beam_active(beam_active), .beam_is_laser(beam_is_laser),
    .beam_x(beam_x), .beam_y(beam_y), .beam_w(beam_w), .beam_h(beam_h),
    .vga_plot(vga_plot),
    .vga_x(vga_x),
    .vga_y(vga_y),
    .vga_colour(vga_colour)
);

vga_adapter #(
    .RESOLUTION("640x480"),
    .COLOR_DEPTH(CW),
    .BACKGROUND_IMAGE("./MIF/space_bg_640_9.mif") // same picture as the background ROM
) VGA (
    .resetn(resetn),
    .clock(CLOCK_50),
    .color(vga_colour),
    .x(vga_x),
    .y(vga_y),
    .write(vga_plot),
    .VGA_R(VGA_R),
    .VGA_G(VGA_G),
    .VGA_B(VGA_B),
    .VGA_HS(VGA_HS),
    .VGA_VS(VGA_VS),
    .VGA_BLANK_N(VGA_BLANK_N),
    .VGA_SYNC_N(VGA_SYNC_N),
    .VGA_CLK(VGA_CLK)
);

assign LEDR[0] = right_down;
assign LEDR[1] = p_bullet_active_1;
assign LEDR[2] = p_bullet_active_2;
assign LEDR[3] = p_bullet_active_3;
assign LEDR[4] = b_bullet_active_1;
assign LEDR[5] = b_bullet_active_2;
assign LEDR[6] = b_bullet_active_3;
assign LEDR[7] = laser_ready; // laser can be fired
assign LEDR[9:8] = game_state; // 00 start, 01 game, 10 end

endmodule
