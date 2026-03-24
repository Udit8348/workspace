`default_nettype none

module mt9v034_camera_top (
  input  wire       clk_core,
  input  wire       rst_n,
  
  input  wire       s_pixclk,
  input  wire       s_frame_valid,
  input  wire       s_line_valid,
  input  wire [9:0] s_dout,
  
  output wire       s_sysclk_out,
  output wire       s_sclk,
  inout  wire       s_sdata,
  
  input  wire       h_sclk,
  input  wire       h_csn,
  input  wire       h_mosi,
  output wire       h_miso,
  output wire       h_irq
);

  wire       core_rst_n;
  wire       sensor_rst_n;

  wire       capture_enable;
  wire       arm_capture;
  wire       soft_reset;
  wire [1:0] output_format;
  wire       crop_enable;
  wire       downsample_enable;
  wire [9:0] crop_x0;
  wire [9:0] crop_y0;
  wire [9:0] crop_x1;
  wire [9:0] crop_y1;
  wire [2:0] clk_div;
  wire [10:0] fifo_threshold;
  wire [7:0] irq_enable;
  wire [7:0] irq_clear;
  
  wire       frame_active;
  /* verilator lint_off UNUSEDSIGNAL */
  wire       fifo_overflow_flag;
  wire       frame_dropped_flag;
  /* verilator lint_on UNUSEDSIGNAL */
  wire       tx_fifo_empty;
  /* verilator lint_off UNUSEDSIGNAL */
  wire [31:0] frame_count_val;
  wire [31:0] drop_count_val;
  /* verilator lint_on UNUSEDSIGNAL */
  wire [10:0] async_fifo_level;
  wire [7:0] irq_status_val;

  /* verilator lint_off UNUSEDSIGNAL */
  wire       clk_locked;
  wire       sensor_reset_out;
  /* verilator lint_on UNUSEDSIGNAL */

  wire       pixel_fifo_wr_en;
  wire [15:0] pixel_fifo_wr_data;
  /* verilator lint_off UNUSEDSIGNAL */
  wire [9:0] line_count_val;
  wire [10:0] pixel_count_val;
  /* verilator lint_on UNUSEDSIGNAL */
  wire       frame_drop_flag;

  wire       async_fifo_full;
  wire       async_fifo_almost_full;
  /* verilator lint_off UNUSEDSIGNAL */
  wire [10:0] async_fifo_wr_count;
  /* verilator lint_on UNUSEDSIGNAL */
  wire [15:0] async_fifo_rd_data;
  wire       async_fifo_rd_en;
  wire       async_fifo_empty;
  /* verilator lint_off UNUSEDSIGNAL */
  wire       async_fifo_almost_empty;
  /* verilator lint_on UNUSEDSIGNAL */
  wire [10:0] async_fifo_rd_count;

  wire       formatter_token_valid;
  wire [15:0] formatter_token_data;
  wire       formatter_token_ready;
  wire       formatter_out_valid;
  wire [7:0] formatter_out_data;
  wire       formatter_out_sof;
  wire       formatter_out_eof;
  /* verilator lint_off UNUSEDSIGNAL */
  wire [15:0] formatter_frame_width;
  wire [15:0] formatter_frame_height;
  /* verilator lint_on UNUSEDSIGNAL */

  wire [7:0] tx_fifo_rd_data;
  wire       tx_fifo_rd_en;
  wire       tx_fifo_wr_en;
  wire [7:0] tx_fifo_wr_data;
  /* verilator lint_off UNUSEDSIGNAL */
  wire       tx_fifo_full;
  wire       tx_fifo_almost_full;
  wire [9:0] tx_fifo_level;
  /* verilator lint_on UNUSEDSIGNAL */

  wire [7:0] spi_tx_data;
  wire       spi_tx_valid;
  wire       spi_tx_ready;
  /* verilator lint_off UNUSEDSIGNAL */
  wire [7:0] spi_rx_data;
  wire       spi_rx_valid;
  wire [7:0] spi_cmd;
  wire       spi_cmd_valid;
  /* verilator lint_on UNUSEDSIGNAL */
  wire [7:0] spi_addr;
  wire       spi_addr_valid;
  wire [31:0] spi_data;
  wire       spi_data_valid;

  wire [7:0] reg_addr;
  wire       reg_wr_en;
  wire [31:0] reg_wr_data;
  wire       reg_rd_en;
  /* verilator lint_off UNUSEDSIGNAL */
  wire [31:0] reg_rd_data;
  wire       reg_rd_valid;
  /* verilator lint_on UNUSEDSIGNAL */

  wire       i2c_cmd_valid;
  /* verilator lint_off UNUSEDSIGNAL */
  wire       i2c_cmd_ready;
  /* verilator lint_on UNUSEDSIGNAL */
  wire       i2c_cmd_rw;
  wire [6:0] i2c_cmd_addr;
  wire [15:0] i2c_cmd_reg;
  wire [15:0] i2c_cmd_data;
  /* verilator lint_off UNUSEDSIGNAL */
  wire       i2c_rsp_valid;
  wire [15:0] i2c_rsp_data;
  wire       i2c_rsp_error;
  /* verilator lint_on UNUSEDSIGNAL */

  reg [31:0] frame_counter;
  reg [31:0] drop_counter;
  reg        frame_active_d1;
  reg        frame_dropped_sticky;
  reg        fifo_overflow_sticky;

  reset_sync u_reset_sync_core (
    .clk         (clk_core),
    .async_rst_n (rst_n),
    .sync_rst_n  (core_rst_n)
  );

  reset_sync u_reset_sync_sensor (
    .clk         (s_pixclk),
    .async_rst_n (rst_n),
    .sync_rst_n  (sensor_rst_n)
  );

  sensor_clk_ctrl u_sensor_clk_ctrl (
    .clk_core       (clk_core),
    .rst_n          (core_rst_n),
    .clk_div        (clk_div),
    .clk_enable     (capture_enable),
    .s_sysclk_out   (s_sysclk_out),
    .sensor_reset_n (sensor_reset_out),
    .clk_locked     (clk_locked)
  );

  pixel_capture u_pixel_capture (
    .s_pixclk          (s_pixclk),
    .s_rst_n           (sensor_rst_n),
    .s_frame_valid     (s_frame_valid),
    .s_line_valid      (s_line_valid),
    .s_dout            (s_dout),
    .capture_enable    (capture_enable && arm_capture),
    .fifo_almost_full  (async_fifo_almost_full),
    .fifo_wr_en        (pixel_fifo_wr_en),
    .fifo_wr_data      (pixel_fifo_wr_data),
    .frame_active      (frame_active),
    .line_count        (line_count_val),
    .pixel_count       (pixel_count_val),
    .frame_drop_flag   (frame_drop_flag)
  );

  async_fifo #(
    .DATA_WIDTH (16),
    .ADDR_WIDTH (10)
  ) u_async_fifo (
    .wr_clk               (s_pixclk),
    .wr_rst_n             (sensor_rst_n),
    .wr_en                (pixel_fifo_wr_en),
    .wr_data              (pixel_fifo_wr_data),
    .wr_full              (async_fifo_full),
    .wr_almost_full       (async_fifo_almost_full),
    .wr_count             (async_fifo_wr_count),
    .rd_clk               (clk_core),
    .rd_rst_n             (core_rst_n),
    .rd_en                (async_fifo_rd_en),
    .rd_data              (async_fifo_rd_data),
    .rd_empty             (async_fifo_empty),
    .rd_almost_empty      (async_fifo_almost_empty),
    .rd_count             (async_fifo_rd_count),
    .almost_full_threshold (fifo_threshold),
    .almost_empty_threshold(11'd16)
  );

  assign formatter_token_valid = !async_fifo_empty;
  assign formatter_token_data  = async_fifo_rd_data;
  assign async_fifo_rd_en      = formatter_token_ready && !async_fifo_empty;
  assign async_fifo_level      = async_fifo_rd_count;

  pixel_formatter u_pixel_formatter (
    .clk              (clk_core),
    .rst_n            (core_rst_n),
    .token_valid      (formatter_token_valid),
    .token_data       (formatter_token_data),
    .token_ready      (formatter_token_ready),
    .output_format    (output_format),
    .crop_enable      (crop_enable),
    .crop_x0          (crop_x0),
    .crop_y0          (crop_y0),
    .crop_x1          (crop_x1),
    .crop_y1          (crop_y1),
    .downsample_enable(downsample_enable),
    .out_valid        (formatter_out_valid),
    .out_data         (formatter_out_data),
    .out_sof          (formatter_out_sof),
    .out_eof          (formatter_out_eof),
    .frame_width      (formatter_frame_width),
    .frame_height     (formatter_frame_height)
  );

  assign tx_fifo_wr_en   = formatter_out_valid;
  assign tx_fifo_wr_data = formatter_out_data;

  spi_tx_fifo #(
    .DEPTH      (512),
    .ADDR_WIDTH (9)
  ) u_spi_tx_fifo (
    .clk            (clk_core),
    .rst_n          (core_rst_n),
    .wr_data        (tx_fifo_wr_data),
    .wr_en          (tx_fifo_wr_en),
    .wr_full        (tx_fifo_full),
    .wr_almost_full (tx_fifo_almost_full),
    .rd_data        (tx_fifo_rd_data),
    .rd_en          (tx_fifo_rd_en),
    .rd_empty       (tx_fifo_empty),
    .fill_level     (tx_fifo_level)
  );

  assign spi_tx_data  = tx_fifo_rd_data;
  assign spi_tx_valid = !tx_fifo_empty;
  assign tx_fifo_rd_en = spi_tx_ready && !tx_fifo_empty;

  spi_slave u_spi_slave (
    .h_sclk      (h_sclk),
    .h_csn       (h_csn),
    .h_mosi      (h_mosi),
    .h_miso      (h_miso),
    .clk         (clk_core),
    .rst_n       (core_rst_n),
    .tx_data     (spi_tx_data),
    .tx_valid    (spi_tx_valid),
    .tx_ready    (spi_tx_ready),
    .rx_data     (spi_rx_data),
    .rx_valid    (spi_rx_valid),
    .cmd_out     (spi_cmd),
    .cmd_valid   (spi_cmd_valid),
    .addr_out    (spi_addr),
    .addr_valid  (spi_addr_valid),
    .data_out    (spi_data),
    .data_valid  (spi_data_valid)
  );

  assign reg_addr    = spi_addr;
  assign reg_wr_en   = spi_data_valid;
  assign reg_wr_data = spi_data;
  assign reg_rd_en   = spi_addr_valid && (spi_cmd == 8'h10);

  register_file u_register_file (
    .clk              (clk_core),
    .rst_n            (core_rst_n),
    .reg_addr         (reg_addr),
    .reg_wr_en        (reg_wr_en),
    .reg_wr_data      (reg_wr_data),
    .reg_rd_en        (reg_rd_en),
    .reg_rd_data      (reg_rd_data),
    .reg_rd_valid     (reg_rd_valid),
    .frame_active     (frame_active),
    .fifo_overflow    (fifo_overflow_sticky),
    .frame_dropped    (frame_dropped_sticky),
    .tx_fifo_empty    (tx_fifo_empty),
    .frame_count      (frame_counter),
    .drop_count       (drop_counter),
    .fifo_level       (async_fifo_level),
    .irq_status_in    (irq_status_val),
    .capture_enable   (capture_enable),
    .arm_capture      (arm_capture),
    .soft_reset       (soft_reset),
    .output_format    (output_format),
    .crop_enable      (crop_enable),
    .downsample_enable(downsample_enable),
    .crop_x0          (crop_x0),
    .crop_y0          (crop_y0),
    .crop_x1          (crop_x1),
    .crop_y1          (crop_y1),
    .clk_div          (clk_div),
    .fifo_threshold   (fifo_threshold),
    .irq_enable       (irq_enable),
    .irq_clear        (irq_clear)
  );

  interrupt_ctrl u_interrupt_ctrl (
    .clk              (clk_core),
    .rst_n            (core_rst_n),
    .irq_enable       (irq_enable),
    .irq_clear        (irq_clear),
    .frame_start      (formatter_out_sof),
    .frame_end        (formatter_out_eof),
    .fifo_almost_full (async_fifo_almost_full),
    .fifo_overflow    (fifo_overflow_sticky),
    .frame_dropped    (frame_dropped_sticky),
    .irq_status       (irq_status_val),
    .irq_output       (h_irq)
  );

  i2c_master u_i2c_master (
    .clk       (clk_core),
    .rst_n     (core_rst_n),
    .cmd_valid (i2c_cmd_valid),
    .cmd_ready (i2c_cmd_ready),
    .cmd_rw    (i2c_cmd_rw),
    .cmd_addr  (i2c_cmd_addr),
    .cmd_reg   (i2c_cmd_reg),
    .cmd_data  (i2c_cmd_data),
    .rsp_valid (i2c_rsp_valid),
    .rsp_data  (i2c_rsp_data),
    .rsp_error (i2c_rsp_error),
    .scl       (s_sclk),
    .sda       (s_sdata)
  );

  assign i2c_cmd_valid = 1'b0;
  assign i2c_cmd_rw    = 1'b0;
  assign i2c_cmd_addr  = 7'd0;
  assign i2c_cmd_reg   = 16'd0;
  assign i2c_cmd_data  = 16'd0;

  always @(posedge clk_core or negedge core_rst_n) begin
    if (!core_rst_n) begin
      frame_counter        <= 32'd0;
      drop_counter         <= 32'd0;
      frame_active_d1      <= 1'b0;
      frame_dropped_sticky <= 1'b0;
      fifo_overflow_sticky <= 1'b0;
    end else begin
      frame_active_d1 <= frame_active;
      
      if (soft_reset || irq_clear[3]) begin
        fifo_overflow_sticky <= 1'b0;
      end else if (async_fifo_full && pixel_fifo_wr_en) begin
        fifo_overflow_sticky <= 1'b1;
      end
      
      if (soft_reset || irq_clear[4]) begin
        frame_dropped_sticky <= 1'b0;
      end else if (frame_drop_flag) begin
        frame_dropped_sticky <= 1'b1;
      end
      
      if (!frame_active_d1 && frame_active) begin
        frame_counter <= frame_counter + 32'd1;
      end
      
      if (frame_drop_flag && !frame_active) begin
        drop_counter <= drop_counter + 32'd1;
      end
    end
  end

  assign frame_count_val = frame_counter;
  assign drop_count_val  = drop_counter;

endmodule

`default_nettype wire
