package CreditChan;

import Vector::*;
import FIFOF::*;
import ChanAbi::*;

interface CreditLink#(type t, numeric type vc);
  method Action send(Bit#(TLog#(vc)) vcId, t flit);
  method Action retCred(Bit#(TLog#(vc)) vcId);
  method Action deq(Bit#(TLog#(vc)) vcId);
  (* always_ready *) method Bool     notEmpty(Bit#(TLog#(vc)) vcId);
  (* always_ready *) method t        first(Bit#(TLog#(vc)) vcId);
  (* always_ready *) method UInt#(8) credits(Bit#(TLog#(vc)) vcId);
endinterface

instance CreditChan#(CreditLink#(t, vc), t, vc);
  function Action sendFlit(CreditLink#(t, vc) link, Bit#(TLog#(vc)) vcId, t flit) = link.send(vcId, flit);
  function Action retCred(CreditLink#(t, vc) link, Bit#(TLog#(vc)) vcId) = link.retCred(vcId);
endinstance

module mkCreditLink#(Integer depth)(CreditLink#(t, vc))
    provisos (Bits#(t, _tw), Add#(1, _vc, vc));
  Vector#(vc, FIFOF#(t))             qs    <- replicateM(mkGSizedFIFOF(True, False, depth));
  Vector#(vc, Array#(Reg#(UInt#(8)))) creds <- replicateM(mkCReg(2, fromInteger(depth)));

  method Action send(Bit#(TLog#(vc)) vcId, t flit);
    if (creds[vcId][0] > 0 && qs[vcId].notFull) begin
      qs[vcId].enq(flit);
      creds[vcId][0] <= creds[vcId][0] - 1;
    end
  endmethod

  method Action retCred(Bit#(TLog#(vc)) vcId);
    if (creds[vcId][1] < fromInteger(depth))
      creds[vcId][1] <= creds[vcId][1] + 1;
  endmethod

  method Action deq(Bit#(TLog#(vc)) vcId);
    if (qs[vcId].notEmpty)
      qs[vcId].deq;
  endmethod

  method Bool     notEmpty(Bit#(TLog#(vc)) vcId) = qs[vcId].notEmpty;
  method t        first(Bit#(TLog#(vc)) vcId)    = qs[vcId].first;
  method UInt#(8) credits(Bit#(TLog#(vc)) vcId)  = creds[vcId][0];
endmodule

endpackage
