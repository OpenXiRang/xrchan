module xrchan_props (
  input logic        clk,
  input logic        rst_n,
  input logic        snk_valid,
  input logic [31:0] snk_data,
  input logic [3:0]  snk_keep,
  input logic        snk_last,
  input logic        src_ready,
  input logic        en_cred_send,
  input logic        cred_send_vc,
  input logic [7:0]  cred_send_flit,
  input logic        en_cred_ret,
  input logic        cred_ret_vc
);
  logic        snk_ready, src_valid;
  logic [31:0] src_data;
  logic [7:0]  cred0, cred1;
  logic [3:0]  cyc;
  logic [2:0]  occ_cnt;

  mkXrchanFormalTop dut (
    .CLK(clk),
    .RST_N(rst_n),
    .skidSnk_v(snk_valid),
    .skidSnk_data(snk_data),
    .skidSnk_keep(snk_keep),
    .skidSnk_last(snk_last),
    .skidSnkReady(snk_ready),
    .skidSrcValid(src_valid),
    .skidSrcData(src_data),
    .skidSrcReady_r(src_ready),
    .EN_credSend(en_cred_send),
    .credSend_vc(cred_send_vc),
    .credSend_flit(cred_send_flit),
    .RDY_credSend(),
    .EN_credRet(en_cred_ret),
    .credRet_vc(cred_ret_vc),
    .RDY_credRet(),
    .cred0(cred0),
    .cred1(cred1)
  );

  initial begin
    cyc = 4'd0;
    occ_cnt = 3'd0;
  end

  always @(*) assume (rst_n == (cyc != 4'd0));
  always @(*) if (rst_n) begin
    assume (!en_cred_send || (cred_send_vc ? (cred1 > 8'd0) : (cred0 > 8'd0)));
    assume (!en_cred_ret  || (cred_ret_vc  ? (cred1 < 8'd2) : (cred0 < 8'd2)));
  end

  always @(posedge clk) begin
    cyc <= (cyc == 4'hF) ? 4'hF : (cyc + 4'd1);
    if (!rst_n) begin
      occ_cnt <= 3'd0;
    end else begin
      case ({snk_valid && snk_ready, src_valid && src_ready})
        2'b10: occ_cnt <= occ_cnt + 3'd1;
        2'b01: occ_cnt <= occ_cnt - 3'd1;
        default: occ_cnt <= occ_cnt;
      endcase
    end
  end

  always @(posedge clk) if (cyc >= 4'd1) begin
    if (cyc >= 4'd2 && $past(src_valid && !src_ready)) begin
      p_sched001_valid_hold: assert (src_valid == 1'b1);
      p_sched001_data_hold:  assert (src_data == $past(src_data));
    end
    p_skid_no_underflow:    assert (!(src_valid && src_ready && !(snk_valid && snk_ready) && occ_cnt == 3'd0));
    p_skid_count_conserved: assert (occ_cnt <= 3'd2);
    p_credit_bound_vc0:     assert (cred0 <= 8'd2);
    p_credit_bound_vc1:     assert (cred1 <= 8'd2);
  end
endmodule
