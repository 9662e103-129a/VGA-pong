// Rendering simulation: run from the repo root with
//   iverilog -g2012 -o render_sim sim/render_tb.v v/vga_controller.v v/video_sync_generator.v && vvp render_sim
// Writes frame2.ppm..frame4.ppm (640x480) timed from the HSYNC/VSYNC outputs.
`timescale 1ns/1ps
module tb;
  reg clk=0, rst_n=0, up=0, dn=0;
  wire hs, vs, bl; wire [3:0] r,g,b;
  always #20 clk = ~clk; // 25 MHz, same as PLL c0 (50 MHz / 2)
  vga_controller dut(.iRST_n(rst_n),.iVGA_CLK(clk),.iUP_BTN(up),.iDOWN_BTN(dn),
    .oBLANK_n(bl),.oHS(hs),.oVS(vs),.oVGA_B(b),.oVGA_G(g),.oVGA_R(r));
  // Monitor emulation: time pixels from the sync edges at the module's outputs
  integer hc=0, vc=0, frame=0, f, nonblack_outside=0, tear=0;
  reg phs=1, pvs=1; reg [9:0] bx0, by0, py0;
  initial begin
    #1000 rst_n=1;
  end
  always @(posedge clk) begin
    if (phs && !hs) begin hc=0; vc=vc+1; end else hc=hc+1;
    if (pvs && !vs) begin vc=0; frame=frame+1;
      if (frame>=2 && frame<=4) begin
        f=$fopen($sformatf("frame%0d.ppm",frame),"w");
        $fwrite(f,"P3\n640 480\n15\n");
      end
    end
    phs=hs; pvs=vs;
    if (frame>=2 && frame<=4) begin
      if (hc>=144 && hc<784 && vc>=34 && vc<514) begin
        $fwrite(f,"%0d %0d %0d\n",r,g,b);
        if (hc==144 && vc==34) begin bx0=dut.ball_x; by0=dut.ball_y; py0=dut.paddle_y; end
        if (dut.ball_x!=bx0 || dut.ball_y!=by0 || dut.paddle_y!=py0) tear=tear+1;
      end else if (r|g|b) nonblack_outside=nonblack_outside+1;
      if (hc==784 && vc==513) begin
        $display("frame %0d ball=(%0d,%0d) paddle_y=%0d", frame, bx0, by0, py0);
        $fclose(f);
      end
    end
    if (frame==5) begin
      $display("nonblack outside active=%0d  state changes during active scan=%0d", nonblack_outside, tear);
      $finish;
    end
  end
endmodule
