package Waist;

import Vector::*;
import Clocks::*;
import DReg::*;
import RegIf::*;
import MemIf::*;

// 1. Register slice cut (exported under both mkRegCut and mkChanCut for XR-SCHED-003).
module mkRegCut#(RegTarget#(aw, dw) t)(RegTarget#(aw, dw));
  Reg#(Bool)              busy <- mkReg(False);
  Reg#(Bool)              sent <- mkReg(False);
  Reg#(RegReq#(aw, dw))   held <- mkReg(unpack(0));
  Reg#(Bool)              ansV <- mkReg(False);
  Reg#(RegRsp#(dw))       ansX <- mkReg(unpack(0));

  Wire#(Bool)             inV  <- mkDWire(False);
  Wire#(RegReq#(aw, dw))  inR  <- mkDWire(unpack(0));
  Wire#(Bool)             gotW <- mkDWire(False);
  Wire#(Bool)             rspW <- mkDWire(False);
  Wire#(RegRsp#(dw))      datW <- mkDWire(unpack(0));

  rule drive;
    Bool go = busy && !sent;
    t.req(go, held);
    if (go && t.ready) gotW <= True;
    if (busy && t.rspValid) begin
      rspW <= True;
      datW <= t.rsp;
    end
  endrule

  rule upd;
    if (rspW) begin
      busy <= False;
      sent <= False;
      ansV <= True;
      ansX <= datW;
    end else if (!busy && !ansV && inV) begin
      busy <= True;
      sent <= False;
      held <= inR;
    end else begin
      ansV <= False;
      if (gotW) sent <= True;
    end
  endrule

  method Action req(Bool valid, RegReq#(aw, dw) r);
    inV <= valid;
    inR <= r;
  endmethod
  method Bool        ready    = !busy && !ansV;
  method Bool        rspValid = ansV;
  method RegRsp#(dw) rsp      = ansX;
endmodule

module mkChanCut#(RegTarget#(aw, dw) t)(RegTarget#(aw, dw));
  let u <- mkRegCut(t);
  return u;
endmodule

// 2. M:1 round-robin multiplexer -> single RegManager.
module mkRegMux#(Vector#(m, RegManager#(aw, dw)) ms)(RegManager#(aw, dw))
    provisos (Add#(1, _x, m));
  Reg#(Bit#(TLog#(TAdd#(m, 1))))         turn <- mkReg(0);
  Reg#(Maybe#(Bit#(TLog#(TAdd#(m, 1))))) cur  <- mkReg(tagged Invalid);
  Reg#(RegReq#(aw, dw))                  held <- mkReg(unpack(0));

  Wire#(Bool)        dnRdy <- mkDWire(False);
  Wire#(Bool)        dnV   <- mkDWire(False);
  Wire#(RegRsp#(dw)) dnX   <- mkDWire(unpack(0));

  Vector#(m, Wire#(Bool))        gnt  <- replicateM(mkDWire(False));
  Vector#(m, Wire#(RegRsp#(dw))) mrsp <- replicateM(mkDWire(unpack(0)));

  rule arbitrate;
    Bit#(TLog#(TAdd#(m, 1))) s = 0;
    Bool any = False;
    for (Integer i = 0; i < valueOf(m); i = i + 1) begin
      Bit#(TAdd#(TLog#(TAdd#(m, 1)), 1)) w8 = zeroExtend(turn) + fromInteger(i);
      if (w8 >= fromInteger(valueOf(m))) w8 = w8 - fromInteger(valueOf(m));
      Bit#(TLog#(TAdd#(m, 1))) w = truncate(w8);
      if (!any && ms[w].valid) begin s = w; any = True; end
    end
    if (!isValid(cur) && any) begin
      held <= ms[s].req;
      cur  <= tagged Valid s;
    end else if (cur matches tagged Valid .c &&& dnV) begin
      cur <= tagged Invalid;
      Bit#(TAdd#(TLog#(TAdd#(m, 1)), 1)) nx = zeroExtend(c) + 1;
      if (nx >= fromInteger(valueOf(m))) nx = 0;
      turn <= truncate(nx);
      gnt[c]  <= True;
      mrsp[c] <= dnX;
    end
  endrule

  rule drive_up;
    for (Integer i = 0; i < valueOf(m); i = i + 1) begin
      ms[i].ready(gnt[i]);
      ms[i].resp(gnt[i], mrsp[i]);
    end
  endrule

  method Bool            valid = isValid(cur);
  method RegReq#(aw, dw) req   = held;
  method Action ready(Bool r); dnRdy <= r; endmethod
  method Action resp(Bool v, RegRsp#(dw) x);
    dnV <= v;
    dnX <= x;
  endmethod
endmodule

// 3. 1:K address demultiplexer -> downstream RegTargets.
module mkRegDemux#(Vector#(k, Bit#(aw)) bases,
                   Vector#(k, Bit#(aw)) spans,
                   Vector#(k, RegTarget#(aw, dw)) ts)(RegTarget#(aw, dw))
    provisos (Add#(1, _x, k));
  Reg#(Maybe#(Bit#(TLog#(k)))) busy <- mkReg(tagged Invalid);
  Reg#(Bool)                   sent <- mkReg(False);
  Reg#(RegReq#(aw, dw))        held <- mkReg(unpack(0));
  Reg#(Bool)                   missV <- mkReg(False);

  Wire#(Bool)            inV  <- mkDWire(False);
  Wire#(RegReq#(aw, dw)) inR  <- mkDWire(unpack(0));
  Wire#(Bool)            gotW <- mkDWire(False);
  Wire#(Bool)            rspW <- mkDWire(False);
  Wire#(RegRsp#(dw))     datW <- mkDWire(unpack(0));

  rule drive;
    for (Integer i = 0; i < valueOf(k); i = i + 1) begin
      Bool mine = busy matches tagged Valid .b ? b == fromInteger(i) : False;
      Bool go = mine && !sent;
      ts[i].req(go, RegReq { addr: held.addr - bases[i], write: held.write,
                             wdata: held.wdata, wstrb: held.wstrb });
      if (go && ts[i].ready) gotW <= True;
      if (mine && ts[i].rspValid) begin
        rspW <= True;
        datW <= ts[i].rsp;
      end
    end
  endrule

  rule upd;
    if (rspW) begin
      busy <= tagged Invalid;
      sent <= False;
      missV <= False;
    end else if (missV) begin
      missV <= False;
    end else if (!isValid(busy) && inV) begin
      Bool hit = False;
      Bit#(TLog#(k)) which = 0;
      for (Integer i = 0; i < valueOf(k); i = i + 1) begin
        if (inR.addr >= bases[i] && inR.addr < bases[i] + spans[i]) begin
          hit = True;
          which = fromInteger(i);
        end
      end
      if (hit) begin
        busy <= tagged Valid which;
        sent <= False;
        held <= inR;
      end else begin
        missV <= True;
      end
    end else if (gotW) begin
      sent <= True;
    end
  endrule

  method Action req(Bool valid, RegReq#(aw, dw) r);
    inV <= valid;
    inR <= r;
  endmethod
  method Bool        ready    = !isValid(busy) && !missV;
  method Bool        rspValid = rspW || missV;
  method RegRsp#(dw) rsp      = missV ? regErr : datW;
endmodule

// 4. Dual-clock RegTarget CDC bridge.
module mkRegCdc#(Clock sClk, Reset sRst, RegTarget#(aw, dw) dst)(RegTarget#(aw, dw));
  Clock curClk <- exposeCurrentClock;
  Reset curRst <- exposeCurrentReset;

  SyncFIFOIfc#(RegReq#(aw, dw)) reqQ <- mkSyncFIFO(2, curClk, curRst, sClk);
  SyncFIFOIfc#(RegRsp#(dw))     rspQ <- mkSyncFIFO(2, sClk, sRst, curClk);

  Reg#(Bool)            inflight[2] <- mkCReg(2, False);
  Reg#(Bool)            dstBusy[2]  <- mkCReg(2, False);
  Reg#(Bool)            dstSent[2]  <- mkCReg(2, False);
  Reg#(RegReq#(aw, dw)) dstHeld     <- mkReg(unpack(0), clocked_by sClk, reset_by sRst);

  Wire#(Bool)            inV     <- mkDWire(False);
  Wire#(RegReq#(aw, dw)) inR     <- mkDWire(unpack(0));
  Reg#(Bool)             outV[2] <- mkCReg(2, False);
  Reg#(RegRsp#(dw))      outX    <- mkReg(unpack(0));

  rule src_enq (!inflight[0] && inV);
    reqQ.enq(inR);
    inflight[0] <= True;
  endrule

  rule src_deq (inflight[0] && !outV[1]);
    outV[1] <= True;
    outX <= rspQ.first;
    rspQ.deq;
  endrule

  rule src_clr (outV[0]);
    outV[0] <= False;
    inflight[1] <= False;
  endrule

  rule dst_drive (dstBusy[0]);
    Bool go = !dstSent[0];
    dst.req(go, dstHeld);
    if (dst.rspValid && rspQ.notFull) begin
      rspQ.enq(dst.rsp);
      dstBusy[0] <= False;
      dstSent[0] <= False;
    end else if (go && dst.ready) begin
      dstSent[0] <= True;
    end
  endrule

  rule dst_idle (!dstBusy[0]);
    dst.req(False, unpack(0));
  endrule

  rule dst_take (!dstBusy[1]);
    dstHeld <= reqQ.first;
    reqQ.deq;
    dstBusy[1] <= True;
    dstSent[1] <= False;
  endrule

  method Action req(Bool valid, RegReq#(aw, dw) r);
    inV <= valid;
    inR <= r;
  endmethod
  method Bool        ready    = !inflight[0] && reqQ.notFull;
  method Bool        rspValid = outV[0];
  method RegRsp#(dw) rsp      = outX;
endmodule

// 5. Zero-wait RegIf -> stalling RegTarget adapter (1-cycle response register).
module asTarget#(RegIf#(aw, dw) r)(RegTarget#(aw, dw));
  Reg#(Bool)        ansV <- mkReg(False);
  Reg#(RegRsp#(dw)) ansX <- mkReg(unpack(0));
  Wire#(Bool)       inV  <- mkDWire(False);
  Wire#(RegReq#(aw, dw)) inR <- mkDWire(unpack(0));
  Wire#(Bool)       gotW <- mkDWire(False);
  Wire#(RegRsp#(dw)) rspW <- mkDWire(unpack(0));

  rule drive (!ansV && inV);
    let y <- r.access(inR);
    gotW <= True;
    rspW <= y;
  endrule

  rule upd;
    if (gotW) begin
      ansV <= True;
      ansX <= rspW;
    end else begin
      ansV <= False;
    end
  endrule

  method Action req(Bool valid, RegReq#(aw, dw) q);
    inV <= valid;
    inR <= q;
  endmethod
  method Bool        ready    = !ansV;
  method Bool        rspValid = ansV;
  method RegRsp#(dw) rsp      = ansX;
endmodule

// 6. Transaction timeout guard.
interface RegTimeoutIfc#(numeric type aw, numeric type dw);
  interface RegTarget#(aw, dw) tgt;
  (* always_ready *) method Bool timedOut;
endinterface

module mkRegTimeout#(Bit#(16) limit, RegTarget#(aw, dw) dst)(RegTimeoutIfc#(aw, dw));
  Reg#(Bool)            busy <- mkReg(False);
  Reg#(Bool)            sent <- mkReg(False);
  Reg#(RegReq#(aw, dw)) held <- mkReg(unpack(0));
  Reg#(Bit#(16))        cnt  <- mkReg(0);
  Reg#(Bool)            toV  <- mkReg(False);
  Reg#(Bool)            toP  <- mkDReg(False);

  Wire#(Bool)            inV  <- mkDWire(False);
  Wire#(RegReq#(aw, dw)) inR  <- mkDWire(unpack(0));
  Wire#(Bool)            gotW <- mkDWire(False);

  Bool hitTimeout = busy && !dst.rspValid && (cnt >= limit);

  rule drive;
    Bool go = busy && !sent && !hitTimeout;
    dst.req(go, held);
    if (go && dst.ready) gotW <= True;
  endrule

  rule upd;
    if (toV) begin
      toV <= False;
    end else if (hitTimeout) begin
      busy <= False;
      sent <= False;
      cnt  <= 0;
      toV  <= True;
      toP  <= True;
    end else if (busy && dst.rspValid) begin
      busy <= False;
      sent <= False;
      cnt  <= 0;
    end else if (!busy && !toV && inV) begin
      busy <= True;
      sent <= False;
      held <= inR;
      cnt  <= 0;
    end else if (busy) begin
      cnt <= cnt + 1;
      if (gotW) sent <= True;
    end
  endrule

  interface RegTarget tgt;
    method Action req(Bool valid, RegReq#(aw, dw) r);
      inV <= valid;
      inR <= r;
    endmethod
    method Bool        ready    = !busy && !toV;
    method Bool        rspValid = toV || (busy && dst.rspValid);
    method RegRsp#(dw) rsp      = toV ? RegRsp { rdata: 0, err: True } : dst.rsp;
  endinterface
  method Bool timedOut = toP;
endmodule

// 7. Address window offset shifter.
module mkRegWindow#(Bit#(aw) base, RegTarget#(aw, dw) dst)(RegTarget#(aw, dw));
  method Action req(Bool valid, RegReq#(aw, dw) r);
    let q = r;
    q.addr = r.addr - base;
    dst.req(valid, q);
  endmethod
  method Bool        ready    = dst.ready;
  method Bool        rspValid = dst.rspValid;
  method RegRsp#(dw) rsp      = dst.rsp;
endmodule

// 8. M:1 round-robin arbiter to a stalling RegTarget.
module mkArb#(Vector#(m, RegManager#(aw, dw)) ms, RegTarget#(aw, dw) t)(Empty)
    provisos (Add#(1, _x, m));
  Reg#(Bit#(TLog#(TAdd#(m, 1))))         turn <- mkReg(0);
  Reg#(Maybe#(Bit#(TLog#(TAdd#(m, 1))))) cur  <- mkReg(tagged Invalid);

  Vector#(m, Wire#(Bool))          gnt  <- replicateM(mkDWire(False));
  Vector#(m, Wire#(RegRsp#(dw)))   mrsp <- replicateM(
      mkDWire(RegRsp { rdata: 0, err: False }));

  Wire#(Bool)                     actW <- mkDWire(False);
  Wire#(Bool)                     goW  <- mkDWire(False);
  Wire#(Bit#(TLog#(TAdd#(m, 1)))) whoW <- mkDWire(0);
  Wire#(Bit#(TLog#(TAdd#(m, 1)))) selW <- mkDWire(0);

  rule issue;
    Bit#(TLog#(TAdd#(m, 1))) s = 0;
    Bool any = False;
    for (Integer i = 0; i < valueOf(m); i = i + 1) begin
      Bit#(TAdd#(TLog#(TAdd#(m, 1)), 1)) w8 = zeroExtend(turn) + fromInteger(i);
      if (w8 >= fromInteger(valueOf(m))) w8 = w8 - fromInteger(valueOf(m));
      Bit#(TLog#(TAdd#(m, 1))) w = truncate(w8);
      if (!any && ms[w].valid) begin s = w; any = True; end
    end

    Bool go = False;
    RegReq#(aw, dw) rq = unpack(0);
    Bit#(TLog#(TAdd#(m, 1))) who = 0;
    Bool act = False;
    if (cur matches tagged Valid .c) begin
      who = c;
      act = True;
    end else if (any) begin
      go  = True;
      rq  = ms[s].req;
      who = s;
      act = True;
    end
    t.req(go, rq);
    actW <= act;
    goW  <= go;
    whoW <= who;
    selW <= s;
  endrule

  rule collect;
    Bool done = actW && t.rspValid;
    Maybe#(Bit#(TLog#(TAdd#(m, 1)))) ncur = cur;
    Bit#(TLog#(TAdd#(m, 1)))         nturn = turn;
    if (done) begin
      ncur  = tagged Invalid;
      Bit#(TAdd#(TLog#(TAdd#(m, 1)), 1)) nx = zeroExtend(whoW) + 1;
      if (nx >= fromInteger(valueOf(m))) nx = 0;
      nturn = truncate(nx);
    end else if (goW)
      ncur = tagged Valid selW;
    cur  <= ncur;
    turn <= nturn;

    for (Integer i = 0; i < valueOf(m); i = i + 1)
      if (done && whoW == fromInteger(i)) begin
        gnt[i]  <= True;
        mrsp[i] <= t.rsp;
      end
  endrule

  rule drive;
    for (Integer i = 0; i < valueOf(m); i = i + 1) begin
      ms[i].ready(gnt[i]);
      ms[i].resp(gnt[i], mrsp[i]);
    end
  endrule
endmodule

// 9. LR/SC exclusive reservation monitor on MemTarget.
module mkExclMonitor#(MemTarget#(aw, dw, iw) dst)(MemTarget#(aw, dw, iw));
  Reg#(Bool)     resValid <- mkReg(False);
  Reg#(Bit#(aw)) resAddr  <- mkReg(0);
  Reg#(Bit#(iw)) resId    <- mkReg(0);
  Reg#(Bool)     scFail   <- mkReg(False);
  Reg#(Bit#(iw)) scId     <- mkReg(0);
  Reg#(Bool)     pendingExcl <- mkReg(False);

  Wire#(Bool)              inV <- mkDWire(False);
  Wire#(MemReq#(aw, dw, iw)) inR <- mkDWire(unpack(0));

  Bool isFailSc = inV && inR.write && inR.lock && (!resValid || resAddr != inR.addr || resId != inR.id);
  Bool passThru = inV && !isFailSc && !scFail;

  rule drive;
    dst.req(passThru, inR);
  endrule

  rule upd;
    if (scFail) begin
      scFail <= False;
    end else if (isFailSc) begin
      scFail <= True;
      scId <= inR.id;
      resValid <= False;
    end else if (passThru && dst.ready) begin
      if (!inR.write && inR.lock) begin
        resValid <= True;
        resAddr <= inR.addr;
        resId <= inR.id;
        pendingExcl <= True;
      end else if (inR.write && inR.lock) begin
        resValid <= False;
        pendingExcl <= True;
      end else begin
        pendingExcl <= False;
        if (inR.write && resValid && inR.addr == resAddr)
          resValid <= False;
      end
    end
  endrule

  method Action req(Bool valid, MemReq#(aw, dw, iw) r);
    inV <= valid;
    inR <= r;
  endmethod
  method Bool ready = !scFail && dst.ready;
  method Bool rspValid = scFail || dst.rspValid;
  method MemRsp#(dw, iw) rsp;
    if (scFail)
      return MemRsp { rdata: 0, err: False, last: True, id: scId, excl: False };
    else begin
      let x = dst.rsp;
      x.excl = pendingExcl;
      return x;
    end
  endmethod
endmodule

endpackage
