`default_nettype none

module interrupt_ctrl (
  input  wire       clk,
  input  wire       rst_n,
  
  input  wire [7:0] irq_enable,
  input  wire [7:0] irq_clear,
  
  input  wire       frame_start,
  input  wire       frame_end,
  input  wire       fifo_almost_full,
  input  wire       fifo_overflow,
  input  wire       frame_dropped,
  
  output reg  [7:0] irq_status,
  output wire       irq_output
);

  localparam BIT_SOF   = 0;
  localparam BIT_EOF   = 1;
  localparam BIT_AFULL = 2;
  localparam BIT_OFLOW = 3;
  localparam BIT_DROP  = 4;

  reg frame_start_d1;
  reg frame_end_d1;
  reg fifo_almost_full_d1;
  reg fifo_overflow_d1;
  reg frame_dropped_d1;

  wire frame_start_edge = frame_start && !frame_start_d1;
  wire frame_end_edge   = frame_end && !frame_end_d1;
  wire fifo_almost_full_edge = fifo_almost_full && !fifo_almost_full_d1;
  wire fifo_overflow_edge = fifo_overflow && !fifo_overflow_d1;
  wire frame_dropped_edge = frame_dropped && !frame_dropped_d1;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      frame_start_d1      <= 1'b0;
      frame_end_d1        <= 1'b0;
      fifo_almost_full_d1 <= 1'b0;
      fifo_overflow_d1    <= 1'b0;
      frame_dropped_d1    <= 1'b0;
    end else begin
      frame_start_d1      <= frame_start;
      frame_end_d1        <= frame_end;
      fifo_almost_full_d1 <= fifo_almost_full;
      fifo_overflow_d1    <= fifo_overflow;
      frame_dropped_d1    <= frame_dropped;
    end
  end

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      irq_status <= 8'd0;
    end else begin
      if (frame_start_edge && irq_enable[BIT_SOF]) begin
        irq_status[BIT_SOF] <= 1'b1;
      end else if (irq_clear[BIT_SOF]) begin
        irq_status[BIT_SOF] <= 1'b0;
      end
      
      if (frame_end_edge && irq_enable[BIT_EOF]) begin
        irq_status[BIT_EOF] <= 1'b1;
      end else if (irq_clear[BIT_EOF]) begin
        irq_status[BIT_EOF] <= 1'b0;
      end
      
      if (fifo_almost_full_edge && irq_enable[BIT_AFULL]) begin
        irq_status[BIT_AFULL] <= 1'b1;
      end else if (irq_clear[BIT_AFULL]) begin
        irq_status[BIT_AFULL] <= 1'b0;
      end
      
      if (fifo_overflow_edge && irq_enable[BIT_OFLOW]) begin
        irq_status[BIT_OFLOW] <= 1'b1;
      end else if (irq_clear[BIT_OFLOW]) begin
        irq_status[BIT_OFLOW] <= 1'b0;
      end
      
      if (frame_dropped_edge && irq_enable[BIT_DROP]) begin
        irq_status[BIT_DROP] <= 1'b1;
      end else if (irq_clear[BIT_DROP]) begin
        irq_status[BIT_DROP] <= 1'b0;
      end
    end
  end

  assign irq_output = |(irq_status & irq_enable);

endmodule

`default_nettype wire
