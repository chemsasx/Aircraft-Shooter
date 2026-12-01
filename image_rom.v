// ============================================================================
// image_rom.v  -  a picture stored in on-chip memory (read-only)
// ----------------------------------------------------------------------------
// One colour per word (CW bits: 9 = {RRR,GGG,BBB}, 1 for the text ROM). The words are read from a text
// file (one 3-digit hex number per line) with $readmemh when the FPGA is
// programmed / the simulation starts. Quartus builds this from M10K blocks.
//
// Read is synchronous: the colour of "address" appears ONE clock later.
//
// Used three times in display.v:
//   picture ROM    : MIF/pictures.hex   9-bit, player 37 x 66 (words 0 .. 2441)
//                                       then boss 112 x 117 (words 2442 .. 15545)
//                                       then boss bullet 40 x 10 (words 15546 .. 15945)
//                                       1c7 = TRANSPARENT (not drawn)
//   text ROM       : MIF/text.hex       1-bit, 1 = letter, all 35 rows high, one after another:
//                                       "CLICK TO START" 415, "CLICK TO RESTART" 475,
//                                       "AIRCRAFT SHOOTER" 475, "YOU WIN!" 235, "YOU LOSE!" 265
//                                       (65275 words)
//   background ROM : MIF/space_bg_160x120.hex  9-bit, one word per 4 x 4 block of the screen
// (MIF/*_preview.png show what they look like.)
// ============================================================================
module image_rom #(
    parameter AW = 14,                         // address bits
    parameter CW = 9,                          // colour bits
    parameter DEPTH = 15546,                   // number of words
    parameter INIT_FILE = "MIF/pictures.hex"
)(
    input clk,
    input [AW-1:0] address,
    output reg [CW-1:0] colour
);

    reg [CW-1:0] memory [0:DEPTH-1];

    initial $readmemh(INIT_FILE, memory);      // load the picture

    always @(posedge clk)
        colour <= memory[address];

endmodule
