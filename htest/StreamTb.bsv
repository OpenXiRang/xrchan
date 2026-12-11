package StreamTb;

import XrchanCfg::*;
import StmtFSM::*;
import Stream::*;
import StreamChan::*;

(* synthesize *)
module mkStreamTb(Empty);
  StreamSkid#(DW, TDiv#(DW, 8)) skid <- mkStreamSkid;

  Reg#(UInt#(8)) sent <- mkReg(0);
  Reg#(UInt#(8)) recv <- mkReg(0);
  Reg#(Bool)     stall <- mkReg(False);
  Reg#(Bool)     bad <- mkReg(False);

  rule feed;
    Bool v = sent < 8;
    Beat#(DW, TDiv#(DW, 8)) b = Beat {
      data: zeroExtend(pack(sent)) + 'hA0,
      keep: '1,
      last: sent == 7
    };
    skid.snk.beat(v, b);
    if (v && skid.snk.ready) sent <= sent + 1;
  endrule

  rule drain;
    Bool rdy = !stall;
    skid.src.ready(rdy);
    if (skid.src.valid && rdy) begin
      Bit#(DW) exp = zeroExtend(pack(recv)) + 'hA0;
      if (skid.src.data.data != exp || skid.src.data.last != (recv == 7)) begin
        $display("FAIL StreamTb: got %08h last=%0d, want %08h last=%0d",
                 skid.src.data.data, skid.src.data.last, exp, recv == 7);
        bad <= True;
      end
      recv <= recv + 1;
    end
  endrule

  Stmt test = seq
    delay(2);
    action stall <= True; endaction
    delay(3);
    action stall <= False; endaction
    await(recv == 8);
    action
      if (bad) $display("FAILED");
      else $display("PASS stream: 8 beats traversed mkStreamSkid with backpressure and last intact");
      $finish(bad ? 1 : 0);
    endaction
  endseq;

  FSM fsm <- mkFSM(test);
  Reg#(Bool) go <- mkReg(False);
  Reg#(UInt#(12)) cyc <- mkReg(0);

  rule start (!go); go <= True; fsm.start; endrule
  rule wdt;
    cyc <= cyc + 1;
    if (cyc > 1000) begin $display("TIMEOUT"); $finish(1); end
  endrule
endmodule

endpackage
