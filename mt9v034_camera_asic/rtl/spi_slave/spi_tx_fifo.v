`default_nettype none

module spi_tx_fifo #(
  parameter DEPTH = 512,
  parameter ADDR_WIDTH = 9
) (
  input  wire       clk,
  input  wire       rst_n,
  
  input  wire [7:0] wr_data,
  input  wire       wr_en,
  output wire       wr_full,
  output wire       wr_almost_full,
  
  output wire [7:0] rd_data,
  input  wire       rd_en,
  output wire       rd_empty,
  
  output wire [ADDR_WIDTH:0] fill_level
);

  reg [7:0] mem [0:DEPTH-1];
  reg [ADDR_WIDTH:0] wr_ptr;
  reg [ADDR_WIDTH:0] rd_ptr;
  
  wire [ADDR_WIDTH:0] count = wr_ptr - rd_ptr;
  
  assign wr_full = (count == DEPTH);
  assign wr_almost_full = (count >= (DEPTH - 16));
  assign rd_empty = (count == 0);
  assign fill_level = count;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      wr_ptr <= {(ADDR_WIDTH+1){1'b0}};
    end else begin
      if (wr_en && !wr_full) begin
        mem[wr_ptr[ADDR_WIDTH-1:0]] <= wr_data;
        wr_ptr <= wr_ptr + 1'b1;
      end
    end
  end

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      rd_ptr <= {(ADDR_WIDTH+1){1'b0}};
    end else begin
      if (rd_en && !rd_empty) begin
        rd_ptr <= rd_ptr + 1'b1;
      end
    end
  end

  assign rd_data = rd_empty ? 8'h00 : mem[rd_ptr[ADDR_WIDTH-1:0]];

endmodule

`default_nettype wire
