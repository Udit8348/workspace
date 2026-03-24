`default_nettype none

module async_fifo #(
  parameter DATA_WIDTH = 16,
  parameter ADDR_WIDTH = 10
) (
  input  wire                   wr_clk,
  input  wire                   wr_rst_n,
  input  wire                   wr_en,
  input  wire [DATA_WIDTH-1:0]  wr_data,
  output wire                   wr_full,
  output wire                   wr_almost_full,
  output wire [ADDR_WIDTH:0]    wr_count,

  input  wire                   rd_clk,
  input  wire                   rd_rst_n,
  input  wire                   rd_en,
  output wire [DATA_WIDTH-1:0]  rd_data,
  output wire                   rd_empty,
  output wire                   rd_almost_empty,
  output wire [ADDR_WIDTH:0]    rd_count,

  input  wire [ADDR_WIDTH:0]    almost_full_threshold,
  input  wire [ADDR_WIDTH:0]    almost_empty_threshold
);

  localparam DEPTH = 1 << ADDR_WIDTH;

  reg [ADDR_WIDTH:0] wr_ptr_bin;
  reg [ADDR_WIDTH:0] wr_ptr_gray;
  reg [ADDR_WIDTH:0] rd_ptr_bin;
  reg [ADDR_WIDTH:0] rd_ptr_gray;

  reg [ADDR_WIDTH:0] wr_ptr_gray_sync1;
  reg [ADDR_WIDTH:0] wr_ptr_gray_sync2;
  reg [ADDR_WIDTH:0] rd_ptr_gray_sync1;
  reg [ADDR_WIDTH:0] rd_ptr_gray_sync2;

  reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

  function [ADDR_WIDTH:0] bin_to_gray;
    input [ADDR_WIDTH:0] bin;
    begin
      bin_to_gray = bin ^ (bin >> 1);
    end
  endfunction

  function [ADDR_WIDTH:0] gray_to_bin;
    input [ADDR_WIDTH:0] gray;
    integer i;
    begin
      gray_to_bin[ADDR_WIDTH] = gray[ADDR_WIDTH];
      for (i = ADDR_WIDTH-1; i >= 0; i = i - 1) begin
        gray_to_bin[i] = gray_to_bin[i+1] ^ gray[i];
      end
    end
  endfunction

  always @(posedge wr_clk or negedge wr_rst_n) begin
    if (!wr_rst_n) begin
      wr_ptr_bin  <= {(ADDR_WIDTH+1){1'b0}};
      wr_ptr_gray <= {(ADDR_WIDTH+1){1'b0}};
    end else begin
      if (wr_en && !wr_full) begin
        wr_ptr_bin  <= wr_ptr_bin + 1'b1;
        wr_ptr_gray <= bin_to_gray(wr_ptr_bin + 1'b1);
      end
    end
  end

  always @(posedge wr_clk) begin
    if (wr_en && !wr_full) begin
      mem[wr_ptr_bin[ADDR_WIDTH-1:0]] <= wr_data;
    end
  end

  always @(posedge rd_clk or negedge rd_rst_n) begin
    if (!rd_rst_n) begin
      rd_ptr_bin  <= {(ADDR_WIDTH+1){1'b0}};
      rd_ptr_gray <= {(ADDR_WIDTH+1){1'b0}};
    end else begin
      if (rd_en && !rd_empty) begin
        rd_ptr_bin  <= rd_ptr_bin + 1'b1;
        rd_ptr_gray <= bin_to_gray(rd_ptr_bin + 1'b1);
      end
    end
  end

  assign rd_data = mem[rd_ptr_bin[ADDR_WIDTH-1:0]];

  always @(posedge wr_clk or negedge wr_rst_n) begin
    if (!wr_rst_n) begin
      rd_ptr_gray_sync1 <= {(ADDR_WIDTH+1){1'b0}};
      rd_ptr_gray_sync2 <= {(ADDR_WIDTH+1){1'b0}};
    end else begin
      rd_ptr_gray_sync1 <= rd_ptr_gray;
      rd_ptr_gray_sync2 <= rd_ptr_gray_sync1;
    end
  end

  always @(posedge rd_clk or negedge rd_rst_n) begin
    if (!rd_rst_n) begin
      wr_ptr_gray_sync1 <= {(ADDR_WIDTH+1){1'b0}};
      wr_ptr_gray_sync2 <= {(ADDR_WIDTH+1){1'b0}};
    end else begin
      wr_ptr_gray_sync1 <= wr_ptr_gray;
      wr_ptr_gray_sync2 <= wr_ptr_gray_sync1;
    end
  end

  assign wr_full = (wr_ptr_gray == {~rd_ptr_gray_sync2[ADDR_WIDTH:ADDR_WIDTH-1], 
                                     rd_ptr_gray_sync2[ADDR_WIDTH-2:0]});

  assign rd_empty = (rd_ptr_gray == wr_ptr_gray_sync2);

  wire [ADDR_WIDTH:0] rd_ptr_bin_synced = gray_to_bin(rd_ptr_gray_sync2);
  wire [ADDR_WIDTH:0] wr_count_val = wr_ptr_bin - rd_ptr_bin_synced;
  assign wr_count = wr_count_val;
  assign wr_almost_full = (wr_count_val >= almost_full_threshold);

  wire [ADDR_WIDTH:0] wr_ptr_bin_synced = gray_to_bin(wr_ptr_gray_sync2);
  wire [ADDR_WIDTH:0] rd_count_val = wr_ptr_bin_synced - rd_ptr_bin;
  assign rd_count = rd_count_val;
  assign rd_almost_empty = (rd_count_val <= almost_empty_threshold);

endmodule

`default_nettype wire
