`default_nettype none

/* verilator lint_off SYNCASYNCNET */
/* verilator lint_off UNUSEDSIGNAL */

module spi_slave (
  input  wire       h_sclk,
  input  wire       h_csn,
  input  wire       h_mosi,
  output wire       h_miso,
  
  input  wire       clk,
  input  wire       rst_n,
  
  input  wire [7:0] tx_data,
  input  wire       tx_valid,
  output reg        tx_ready,
  
  output reg  [7:0] rx_data,
  output reg        rx_valid,
  
  output reg  [7:0] cmd_out,
  output reg        cmd_valid,
  output reg  [7:0] addr_out,
  output reg        addr_valid,
  output reg  [31:0] data_out,
  output reg        data_valid
);

/* verilator lint_on UNUSEDSIGNAL */
/* verilator lint_on SYNCASYNCNET */

  reg [7:0]  shift_reg;
  reg [2:0]  bit_cnt;
  reg        h_csn_d1;
  reg        h_csn_d2;
  reg        byte_done;
  reg        first_byte;
  
  reg [7:0]  cmd_reg;
  /* verilator lint_off UNUSEDSIGNAL */
  reg [7:0]  addr_reg;
  reg [31:0] data_reg;
  /* verilator lint_on UNUSEDSIGNAL */
  reg [2:0]  byte_cnt;

  localparam [7:0] CMD_STREAM   = 8'h00;
  localparam [7:0] CMD_READ_REG = 8'h10;
  localparam [7:0] CMD_WRITE_REG= 8'h11;
  localparam [7:0] CMD_STATUS   = 8'h20;

  wire cs_falling = h_csn_d2 && !h_csn_d1;
  wire cs_rising  = !h_csn_d2 && h_csn_d1;

  reg [7:0] miso_shift_reg;
  reg       cs_active;

  always @(posedge h_sclk or posedge h_csn) begin
    if (h_csn) begin
      shift_reg     <= 8'd0;
      bit_cnt       <= 3'd0;
      byte_done     <= 1'b0;
      miso_shift_reg <= 8'd0;
      cs_active     <= 1'b0;
    end else begin
      byte_done  <= 1'b0;
      cs_active  <= 1'b1;
      
      shift_reg <= {shift_reg[6:0], h_mosi};
      
      if (bit_cnt == 3'd7) begin
        bit_cnt        <= 3'd0;
        byte_done      <= 1'b1;
        miso_shift_reg <= tx_data;
      end else begin
        bit_cnt        <= bit_cnt + 3'd1;
        miso_shift_reg <= {miso_shift_reg[6:0], 1'b0};
      end
    end
  end

  assign h_miso = cs_active ? miso_shift_reg[7] : 1'b0;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      h_csn_d1     <= 1'b1;
      h_csn_d2     <= 1'b1;
      first_byte   <= 1'b1;
      cmd_reg      <= 8'd0;
      addr_reg     <= 8'd0;
      data_reg     <= 32'd0;
      byte_cnt     <= 3'd0;
      rx_data      <= 8'd0;
      rx_valid     <= 1'b0;
      cmd_out      <= 8'd0;
      cmd_valid    <= 1'b0;
      addr_out     <= 8'd0;
      addr_valid   <= 1'b0;
      data_out     <= 32'd0;
      data_valid   <= 1'b0;
      tx_ready     <= 1'b0;
    end else begin
      h_csn_d1   <= h_csn;
      h_csn_d2   <= h_csn_d1;
      rx_valid   <= 1'b0;
      cmd_valid  <= 1'b0;
      addr_valid <= 1'b0;
      data_valid <= 1'b0;
      tx_ready   <= 1'b0;
      
      if (cs_falling) begin
        first_byte <= 1'b1;
        byte_cnt   <= 3'd0;
      end else if (cs_rising) begin
        first_byte <= 1'b1;
      end
      
      if (byte_done) begin
        rx_data  <= shift_reg;
        rx_valid <= 1'b1;
        
        if (first_byte) begin
          cmd_reg    <= shift_reg;
          cmd_out    <= shift_reg;
          cmd_valid  <= 1'b1;
          first_byte <= 1'b0;
          byte_cnt   <= 3'd0;
        end else begin
          case (cmd_reg)
            CMD_STREAM: begin
              tx_ready <= 1'b1;
            end
            
            CMD_READ_REG: begin
              if (byte_cnt == 3'd0) begin
                addr_reg   <= shift_reg;
                addr_out   <= shift_reg;
                addr_valid <= 1'b1;
              end
              byte_cnt <= byte_cnt + 3'd1;
            end
            
            CMD_WRITE_REG: begin
              if (byte_cnt == 3'd0) begin
                addr_reg <= shift_reg;
                addr_out <= shift_reg;
              end else if (byte_cnt == 3'd1) begin
                data_reg[31:24] <= shift_reg;
              end else if (byte_cnt == 3'd2) begin
                data_reg[23:16] <= shift_reg;
              end else if (byte_cnt == 3'd3) begin
                data_reg[15:8] <= shift_reg;
              end else if (byte_cnt == 3'd4) begin
                data_reg[7:0] <= shift_reg;
                data_out      <= {data_reg[31:8], shift_reg};
                data_valid    <= 1'b1;
              end
              byte_cnt <= byte_cnt + 3'd1;
            end
            
            CMD_STATUS: begin
              tx_ready <= 1'b1;
              byte_cnt <= byte_cnt + 3'd1;
            end
            
            default: begin
            end
          endcase
        end
      end
    end
  end

endmodule

`default_nettype wire
