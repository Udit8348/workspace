`default_nettype none

module register_file (
  input  wire        clk,
  input  wire        rst_n,
  
  input  wire [7:0]  reg_addr,
  input  wire        reg_wr_en,
  /* verilator lint_off UNUSEDSIGNAL */
  input  wire [31:0] reg_wr_data,
  /* verilator lint_on UNUSEDSIGNAL */
  input  wire        reg_rd_en,
  output reg  [31:0] reg_rd_data,
  output reg         reg_rd_valid,
  
  input  wire        frame_active,
  input  wire        fifo_overflow,
  input  wire        frame_dropped,
  input  wire        tx_fifo_empty,
  input  wire [31:0] frame_count,
  input  wire [31:0] drop_count,
  input  wire [10:0] fifo_level,
  input  wire [7:0]  irq_status_in,
  
  output reg         capture_enable,
  output reg         arm_capture,
  output reg         soft_reset,
  output reg  [1:0]  output_format,
  output reg         crop_enable,
  output reg         downsample_enable,
  output reg  [9:0]  crop_x0,
  output reg  [9:0]  crop_y0,
  output reg  [9:0]  crop_x1,
  output reg  [9:0]  crop_y1,
  output reg  [2:0]  clk_div,
  output reg  [10:0] fifo_threshold,
  output reg  [7:0]  irq_enable,
  output reg  [7:0]  irq_clear
);

  localparam [7:0] ADDR_ID              = 8'h00;
  localparam [7:0] ADDR_CONTROL         = 8'h04;
  localparam [7:0] ADDR_MODE            = 8'h08;
  localparam [7:0] ADDR_CROP_X0         = 8'h0C;
  localparam [7:0] ADDR_CROP_Y0         = 8'h10;
  localparam [7:0] ADDR_CROP_X1         = 8'h14;
  localparam [7:0] ADDR_CROP_Y1         = 8'h18;
  localparam [7:0] ADDR_STATUS          = 8'h20;
  localparam [7:0] ADDR_FRAME_COUNTER   = 8'h24;
  localparam [7:0] ADDR_DROP_COUNTER    = 8'h28;
  localparam [7:0] ADDR_FIFO_LEVEL      = 8'h2C;
  localparam [7:0] ADDR_IRQ_ENABLE      = 8'h30;
  localparam [7:0] ADDR_IRQ_STATUS      = 8'h34;
  localparam [7:0] ADDR_CLK_DIV         = 8'h38;
  localparam [7:0] ADDR_FIFO_THRESHOLD  = 8'h3C;

  localparam [31:0] DEVICE_ID = 32'h9F034001;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      capture_enable     <= 1'b0;
      arm_capture        <= 1'b0;
      soft_reset         <= 1'b0;
      output_format      <= 2'd0;
      crop_enable        <= 1'b0;
      downsample_enable  <= 1'b0;
      crop_x0            <= 10'd0;
      crop_y0            <= 10'd0;
      crop_x1            <= 10'd751;
      crop_y1            <= 10'd479;
      clk_div            <= 3'd2;
      fifo_threshold     <= 11'd768;
      irq_enable         <= 8'd0;
      irq_clear          <= 8'd0;
    end else begin
      soft_reset <= 1'b0;
      irq_clear  <= 8'd0;
      
      if (reg_wr_en) begin
        case (reg_addr)
          ADDR_CONTROL: begin
            capture_enable <= reg_wr_data[0];
            arm_capture    <= reg_wr_data[1];
            soft_reset     <= reg_wr_data[2];
          end
          
          ADDR_MODE: begin
            output_format     <= reg_wr_data[1:0];
            crop_enable       <= reg_wr_data[2];
            downsample_enable <= reg_wr_data[3];
          end
          
          ADDR_CROP_X0: begin
            crop_x0 <= reg_wr_data[9:0];
          end
          
          ADDR_CROP_Y0: begin
            crop_y0 <= reg_wr_data[9:0];
          end
          
          ADDR_CROP_X1: begin
            crop_x1 <= reg_wr_data[9:0];
          end
          
          ADDR_CROP_Y1: begin
            crop_y1 <= reg_wr_data[9:0];
          end
          
          ADDR_IRQ_ENABLE: begin
            irq_enable <= reg_wr_data[7:0];
          end
          
          ADDR_IRQ_STATUS: begin
            irq_clear <= reg_wr_data[7:0];
          end
          
          ADDR_CLK_DIV: begin
            clk_div <= reg_wr_data[2:0];
          end
          
          ADDR_FIFO_THRESHOLD: begin
            fifo_threshold <= reg_wr_data[10:0];
          end
          
          default: begin
          end
        endcase
      end
    end
  end

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      reg_rd_data  <= 32'd0;
      reg_rd_valid <= 1'b0;
    end else begin
      reg_rd_valid <= 1'b0;
      
      if (reg_rd_en) begin
        reg_rd_valid <= 1'b1;
        
        case (reg_addr)
          ADDR_ID: begin
            reg_rd_data <= DEVICE_ID;
          end
          
          ADDR_CONTROL: begin
            reg_rd_data <= {29'd0, soft_reset, arm_capture, capture_enable};
          end
          
          ADDR_MODE: begin
            reg_rd_data <= {28'd0, downsample_enable, crop_enable, output_format};
          end
          
          ADDR_CROP_X0: begin
            reg_rd_data <= {22'd0, crop_x0};
          end
          
          ADDR_CROP_Y0: begin
            reg_rd_data <= {22'd0, crop_y0};
          end
          
          ADDR_CROP_X1: begin
            reg_rd_data <= {22'd0, crop_x1};
          end
          
          ADDR_CROP_Y1: begin
            reg_rd_data <= {22'd0, crop_y1};
          end
          
          ADDR_STATUS: begin
            reg_rd_data <= {28'd0, frame_dropped, fifo_overflow, 
                           tx_fifo_empty, frame_active};
          end
          
          ADDR_FRAME_COUNTER: begin
            reg_rd_data <= frame_count;
          end
          
          ADDR_DROP_COUNTER: begin
            reg_rd_data <= drop_count;
          end
          
          ADDR_FIFO_LEVEL: begin
            reg_rd_data <= {21'd0, fifo_level};
          end
          
          ADDR_IRQ_ENABLE: begin
            reg_rd_data <= {24'd0, irq_enable};
          end
          
          ADDR_IRQ_STATUS: begin
            reg_rd_data <= {24'd0, irq_status_in};
          end
          
          ADDR_CLK_DIV: begin
            reg_rd_data <= {29'd0, clk_div};
          end
          
          ADDR_FIFO_THRESHOLD: begin
            reg_rd_data <= {21'd0, fifo_threshold};
          end
          
          default: begin
            reg_rd_data <= 32'd0;
          end
        endcase
      end
    end
  end

endmodule

`default_nettype wire
