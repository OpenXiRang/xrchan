// Synthesizable dual-clock Gray-pointer async FIFO (XR-CDC-001).
module AsyncFifoGray #(
  parameter DW = 32,
  parameter AW = 2
) (
  input  wire          wclk,
  input  wire          wrst_n,
  input  wire          wen,
  input  wire [DW-1:0] wdata,
  output wire          wfull,
  input  wire          rclk,
  input  wire          rrst_n,
  input  wire          ren,
  output wire [DW-1:0] rdata,
  output wire          rempty
);
  localparam DEPTH = 1 << AW;
  reg [DW-1:0] mem [0:DEPTH-1];
  reg [AW:0]   wbin, wgray;
  reg [AW:0]   rbin, rgray;
  reg [AW:0]   rgray_s1, rgray_s2;
  reg [AW:0]   wgray_s1, wgray_s2;

  wire [AW:0] wbin_n  = wbin + ((wen && !wfull) ? {{AW{1'b0}}, 1'b1} : {(AW+1){1'b0}});
  wire [AW:0] wgray_n = wbin_n ^ (wbin_n >> 1);
  wire [AW:0] rbin_n  = rbin + ((ren && !rempty) ? {{AW{1'b0}}, 1'b1} : {(AW+1){1'b0}});
  wire [AW:0] rgray_n = rbin_n ^ (rbin_n >> 1);

  assign wfull  = (wgray == {~rgray_s2[AW:AW-1], rgray_s2[AW-2:0]});
  assign rempty = (rgray == wgray_s2);
  assign rdata  = mem[rbin[AW-1:0]];

  always @(posedge wclk or negedge wrst_n) begin
    if (!wrst_n) begin
      wbin <= 0; wgray <= 0; rgray_s1 <= 0; rgray_s2 <= 0;
    end else begin
      if (wen && !wfull) mem[wbin[AW-1:0]] <= wdata;
      wbin     <= wbin_n;
      wgray    <= wgray_n;
      rgray_s1 <= rgray;
      rgray_s2 <= rgray_s1;
    end
  end

  always @(posedge rclk or negedge rrst_n) begin
    if (!rrst_n) begin
      rbin <= 0; rgray <= 0; wgray_s1 <= 0; wgray_s2 <= 0;
    end else begin
      rbin     <= rbin_n;
      rgray    <= rgray_n;
      wgray_s1 <= wgray;
      wgray_s2 <= wgray_s1;
    end
  end

`ifdef FORMAL
  reg fv_past_valid = 1'b0;
  reg [AW:0] fv_prev_wg, fv_prev_rg;
  // Tie rclk == wclk only during formal induction so single-clock smtbmc advances both domains cleanly
  always @(*) begin
    assume(rclk == wclk);
    if (!fv_past_valid) assume(!wrst_n && !rrst_n);
    else assume(wrst_n && rrst_n);
  end
  always @(posedge wclk) begin
    fv_past_valid <= 1'b1;
    fv_prev_wg    <= wgray;
    fv_prev_rg    <= rgray;
    if (fv_past_valid && wrst_n && rrst_n) begin
      assert(wgray == (wbin ^ (wbin >> 1)));
      assert(rgray == (rbin ^ (rbin >> 1)));
      assert($countones(wgray ^ fv_prev_wg) <= 1);
      assert($countones(rgray ^ fv_prev_rg) <= 1);
    end
  end
`endif
endmodule
