`default_nettype none

module tt_um_QTOGAL_2048 (
    input  wire [7:0] ui_in,    
    output wire [7:0] uo_out,   
    input  wire [7:0] uio_in,   
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,      
    input  wire       rst_n     
);


  wire       hsync, vsync, video_active;
  wire [9:0] pix_x, pix_y;

  hvsync_generator hvsync_gen (
      .clk       (clk),
      .reset     (~rst_n),
      .hsync     (hsync),
      .vsync     (vsync),
      .display_on(video_active),
      .hpos      (pix_x),
      .vpos      (pix_y)
  );

  // TinyVGA Pmod pin
  wire [1:0] R, G, B;
  assign uo_out = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};

//unused outputs assigned 0
  assign uio_out = 8'b0;
  assign uio_oe  = 8'b0;
  wire _unused_ok = &{ena, ui_in[7:5], uio_in};


  wire frame_tick = (pix_x == 10'd0) && (pix_y == 10'd480);

  wire       move_valid, new_game;
  wire [1:0] move_dir;

//button click

  buttons btns (
      .clk       (clk),
      .rst_n     (rst_n),
      .btn       (ui_in[4:0]),
      .sample    (frame_tick),
      .move_valid(move_valid),
      .move_dir  (move_dir),
      .new_game  (new_game)
  );

//drwaing the board

  reg [3:0] board [0:15];
  integer i;

  always @(posedge clk) begin
    if (!rst_n || new_game) begin
      for (i = 0; i < 16; i++)
        board[i] <= 4'd0;  // empty board
    end else if (move_valid) begin
      if (move_dir&0) begin
        
      end
    end
  end

  // 64x64 px cells with 4 px gaps, centred on 640x480
  localparam BOARD_X = 190;  // (640-260)/2
  localparam BOARD_Y = 110;  // (480-260)/2

  // Pixel position relative to the board's top-left corner.
  // Anything negative wraps around as large number (<256 check works later because of this).
  wire [9:0] bx = pix_x - BOARD_X;
  wire [9:0] by = pix_y - BOARD_Y;

  // Cells can be determined by reading the bits above bit 5 because they are 64px

  wire [1:0] col = bx[7:6];
  wire [1:0] row = by[7:6];

  // Inside the 256x256 grid, and not in the 4 px gap at the left/top of each cell
  // bx and by should have 00 in the top two digits when <256
  // bx and by should not have 00 [5:2] since those are the 4px gap on the left and top
  wire in_cell = (bx[9:8] == 2'b00) && (by[9:8] == 2'b00)
              && (bx[5:2] != 4'b0)  && (by[5:2] != 4'b0);

  // The grid plus the 4 px gap on its right/bottom edge
  wire in_frame = (bx < 10'd260) && (by < 10'd260);

 //color assigned to each value in a cell
  wire [3:0] value = board[{row, col}];

  reg [5:0] tile_color;  // {RR, GG, BB}
  always @(*) begin
    case (value)
      4'd0:    tile_color = 6'b10_10_10;  // empty  gray
      4'd1:    tile_color = 6'b11_11_11;  // 2      white
      4'd2:    tile_color = 6'b11_11_10;  // 4      cream
      4'd3:    tile_color = 6'b11_10_01;  // 8      light orange
      4'd4:    tile_color = 6'b11_10_00;  // 16     orange
      4'd5:    tile_color = 6'b11_01_00;  // 32     dark orange
      4'd6:    tile_color = 6'b11_00_00;  // 64     red
      4'd7:    tile_color = 6'b11_11_00;  // 128    yellow
      4'd8:    tile_color = 6'b00_11_00;  // 256    green
      4'd9:    tile_color = 6'b00_11_11;  // 512    cyan
      4'd10:   tile_color = 6'b00_01_11;  // 1024   blue
      4'd11:   tile_color = 6'b11_00_11;  // 2048   magenta
      default: tile_color = 6'b01_00_01;  // 12-15 should never happen: dark purple
    endcase
  end

  // Output black outside the visible area
  assign {R, G, B} = !video_active ? 6'b00_00_00 :
                     in_cell       ? tile_color  :
                     in_frame      ? 6'b01_01_01 :  // gaps: dark gray
                                     6'b00_00_00;   // background: black

endmodule


//debounce

module buttons (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [4:0] btn,         // ui_in[4:0]: 0 up, 1 down, 2 left, 3 right, 4 new game
    input  wire       sample,      
    output wire       move_valid,  
    output wire [1:0] move_dir,    
    output wire       new_game     
);

  // Synchronizer
  reg [4:0] sync1, sync2;
  always @(posedge clk) begin
    sync1 <= btn;
    sync2 <= sync1;   
  end

  // Debounce
  reg [4:0] last;  // what the buttons were at the previous look
  always @(posedge clk) begin
    if (!rst_n)
      last <= 5'b11111;  // a button held during reset must be released and pressed again
    else if (sample)
      last <= sync2;     // otherwise unchanged: changes between looks are ignored
  end

  // ---- 3. Edge detect: down now, up at the last look, and only on a look cycle
  wire [4:0] pressed = sample ? (sync2 & ~last) : 5'b00000;
  //                            └─ bitwise: checks all 5 buttons at once

  // ---- Turn the 4 direction buttons into a valid flag + a 2-bit direction.
  // If two are pressed in the same frame, the first one listed wins.
  assign move_valid = |pressed[3:0];      // any direction pressed
  assign move_dir   = pressed[2] ? 2'd0 :  // left
                      pressed[3] ? 2'd1 :  // right
                      pressed[0] ? 2'd2 :  // up
                                   2'd3;   // down 
  assign new_game   = pressed[4];

endmodule