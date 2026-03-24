`default_nettype none

module sensor_clk_ctrl (
  input  wire       clk_core,
  input  wire       rst_n,
  input  wire [2:0] clk_div,
  input  wire       clk_enable,
  output reg        s_sysclk_out,
  output reg        sensor_reset_n,
  output wire       clk_locked
);

  localparam [2:0] DIV_1 = 3'd0;
  localparam [2:0] DIV_2 = 3'd1;
  localparam [2:0] DIV_4 = 3'd2;
  localparam [2:0] DIV_8 = 3'd3;

  localparam [7:0] RESET_DELAY_CYCLES = 8'd50;

  reg [7:0] div_counter;
  reg       clk_internal;
  reg [7:0] reset_delay_cnt;
  reg       locked_internal;

  always @(posedge clk_core or negedge rst_n) begin
    if (!rst_n) begin
      div_counter   <= 8'd0;
      clk_internal  <= 1'b0;
      locked_internal <= 1'b0;
    end else begin
      case (clk_div)
        DIV_1: begin
          clk_internal <= clk_core;
          locked_internal <= 1'b1;
        end
        DIV_2: begin
          if (div_counter == 8'd0) begin
            clk_internal <= ~clk_internal;
            div_counter  <= 8'd0;
          end else begin
            div_counter  <= div_counter + 8'd1;
          end
          locked_internal <= 1'b1;
        end
        DIV_4: begin
          if (div_counter >= 8'd1) begin
            clk_internal <= ~clk_internal;
            div_counter  <= 8'd0;
          end else begin
            div_counter  <= div_counter + 8'd1;
          end
          locked_internal <= 1'b1;
        end
        DIV_8: begin
          if (div_counter >= 8'd3) begin
            clk_internal <= ~clk_internal;
            div_counter  <= 8'd0;
          end else begin
            div_counter  <= div_counter + 8'd1;
          end
          locked_internal <= 1'b1;
        end
        default: begin
          clk_internal <= 1'b0;
          div_counter  <= 8'd0;
          locked_internal <= 1'b0;
        end
      endcase
    end
  end

  always @(posedge clk_core or negedge rst_n) begin
    if (!rst_n) begin
      s_sysclk_out <= 1'b0;
    end else begin
      if (clk_enable && locked_internal) begin
        s_sysclk_out <= clk_internal;
      end else begin
        s_sysclk_out <= 1'b0;
      end
    end
  end

  always @(posedge clk_core or negedge rst_n) begin
    if (!rst_n) begin
      sensor_reset_n   <= 1'b0;
      reset_delay_cnt  <= 8'd0;
    end else begin
      if (locked_internal && clk_enable) begin
        if (reset_delay_cnt < RESET_DELAY_CYCLES) begin
          reset_delay_cnt  <= reset_delay_cnt + 8'd1;
          sensor_reset_n   <= 1'b0;
        end else begin
          sensor_reset_n   <= 1'b1;
        end
      end else begin
        sensor_reset_n   <= 1'b0;
        reset_delay_cnt  <= 8'd0;
      end
    end
  end

  assign clk_locked = locked_internal;

endmodule

`default_nettype wire
