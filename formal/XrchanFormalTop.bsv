package XrchanFormalTop;

import Stream::*;
import StreamChan::*;
import CreditChan::*;

interface XrchanFormalIfc;
  (* always_ready, always_enabled *)
  method Action skidSnk(Bool v, Bit#(32) data, Bit#(4) keep, Bool last);
  (* always_ready *) method Bool     skidSnkReady;
  (* always_ready *) method Bool     skidSrcValid;
  (* always_ready *) method Bit#(32) skidSrcData;
  (* always_ready, always_enabled *)
  method Action skidSrcReady(Bool r);

  method Action credSend(Bit#(1) vc, Bit#(8) flit);
  method Action credRet(Bit#(1) vc);
  (* always_ready *) method UInt#(8) cred0;
  (* always_ready *) method UInt#(8) cred1;
endinterface

(* synthesize *)
module mkXrchanFormalTop(XrchanFormalIfc);
  StreamSkid#(32, 4)      sk <- mkStreamSkid;
  CreditLink#(Bit#(8), 2) cl <- mkCreditLink(2);

  method Action skidSnk(Bool v, Bit#(32) data, Bit#(4) keep, Bool last) =
    sk.snk.beat(v, Beat { data: data, keep: keep, last: last });
  method Bool     skidSnkReady = sk.snk.ready;
  method Bool     skidSrcValid = sk.src.valid;
  method Bit#(32) skidSrcData  = sk.src.data.data;
  method Action   skidSrcReady(Bool r) = sk.src.ready(r);

  method Action credSend(Bit#(1) vc, Bit#(8) flit) = cl.send(vc, flit);
  method Action credRet(Bit#(1) vc) = cl.retCred(vc);
  method UInt#(8) cred0 = cl.credits(1'b0);
  method UInt#(8) cred1 = cl.credits(1'b1);
endmodule

endpackage
