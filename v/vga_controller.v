module vga_controller(
	iRST_n,
	iVGA_CLK,
	iUP_BTN,
	iDOWN_BTN,
	oBLANK_n,
	oHS,
	oVS,
	oVGA_B,
	oVGA_G,
	oVGA_R
);
	input  wire       iRST_n;
	input  wire       iVGA_CLK;
	input  wire       iUP_BTN;
	input  wire       iDOWN_BTN;
	output reg        oBLANK_n;
	output reg        oHS;
	output reg        oVS;
	output wire [3:0] oVGA_B;
	output wire [3:0] oVGA_G;
	output wire [3:0] oVGA_R;

	parameter VIDEO_W    = 640;
	parameter VIDEO_H    = 480;
	
	parameter PADDLE_X = 40;
	parameter PADDLE_W = 12;
	parameter PADDLE_H = 80;
	parameter PADDLE_SPD = 4;

	parameter WALL_W = 16;
	parameter WALL_X = VIDEO_W - WALL_W;

	parameter BALL_SIZE  = 12;

	wire cBLANK_n;
	wire cHS;
	wire cVS;
	wire rst;
	wire frame_pulse;

	reg blank_q;
	reg [9:0] x;
	reg [9:0] y;
	reg [23:0] bgr_data;
	
	// ~~ BOILERPLATE CODE START ~~ 
	assign rst = ~iRST_n;
	reg prev_vs;
	
	always @(posedge iVGA_CLK or negedge iRST_n) begin
		if (!iRST_n)
			prev_vs <= 1'b1;
		else
			prev_vs <= cVS;
	end

	// 1-cycle pulse once per vertical sync cycle
	assign frame_pulse = (~prev_vs && cVS);

	video_sync_generator LTM_ins (
		.vga_clk(iVGA_CLK),
		.reset(rst),
		.blank_n(cBLANK_n),
		.HS(cHS),
		.VS(cVS)
	);

	// Register cBLANK_n on posedge iVGA_CLK so x, y, and frame_pulse stay aligned
	always @(posedge iVGA_CLK or negedge iRST_n) begin
		if (!iRST_n)
			blank_q <= 1'b0;
		else
			blank_q <= cBLANK_n;
	end

	// ~~ BOILERPLATE CODE END ~~ 
	
	// Track active (x, y) pixel coordinates
	always @(posedge iVGA_CLK or negedge iRST_n) begin
		if (!iRST_n) begin
			x <= 10'd0;
			y <= 10'd0;
		end else if (!cVS) begin
			x <= 10'd0;
			y <= 10'd0;
		end else if (cBLANK_n) begin
			if (x == VIDEO_W - 1) begin
				x <= 10'd0;
				if (y < VIDEO_H - 1)
					y <= y + 10'd1;
			end else begin
				x <= x + 10'd1;
			end
		end else begin
			x <= 10'd0;
		end
	end

	// --- Single-player paddle state (top edge y in 0 .. VIDEO_H - PADDLE_H) ---
	reg [9:0] paddle_y;

	always @(posedge iVGA_CLK or negedge iRST_n) begin
		if (!iRST_n) begin
			paddle_y <= (VIDEO_H - PADDLE_H) / 2;
		end else if (frame_pulse) begin
			// Screen y=0 is TOP, y=479 is BOTTOM
			if (iUP_BTN && !iDOWN_BTN) begin
				if (paddle_y > PADDLE_SPD)
					paddle_y <= paddle_y - PADDLE_SPD;
				else
					paddle_y <= 10'd0;
			end else if (iDOWN_BTN && !iUP_BTN) begin
				if (paddle_y + PADDLE_H + PADDLE_SPD < VIDEO_H)
					paddle_y <= paddle_y + PADDLE_SPD;
				else
					paddle_y <= VIDEO_H - PADDLE_H;
			end
		end
	end

	// --- Single-player ball + wall state ---
	reg [9:0] ball_x;
	reg [9:0] ball_y;
	reg signed [9:0] vx;
	reg signed [9:0] vy;
	reg missed;

	reg signed [10:0] next_x;
	reg signed [10:0] next_y;
	reg signed [10:0] next_vx;
	reg signed [10:0] next_vy;

	always @(*) begin
		missed = (ball_x == 10'd0);
	end

	always @(posedge iVGA_CLK or negedge iRST_n) begin
		if (!iRST_n) begin
			ball_x <= VIDEO_W / 2;
			ball_y <= VIDEO_H / 2;
			vx <= 10'sd4;
			vy <= 10'sd2;
		end else if (missed && frame_pulse) begin
			ball_x <= VIDEO_W / 2;
			ball_y <= VIDEO_H / 2;
			vx <= 10'sd4;
			vy <= 10'sd2;
		end else if (frame_pulse) begin
			next_x = $signed({1'b0, ball_x}) + vx;
			next_y = $signed({1'b0, ball_y}) + vy;
			next_vx = vx;
			next_vy = vy;

			// Top and bottom screen bounce
			if (next_y <= 0) begin
				next_y = 0;
				next_vy = -next_vy;
			end else if (next_y + BALL_SIZE >= VIDEO_H) begin
				next_y = VIDEO_H - BALL_SIZE;
				next_vy = -next_vy;
			end

			// Right wall bounce
			if (next_x + BALL_SIZE >= WALL_X) begin
				next_x = WALL_X - BALL_SIZE;
				next_vx = -next_vx;
			end

			// Paddle hit (moving left toward paddle)
			if ((next_vx < 0) &&
			    (next_x <= PADDLE_X + PADDLE_W) &&
			    (next_x + BALL_SIZE >= PADDLE_X) &&
			    (next_y + BALL_SIZE >= paddle_y) &&
			    (next_y <= paddle_y + PADDLE_H)) begin
				next_x  = PADDLE_X + PADDLE_W;
				next_vx = -next_vx;
				next_vy = ((next_y + (BALL_SIZE / 2)) - (paddle_y + (PADDLE_H / 2))) / 8;
				if (next_vy == 0)
					next_vy = (vx < 0) ? 2 : -2;
			end

			// Clamp coordinates before writing unsigned 10-bit registers
			if (next_x <= 0)
				ball_x <= 10'd0;
			else if (next_x + BALL_SIZE >= WALL_X)
				ball_x <= WALL_X - BALL_SIZE;
			else
				ball_x <= next_x[9:0];

			if (next_y <= 0)
				ball_y <= 10'd0;
			else if (next_y + BALL_SIZE >= VIDEO_H)
				ball_y <= VIDEO_H - BALL_SIZE;
			else
				ball_y <= next_y[9:0];

			vx <= next_vx[9:0];
			vy <= next_vy[9:0];
		end
	end

	// --- Pixel region checks ---
	wire hit_wall = (x >= WALL_X) && (x < (WALL_X + WALL_W)) && (y < VIDEO_H);
	
	wire hit_paddle = (x >= PADDLE_X) && (x < (PADDLE_X + PADDLE_W)) && (y >= paddle_y) && (y < (paddle_y + PADDLE_H));
	
	wire hit_ball = (x >= ball_x) && (x < (ball_x + BALL_SIZE)) && (y >= ball_y) && (y < (ball_y + BALL_SIZE));

	always @(posedge iVGA_CLK or negedge iRST_n) begin
		if (!iRST_n) begin
			bgr_data <= 24'h000000;
		end else if (!cBLANK_n) begin
			bgr_data <= 24'h000000;
		end else if (hit_wall || hit_paddle || hit_ball) begin
			bgr_data <= 24'hffffff;
		end else begin
			bgr_data <= 24'h000000;
		end
	end
	
	// ~~ BOILERPLATE CODE START ~~ 
	assign oVGA_B = bgr_data[23:20];
	assign oVGA_G = bgr_data[15:12];
	assign oVGA_R = bgr_data[7:4];

	always @(posedge iVGA_CLK) begin
		oHS <= cHS;
		oVS <= cVS;
		oBLANK_n <= cBLANK_n;
	end

	// SignalTap debug counter
	reg [18:0] H_Cont /* synthesis noprune */;

	always @(posedge iVGA_CLK or negedge iRST_n) begin
		if (!iRST_n)
			H_Cont <= 19'd0;
		else if (oHS == 1'b1)
			H_Cont <= H_Cont + 19'd1;
		else
			H_Cont <= 19'd0;
	end
	// ~~ BOILERPLATE CODE END ~~ 
endmodule