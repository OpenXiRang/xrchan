package StreamChan;

import FIFOF::*;
import Clocks::*;
import Stream::*;

interface StreamSkid#(numeric type dw, numeric type kw);
  interface StreamSnk#(dw, kw) snk;
  interface StreamSrc#(dw, kw) src;
endinterface

// 1-entry skid buffer breaking ready combinational paths while maintaining 1 beat/cycle throughput.
module mkStreamSkid(StreamSkid#(dw, kw));
  Reg#(Bool)          mainV <- mkReg(False);
  Reg#(Beat#(dw, kw)) mainB <- mkReg(unpack(0));
  Reg#(Bool)          skidV <- mkReg(False);
  Reg#(Beat#(dw, kw)) skidB <- mkReg(unpack(0));

  Wire#(Bool)          inV  <- mkDWire(False);
  Wire#(Beat#(dw, kw)) inB  <- mkDWire(unpack(0));
  Wire#(Bool)          outR <- mkDWire(False);

  rule step;
    Bool pop = mainV && outR;
    Bool push = inV && !skidV;
    if (skidV) begin
      if (pop) begin
        mainV <= True;
        mainB <= skidB;
        skidV <= False;
      end
    end else if (mainV) begin
      if (pop) begin
        mainV <= push;
        if (push) mainB <= inB;
      end else if (push) begin
        skidV <= True;
        skidB <= inB;
      end
    end else if (push) begin
      mainV <= True;
      mainB <= inB;
    end
  endrule

  interface StreamSnk snk;
    method Action beat(Bool v, Beat#(dw, kw) b);
      inV <= v;
      inB <= b;
    endmethod
    method Bool ready = !skidV;
  endinterface

  interface StreamSrc src;
    method Bool          valid = mainV;
    method Beat#(dw, kw) data  = mainB;
    method Action ready(Bool r);
      outR <= r;
    endmethod
  endinterface
endmodule

module mkStreamFifo#(Integer depth)(StreamSkid#(dw, kw));
  FIFOF#(Beat#(dw, kw)) q <- mkGSizedFIFOF(True, False, depth);
  Wire#(Bool)          inV  <- mkDWire(False);
  Wire#(Beat#(dw, kw)) inB  <- mkDWire(unpack(0));
  Wire#(Bool)          outR <- mkDWire(False);

  rule enq (inV && q.notFull);
    q.enq(inB);
  endrule
  rule deq (outR && q.notEmpty);
    q.deq;
  endrule

  interface StreamSnk snk;
    method Action beat(Bool v, Beat#(dw, kw) b);
      inV <= v;
      inB <= b;
    endmethod
    method Bool ready = q.notFull;
  endinterface

  interface StreamSrc src;
    method Bool          valid = q.notEmpty;
    method Beat#(dw, kw) data  = q.first;
    method Action ready(Bool r);
      outR <= r;
    endmethod
  endinterface
endmodule

module mkStreamCdc#(Clock sClk, Reset sRst, Clock dClk, Reset dRst)(StreamSkid#(dw, kw));
  SyncFIFOIfc#(Beat#(dw, kw)) q <- mkSyncFIFO(4, sClk, sRst, dClk);
  Wire#(Bool)          inV  <- mkDWire(False);
  Wire#(Beat#(dw, kw)) inB  <- mkDWire(unpack(0));
  Wire#(Bool)          outR <- mkDWire(False);

  rule enq (inV && q.notFull);
    q.enq(inB);
  endrule
  rule deq (outR && q.notEmpty);
    q.deq;
  endrule

  interface StreamSnk snk;
    method Action beat(Bool v, Beat#(dw, kw) b);
      inV <= v;
      inB <= b;
    endmethod
    method Bool ready = q.notFull;
  endinterface

  interface StreamSrc src;
    method Bool          valid = q.notEmpty;
    method Beat#(dw, kw) data  = q.first;
    method Action ready(Bool r);
      outR <= r;
    endmethod
  endinterface
endmodule

interface StreamGearbox2to1#(numeric type dw, numeric type kw);
  interface StreamSnk#(TMul#(2, dw), TMul#(2, kw)) snk;
  interface StreamSrc#(dw, kw) src;
endinterface

module mkStreamGearbox2to1(StreamGearbox2to1#(dw, kw))
    provisos (Add#(dw, a__, TMul#(2, dw)), Add#(kw, b__, TMul#(2, kw)));
  Reg#(Bool)                               full <- mkReg(False);
  Reg#(Bool)                               hi   <- mkReg(False);
  Reg#(Beat#(TMul#(2, dw), TMul#(2, kw)))  bufB <- mkReg(unpack(0));
  Wire#(Bool)                              inV  <- mkDWire(False);
  Wire#(Beat#(TMul#(2, dw), TMul#(2, kw))) inB  <- mkDWire(unpack(0));
  Wire#(Bool)                              outR <- mkDWire(False);

  rule step;
    if (full && outR) begin
      if (!hi) hi <= True;
      else begin
        full <= False;
        hi <= False;
      end
    end else if (!full && inV) begin
      bufB <= inB;
      full <= True;
      hi <= False;
    end
  endrule

  interface StreamSnk snk;
    method Action beat(Bool v, Beat#(TMul#(2, dw), TMul#(2, kw)) b);
      inV <= v;
      inB <= b;
    endmethod
    method Bool ready = !full;
  endinterface

  interface StreamSrc src;
    method Bool valid = full;
    method Beat#(dw, kw) data;
      Bit#(dw) d = hi ? truncateLSB(bufB.data) : truncate(bufB.data);
      Bit#(kw) k = hi ? truncateLSB(bufB.keep) : truncate(bufB.keep);
      Bool l = hi ? bufB.last : False;
      return Beat { data: d, keep: k, last: l };
    endmethod
    method Action ready(Bool r);
      outR <= r;
    endmethod
  endinterface
endmodule

endpackage
