`default_nettype none

module i2c_master (
  input  wire        clk,
  input  wire        rst_n,
  
  input  wire        cmd_valid,
  output reg         cmd_ready,
  input  wire        cmd_rw,
  input  wire [6:0]  cmd_addr,
  input  wire [15:0] cmd_reg,
  input  wire [15:0] cmd_data,
  
  output reg         rsp_valid,
  output reg  [15:0] rsp_data,
  output reg         rsp_error,
  
  output reg         scl,
  inout  wire        sda
);

  localparam [3:0] ST_IDLE       = 4'd0;
  localparam [3:0] ST_START      = 4'd1;
  localparam [3:0] ST_ADDR       = 4'd2;
  localparam [3:0] ST_ACK_ADDR   = 4'd3;
  localparam [3:0] ST_REG_H      = 4'd4;
  localparam [3:0] ST_ACK_REG_H  = 4'd5;
  localparam [3:0] ST_REG_L      = 4'd6;
  localparam [3:0] ST_ACK_REG_L  = 4'd7;
  localparam [3:0] ST_DATA_H     = 4'd8;
  localparam [3:0] ST_ACK_DATA_H = 4'd9;
  localparam [3:0] ST_DATA_L     = 4'd10;
  localparam [3:0] ST_ACK_DATA_L = 4'd11;
  localparam [3:0] ST_STOP       = 4'd12;

  reg [3:0]  state;
  reg [7:0]  clk_div_cnt;
  reg        clk_tick;
  reg [1:0]  phase;
  reg [2:0]  bit_cnt;
  reg [7:0]  shift_reg;
  reg        sda_out;
  reg        sda_oe;
  reg        rw_bit;
  reg [15:0] reg_addr;
  reg [15:0] data_buf;
  reg        ack_bit;

  localparam CLK_DIV = 8'd100;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      clk_div_cnt <= 8'd0;
      clk_tick    <= 1'b0;
      phase       <= 2'd0;
    end else begin
      clk_tick <= 1'b0;
      
      if (clk_div_cnt >= CLK_DIV - 1) begin
        clk_div_cnt <= 8'd0;
        clk_tick    <= 1'b1;
        phase       <= phase + 2'd1;
      end else begin
        clk_div_cnt <= clk_div_cnt + 8'd1;
      end
    end
  end

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state      <= ST_IDLE;
      cmd_ready  <= 1'b1;
      rsp_valid  <= 1'b0;
      rsp_data   <= 16'd0;
      rsp_error  <= 1'b0;
      scl        <= 1'b1;
      sda_out    <= 1'b1;
      sda_oe     <= 1'b0;
      bit_cnt    <= 3'd0;
      shift_reg  <= 8'd0;
      rw_bit     <= 1'b0;
      reg_addr   <= 16'd0;
      data_buf   <= 16'd0;
    end else begin
      rsp_valid <= 1'b0;
      
      if (clk_tick) begin
        case (state)
          ST_IDLE: begin
            cmd_ready <= 1'b1;
            sda_oe    <= 1'b0;
            sda_out   <= 1'b1;
            scl       <= 1'b1;
            
            if (cmd_valid) begin
              cmd_ready <= 1'b0;
              rw_bit    <= cmd_rw;
              reg_addr  <= cmd_reg;
              data_buf  <= cmd_data;
              shift_reg <= {cmd_addr, 1'b0};
              state     <= ST_START;
              phase     <= 2'd0;
            end
          end

          ST_START: begin
            case (phase)
              2'd0: begin
                sda_oe  <= 1'b1;
                sda_out <= 1'b0;
                scl     <= 1'b1;
              end
              2'd2: begin
                scl     <= 1'b0;
                state   <= ST_ADDR;
                bit_cnt <= 3'd7;
                phase   <= 2'd0;
              end
              default: begin
              end
            endcase
          end

          ST_ADDR: begin
            case (phase)
              2'd0: begin
                sda_out <= shift_reg[7];
                scl     <= 1'b0;
              end
              2'd1: begin
                scl <= 1'b1;
              end
              2'd2: begin
                scl <= 1'b1;
              end
              2'd3: begin
                scl       <= 1'b0;
                shift_reg <= {shift_reg[6:0], 1'b0};
                
                if (bit_cnt == 3'd0) begin
                  state <= ST_ACK_ADDR;
                  phase <= 2'd0;
                end else begin
                  bit_cnt <= bit_cnt - 3'd1;
                  phase   <= 2'd0;
                end
              end
            endcase
          end

          ST_ACK_ADDR: begin
            case (phase)
              2'd0: begin
                sda_oe <= 1'b0;
                scl    <= 1'b0;
              end
              2'd1: begin
                scl <= 1'b1;
              end
              2'd2: begin
                ack_bit <= sda;
                scl     <= 1'b1;
              end
              2'd3: begin
                scl <= 1'b0;
                
                if (ack_bit) begin
                  rsp_error <= 1'b1;
                  state     <= ST_STOP;
                end else begin
                  shift_reg <= reg_addr[15:8];
                  state     <= ST_REG_H;
                  bit_cnt   <= 3'd7;
                end
                phase <= 2'd0;
              end
            endcase
          end

          ST_REG_H: begin
            case (phase)
              2'd0: begin
                sda_oe  <= 1'b1;
                sda_out <= shift_reg[7];
                scl     <= 1'b0;
              end
              2'd1: begin
                scl <= 1'b1;
              end
              2'd2: begin
                scl <= 1'b1;
              end
              2'd3: begin
                scl       <= 1'b0;
                shift_reg <= {shift_reg[6:0], 1'b0};
                
                if (bit_cnt == 3'd0) begin
                  state <= ST_ACK_REG_H;
                  phase <= 2'd0;
                end else begin
                  bit_cnt <= bit_cnt - 3'd1;
                  phase   <= 2'd0;
                end
              end
            endcase
          end

          ST_ACK_REG_H: begin
            case (phase)
              2'd0: begin
                sda_oe <= 1'b0;
                scl    <= 1'b0;
              end
              2'd1: begin
                scl <= 1'b1;
              end
              2'd2: begin
                ack_bit <= sda;
                scl     <= 1'b1;
              end
              2'd3: begin
                scl <= 1'b0;
                
                if (ack_bit) begin
                  rsp_error <= 1'b1;
                  state     <= ST_STOP;
                end else begin
                  shift_reg <= reg_addr[7:0];
                  state     <= ST_REG_L;
                  bit_cnt   <= 3'd7;
                end
                phase <= 2'd0;
              end
            endcase
          end

          ST_REG_L: begin
            case (phase)
              2'd0: begin
                sda_oe  <= 1'b1;
                sda_out <= shift_reg[7];
                scl     <= 1'b0;
              end
              2'd1: begin
                scl <= 1'b1;
              end
              2'd2: begin
                scl <= 1'b1;
              end
              2'd3: begin
                scl       <= 1'b0;
                shift_reg <= {shift_reg[6:0], 1'b0};
                
                if (bit_cnt == 3'd0) begin
                  state <= ST_ACK_REG_L;
                  phase <= 2'd0;
                end else begin
                  bit_cnt <= bit_cnt - 3'd1;
                  phase   <= 2'd0;
                end
              end
            endcase
          end

          ST_ACK_REG_L: begin
            case (phase)
              2'd0: begin
                sda_oe <= 1'b0;
                scl    <= 1'b0;
              end
              2'd1: begin
                scl <= 1'b1;
              end
              2'd2: begin
                ack_bit <= sda;
                scl     <= 1'b1;
              end
              2'd3: begin
                scl <= 1'b0;
                
                if (ack_bit) begin
                  rsp_error <= 1'b1;
                  state     <= ST_STOP;
                end else begin
                  if (rw_bit) begin
                    state <= ST_STOP;
                  end else begin
                    shift_reg <= data_buf[15:8];
                    state     <= ST_DATA_H;
                    bit_cnt   <= 3'd7;
                  end
                end
                phase <= 2'd0;
              end
            endcase
          end

          ST_DATA_H: begin
            case (phase)
              2'd0: begin
                sda_oe  <= 1'b1;
                sda_out <= shift_reg[7];
                scl     <= 1'b0;
              end
              2'd1: begin
                scl <= 1'b1;
              end
              2'd2: begin
                scl <= 1'b1;
              end
              2'd3: begin
                scl       <= 1'b0;
                shift_reg <= {shift_reg[6:0], 1'b0};
                
                if (bit_cnt == 3'd0) begin
                  state <= ST_ACK_DATA_H;
                  phase <= 2'd0;
                end else begin
                  bit_cnt <= bit_cnt - 3'd1;
                  phase   <= 2'd0;
                end
              end
            endcase
          end

          ST_ACK_DATA_H: begin
            case (phase)
              2'd0: begin
                sda_oe <= 1'b0;
                scl    <= 1'b0;
              end
              2'd1: begin
                scl <= 1'b1;
              end
              2'd2: begin
                ack_bit <= sda;
                scl     <= 1'b1;
              end
              2'd3: begin
                scl <= 1'b0;
                
                if (ack_bit) begin
                  rsp_error <= 1'b1;
                  state     <= ST_STOP;
                end else begin
                  shift_reg <= data_buf[7:0];
                  state     <= ST_DATA_L;
                  bit_cnt   <= 3'd7;
                end
                phase <= 2'd0;
              end
            endcase
          end

          ST_DATA_L: begin
            case (phase)
              2'd0: begin
                sda_oe  <= 1'b1;
                sda_out <= shift_reg[7];
                scl     <= 1'b0;
              end
              2'd1: begin
                scl <= 1'b1;
              end
              2'd2: begin
                scl <= 1'b1;
              end
              2'd3: begin
                scl       <= 1'b0;
                shift_reg <= {shift_reg[6:0], 1'b0};
                
                if (bit_cnt == 3'd0) begin
                  state <= ST_ACK_DATA_L;
                  phase <= 2'd0;
                end else begin
                  bit_cnt <= bit_cnt - 3'd1;
                  phase   <= 2'd0;
                end
              end
            endcase
          end

          ST_ACK_DATA_L: begin
            case (phase)
              2'd0: begin
                sda_oe <= 1'b0;
                scl    <= 1'b0;
              end
              2'd1: begin
                scl <= 1'b1;
              end
              2'd2: begin
                ack_bit <= sda;
                scl     <= 1'b1;
              end
              2'd3: begin
                scl       <= 1'b0;
                rsp_error <= ack_bit;
                state     <= ST_STOP;
                phase     <= 2'd0;
              end
            endcase
          end

          ST_STOP: begin
            case (phase)
              2'd0: begin
                sda_oe  <= 1'b1;
                sda_out <= 1'b0;
                scl     <= 1'b0;
              end
              2'd1: begin
                scl <= 1'b1;
              end
              2'd2: begin
                sda_out   <= 1'b1;
                scl       <= 1'b1;
              end
              2'd3: begin
                sda_oe    <= 1'b0;
                rsp_valid <= 1'b1;
                state     <= ST_IDLE;
                phase     <= 2'd0;
              end
            endcase
          end

          default: begin
            state <= ST_IDLE;
          end
        endcase
      end
    end
  end

  assign sda = sda_oe ? sda_out : 1'bz;

endmodule

`default_nettype wire
