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
