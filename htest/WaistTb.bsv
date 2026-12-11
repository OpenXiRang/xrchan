package WaistTb;

import XrchanCfg::*;
import Vector::*;
import Clocks::*;
import ConfigReg::*;
import StmtFSM::*;
import RegIf::*;
import Waist::*;
import Fakes::*;

(* synthesize *)
module mkWaistTb(Empty);
  Clock curClk <- exposeCurrentClock;
  Reset curRst <- exposeCurrentReset;

  RegTarget#(AW, DW) t0 <- mkSlow(1);
  RegTarget#(AW, DW) t1 <- mkSlow(2);

  RegTarget#(AW, DW) cut0 <- mkRegCut(t0);

  Vector#(2, Bit#(AW)) bases = newVector;
  Vector#(2, Bit#(AW)) spans = newVector;
  Vector#(2, RegTarget#(AW, DW)) ts = newVector;
  bases[0] = 'h00; spans[0] = 'h10; ts[0] = cut0;
  bases[1] = 'h10; spans[1] = 'h10; ts[1] = t1;

  RegTarget#(AW, DW) dmx <- mkRegDemux(bases, spans, ts);
  RegTarget#(AW, DW) cdc <- mkRegCdc(curClk, curRst, dmx);

  // 同时验证 mkRegMux + mkProg
  FakeMgr p0 <- mkProg('h04, 'h11223344, 2, 1);
  FakeMgr p1 <- mkProg('h14, 'h55667788, 2, 2);
  Vector#(2, RegManager#(AW, DW)) ms = newVector;
  ms[0] = p0.m;
  ms[1] = p1.m;
  RegManager#(AW, DW) mux <- mkRegMux(ms);

  Reg#(Bool)            reqV[2]  <- mkCReg(2, False);
  Reg#(RegReq#(AW, DW)) reqR     <- mkConfigReg(unpack(0));
  Reg#(Bool)            gotV[2]  <- mkCReg(2, False);
  Reg#(RegRsp#(DW))     gotX     <- mkConfigReg(unpack(0));
  Reg#(Bool)            bad      <- mkConfigReg(False);
  Reg#(Bool)            muxDone  <- mkReg(False);

  rule drive_cdc;
    if (!muxDone) begin
      cdc.req(mux.valid, mux.req);
      mux.ready(cdc.ready);
      mux.resp(cdc.rspValid, cdc.rsp);
    end else begin
      cdc.req(reqV[0], reqR);
      if (reqV[0] && cdc.ready) reqV[0] <= False;
      if (cdc.rspValid) begin
        gotV[0] <= True;
        gotX <= cdc.rsp;
      end
    end
  endrule

  function Stmt xfer(Bool w, Bit#(AW) a, Bit#(DW) d) = seq
    action
      gotV[1] <= False;
      reqR <= RegReq { addr: a, write: w, wdata: d, wstrb: '1 };
      reqV[1] <= True;
    endaction
    await(gotV[1]);
  endseq;

  Stmt test = seq
    await(p0.fin && p1.fin);
    action
      if (p0.bad || p1.bad) begin
        $display("FAIL WaistTb mkRegMux + mkProg: p0.bad=%0d p1.bad=%0d", p0.bad, p1.bad);
        bad <= True;
      end
      muxDone <= True;
    endaction
    xfer(True,  'h04, 'h12345678);
    xfer(False, 'h04, 0);
    action
      if (gotX.err || gotX.rdata != 'h12345678) begin
        $display("FAIL WaistTb cut+demux+cdc ch0: %08h err=%0d", gotX.rdata, gotX.err);
        bad <= True;
      end
    endaction
    xfer(True,  'h14, 'hCAFEBABE);
    xfer(False, 'h14, 0);
    action
      if (gotX.err || gotX.rdata != 'hCAFEBABE) begin
        $display("FAIL WaistTb demux+cdc ch1: %08h err=%0d", gotX.rdata, gotX.err);
        bad <= True;
      end
    endaction
    xfer(False, 'h30, 0);
    action
      if (!gotX.err) begin
        $display("FAIL WaistTb unmapped address did not error: rdata=%08h err=%0d", gotX.rdata, gotX.err);
        bad <= True;
      end
    endaction
    action
      if (bad) $display("FAILED");
      else $display("PASS waist: mkRegMux + mkRegCut + mkRegDemux + mkRegCdc passed");
      $finish(bad ? 1 : 0);
    endaction
  endseq;

  FSM fsm <- mkFSM(test);
  Reg#(Bool) go <- mkReg(False);
  Reg#(UInt#(12)) cyc <- mkReg(0);
  rule start (!go); go <= True; fsm.start; endrule
  rule wdt;
    cyc <= cyc + 1;
    if (cyc > 3000) begin $display("TIMEOUT"); $finish(1); end
  endrule
endmodule

endpackage
