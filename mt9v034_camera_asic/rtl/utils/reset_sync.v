`default_nettype none

module reset_sync (
  input  wire clk,
  input  wire async_rst_n,
  output wire sync_rst_n
);

  reg rst_sync_n_q1;
  reg rst_sync_n_q2;

  always @(posedge clk or negedge async_rst_n) begin
    if (!async_rst_n) begin
      rst_sync_n_q1 <= 1'b0;
      rst_sync_n_q2 <= 1'b0;
    end else begin
      rst_sync_n_q1 <= 1'b1;
      rst_sync_n_q2 <= rst_sync_n_q1;
    end
  end

  assign sync_rst_n = rst_sync_n_q2;

endmodule

`default_nettype wire
