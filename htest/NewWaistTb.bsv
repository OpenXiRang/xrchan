package NewWaistTb;

import RegIf::*;
import Waist::*;
import Stream::*;
import StreamChan::*;
import MemIf::*;

module mkHungTarget(RegTarget#(8, 32));
  method Action req(Bool valid, RegReq#(8, 32) r) = noAction;
  method Bool ready = True;
  method Bool rspValid = False;
  method RegRsp#(32) rsp = RegRsp { rdata: 0, err: False };
endmodule

module mkZeroWaitEcho(RegIf#(8, 32));
  method ActionValue#(RegRsp#(32)) access(RegReq#(8, 32) r);
    return RegRsp { rdata: zeroExtend(r.addr) + 32'h100, err: False };
  endmethod
endmodule

module mkDummyMemTarget(MemTarget#(16, 32, 2));
  Reg#(Bool) v <- mkReg(False);
  Reg#(Bit#(2)) rid <- mkReg(0);
  method Action req(Bool valid, MemReq#(16, 32, 2) r);
    v <= valid;
    rid <= r.id;
  endmethod
  method Bool ready = True;
  method Bool rspValid = v;
  method MemRsp#(32, 2) rsp = MemRsp { rdata: 32'hCAFE, err: False, last: True, id: rid, excl: False };
endmodule

(* synthesize *)
module mkNewWaistTb(Empty);
  RegTarget#(8, 32) hung <- mkHungTarget;
  RegTimeoutIfc#(8, 32) to <- mkRegTimeout(4, hung);
  RegIf#(8, 32) zw <- mkZeroWaitEcho;
  RegTarget#(8, 32) asT <- asTarget(zw);
  RegTarget#(8, 32) win <- mkRegWindow(8'h20, asT);

  StreamSkid#(8, 1) sfifo <- mkStreamFifo(4);
  StreamGearbox2to1#(8, 1) gb <- mkStreamGearbox2to1;

  MemTarget#(16, 32, 2) memRaw <- mkDummyMemTarget;
  MemTarget#(16, 32, 2) excl <- mkExclMonitor(memRaw);

  Reg#(Bit#(6)) cyc <- mkReg(0);
  Reg#(Bool) gotWin <- mkReg(False);
  Reg#(Bool) gotTo  <- mkReg(False);
  Reg#(Bool) gotEx1 <- mkReg(False);
  Reg#(Bool) gotEx0 <- mkReg(False);

  rule drive;
    win.req(cyc == 1, RegReq { addr: 8'h24, write: False, wdata: 0, wstrb: 0 });
    to.tgt.req(cyc == 5, RegReq { addr: 8'h00, write: False, wdata: 0, wstrb: 0 });
    sfifo.snk.beat(cyc == 1, Beat { data: 8'hAA, keep: 1'b1, last: True });
    sfifo.src.ready(cyc == 2);
    gb.snk.beat(cyc == 1, Beat { data: 16'hBEEF, keep: 2'b11, last: True });
    gb.src.ready(cyc == 2 || cyc == 3);

    MemReq#(16, 32, 2) mr = defaultMemReq(16'h10, cyc == 2 || cyc == 3 || cyc == 4, 32'h1234, 4'hF);
    mr.lock = (cyc == 1 || cyc == 2 || cyc == 4);
    excl.req(cyc >= 1 && cyc <= 4, mr);
  endrule

  rule check (cyc < 20);
    if (win.rspValid && win.rsp.rdata == 32'h104) gotWin <= True;
    if (to.tgt.rspValid && to.tgt.rsp.err) gotTo <= True;
    if (cyc == 3 && excl.rspValid && excl.rsp.excl) gotEx1 <= True;
    if (cyc == 5 && excl.rspValid && !excl.rsp.excl) gotEx0 <= True;
    cyc <= cyc + 1;
  endrule

  rule finish (cyc == 20);
    if (!gotWin || !gotTo || !gotEx1 || !gotEx0) begin
      $display("FAIL gotWin=%0d gotTo=%0d gotEx1=%0d gotEx0=%0d", gotWin, gotTo, gotEx1, gotEx0);
      $finish(1);
    end
    $display("PASS NewWaistTb: asTarget + mkRegWindow + mkRegTimeout + mkExclMonitor + mkStreamFifo + mkStreamGearbox passed");
    $finish(0);
  endrule
endmodule

endpackage
