`default_nettype none

module pixel_formatter (
  input  wire        clk,
  input  wire        rst_n,
  
  input  wire        token_valid,
  input  wire [15:0] token_data,
  output reg         token_ready,
  
  input  wire [1:0]  output_format,
  input  wire        crop_enable,
  input  wire [9:0]  crop_x0,
  input  wire [9:0]  crop_y0,
  input  wire [9:0]  crop_x1,
  input  wire [9:0]  crop_y1,
  input  wire        downsample_enable,
  
  output reg         out_valid,
  output reg  [7:0]  out_data,
  output reg         out_sof,
  output reg         out_eof,
  output reg  [15:0] frame_width,
  output reg  [15:0] frame_height
);

  localparam [1:0] FMT_RAW8  = 2'd0;
  localparam [1:0] FMT_RAW10 = 2'd1;
  localparam [1:0] FMT_RAW16 = 2'd2;

  localparam [3:0] TOKEN_SOF   = 4'hF;
  localparam [3:0] TOKEN_SOL   = 4'hE;
  localparam [3:0] TOKEN_PIXEL = 4'h0;
  localparam [3:0] TOKEN_EOL   = 4'hD;
  localparam [3:0] TOKEN_EOF   = 4'hC;

  localparam [2:0] ST_IDLE        = 3'd0;
  localparam [2:0] ST_HEADER      = 3'd1;
  localparam [2:0] ST_PROCESS     = 3'd2;
  localparam [2:0] ST_RAW10_PACK  = 3'd3;
  localparam [2:0] ST_RAW16_BYTE2 = 3'd4;

  reg [2:0]  state;
  reg [3:0]  header_byte_cnt;
  reg [10:0] current_x;
  reg [9:0]  current_y;
  reg [11:0] frame_number;
  reg [15:0] actual_width;
  reg [15:0] actual_height;
  
  reg [9:0]  pixel_buf[0:3];
  reg [1:0]  pixel_buf_cnt;
  reg [2:0]  pack_byte_cnt;

  wire [3:0] token_type = token_data[15:12];
  wire [9:0] pixel_data = token_data[9:0];

  wire in_crop_x = (!crop_enable) || ((current_x >= {1'b0, crop_x0}) && (current_x <= {1'b0, crop_x1}));
  wire in_crop_y = (!crop_enable) || ((current_y >= crop_y0) && (current_y <= crop_y1));
  wire in_crop   = in_crop_x && in_crop_y;
  
  wire skip_downsample = downsample_enable && ((current_x[0]) || (current_y[0]));

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state           <= ST_IDLE;
      token_ready     <= 1'b0;
      out_valid       <= 1'b0;
      out_data        <= 8'd0;
      out_sof         <= 1'b0;
      out_eof         <= 1'b0;
      header_byte_cnt <= 4'd0;
      current_x       <= 11'd0;
      current_y       <= 10'd0;
      frame_number    <= 12'd0;
      pixel_buf_cnt   <= 2'd0;
      pack_byte_cnt   <= 3'd0;
      frame_width     <= 16'd0;
      frame_height    <= 16'd0;
      actual_width    <= 16'd0;
      actual_height   <= 16'd0;
    end else begin
      out_valid <= 1'b0;
      out_sof   <= 1'b0;
      out_eof   <= 1'b0;
      token_ready <= 1'b0;

      case (state)
        ST_IDLE: begin
          if (token_valid && token_type == TOKEN_SOF) begin
            frame_number <= token_data[11:0];
            current_x    <= 11'd0;
            current_y    <= 10'd0;
            pixel_buf_cnt <= 2'd0;
            
            if (crop_enable) begin
              actual_width  <= {6'd0, (crop_x1 - crop_x0 + 10'd1)};
              actual_height <= {6'd0, (crop_y1 - crop_y0 + 10'd1)};
            end else begin
              actual_width  <= 16'd752;
              actual_height <= 16'd480;
            end
            
            if (downsample_enable) begin
              if (crop_enable) begin
                frame_width  <= {6'd0, (crop_x1 - crop_x0 + 10'd1)} >> 1;
                frame_height <= {6'd0, (crop_y1 - crop_y0 + 10'd1)} >> 1;
              end else begin
                frame_width  <= 16'd376;
                frame_height <= 16'd240;
              end
            end else begin
              frame_width  <= actual_width;
              frame_height <= actual_height;
            end
            
            state           <= ST_HEADER;
            header_byte_cnt <= 4'd0;
            token_ready     <= 1'b1;
          end
        end

        ST_HEADER: begin
          out_valid <= 1'b1;
          out_sof   <= (header_byte_cnt == 4'd0);
          
          case (header_byte_cnt)
            4'd0:  out_data <= 8'hCA;
            4'd1:  out_data <= 8'hFE;
            4'd2:  out_data <= 8'h01;
            4'd3:  out_data <= {6'd0, output_format};
            4'd4:  out_data <= frame_width[15:8];
            4'd5:  out_data <= frame_width[7:0];
            4'd6:  out_data <= frame_height[15:8];
            4'd7:  out_data <= frame_height[7:0];
            4'd8:  out_data <= {4'd0, frame_number[11:8]};
            4'd9:  out_data <= frame_number[7:0];
            4'd10: out_data <= 8'h00;
            4'd11: out_data <= 8'h00;
            default: out_data <= 8'h00;
          endcase
          
          if (header_byte_cnt == 4'd11) begin
            state           <= ST_PROCESS;
            header_byte_cnt <= 4'd0;
          end else begin
            header_byte_cnt <= header_byte_cnt + 4'd1;
          end
        end

        ST_PROCESS: begin
          if (token_valid) begin
            token_ready <= 1'b1;
            
            case (token_type)
              TOKEN_SOL: begin
                current_x <= 11'd0;
              end
              
              TOKEN_EOL: begin
                current_y <= current_y + 10'd1;
              end
              
              TOKEN_EOF: begin
                out_valid <= 1'b1;
                out_eof   <= 1'b1;
                out_data  <= 8'h00;
                state     <= ST_IDLE;
              end
              
              TOKEN_PIXEL: begin
                if (in_crop && !skip_downsample) begin
                  case (output_format)
                    FMT_RAW8: begin
                      out_valid <= 1'b1;
                      out_data  <= pixel_data[9:2];
                    end
                    
                    FMT_RAW10: begin
                      pixel_buf[pixel_buf_cnt] <= pixel_data;
                      
                      if (pixel_buf_cnt == 2'd3) begin
                        state         <= ST_RAW10_PACK;
                        pack_byte_cnt <= 3'd0;
                        pixel_buf_cnt <= 2'd0;
                      end else begin
                        pixel_buf_cnt <= pixel_buf_cnt + 2'd1;
                      end
                    end
                    
                    FMT_RAW16: begin
                      out_valid     <= 1'b1;
                      out_data      <= {pixel_data[9:2]};
                      state         <= ST_RAW16_BYTE2;
                    end
                    
                    default: begin
                      out_valid <= 1'b1;
                      out_data  <= pixel_data[9:2];
                    end
                  endcase
                end
                
                current_x <= current_x + 11'd1;
              end
              
              default: begin
              end
            endcase
          end
        end

        ST_RAW10_PACK: begin
          out_valid <= 1'b1;
          
          case (pack_byte_cnt)
            3'd0: out_data <= pixel_buf[0][9:2];
            3'd1: out_data <= pixel_buf[1][9:2];
            3'd2: out_data <= pixel_buf[2][9:2];
            3'd3: out_data <= pixel_buf[3][9:2];
            3'd4: out_data <= {pixel_buf[3][1:0], pixel_buf[2][1:0], 
                               pixel_buf[1][1:0], pixel_buf[0][1:0]};
            default: out_data <= 8'h00;
          endcase
          
          if (pack_byte_cnt == 3'd4) begin
            state         <= ST_PROCESS;
            pack_byte_cnt <= 3'd0;
          end else begin
            pack_byte_cnt <= pack_byte_cnt + 3'd1;
          end
        end

        ST_RAW16_BYTE2: begin
          out_valid <= 1'b1;
          out_data  <= {pixel_data[1:0], 6'd0};
          state     <= ST_PROCESS;
        end

        default: begin
          state <= ST_IDLE;
        end
      endcase
    end
  end

endmodule

`default_nettype wire
