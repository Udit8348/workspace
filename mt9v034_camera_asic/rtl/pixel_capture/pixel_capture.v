`default_nettype none

module pixel_capture (
  input  wire        s_pixclk,
  input  wire        s_rst_n,
  input  wire        s_frame_valid,
  input  wire        s_line_valid,
  input  wire [9:0]  s_dout,
  input  wire        capture_enable,
  input  wire        fifo_almost_full,
  
  output reg         fifo_wr_en,
  output reg  [15:0] fifo_wr_data,
  output reg         frame_active,
  output wire [9:0]  line_count,
  output wire [10:0] pixel_count,
  output reg         frame_drop_flag
);

  localparam [3:0] TOKEN_SOF   = 4'hF;
  localparam [3:0] TOKEN_SOL   = 4'hE;
  localparam [3:0] TOKEN_PIXEL = 4'h0;
  localparam [3:0] TOKEN_EOL   = 4'hD;
  localparam [3:0] TOKEN_EOF   = 4'hC;

  reg        frame_valid_d1;
  reg        line_valid_d1;
  reg        in_frame;
  reg        in_line;
  reg [9:0]  line_cnt;
  reg [10:0] pixel_cnt;
  reg [11:0] frame_cnt;
  reg        drop_next_frame;

  assign line_count = line_cnt;
  assign pixel_count = pixel_cnt;

  always @(posedge s_pixclk or negedge s_rst_n) begin
    if (!s_rst_n) begin
      frame_valid_d1 <= 1'b0;
      line_valid_d1  <= 1'b0;
    end else begin
      frame_valid_d1 <= s_frame_valid;
      line_valid_d1  <= s_line_valid;
    end
  end

  wire frame_start = s_frame_valid && !frame_valid_d1;
  wire frame_end   = !s_frame_valid && frame_valid_d1;
  wire line_start  = s_line_valid && !line_valid_d1 && s_frame_valid;
  wire line_end    = !s_line_valid && line_valid_d1 && s_frame_valid;

  always @(posedge s_pixclk or negedge s_rst_n) begin
    if (!s_rst_n) begin
      in_frame        <= 1'b0;
      in_line         <= 1'b0;
      line_cnt        <= 10'd0;
      pixel_cnt       <= 11'd0;
      frame_cnt       <= 12'd0;
      frame_active    <= 1'b0;
      drop_next_frame <= 1'b0;
      frame_drop_flag <= 1'b0;
    end else begin
      if (!capture_enable) begin
        in_frame        <= 1'b0;
        in_line         <= 1'b0;
        frame_active    <= 1'b0;
      end else begin
        if (frame_start) begin
          if (drop_next_frame || fifo_almost_full) begin
            in_frame     <= 1'b0;
            frame_active <= 1'b0;
            drop_next_frame <= 1'b1;
            frame_drop_flag <= 1'b1;
          end else begin
            in_frame     <= 1'b1;
            frame_active <= 1'b1;
            line_cnt     <= 10'd0;
            drop_next_frame <= 1'b0;
          end
        end else if (frame_end) begin
          in_frame     <= 1'b0;
          frame_active <= 1'b0;
          if (in_frame) begin
            frame_cnt <= frame_cnt + 12'd1;
          end
          if (!fifo_almost_full) begin
            drop_next_frame <= 1'b0;
          end
        end

        if (line_start && in_frame) begin
          in_line   <= 1'b1;
          pixel_cnt <= 11'd0;
        end else if (line_end && in_frame) begin
          in_line <= 1'b0;
          line_cnt <= line_cnt + 10'd1;
        end else if (in_line && in_frame) begin
          pixel_cnt <= pixel_cnt + 11'd1;
        end
      end
    end
  end

  always @(posedge s_pixclk or negedge s_rst_n) begin
    if (!s_rst_n) begin
      fifo_wr_en   <= 1'b0;
      fifo_wr_data <= 16'd0;
    end else begin
      fifo_wr_en   <= 1'b0;
      fifo_wr_data <= 16'd0;

      if (capture_enable && in_frame) begin
        if (frame_start && !drop_next_frame && !fifo_almost_full) begin
          fifo_wr_en   <= 1'b1;
          fifo_wr_data <= {TOKEN_SOF, frame_cnt};
        end else if (line_start) begin
          fifo_wr_en   <= 1'b1;
          fifo_wr_data <= {TOKEN_SOL, 2'b00, line_cnt};
        end else if (line_end) begin
          fifo_wr_en   <= 1'b1;
          fifo_wr_data <= {TOKEN_EOL, 1'b0, pixel_cnt};
        end else if (in_line && s_line_valid) begin
          fifo_wr_en   <= 1'b1;
          fifo_wr_data <= {TOKEN_PIXEL, 2'b00, s_dout};
        end
      end

      if (frame_end && in_frame) begin
        fifo_wr_en   <= 1'b1;
        fifo_wr_data <= {TOKEN_EOF, frame_cnt};
      end
    end
  end

endmodule

`default_nettype wire
