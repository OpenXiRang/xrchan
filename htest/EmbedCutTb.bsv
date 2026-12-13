package EmbedCutTb;

import FIFOF::*;
import RegIf::*;
import MemIf::*;
import CohIf::*;
import ChanAbi::*;
import Waist::*;

(* synthesize *)
module mkEmbedCutTb(Empty);
  FIFOF#(Bit#(32)) qIn  <- mkFIFOF;
  FIFOF#(Bit#(32)) qOut <- mkFIFOF;
  Empty cut <- mkElasticCut(qIn, qOut);

  Reg#(Bit#(32)) backing <- mkReg(32'hBEEF_0042);
  RegIf#(8, 32) zw = interface RegIf;
    method ActionValue#(RegRsp#(32)) access(RegReq#(8, 32) r);
      if (r.write) backing <= r.wdata;
      return regOk(r.write ? r.wdata : backing);
    endmethod
  endinterface;
  RegTarget#(8, 32) rt <- asTarget(zw);
  MemTarget#(8, 32, 4) mt <- asMem(rt);

  Reg#(Bit#(8))  step   <- mkReg(0);
  Reg#(Bit#(12)) cyc    <- mkReg(0);
  Reg#(Bool)     enqed  <- mkReg(False);
  Reg#(Bool)     gotQ   <- mkReg(False);
  Reg#(Bit#(32)) qVal   <- mkReg(0);

  rule tick;
    cyc <= cyc + 1;
    if (cyc > 200) begin
      $display("TIMEOUT EmbedCutTb step=%0d gotQ=%0d", step, gotQ);
      $finish(1);
    end
  endrule

  rule feed_q (!enqed);
    qIn.enq(32'h5A5A_A5A5);
    enqed <= True;
  endrule

  rule drain_q (!gotQ);
    qVal <= qOut.first;
    qOut.deq;
    gotQ <= True;
  endrule

  rule drive;
    if (step == 0) begin
      if (mt.ready) begin
        mt.req(True, defaultMemReq(8'h0, False, 0, 0));
        step <= 1;
      end else begin
        mt.req(False, unpack(0));
      end
    end else if (step == 1) begin
      mt.req(False, unpack(0));
      if (!mt.rspValid || mt.rsp.err || mt.rsp.rdata != 32'hBEEF_0042) begin
        $display("FAIL asMem single-beat mismatch rdata=%h", mt.rsp.rdata);
        $finish(1);
      end
      step <= 2;
    end else if (step == 2) begin
      if (mt.ready) begin
        let breq = defaultMemReq(8'h0, False, 0, 0);
        breq.len = 3;
        mt.req(True, breq);
        step <= 3;
      end else begin
        mt.req(False, unpack(0));
      end
    end else if (step == 3) begin
      mt.req(False, unpack(0));
      if (!mt.rspValid || !mt.rsp.err) begin
        $display("FAIL asMem burst was NOT rejected!");
        $finish(1);
      end
      step <= 4;
    end else begin
      mt.req(False, unpack(0));
      if (gotQ) begin
        if (qVal != 32'h5A5A_A5A5) begin
          $display("FAIL mkElasticCut mismatch v=%h", qVal);
          $finish(1);
        end
        $display("PASS EmbedCutTb: asMem single-beat + burst-reject + mkElasticCut passed");
        $finish(0);
      end
    end
  endrule
endmodule

endpackage
