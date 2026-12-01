// recieve the start coordinates (x, y), assume it as the top-left
// make start = 1 for one clock
// output one pixel per clock on plot/x/y/colour
// connect to vga_adapter .write/ .x / .y/ .colour
// when last pixel is drawn, done = 1
// scan from left to right, top to bottom

// three parts:
// draw_rect_control: FSM IDLE->DRAW->DONE
// draw_rect_datapath
// draw_rect

// to draw a w*h rectangle, takes w*h+2 clock

// colour_mode says where the colour of each pixel comes from:
//   MODE_SOLID      (0): colour_in, the whole rectangle has one colour (bullets, HP bars)
//   MODE_PICTURE    (1): the picture ROM (player / boss picture).
//                        TRANSPARENT pixels are not plotted.
//   MODE_BACKGROUND (2): the background ROM (used to clear the screen and to erase).
//                        The background is stored at 1/4 size (160 x 120), so
//                        screen pixel (x, y) reads word (y/4) * 160 + (x/4).
//   MODE_TEXT       (3): the text ROM (1 bit per pixel): 1 = draw colour_in,
//                        0 = not plotted ("CLICK TO START" / "CLICK TO RESTART").
//
// picture_addr starts at picture_base and counts +1 per pixel, in the same
// order the pixels are drawn (left to right, top to bottom), so pixel k of the
// rectangle reads word picture_base + k. It is used for BOTH the picture ROM
// and the text ROM (only the ROM selected by colour_mode is used).
// w must equal the picture / text width.
//
// The ROMs need one clock to answer, so plot / x / y are delayed by one
// register stage to line up with the ROM output (for every rectangle).

// sizes are parameters (passed down from top -> display -> draw_rect),
// the defaults below are our 640x480, 9-bit colour screen

// draw_rect_control (no widths inside, so it needs no parameters)

module draw_rect_control (
    input  clk,
    input  resetn,
    input  start, // start = 1, draw a new rectangle
    input  empty, // draw nothing, w == 0 or h == 0
    input  last_col, // cx is at the last column
    input  last_row, // cy is at the last row
    output load, // save the inputs, clear cx and cy
    output draw_en, // output this pixel, then count
    output done // finished, done = 1
);

    localparam S_IDLE = 2'd0, // waiting for start
               S_DRAW = 2'd1, // one pixel per clock
               S_DONE = 2'd2; // finished, stay here for one clock

    reg [1:0] state, next_state;

    always @(*) begin
        next_state = state; // default case
        case (state)
            S_IDLE: if (start)
                        next_state = empty ? S_DONE : S_DRAW; // empty-> done, !empty-> begin to draw
            S_DRAW: if (last_col && last_row) // this is the last pixel, then done
                        next_state = S_DONE;
            S_DONE: next_state = S_IDLE;
            default: next_state = S_IDLE;
        endcase
    end

    always @(posedge clk) begin
        if (!resetn) state <= S_IDLE;
        else state <= next_state;
    end

    assign load = (state == S_IDLE) && start; // begin to draw new rect, record input, clear cx, cy
    assign draw_en = (state == S_DRAW); // draw_en = 1, pass the coordinates to VGA, draw a pixel, plot = 1
    assign done = (state == S_DONE); // work finished

endmodule

module draw_rect_datapath #(
    parameter XW = 10, // x bits: 0..639
    parameter YW = 9, // y bits: 0..479
    parameter CW = 9, // colour bits {RRR,GGG,BBB}
    parameter SCREEN_WIDTH  = 640,
    parameter SCREEN_HEIGHT = 480,
    parameter PICTURE_AW = 16, // picture / text ROM address bits (31150 text words < 65536)
    parameter BG_AW = 15, // background ROM address bits (19200 words < 32768)
    parameter BG_SHIFT = 2, // background is stored at 1 / 2^BG_SHIFT = 1/4 size
    parameter TRANSPARENT = 9'b111_000_111 // picture colour that is not drawn
)(
    input clk,
    input resetn,
    input load, // from control
    input draw_en, // from control
    input [XW-1:0] x0, // top-left corner
    input [YW-1:0] y0,
    input [XW-1:0] w, // width  (number of columns)
    input [YW-1:0] h, // height (number of rows)
    input [CW-1:0] colour_in,
    input [1:0] colour_mode, // MODE_SOLID / MODE_PICTURE / MODE_BACKGROUND / MODE_TEXT
    input [PICTURE_AW-1:0] picture_base, // first ROM word of the picture / text
    input [CW-1:0] picture_colour, // from the picture ROM (one clock after picture_addr)
    input text_bit, // from the text ROM (one clock after picture_addr)
    input [CW-1:0] bg_colour, // from the background ROM (one clock after bg_addr)

    output last_col, // to control
    output last_row, // to control
    output empty, // to control

    output reg [PICTURE_AW-1:0] picture_addr, // to the picture ROM and the text ROM
    output [BG_AW-1:0] bg_addr, // to the background ROM
    output plot, // to vga_adapter .write
    output reg [XW-1:0] x, // to vga_adapter .x
    output reg [YW-1:0] y, // to vga_adapter .y
    output reg [CW-1:0] colour // to vga_adapter .color
);

    localparam MODE_SOLID = 2'd0,
               MODE_PICTURE = 2'd1,
               MODE_BACKGROUND = 2'd2,
               MODE_TEXT = 2'd3;

    localparam BG_WIDTH = SCREEN_WIDTH >> BG_SHIFT; // 160 words per background row

    reg [XW-1:0] x0_r, w_r;
    reg [YW-1:0] y0_r, h_r;
    reg [CW-1:0] colour_r;
    reg [1:0] colour_mode_r;

    reg [XW-1:0] cx; // current col
    reg [YW-1:0] cy; // current row

    always @(posedge clk) begin
        if (!resetn) begin
        // initialize the parameters
            x0_r <= 0;  y0_r <= 0;  w_r <= 0;  h_r <= 0;  colour_r <= 0;  colour_mode_r <= MODE_SOLID;
            cx   <= 0;  cy   <= 0;  picture_addr <= 0;
        end
        else if (load) begin // load = 1, drawing a new rectangle is allowed
            x0_r <= x0;  y0_r <= y0;  w_r <= w;  h_r <= h;  colour_r <= colour_in;  colour_mode_r <= colour_mode;
            cx   <= 0;   cy   <= 0;   picture_addr <= picture_base;
        end
        else if (draw_en) begin // draw one pixel per clock
        // left to right, top to bottom
            if (last_col) begin // end of this row:
                cx <= 0;
                if (!last_row)
                    cy <= cy + 1'b1;
            end
            else
                cx <= cx + 1'b1;
            picture_addr <= picture_addr + 1'b1; // next pixel = next ROM word
        end
    end

    assign last_col = (cx == w_r - 1'b1);
    assign last_row = (cy == h_r - 1'b1);

    assign empty = (w == 0) || (h == 0);

    // one extra bit so a big sum cannot wrap around to a small number
    wire [XW:0] x_sum = {1'b0, x0_r} + {1'b0, cx};
    wire [YW:0] y_sum = {1'b0, y0_r} + {1'b0, cy};

    wire in_screen = (x_sum < SCREEN_WIDTH) && (y_sum < SCREEN_HEIGHT); // off-screen pixels are skipped

    // background address: drop the low 2 bits of x and y (divide by 4), then row * 160 + col
    // (* 160 is a constant multiply = (row << 7) + (row << 5): two shifts and an adder)
    wire [YW:0] bg_row = y_sum >> BG_SHIFT;
    wire [XW:0] bg_col = x_sum >> BG_SHIFT;
    assign bg_addr = bg_row * BG_WIDTH + bg_col;

    // delay register: wait one clock for the ROMs, so x, y, plot and the ROM output belong to the same pixel
    reg plot_d;
    always @(posedge clk) begin
        if (!resetn) begin
            plot_d <= 0;  x <= 0;  y <= 0;
        end
        else begin
            plot_d <= draw_en && in_screen; // this pixel is inside the screen
            x <= x_sum[XW-1:0];
            y <= y_sum[YW-1:0];
        end
    end

    // colour MUX (4-to-1; SOLID and TEXT both use colour_in)
    always @(*) begin
        case (colour_mode_r)
            MODE_PICTURE:    colour = picture_colour;
            MODE_BACKGROUND: colour = bg_colour;
            default:         colour = colour_r;
        endcase
    end

    // pixels that are not plotted: transparent picture pixels and the empty (0) pixels of the text
    wire transparent = ((colour_mode_r == MODE_PICTURE) && (picture_colour == TRANSPARENT))
                    || ((colour_mode_r == MODE_TEXT) && !text_bit);

    assign plot = plot_d && !transparent; // when plot = 1, this pixel is allowed to draw

endmodule

// connext draw_rect_control with datapath
module draw_rect #(
    parameter XW = 10,
    parameter YW = 9,
    parameter CW = 9,
    parameter SCREEN_WIDTH  = 640,
    parameter SCREEN_HEIGHT = 480,
    parameter PICTURE_AW = 16,
    parameter BG_AW = 15,
    parameter BG_SHIFT = 2
)(
    input clk,
    input resetn,
    input start,
    input [XW-1:0] x0,
    input [YW-1:0] y0,
    input [XW-1:0] w,
    input [YW-1:0] h,
    input [CW-1:0] colour_in,
    input [1:0] colour_mode,
    input [PICTURE_AW-1:0] picture_base,
    input [CW-1:0] picture_colour,
    input text_bit,
    input [CW-1:0] bg_colour,

    output [PICTURE_AW-1:0] picture_addr,
    output [BG_AW-1:0] bg_addr,
    output plot,
    output [XW-1:0] x,
    output [YW-1:0] y,
    output [CW-1:0] colour,
    output done
);

    wire load, draw_en; // control  -> datapath
    wire last_col, last_row, empty; // datapath -> control

    draw_rect_control u_control (
        .clk(clk), .resetn(resetn), .start(start),
        .empty(empty), .last_col(last_col), .last_row(last_row),
        .load(load), .draw_en(draw_en), .done(done)
    );

    // pass the parameters one level further down
    draw_rect_datapath #(
        .XW(XW), .YW(YW), .CW(CW),
        .SCREEN_WIDTH(SCREEN_WIDTH), .SCREEN_HEIGHT(SCREEN_HEIGHT),
        .PICTURE_AW(PICTURE_AW), .BG_AW(BG_AW), .BG_SHIFT(BG_SHIFT)
    ) u_datapath (
        .clk(clk), .resetn(resetn), .load(load), .draw_en(draw_en),
        .x0(x0), .y0(y0), .w(w), .h(h), .colour_in(colour_in),
        .colour_mode(colour_mode), .picture_base(picture_base),
        .picture_colour(picture_colour), .text_bit(text_bit), .bg_colour(bg_colour),
        .last_col(last_col), .last_row(last_row), .empty(empty),
        .picture_addr(picture_addr), .bg_addr(bg_addr),
        .plot(plot), .x(x), .y(y), .colour(colour)
    );

endmodule
